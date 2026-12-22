#include "computermanager.h"
#include "boxartmanager.h"
#include "nvhttp.h"
#include "nvpairingmanager.h"

#include <Limelight.h>
#include <QtEndian>

#include <QThread>
#include <QThreadPool>
#include <QRunnable>
#include <QSettings>
#include <QCoreApplication>
#include <QUrl>
#include <QNetworkInterface>
#include <QTcpSocket>
#include <QElapsedTimer>
#include <QProcess>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QEventLoop>
#include <QTimer>
#include <QRegularExpression>
#include <QSet>
#include <QFileInfo>
#include <QStandardPaths>
#include <QPointer>
#include <QUuid>

#include <algorithm>
#include <functional>
#include <utility>

#define SER_HOSTS "hosts"
#define SER_HOSTS_BACKUP "hostsbackup"

static NvComputer::HostOS parseTailscaleOs(const QString& osStr)
{
    return NvComputer::stringToHostOs(osStr);
}

static QHash<QString, NvComputer::HostOS> getCachedTailscaleOsMap()
{
    static QMutex cacheMutex;
    static QElapsedTimer cacheTimer;
    static bool initialized = false;
    static QHash<QString, NvComputer::HostOS> cachedMap;

    QMutexLocker locker(&cacheMutex);
    if (initialized && cacheTimer.elapsed() < 30000) {
        return cachedMap;
    }

    QHash<QString, NvComputer::HostOS> freshMap;
    QString tailscaleBin = QStandardPaths::findExecutable("tailscale");
#ifdef Q_OS_MACOS
    if (tailscaleBin.isEmpty() && QFileInfo::exists("/Applications/Tailscale.app/Contents/MacOS/Tailscale")) {
        tailscaleBin = "/Applications/Tailscale.app/Contents/MacOS/Tailscale";
    }
#endif
    if (!tailscaleBin.isEmpty()) {
        QProcess proc;
        proc.start(tailscaleBin, { "status", "--json" });
        if (proc.waitForFinished(1200) && proc.exitCode() == 0) {
            const QJsonDocument doc = QJsonDocument::fromJson(proc.readAllStandardOutput());
            const QJsonObject peers = doc.object().value("Peer").toObject();
            for (auto it = peers.begin(); it != peers.end(); ++it) {
                const QJsonObject peer = it.value().toObject();
                const NvComputer::HostOS os = parseTailscaleOs(peer.value("OS").toString());
                if (os == NvComputer::OS_UNKNOWN) {
                    continue;
                }
                const QJsonArray ips = peer.value("TailscaleIPs").toArray();
                for (const QJsonValue& ipVal : ips) {
                    const QString ipStr = ipVal.toString().trimmed();
                    if (!ipStr.isEmpty()) {
                        freshMap.insert(ipStr, os);
                    }
                }
                const QString hostName = peer.value("HostName").toString().trimmed().toLower();
                if (!hostName.isEmpty()) {
                    freshMap.insert("host:" + hostName, os);
                }
            }
        } else {
            proc.kill();
        }
    }

    cachedMap = freshMap;
    cacheTimer.restart();
    initialized = true;
    return cachedMap;
}

static bool probeTcpPortOpen(const QHostAddress& addr, quint16 port, int timeoutMs)
{
    QTcpSocket sock;
    sock.connectToHost(addr, port);
    const bool ok = sock.waitForConnected(timeoutMs);
    sock.abort();
    return ok;
}

static NvComputer::HostOS probeSshBannerOs(const QHostAddress& addr, int timeoutMs)
{
    QTcpSocket sock;
    sock.connectToHost(addr, 22);
    if (!sock.waitForConnected(timeoutMs)) {
        sock.abort();
        return NvComputer::OS_UNKNOWN;
    }
    QByteArray banner;
    if (sock.waitForReadyRead(timeoutMs)) {
        banner = sock.read(256);
    }
    sock.abort();
    if (banner.isEmpty()) {
        return NvComputer::OS_UNKNOWN;
    }
    const QString text = QString::fromLatin1(banner);
    return NvComputer::stringToHostOs(text);
}

static NvComputer::HostOS probeHostOsOverNetwork(const QString& ipStr,
                                                  const QString& hostname,
                                                  NvComputer::HostOS currentOs)
{
    NvComputer::HostOS best = currentOs;

    // 1. Authoritative Tailscale peer OS (by IP first, then hostname)
    const QHash<QString, NvComputer::HostOS> tsMap = getCachedTailscaleOsMap();
    if (!ipStr.isEmpty() && tsMap.contains(ipStr)) {
        const NvComputer::HostOS tsOs = tsMap.value(ipStr);
        if (best == NvComputer::OS_UNKNOWN || (best == NvComputer::OS_LINUX && tsOs > NvComputer::OS_LINUX)) {
            best = tsOs;
        }
    }
    if (best == NvComputer::OS_UNKNOWN && !hostname.isEmpty()) {
        const QString key = "host:" + hostname.trimmed().toLower();
        if (tsMap.contains(key)) {
            best = tsMap.value(key);
        }
    }

    QHostAddress addr(ipStr);
    if (addr.isNull()) {
        return best;
    }

    // 2. If unknown or generic Linux, check SSH banner (can identify exact Linux distro!)
    if (best == NvComputer::OS_UNKNOWN || best == NvComputer::OS_LINUX) {
        const NvComputer::HostOS sshOs = probeSshBannerOs(addr, 350);
        if (sshOs != NvComputer::OS_UNKNOWN) {
            if (best == NvComputer::OS_UNKNOWN || sshOs > NvComputer::OS_LINUX) {
                best = sshOs;
            }
        }
    }

    // 3. If still unknown, check classic Windows service ports (RDP 3389, SMB 445)
    if (best == NvComputer::OS_UNKNOWN) {
        if (probeTcpPortOpen(addr, 3389, 300) || probeTcpPortOpen(addr, 445, 300)) {
            best = NvComputer::OS_WINDOWS;
        }
    }

    return best;
}

class PcMonitorThread : public QThread
{
    Q_OBJECT

#define TRIES_BEFORE_OFFLINING 2
#define POLLS_PER_APPLIST_FETCH 10

public:
    PcMonitorThread(NvComputer* computer)
        : m_Computer(computer)
    {
        setObjectName("Polling thread for " + computer->name);
    }

private:
    bool tryPollComputer(QNetworkAccessManager* nam, NvAddress address, bool& changed)
    {
        NvHTTP http(address, 0, m_Computer->serverCert, !m_Computer->isNvidiaServerSoftware, nam);

        QString serverInfo;
        try {
            serverInfo = http.getServerInfo(NvHTTP::NvLogLevel::NVLL_NONE, true);
        } catch (...) {
            return false;
        }

        NvComputer newState(http, serverInfo);

        // Ensure the machine that responded is the one we intended to contact
        if (m_Computer->uuid != newState.uuid) {
            qInfo() << "Found unexpected PC" << newState.name << "looking for" << m_Computer->name;
            return false;
        }

        changed = m_Computer->update(newState);
        return true;
    }

    bool updateAppList(QNetworkAccessManager* nam, bool& changed)
    {
        NvHTTP http(m_Computer, nam);

        QVector<NvApp> appList;

        try {
            appList = http.getAppList();
            if (appList.isEmpty()) {
                return false;
            }
        } catch (...) {
            return false;
        }

        QWriteLocker lock(&m_Computer->lock);
        changed = m_Computer->updateAppList(appList);
        return true;
    }

    void run() override
    {
        // Reduce the power and performance impact of our
        // computer status polling while it's running.
        setPriority(QThread::LowPriority);
#if QT_VERSION >= QT_VERSION_CHECK(6, 9, 0)
        setServiceLevel(QThread::QualityOfService::Eco);
#endif

        // Share the QNetworkAccessManager to conserve resources when polling.
        // Each instance creates a worker thread, so sharing them ensures that
        // we are not spamming a new thread for every single polling attempt.
        //
        // Since QThread inherit the priority of the current thread, this also
        // ensures that the NAM's worker thread will inherit our lower priority.
        QNetworkAccessManager nam;

        // Always fetch the applist the first time
        int pollsSinceLastAppListFetch = POLLS_PER_APPLIST_FETCH;
        bool attemptedOsProbe = false;

        // Pre-seed OS from cached Tailscale peer info even if host is currently offline
        {
            NvComputer::HostOS curOs;
            QString hostName;
            QVector<NvAddress> addrs;
            {
                QReadLocker lock(&m_Computer->lock);
                curOs = m_Computer->detectedOs;
                hostName = m_Computer->name;
                addrs = { m_Computer->activeAddress, m_Computer->localAddress,
                          m_Computer->manualAddress, m_Computer->remoteAddress };
            }
            if (curOs == NvComputer::OS_UNKNOWN) {
                const auto tsMap = getCachedTailscaleOsMap();
                NvComputer::HostOS matched = NvComputer::OS_UNKNOWN;
                for (const NvAddress& a : addrs) {
                    if (!a.isNull() && tsMap.contains(a.address())) {
                        matched = tsMap.value(a.address());
                        break;
                    }
                }
                if (matched == NvComputer::OS_UNKNOWN && !hostName.isEmpty()) {
                    const QString key = "host:" + hostName.trimmed().toLower();
                    if (tsMap.contains(key)) {
                        matched = tsMap.value(key);
                    }
                }
                if (matched != NvComputer::OS_UNKNOWN) {
                    QWriteLocker lock(&m_Computer->lock);
                    m_Computer->detectedOs = matched;
                    emit computerStateChanged(m_Computer);
                }
            }
        }

        while (!isInterruptionRequested()) {
            bool stateChanged = false;
            bool online = false;
            bool wasOnline = m_Computer->state == NvComputer::CS_ONLINE;
            for (int i = 0; i < (wasOnline ? TRIES_BEFORE_OFFLINING : 1) && !online; i++) {
                for (auto& address : m_Computer->uniqueAddresses()) {
                    if (isInterruptionRequested()) {
                        return;
                    }

                    if (tryPollComputer(&nam, address, stateChanged)) {
                        if (!wasOnline) {
                            qInfo() << m_Computer->name << "is now online at" << m_Computer->activeAddress.toString();
                        }
                        online = true;
                        break;
                    }
                }
            }

            // Perform OS/distro network probe once when online if still unknown or generic Linux
            if (online && !attemptedOsProbe && !isInterruptionRequested()) {
                NvComputer::HostOS curOs;
                QString activeIp;
                QString hostName;
                {
                    QReadLocker lock(&m_Computer->lock);
                    curOs = m_Computer->detectedOs;
                    activeIp = m_Computer->activeAddress.address();
                    hostName = m_Computer->name;
                }
                if (curOs == NvComputer::OS_UNKNOWN || curOs == NvComputer::OS_LINUX) {
                    const NvComputer::HostOS probedOs = probeHostOsOverNetwork(activeIp, hostName, curOs);
                    if (probedOs != curOs && probedOs != NvComputer::OS_UNKNOWN) {
                        QWriteLocker lock(&m_Computer->lock);
                        m_Computer->detectedOs = probedOs;
                        stateChanged = true;
                        qInfo() << "Detected host OS for" << hostName << "as" << NvComputer::hostOsDisplayName(probedOs);
                    }
                }
                attemptedOsProbe = true;
            }
            if (!online) {
                attemptedOsProbe = false;
            }

            // Check if we failed after all retry attempts
            // Note: we don't need to acquire the read lock here,
            // because we're on the writing thread.
            if (!online && m_Computer->state != NvComputer::CS_OFFLINE) {
                qInfo() << m_Computer->name << "is now offline";
                m_Computer->state = NvComputer::CS_OFFLINE;
                stateChanged = true;
            }

            // Grab the applist if it's empty or it's been long enough that we need to refresh
            pollsSinceLastAppListFetch++;
            if (m_Computer->state == NvComputer::CS_ONLINE &&
                    m_Computer->pairState == NvComputer::PS_PAIRED &&
                    (m_Computer->appList.isEmpty() || pollsSinceLastAppListFetch >= POLLS_PER_APPLIST_FETCH)) {
                // Notify prior to the app list poll since it may take a while, and we don't
                // want to delay onlining of a machine, especially if we already have a cached list.
                if (stateChanged) {
                    emit computerStateChanged(m_Computer);
                    stateChanged = false;
                }

                if (updateAppList(&nam, stateChanged)) {
                    pollsSinceLastAppListFetch = 0;
                }
            }

            if (stateChanged) {
                // Tell anyone listening that we've changed state
                emit computerStateChanged(m_Computer);
            }

            // Wait a bit to poll again, but do it in 100 ms chunks
            // so we can be interrupted reasonably quickly.
            // FIXME: QWaitCondition would be better.
            for (int i = 0; i < 30 && !isInterruptionRequested(); i++) {
                QThread::msleep(100);
            }
        }
    }

signals:
   void computerStateChanged(NvComputer* computer);

private:
    NvComputer* m_Computer;
};

ComputerManager::ComputerManager(StreamingPreferences* prefs)
    : m_Prefs(prefs),
      m_PollingRef(0),
      m_MdnsBrowser(nullptr),
      m_CompatFetcher(nullptr),
      m_NeedsDelayedFlush(false),
      m_NetworkScanThread(nullptr),
      m_ScanningNetwork(false)
{
    QSettings settings;

    // If there's a hosts backup copy, we must have failed to commit
    // a previous update before exiting. Restore the backup now.
    int hosts = settings.beginReadArray(SER_HOSTS_BACKUP);
    if (hosts == 0) {
        // If there's no host backup, read from the primary location.
        settings.endArray();
        hosts = settings.beginReadArray(SER_HOSTS);
    }

    // Inflate our hosts from QSettings
    for (int i = 0; i < hosts; i++) {
        settings.setArrayIndex(i);
        NvComputer* computer = new NvComputer(settings);
        m_KnownHosts[computer->uuid] = computer;
        m_LastSerializedHosts[computer->uuid] = *computer;
    }
    settings.endArray();

    // Fetch latest compatibility data asynchronously
    m_CompatFetcher.start();

    // Start the delayed flush thread to handle saveHosts() calls
    m_DelayedFlushThread = new DelayedFlushThread(this);
    m_DelayedFlushThread->start();

    // To quit in a timely manner, we must block additional requests
    // after we receive the aboutToQuit() signal. This is necessary
    // because NvHTTP uses aboutToQuit() to abort requests in progress
    // while quitting, however this is a one time signal - additional
    // requests would not be aborted and block termination.
    connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, &ComputerManager::handleAboutToQuit);
}

ComputerManager::~ComputerManager()
{
    stopNetworkScan();
    if (m_NetworkScanThread != nullptr) {
        m_NetworkScanThread->wait();
        delete m_NetworkScanThread;
        m_NetworkScanThread = nullptr;
    }

    // Stop the delayed flush thread before acquiring the lock in write mode
    // to avoid deadlocking with a flush that needs the lock in read mode.
    {
        // Acquire the delayed flush mutex before requesting interruption and
        // waking the thread so we cannot race with its predicate check and wait().
        {
            QMutexLocker locker(&m_DelayedFlushMutex);
            m_DelayedFlushThread->requestInterruption();
            m_DelayedFlushCondition.wakeOne();
        }

        // Wait for it to terminate (and finish any pending flush)
        m_DelayedFlushThread->wait();
        delete m_DelayedFlushThread;

        // Delayed flushes should have completed by now
        Q_ASSERT(!m_NeedsDelayedFlush);
    }

    QWriteLocker lock(&m_Lock);

    // Delete machines that haven't been resolved yet
    while (!m_PendingResolution.isEmpty()) {
        MdnsPendingComputer* computer = m_PendingResolution.first();
        delete computer;
        m_PendingResolution.removeFirst();
    }

    // Delete the browser to stop discovery
    delete m_MdnsBrowser;
    m_MdnsBrowser = nullptr;

    // Interrupt polling
    for (ComputerPollingEntry* entry : std::as_const(m_PollEntries)) {
        entry->interrupt();
    }

    // Delete all polling entries (and associated threads)
    for (ComputerPollingEntry* entry : std::as_const(m_PollEntries)) {
        delete entry;
    }

    // Destroy all NvComputer objects now that polling is halted
    for (NvComputer* computer : std::as_const(m_KnownHosts)) {
        delete computer;
    }
}

void DelayedFlushThread::run() {
    for (;;) {
        // Wait for a delayed flush request or an interruption
        {
            QMutexLocker locker(&m_ComputerManager->m_DelayedFlushMutex);

            while (!QThread::currentThread()->isInterruptionRequested() && !m_ComputerManager->m_NeedsDelayedFlush) {
                m_ComputerManager->m_DelayedFlushCondition.wait(&m_ComputerManager->m_DelayedFlushMutex);
            }

            // Bail without flushing if we woke up for an interruption alone.
            // If we have both an interruption and a flush request, do the flush.
            if (!m_ComputerManager->m_NeedsDelayedFlush) {
                Q_ASSERT(QThread::currentThread()->isInterruptionRequested());
                break;
            }

            // Reset the delayed flush flag to ensure any racing saveHosts() call will set it again
            m_ComputerManager->m_NeedsDelayedFlush = false;

            // Update the last serialized hosts map under the delayed flush mutex
            m_ComputerManager->m_LastSerializedHosts.clear();
            for (const NvComputer* computer : std::as_const(m_ComputerManager->m_KnownHosts)) {
                // Copy the current state of the NvComputer to allow us to check later if we need
                // to serialize it again when attribute updates occur.
                QReadLocker computerLock(&computer->lock);
                m_ComputerManager->m_LastSerializedHosts[computer->uuid] = *computer;
            }
        }

        // Perform the flush
        {
            QSettings settings;

            // First, write to the backup location
            settings.beginWriteArray(SER_HOSTS_BACKUP);
            {
                QReadLocker lock(&m_ComputerManager->m_Lock);
                int i = 0;
                for (const NvComputer* computer : std::as_const(m_ComputerManager->m_KnownHosts)) {
                    settings.setArrayIndex(i++);
                    computer->serialize(settings, false);
                }
            }
            settings.endArray();

            // Next, write to the primary location
            settings.remove(SER_HOSTS);
            settings.beginWriteArray(SER_HOSTS);
            {
                QReadLocker lock(&m_ComputerManager->m_Lock);
                int i = 0;
                for (const NvComputer* computer : std::as_const(m_ComputerManager->m_KnownHosts)) {
                    settings.setArrayIndex(i++);
                    computer->serialize(settings, true);
                }
            }
            settings.endArray();

            // Finally, delete the backup copy
            settings.remove(SER_HOSTS_BACKUP);
        }
    }
}

void ComputerManager::saveHosts()
{
    Q_ASSERT(m_DelayedFlushThread != nullptr && m_DelayedFlushThread->isRunning());

    // Punt to a worker thread because QSettings on macOS can take ages (> 500 ms)
    // to persist our host list to disk (especially when a host has a bunch of apps).
    QMutexLocker locker(&m_DelayedFlushMutex);
    m_NeedsDelayedFlush = true;
    m_DelayedFlushCondition.wakeOne();
}

QHostAddress ComputerManager::getBestGlobalAddressV6(QVector<QHostAddress> &addresses)
{
    for (const QHostAddress& address : addresses) {
        if (address.protocol() == QAbstractSocket::IPv6Protocol) {
            if (address.isInSubnet(QHostAddress("fe80::"), 10)) {
                // Link-local
                continue;
            }

            if (address.isInSubnet(QHostAddress("fec0::"), 10)) {
                qInfo() << "Ignoring site-local address:" << address;
                continue;
            }

            if (address.isInSubnet(QHostAddress("fc00::"), 7)) {
                qInfo() << "Ignoring ULA:" << address;
                continue;
            }

            if (address.isInSubnet(QHostAddress("2002::"), 16)) {
                qInfo() << "Ignoring 6to4 address:" << address;
                continue;
            }

            if (address.isInSubnet(QHostAddress("2001::"), 32)) {
                qInfo() << "Ignoring Teredo address:" << address;
                continue;
            }

            return address;
        }
    }

    return QHostAddress();
}

void ComputerManager::startPolling()
{
    QWriteLocker lock(&m_Lock);

    if (++m_PollingRef > 1) {
        return;
    }

    if (m_Prefs->enableMdns) {
        // Start an MDNS query for GameStream hosts
        m_MdnsServer.reset(new QMdnsEngine::Server());
        m_MdnsBrowser = new QMdnsEngine::Browser(m_MdnsServer.data(), "_nvstream._tcp.local.");
        connect(m_MdnsBrowser, &QMdnsEngine::Browser::serviceAdded,
                this, [this](const QMdnsEngine::Service& service) {
            qInfo() << "Discovered mDNS host:" << service.hostname();

            MdnsPendingComputer* pendingComputer = new MdnsPendingComputer(m_MdnsServer, service);
            connect(pendingComputer, &MdnsPendingComputer::resolvedHost,
                    this, &ComputerManager::handleMdnsServiceResolved);
            m_PendingResolution.append(pendingComputer);
        });
    }
    else {
        qWarning() << "mDNS is disabled by user preference";
    }

    // Start polling threads for each known host
    QMapIterator<QString, NvComputer*> i(m_KnownHosts);
    while (i.hasNext()) {
        i.next();
        startPollingComputer(i.value());
    }
}

// Must hold m_Lock for write
void ComputerManager::startPollingComputer(NvComputer* computer)
{
    if (m_PollingRef == 0) {
        return;
    }

    ComputerPollingEntry* pollingEntry;

    if (!m_PollEntries.contains(computer->uuid)) {
        pollingEntry = m_PollEntries[computer->uuid] = new ComputerPollingEntry();
    }
    else {
        pollingEntry = m_PollEntries[computer->uuid];
    }

    if (!pollingEntry->isActive()) {
        PcMonitorThread* thread = new PcMonitorThread(computer);
        connect(thread, &PcMonitorThread::computerStateChanged,
                this, &ComputerManager::handleComputerStateChanged);
        pollingEntry->setActiveThread(thread);
        thread->start();
    }
}

void ComputerManager::handleMdnsServiceResolved(MdnsPendingComputer* computer,
                                                QVector<QHostAddress>& addresses)
{
    QHostAddress v6Global = getBestGlobalAddressV6(addresses);
    bool added = false;

    // Add the host using the IPv4 address
    for (const QHostAddress& address : std::as_const(addresses)) {
        if (address.protocol() == QAbstractSocket::IPv4Protocol) {
            // NB: We don't just call addNewHost() here with v6Global because the IPv6
            // address may not be reachable (if the user hasn't installed the IPv6 helper yet
            // or if this host lacks outbound IPv6 capability). We want to add IPv6 even if
            // it's not currently reachable.
            addNewHost(NvAddress(address, computer->port()),
                       true, computer->hostname(),
                       NvAddress(v6Global, computer->port()));
            added = true;
            break;
        }
    }

    if (!added) {
        // If we get here, there wasn't an IPv4 address so we'll do it v6-only
        for (const QHostAddress& address : std::as_const(addresses)) {
            if (address.protocol() == QAbstractSocket::IPv6Protocol) {
                // Use a link-local or site-local address for the "local address"
                if (address.isInSubnet(QHostAddress("fe80::"), 10) ||
                        address.isInSubnet(QHostAddress("fec0::"), 10) ||
                        address.isInSubnet(QHostAddress("fc00::"), 7)) {
                    addNewHost(NvAddress(address, computer->port()),
                               true, computer->hostname(),
                               NvAddress(v6Global, computer->port()));
                    break;
                }
            }
        }
    }

    m_PendingResolution.removeOne(computer);
    computer->deleteLater();
}

void ComputerManager::saveHost(NvComputer *computer)
{
    // If no serializable properties changed, don't bother saving hosts
    QMutexLocker lock(&m_DelayedFlushMutex);
    QReadLocker computerLock(&computer->lock);
    if (!m_LastSerializedHosts.value(computer->uuid).isEqualSerialized(*computer)) {
        // Queue a request for a delayed flush to QSettings outside of the lock
        computerLock.unlock();
        lock.unlock();
        saveHosts();
    }
}

void ComputerManager::handleComputerStateChanged(NvComputer* computer)
{
    emit computerStateChanged(computer);

    if (computer->pendingQuit && computer->currentGameId == 0) {
        computer->pendingQuit = false;
        emit quitAppCompleted(QVariant());
    }

    // Save updates to this host
    saveHost(computer);
}

QVector<NvComputer*> ComputerManager::getComputers()
{
    QReadLocker lock(&m_Lock);

    // Return a sorted host list
    auto hosts = QVector<NvComputer*>::fromList(m_KnownHosts.values());
    std::stable_sort(hosts.begin(), hosts.end(), [](const NvComputer* host1, const NvComputer* host2) {
        return host1->name.toLower() < host2->name.toLower();
    });
    return hosts;
}

class DeferredHostDeletionTask : public QRunnable
{
public:
    DeferredHostDeletionTask(ComputerManager* cm, NvComputer* computer)
        : m_Computer(computer),
          m_ComputerManager(cm) {}

    void run()
    {
        ComputerPollingEntry* pollingEntry;

        // Only do the minimum amount of work while holding the writer lock.
        // We must release it before calling saveHosts().
        {
            QWriteLocker lock(&m_ComputerManager->m_Lock);

            pollingEntry = m_ComputerManager->m_PollEntries.take(m_Computer->uuid);

            m_ComputerManager->m_KnownHosts.remove(m_Computer->uuid);
        }

        // Persist the new host list with this computer deleted
        m_ComputerManager->saveHosts();

        // Delete the polling entry first. This will stop all polling threads too.
        delete pollingEntry;

        // Delete cached box art
        BoxArtManager::deleteBoxArt(m_Computer);

        // Finally, delete the computer itself. This must be done
        // last because the polling thread might be using it.
        delete m_Computer;
    }

private:
    NvComputer* m_Computer;
    ComputerManager* m_ComputerManager;
};

void ComputerManager::deleteHost(NvComputer* computer)
{
    // Punt to a worker thread to avoid stalling the
    // UI while waiting for the polling thread to die
    QThreadPool::globalInstance()->start(new DeferredHostDeletionTask(this, computer));
}

void ComputerManager::renameHost(NvComputer* computer, QString name)
{
    {
        QWriteLocker lock(&computer->lock);

        computer->name = name;
        computer->hasCustomName = true;
    }

    // Notify the UI of the state change
    handleComputerStateChanged(computer);
}

void ComputerManager::setHostOs(NvComputer* computer, NvComputer::HostOS hostOs)
{
    {
        QWriteLocker lock(&computer->lock);

        computer->hostOsOverride = hostOs;
    }

    // Notify the UI of the state change
    handleComputerStateChanged(computer);
}

void ComputerManager::clientSideAttributeUpdated(NvComputer* computer)
{
    // Notify the UI of the state change
    handleComputerStateChanged(computer);
}

void ComputerManager::handleAboutToQuit()
{
    stopNetworkScan();

    QReadLocker lock(&m_Lock);

    // Interrupt polling threads immediately, so they
    // avoid making additional requests while quitting
    for (ComputerPollingEntry* entry : std::as_const(m_PollEntries)) {
        entry->interrupt();
    }
}

class PendingPairingTask : public QObject, public QRunnable
{
    Q_OBJECT

public:
    PendingPairingTask(ComputerManager* computerManager, NvComputer* computer, QString pin)
        : m_ComputerManager(computerManager),
          m_Computer(computer),
          m_Pin(pin)
    {
        connect(this, &PendingPairingTask::pairingCompleted,
                computerManager, &ComputerManager::pairingCompleted);
    }

signals:
    void pairingCompleted(NvComputer* computer, QString error);

private:
    void run()
    {
        NvPairingManager pairingManager(m_Computer);

        try {
           NvPairingManager::PairState result = pairingManager.pair(m_Computer->appVersion, m_Pin, m_Computer->serverCert);
           switch (result)
           {
           case NvPairingManager::PairState::PIN_WRONG:
               emit pairingCompleted(m_Computer, tr("The PIN from the PC didn't match. Please try again."));
               break;
           case NvPairingManager::PairState::FAILED:
               if (m_Computer->currentGameId != 0) {
                   emit pairingCompleted(m_Computer, tr("You cannot pair while a previous session is still running on the host PC. Quit any running games or reboot the host PC, then try pairing again."));
               }
               else {
                   emit pairingCompleted(m_Computer, tr("Pairing failed. Please try again."));
               }
               break;
           case NvPairingManager::PairState::ALREADY_IN_PROGRESS:
               emit pairingCompleted(m_Computer, tr("Another pairing attempt is already in progress."));
               break;
           case NvPairingManager::PairState::PAIRED:
               // Persist the newly pinned server certificate for this host
               m_ComputerManager->saveHost(m_Computer);

               emit pairingCompleted(m_Computer, nullptr);
               break;
           }
        } catch (const GfeHttpResponseException& e) {
            emit pairingCompleted(m_Computer, tr("GeForce Experience returned error: %1").arg(e.toQString()));
        } catch (const QtNetworkReplyException& e) {
            emit pairingCompleted(m_Computer, e.toQString());
        }
    }

    ComputerManager* m_ComputerManager;
    NvComputer* m_Computer;
    QString m_Pin;
};

void ComputerManager::pairHost(NvComputer* computer, QString pin)
{
    // Punt to a worker thread to avoid stalling the
    // UI while waiting for pairing to complete
    PendingPairingTask* pairing = new PendingPairingTask(this, computer, pin);
    QThreadPool::globalInstance()->start(pairing);
}

class PendingQuitTask : public QObject, public QRunnable
{
    Q_OBJECT

public:
    PendingQuitTask(ComputerManager* computerManager, NvComputer* computer)
        : m_Computer(computer)
    {
        connect(this, &PendingQuitTask::quitAppFailed,
                computerManager, &ComputerManager::quitAppCompleted);
    }

signals:
    void quitAppFailed(QString error);

private:
    void run()
    {
        NvHTTP http(m_Computer);

        try {
            if (m_Computer->currentGameId != 0) {
                http.quitApp();
            }
        } catch (const GfeHttpResponseException& e) {
            {
                QWriteLocker lock(&m_Computer->lock);
                m_Computer->pendingQuit = false;
            }
            if (e.getStatusCode() == 599) {
                // 599 is a special code we make a custom message for
                emit quitAppFailed(tr("The running game wasn't started by this PC. "
                                      "You must quit the game on the host PC manually or use the device that originally started the game."));
            }
            else {
                emit quitAppFailed(e.toQString());
            }
        } catch (const QtNetworkReplyException& e) {
            {
                QWriteLocker lock(&m_Computer->lock);
                m_Computer->pendingQuit = false;
            }
            emit quitAppFailed(e.toQString());
        }
    }

    NvComputer* m_Computer;
};

void ComputerManager::quitRunningApp(NvComputer* computer)
{
    QWriteLocker lock(&computer->lock);
    computer->pendingQuit = true;

    PendingQuitTask* quit = new PendingQuitTask(this, computer);
    QThreadPool::globalInstance()->start(quit);
}

void ComputerManager::stopPollingAsync()
{
    QWriteLocker lock(&m_Lock);

    Q_ASSERT(m_PollingRef > 0);
    if (--m_PollingRef > 0) {
        return;
    }

    // Delete machines that haven't been resolved yet
    while (!m_PendingResolution.isEmpty()) {
        MdnsPendingComputer* computer = m_PendingResolution.first();
        computer->deleteLater();
        m_PendingResolution.removeFirst();
    }

    // Delete the browser and server to stop discovery and refresh polling
    delete m_MdnsBrowser;
    m_MdnsBrowser = nullptr;
    m_MdnsServer.reset();

    // Interrupt all threads, but don't wait for them to terminate
    for (ComputerPollingEntry* entry : std::as_const(m_PollEntries)) {
        entry->interrupt();
    }
}

void ComputerManager::addNewHostManually(QString address)
{
    QUrl url = QUrl::fromUserInput("moonlight://" + address);
    if (url.isValid() && !url.host().isEmpty() && url.scheme() == "moonlight") {
        // If there wasn't a port specified, use the default
        addNewHost(NvAddress(url.host(), url.port(DEFAULT_HTTP_PORT)), false);
    }
    else if (QHostAddress(address).protocol() == QAbstractSocket::IPv6Protocol) {
        // The user specified an IPv6 literal without URL escaping, so use the default port
        addNewHost(NvAddress(address, DEFAULT_HTTP_PORT), false);
    }
    else {
        emit computerAddCompleted(false, false);
    }
}

class PendingAddTask : public QObject, public QRunnable
{
    Q_OBJECT

public:
    PendingAddTask(ComputerManager* computerManager, QString name, NvAddress address, NvAddress mdnsIpv6Address, bool mdns)
        : m_ComputerManager(computerManager),
          m_Name(name),
          m_Address(address),
          m_MdnsIpv6Address(mdnsIpv6Address),
          m_Mdns(mdns),
          m_AboutToQuit(false)
    {
        connect(this, &PendingAddTask::computerAddCompleted,
                computerManager, &ComputerManager::computerAddCompleted);
        connect(this, &PendingAddTask::computerStateChanged,
                computerManager, &ComputerManager::handleComputerStateChanged);
        connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit,
                this, &PendingAddTask::handleAboutToQuit);
    }

signals:
    void computerAddCompleted(QVariant success, QVariant detectedPortBlocking);

    void computerStateChanged(NvComputer* computer);

private:
    void handleAboutToQuit()
    {
        m_AboutToQuit = true;
    }

    QString fetchServerInfo(NvHTTP& http)
    {
        QString serverInfo;

        // Do nothing if we're quitting
        if (m_AboutToQuit) {
            return QString();
        }

        try {
            // There's a race condition between GameStream servers reporting presence over
            // mDNS and the HTTPS server being ready to respond to our queries. To work
            // around this issue, we will issue the request again after a few seconds if
            // we see a ServiceUnavailableError error.
            try {
                serverInfo = http.getServerInfo(NvHTTP::NVLL_VERBOSE);
            } catch (const QtNetworkReplyException& e) {
                if (e.getError() == QNetworkReply::ServiceUnavailableError) {
                    qWarning() << "Retrying request in 5 seconds after ServiceUnavailableError";
                    QThread::sleep(5);
                    serverInfo = http.getServerInfo(NvHTTP::NVLL_VERBOSE);
                    qInfo() << "Retry successful";
                }
                else {
                    // Rethrow other errors
                    throw e;
                }
            }
            return serverInfo;
        } catch (...) {
            if (!m_Mdns) {
                unsigned int portTestResult;

                if (m_ComputerManager->m_Prefs->detectNetworkBlocking) {
                    // We failed to connect to the specified PC. Let's test to make sure this network
                    // isn't blocking Moonlight, so we can tell the user about it.
                    portTestResult = LiTestClientConnectivity("qt.conntest.moonlight-stream.org", 443,
                                                              ML_PORT_FLAG_TCP_47984 | ML_PORT_FLAG_TCP_47989);
                }
                else {
                    portTestResult = 0;
                }

                emit computerAddCompleted(false, portTestResult != 0 && portTestResult != ML_TEST_RESULT_INCONCLUSIVE);
            }
            return QString();
        }
    }

    void run()
    {
        // Use the placeholder UID for the initial poll, then we'll switch to the real one if it's not GFE
        NvHTTP http(m_Address, 0, QSslCertificate(), false);

        if (m_Mdns) {
            if (m_MdnsIpv6Address.isNull()) {
                qInfo() << "Processing new PC" << m_Name << "from mDNS with local address" << m_Address.toString();
            }
            else {
                qInfo() << "Processing new PC" << m_Name << "from mDNS with local address" << m_Address.toString()
                        << "and IPv6 address" << m_MdnsIpv6Address.toString();
            }
        }
        else {
            qInfo() << "Processing new PC at" << m_Address.toString() << "from user";
        }

        // Perform initial serverinfo fetch over HTTP since we don't know which cert to use
        QString serverInfo = fetchServerInfo(http);
        if (serverInfo.isEmpty() && !m_MdnsIpv6Address.isNull()) {
            // Retry using the global IPv6 address if the IPv4 or link-local IPv6 address fails
            http.setAddress(m_MdnsIpv6Address);
            serverInfo = fetchServerInfo(http);
        }
        if (serverInfo.isEmpty()) {
            return;
        }

        // Create initial newComputer using HTTP serverinfo with no pinned cert
        NvComputer* newComputer = new NvComputer(http, serverInfo);
        http.setTrueUid(!newComputer->isNvidiaServerSoftware);

        // Check if we have a record of this host UUID to pull the pinned cert
        NvComputer* existingComputer;
        {
            QReadLocker lock(&m_ComputerManager->m_Lock);
            existingComputer = m_ComputerManager->m_KnownHosts.value(newComputer->uuid);
            if (existingComputer != nullptr) {
                http.setServerCert(existingComputer->serverCert);
            }
        }

        // Fetch serverinfo again over HTTPS with the pinned cert
        if (existingComputer != nullptr) {
            Q_ASSERT(http.httpsPort() != 0);
            serverInfo = fetchServerInfo(http);
            if (serverInfo.isEmpty()) {
                return;
            }

            // Update the polled computer with the HTTPS information
            NvComputer httpsComputer(http, serverInfo);
            newComputer->update(httpsComputer);
        }

        // Update addresses depending on the context
        if (m_Mdns) {
            // Only update local address if we actually reached the PC via this address.
            // If we reached it via the IPv6 address after the local address failed,
            // don't store the non-working local address.
            if (http.address() == m_Address) {
                newComputer->localAddress = m_Address;
            }

            // Get the WAN IP address using STUN if we're on mDNS over IPv4
            if (QHostAddress(newComputer->localAddress.address()).protocol() == QAbstractSocket::IPv4Protocol) {
                quint32 addr;
                int err = LiFindExternalAddressIP4("stun.moonlight-stream.org", 3478, &addr);
                if (err == 0) {
                    newComputer->setRemoteAddress(QHostAddress(qFromBigEndian(addr)));
                }
                else {
                    qWarning() << "STUN failed to get WAN address:" << err;
                }
            }

            if (!m_MdnsIpv6Address.isNull()) {
                Q_ASSERT(QHostAddress(m_MdnsIpv6Address.address()).protocol() == QAbstractSocket::IPv6Protocol);
                newComputer->ipv6Address = m_MdnsIpv6Address;
            }
        }
        else {
            newComputer->manualAddress = m_Address;
        }

        QHostAddress hostAddress(m_Address.address());
        bool addressIsSiteLocalV4 =
                hostAddress.isInSubnet(QHostAddress("10.0.0.0"), 8) ||
                hostAddress.isInSubnet(QHostAddress("172.16.0.0"), 12) ||
                hostAddress.isInSubnet(QHostAddress("192.168.0.0"), 16);

        {
            // Check if this PC already exists using opportunistic read lock
            m_ComputerManager->m_Lock.lockForRead();
            NvComputer* existingComputer = m_ComputerManager->m_KnownHosts.value(newComputer->uuid);

            // If it doesn't already exist, convert to a write lock in preparation for updating.
            //
            // NB: ComputerManager's lock protects the host map itself, not the elements inside.
            // Those are protected by their individual locks. Since we only mutate the map itself
            // when the PC doesn't exist, we need the lock in write-mode for that case only.
            if (existingComputer == nullptr) {
                m_ComputerManager->m_Lock.unlock();
                m_ComputerManager->m_Lock.lockForWrite();

                // Since we had to unlock to lock for write, someone could have raced and added
                // this PC before us. We have to check again whether it already exists.
                existingComputer = m_ComputerManager->m_KnownHosts.value(newComputer->uuid);
            }

            if (existingComputer != nullptr) {
                // Fold it into the existing PC
                bool changed = existingComputer->update(*newComputer);
                delete newComputer;

                // Drop the lock before notifying
                m_ComputerManager->m_Lock.unlock();

                // For non-mDNS clients, let them know it succeeded
                if (!m_Mdns) {
                    emit computerAddCompleted(true, false);
                }

                // Tell our client if something changed
                if (changed) {
                    qInfo() << existingComputer->name << "is now at" << existingComputer->activeAddress.toString();
                    emit computerStateChanged(existingComputer);
                }
            }
            else {
                // Store this in our active sets
                m_ComputerManager->m_KnownHosts[newComputer->uuid] = newComputer;

                // Start polling if enabled (write lock required)
                m_ComputerManager->startPollingComputer(newComputer);

                // Drop the lock before notifying
                m_ComputerManager->m_Lock.unlock();

                // If this wasn't added via mDNS but it is a RFC 1918 IPv4 address and not a VPN,
                // go ahead and do the STUN request now to populate an external address.
                if (!m_Mdns && addressIsSiteLocalV4 && newComputer->getActiveAddressReachability() != NvComputer::RI_VPN) {
                    quint32 addr;
                    int err = LiFindExternalAddressIP4("stun.moonlight-stream.org", 3478, &addr);
                    if (err == 0) {
                        newComputer->setRemoteAddress(QHostAddress(qFromBigEndian(addr)));
                    }
                    else {
                        qWarning() << "STUN failed to get WAN address:" << err;
                    }
                }

                // For non-mDNS clients, let them know it succeeded
                if (!m_Mdns) {
                    emit computerAddCompleted(true, false);
                }

                // Tell our client about this new PC
                emit computerStateChanged(newComputer);
            }
        }
    }

    ComputerManager* m_ComputerManager;
    QString m_Name;
    NvAddress m_Address;
    NvAddress m_MdnsIpv6Address;
    bool m_Mdns;
    bool m_AboutToQuit;
};

void ComputerManager::addNewHost(NvAddress address, bool mdns, QString name, NvAddress mdnsIpv6Address)
{
    // Punt to a worker thread to avoid stalling the
    // UI while waiting for serverinfo query to complete
    PendingAddTask* addTask = new PendingAddTask(this, name, address, mdnsIpv6Address, mdns);
    QThreadPool::globalInstance()->start(addTask);
}

QString ComputerManager::generatePinString()
{
    char* pin = LiGeneratePairingPin();
    if (pin == nullptr) {
        return {};
    }

    QString pinStr = QString::fromUtf8(pin);
    LiFreePairingPin(pin);
    return pinStr;
}

static bool isVpnInterface(const QNetworkInterface& iface, const QHostAddress& addr)
{
    const QString name = iface.name().toLower();
    const QString human = iface.humanReadableName().toLower();

    if (name.startsWith("utun") || name.startsWith("tun") || name.startsWith("tap") ||
            name.startsWith("wg") || name.startsWith("tailscale") || name.startsWith("zt") ||
            name.startsWith("ppp") || name.startsWith("ipsec") || name.startsWith("vpn") ||
            human.contains("tailscale") || human.contains("zerotier") ||
            human.contains("wireguard") || human.contains("vpn")) {
        return true;
    }

    // Tailscale / CGNAT VPN range (100.64.0.0/10)
    if (addr.protocol() == QAbstractSocket::IPv4Protocol &&
            addr.isInSubnet(QHostAddress("100.64.0.0"), 10)) {
        return true;
    }

    return false;
}

static QString classifyInterfaceType(const QNetworkInterface& iface, const QHostAddress& addr)
{
    if (isVpnInterface(iface, addr)) {
        return QStringLiteral("VPN");
    }
    if (iface.type() == QNetworkInterface::Wifi || iface.type() == QNetworkInterface::Ieee80211) {
        return QStringLiteral("Wi-Fi");
    }
    if (iface.type() == QNetworkInterface::Ethernet) {
        return QStringLiteral("LAN");
    }
    const QString human = iface.humanReadableName().toLower();
    if (human.contains("wi-fi") || human.contains("wifi") || human.contains("wireless") || human.contains("wlan")) {
        return QStringLiteral("Wi-Fi");
    }
    return QStringLiteral("LAN");
}

static QString classifyAddressType(const QHostAddress& addr,
                                   const QHash<QString, QString>& exactTypeHints,
                                   const QVector<QPair<QPair<quint32, quint32>, QString>>& subnetHints)
{
    const QString ipStr = addr.toString();
    if (exactTypeHints.contains(ipStr)) {
        return exactTypeHints.value(ipStr);
    }
    if (addr.protocol() == QAbstractSocket::IPv4Protocol) {
        if (addr.isInSubnet(QHostAddress("100.64.0.0"), 10)) {
            return QStringLiteral("VPN");
        }
        const quint32 ip = addr.toIPv4Address();
        for (const auto& entry : subnetHints) {
            if ((ip & entry.first.second) == entry.first.first) {
                return entry.second;
            }
        }
    }
    return QStringLiteral("LAN");
}

static QByteArray decodeChunkedHttpBody(const QByteArray& raw)
{
    QByteArray out;
    int pos = 0;
    while (pos < raw.size()) {
        int lineEnd = raw.indexOf("\r\n", pos);
        if (lineEnd == -1) {
            break;
        }
        QByteArray sizeLine = raw.mid(pos, lineEnd - pos).trimmed();
        int semi = sizeLine.indexOf(';');
        if (semi != -1) {
            sizeLine = sizeLine.left(semi);
        }
        bool ok = false;
        int chunkSize = sizeLine.toInt(&ok, 16);
        if (!ok || chunkSize <= 0) {
            break;
        }
        pos = lineEnd + 2;
        if (pos + chunkSize > raw.size()) {
            out.append(raw.mid(pos));
            break;
        }
        out.append(raw.mid(pos, chunkSize));
        pos += chunkSize + 2;
    }
    return out;
}

static QString fetchServerInfoFast(const QHostAddress& address, quint16 port, int timeoutMs)
{
    QTcpSocket socket;
    socket.connectToHost(address, port);
    if (!socket.waitForConnected(timeoutMs)) {
        return QString();
    }

    const QString reqUuid = QUuid::createUuid().toString(QUuid::WithoutBraces);
    const QByteArray request =
            "GET /serverinfo?uniqueid=0123456789ABCDEF&uuid=" + reqUuid.toLatin1() + " HTTP/1.1\r\n"
            "Host: " + address.toString().toLatin1() + ":" + QByteArray::number(port) + "\r\n"
            "Connection: close\r\n\r\n";

    socket.write(request);
    socket.flush();

    QByteArray response;
    QElapsedTimer timer;
    timer.start();
    while (timer.elapsed() < timeoutMs) {
        if (socket.waitForReadyRead(150)) {
            response.append(socket.readAll());
            if (response.contains("</root>")) {
                break;
            }
        }
        else if (socket.state() == QAbstractSocket::UnconnectedState) {
            response.append(socket.readAll());
            break;
        }
    }
    socket.disconnectFromHost();

    int headerEnd = response.indexOf("\r\n\r\n");
    if (headerEnd == -1) {
        return QString();
    }

    const QByteArray headers = response.left(headerEnd).toLower();
    if (!headers.startsWith("http/1.") || (!headers.contains(" 200 ") && !headers.contains(" 200\r\n"))) {
        return QString();
    }

    QByteArray body = response.mid(headerEnd + 4);
    if (headers.contains("transfer-encoding: chunked")) {
        QByteArray decoded = decodeChunkedHttpBody(body);
        if (!decoded.isEmpty()) {
            body = decoded;
        }
    }

    if (!body.contains("<hostname>") && !body.contains("<uniqueid>")) {
        return QString();
    }

    return QString::fromUtf8(body);
}

class NetworkScanThread : public QThread
{
    Q_OBJECT

public:
    explicit NetworkScanThread(ComputerManager* cm)
        : m_ComputerManager(cm)
    {
        setObjectName("Moonlight Network Scanner");
    }

signals:
    void scanProgressChanged(int scanned, int total, QString networksLabel);
    void hostDiscovered(QString name, QString address, QString hostOs, QString networkType, bool alreadyAdded);
    void scanFinished(int foundCount);

protected:
    void run() override
    {
        setPriority(QThread::LowPriority);

        QSet<QString> ownAddresses;
        QSet<QString> seenTargets;
        QVector<QHostAddress> targets;
        QHash<QString, QString> exactTypeHints;
        QVector<QPair<QPair<quint32, quint32>, QString>> subnetHints;
        QStringList activeNetTypes;

        auto addNetTypeLabel = [&activeNetTypes](const QString& label) {
            if (!activeNetTypes.contains(label)) {
                activeNetTypes.append(label);
            }
        };

        auto addTarget = [&](const QHostAddress& addr) {
            if (isInterruptionRequested()) {
                return;
            }
            if (addr.isNull() || addr.protocol() != QAbstractSocket::IPv4Protocol) {
                return;
            }
            const quint32 ip = addr.toIPv4Address();
            // Skip 0.x, 127.x, 169.254.x, multicast/reserved (>= 224.0.0.0)
            const quint8 firstOctet = (ip >> 24) & 0xFF;
            if (firstOctet == 0 || firstOctet == 127 || firstOctet >= 224) {
                return;
            }
            if (((ip >> 16) & 0xFFFF) == 0xA9FE) {
                return;
            }
            const QString ipStr = addr.toString();
            if (ownAddresses.contains(ipStr) || seenTargets.contains(ipStr)) {
                return;
            }
            if (targets.size() >= 1024) {
                return;
            }
            seenTargets.insert(ipStr);
            targets.append(addr);
        };

        // 1. Enumerate local network interfaces (LAN, Wi-Fi, VPN)
        struct InterfaceRange {
            quint32 start;
            quint32 end;
            QString type;
        };
        QVector<InterfaceRange> scanRanges;

        const QList<QNetworkInterface> interfaces = QNetworkInterface::allInterfaces();
        for (const QNetworkInterface& iface : interfaces) {
            const auto flags = iface.flags();
            if (!(flags & QNetworkInterface::IsUp) ||
                    !(flags & QNetworkInterface::IsRunning) ||
                    (flags & QNetworkInterface::IsLoopBack)) {
                continue;
            }

            const QList<QNetworkAddressEntry> entries = iface.addressEntries();
            for (const QNetworkAddressEntry& entry : entries) {
                const QHostAddress ip = entry.ip();
                if (ip.protocol() != QAbstractSocket::IPv4Protocol) {
                    continue;
                }
                const quint32 ipVal = ip.toIPv4Address();
                const quint8 firstOctet = (ipVal >> 24) & 0xFF;
                if (firstOctet == 0 || firstOctet == 127 || firstOctet >= 224 ||
                        ((ipVal >> 16) & 0xFFFF) == 0xA9FE) {
                    continue;
                }

                ownAddresses.insert(ip.toString());

                const QString type = classifyInterfaceType(iface, ip);
                addNetTypeLabel(type);

                int prefixLen = entry.prefixLength();
                if (prefixLen < 0 || prefixLen > 32) {
                    prefixLen = 24;
                }
                const quint32 actualMask = prefixLen == 0 ? 0 : (0xFFFFFFFFu << (32 - prefixLen));
                subnetHints.append(qMakePair(qMakePair(ipVal & actualMask, actualMask), type));

                // Clamp subnet scan window to at most /24 (254 hosts) per interface
                const int scanPrefix = qMax(prefixLen, 24);
                const quint32 scanMask = 0xFFFFFFFFu << (32 - scanPrefix);
                const quint32 netBase = ipVal & scanMask;
                const quint32 broadcast = netBase | (~scanMask);
                if (broadcast > netBase + 1) {
                    scanRanges.append({ netBase + 1, broadcast - 1, type });
                }
            }
        }

        // 2. Collect known hosts first so they resolve immediately
        QSet<QString> knownUuids;
        QSet<QString> knownIps;
        {
            QReadLocker lock(&m_ComputerManager->m_Lock);
            for (NvComputer* host : std::as_const(m_ComputerManager->m_KnownHosts)) {
                QReadLocker hostLock(&host->lock);
                knownUuids.insert(host->uuid);
                const NvAddress addrs[] = {
                    host->activeAddress, host->localAddress, host->manualAddress, host->remoteAddress
                };
                for (const NvAddress& a : addrs) {
                    if (!a.isNull()) {
                        const QString ipStr = a.address();
                        knownIps.insert(ipStr);
                        addTarget(QHostAddress(ipStr));
                    }
                }
            }
        }

        // 3. Collect Tailscale VPN peer IPs if Tailscale CLI is available
        if (!isInterruptionRequested()) {
            QString tailscaleBin = QStandardPaths::findExecutable("tailscale");
#ifdef Q_OS_MACOS
            if (tailscaleBin.isEmpty() && QFileInfo::exists("/Applications/Tailscale.app/Contents/MacOS/Tailscale")) {
                tailscaleBin = "/Applications/Tailscale.app/Contents/MacOS/Tailscale";
            }
#endif
            if (!tailscaleBin.isEmpty()) {
                QProcess proc;
                proc.start(tailscaleBin, { "status", "--json" });
                if (proc.waitForFinished(1200) && proc.exitCode() == 0) {
                    const QJsonDocument doc = QJsonDocument::fromJson(proc.readAllStandardOutput());
                    const QJsonObject peers = doc.object().value("Peer").toObject();
                    for (auto it = peers.begin(); it != peers.end(); ++it) {
                        const QJsonObject peer = it.value().toObject();
                        if (!peer.value("Online").toBool(true)) {
                            continue;
                        }
                        const QJsonArray ips = peer.value("TailscaleIPs").toArray();
                        for (const QJsonValue& ipVal : ips) {
                            QHostAddress peerAddr(ipVal.toString());
                            if (peerAddr.protocol() == QAbstractSocket::IPv4Protocol) {
                                exactTypeHints.insert(peerAddr.toString(), QStringLiteral("VPN"));
                                addNetTypeLabel(QStringLiteral("VPN"));
                                addTarget(peerAddr);
                            }
                        }
                    }
                }
                else {
                    proc.kill();
                }
            }
        }

        // 4. Collect ARP neighbor IPs (fast catch for active LAN/Wi-Fi/bridged VPN peers)
        if (!isInterruptionRequested()) {
            QProcess arpProc;
#ifdef Q_OS_WIN32
            arpProc.start("arp", { "-a" });
#else
            arpProc.start("arp", { "-an" });
#endif
            if (arpProc.waitForFinished(1000)) {
                const QString out = QString::fromUtf8(arpProc.readAllStandardOutput());
                static const QRegularExpression ipv4Regex(R"((\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}))");
                auto matches = ipv4Regex.globalMatch(out);
                while (matches.hasNext()) {
                    const QString ipStr = matches.next().captured(1);
                    QHostAddress addr(ipStr);
                    if (addr.protocol() == QAbstractSocket::IPv4Protocol) {
                        addTarget(addr);
                    }
                }
            }
            else {
                arpProc.kill();
            }
        }

        // 5. Add full clamped subnet ranges from active interfaces
        for (const InterfaceRange& range : scanRanges) {
            for (quint32 ip = range.start; ip <= range.end; ++ip) {
                if (isInterruptionRequested()) {
                    break;
                }
                addTarget(QHostAddress(ip));
                if (targets.size() >= 1024) {
                    break;
                }
            }
            if (targets.size() >= 1024 || isInterruptionRequested()) {
                break;
            }
        }

        const int total = targets.size();
        const QString networksLabel = activeNetTypes.isEmpty()
                ? QStringLiteral("LAN")
                : activeNetTypes.join(QStringLiteral(" • "));

        emit scanProgressChanged(0, total, networksLabel);

        // 6. Probe port 47989 with genuine async concurrency (64 sockets in flight)
        const int maxConcurrent = 64;
        const int connectTimeoutMs = 450;

        QVector<QHostAddress> openHosts;
        QSet<QString> discoveredUuids;
        QSet<QString> discoveredIps;
        int nextIdx = 0;
        int scanned = 0;
        int lastEmittedScanned = -1;
        int inFlight = 0;
        int foundCount = 0;

        auto queryAndEmitHost = [&](const QHostAddress& addr) {
            if (isInterruptionRequested()) {
                return;
            }
            const QString serverInfo = fetchServerInfoFast(addr, DEFAULT_HTTP_PORT, 1500);
            if (serverInfo.isEmpty()) {
                return;
            }

            const QString uuid = NvHTTP::getXmlString(serverInfo, "uniqueid");
            QString hostname = NvHTTP::getXmlString(serverInfo, "hostname");
            if (hostname.isEmpty()) {
                hostname = addr.toString();
            }

            const QString ipStr = addr.toString();
            if ((!uuid.isEmpty() && discoveredUuids.contains(uuid)) || discoveredIps.contains(ipStr)) {
                return;
            }
            if (!uuid.isEmpty()) {
                discoveredUuids.insert(uuid);
            }
            discoveredIps.insert(ipStr);

            const bool isNvidia = NvHTTP::getXmlString(serverInfo, "state").contains("MJOLNIR");
            const QString gpuModel = NvHTTP::getXmlString(serverInfo, "gputype");
            NvComputer::HostOS detectedOs = NvComputer::detectHostOs(serverInfo, isNvidia, gpuModel, hostname);
            if (detectedOs == NvComputer::OS_UNKNOWN || detectedOs == NvComputer::OS_LINUX) {
                detectedOs = probeHostOsOverNetwork(ipStr, hostname, detectedOs);
            }
            const QString osStr = NvComputer::hostOsToString(detectedOs);
            const QString netType = classifyAddressType(addr, exactTypeHints, subnetHints);
            const bool alreadyAdded = (!uuid.isEmpty() && knownUuids.contains(uuid)) || knownIps.contains(ipStr);

            foundCount++;
            emit hostDiscovered(hostname, ipStr, osStr, netType, alreadyAdded);
        };

        if (total > 0 && !isInterruptionRequested()) {
            QEventLoop loop;
            QVector<QTcpSocket*> activeSockets;
            activeSockets.reserve(maxConcurrent);

            std::function<void()> pumpQueue;
            auto finishSlot = [&](QTcpSocket* sock, bool isOpen, const QHostAddress& addr) {
                if (!activeSockets.removeOne(sock)) {
                    return;
                }
                sock->blockSignals(true);
                sock->abort();
                sock->deleteLater();
                inFlight--;
                scanned++;
                if (isOpen) {
                    openHosts.append(addr);
                }
                if (scanned != lastEmittedScanned && (scanned - lastEmittedScanned >= 8 || scanned == total)) {
                    lastEmittedScanned = scanned;
                    emit scanProgressChanged(scanned, total, networksLabel);
                }
                if (isInterruptionRequested()) {
                    loop.quit();
                    return;
                }
                pumpQueue();
                if (inFlight == 0 && nextIdx >= total) {
                    loop.quit();
                }
            };

            pumpQueue = [&]() {
                while (inFlight < maxConcurrent && nextIdx < total && !isInterruptionRequested()) {
                    const QHostAddress addr = targets[nextIdx++];
                    QTcpSocket* sock = new QTcpSocket();
                    activeSockets.append(sock);
                    inFlight++;

                    QTimer* timer = new QTimer(sock);
                    timer->setSingleShot(true);

                    QObject::connect(sock, &QTcpSocket::connected, &loop, [&, sock, addr]() {
                        finishSlot(sock, true, addr);
                    });
#if QT_VERSION >= QT_VERSION_CHECK(5, 15, 0)
                    QObject::connect(sock, &QTcpSocket::errorOccurred, &loop, [&, sock, addr](QAbstractSocket::SocketError) {
                        finishSlot(sock, false, addr);
                    });
#else
                    QObject::connect(sock, QOverload<QAbstractSocket::SocketError>::of(&QTcpSocket::error),
                                     &loop, [&, sock, addr](QAbstractSocket::SocketError) {
                        finishSlot(sock, false, addr);
                    });
#endif
                    QObject::connect(timer, &QTimer::timeout, &loop, [&, sock, addr]() {
                        finishSlot(sock, false, addr);
                    });

                    timer->start(connectTimeoutMs);
                    sock->connectToHost(addr, DEFAULT_HTTP_PORT);
                }
            };

            bool drainingHosts = false;
            QTimer cancelWatch;
            cancelWatch.setInterval(40);
            QObject::connect(&cancelWatch, &QTimer::timeout, &loop, [&]() {
                if (isInterruptionRequested()) {
                    loop.quit();
                    return;
                }
                if (drainingHosts) {
                    return;
                }
                drainingHosts = true;
                while (!openHosts.isEmpty() && !isInterruptionRequested()) {
                    const QHostAddress addr = openHosts.takeFirst();
                    queryAndEmitHost(addr);
                }
                drainingHosts = false;
            });
            cancelWatch.start();

            pumpQueue();
            if (inFlight > 0 && !isInterruptionRequested()) {
                loop.exec();
            }
            cancelWatch.stop();

            // Clean up any remaining active sockets
            for (QTcpSocket* sock : activeSockets) {
                sock->abort();
                delete sock;
            }
            activeSockets.clear();

            // Drain any remaining open hosts discovered right as the loop exited
            while (!openHosts.isEmpty() && !isInterruptionRequested()) {
                const QHostAddress addr = openHosts.takeFirst();
                queryAndEmitHost(addr);
            }
        }

        if (!isInterruptionRequested()) {
            emit scanProgressChanged(total, total, networksLabel);
        }
        emit scanFinished(foundCount);
    }

private:
    ComputerManager* m_ComputerManager;
};

bool ComputerManager::isScanningNetwork() const
{
    return m_ScanningNetwork.load();
}

void ComputerManager::startNetworkScan()
{
    stopNetworkScan();

    if (m_NetworkScanThread != nullptr) {
        m_NetworkScanThread->wait();
        delete m_NetworkScanThread;
        m_NetworkScanThread = nullptr;
    }

    m_ScanningNetwork.store(true);
    emit scanningNetworkChanged(true);

    NetworkScanThread* scanThread = new NetworkScanThread(this);
    m_NetworkScanThread = scanThread;
    connect(scanThread, &NetworkScanThread::scanProgressChanged,
            this, &ComputerManager::scanProgressChanged);
    connect(scanThread, &NetworkScanThread::hostDiscovered,
            this, &ComputerManager::hostDiscovered);
    connect(scanThread, &NetworkScanThread::scanFinished,
            this, &ComputerManager::handleNetworkScanFinished);
    scanThread->start();
}

void ComputerManager::stopNetworkScan()
{
    if (m_NetworkScanThread != nullptr) {
        m_NetworkScanThread->requestInterruption();
    }
    if (m_ScanningNetwork.exchange(false)) {
        emit scanningNetworkChanged(false);
    }
}

void ComputerManager::handleNetworkScanFinished(int foundCount)
{
    m_ScanningNetwork.store(false);
    emit scanningNetworkChanged(false);
    emit networkScanFinished(foundCount);
}

#include "computermanager.moc"
