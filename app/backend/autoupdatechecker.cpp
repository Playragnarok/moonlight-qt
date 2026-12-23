#include "autoupdatechecker.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QSysInfo>
#include <QTextStream>
#include <QUrl>

#include <utility>

namespace {
constexpr const char* kGitHubBranch = "evo";
constexpr const char* kGitHubReleasesApi = "https://api.github.com/repos/Playragnarok/moonlight-qt/releases?per_page=30";
constexpr const char* kGitHubEvoVersionUrl = "https://raw.githubusercontent.com/Playragnarok/moonlight-qt/evo/app/version.txt";
constexpr const char* kGitHubEvoRepoUrl = "https://github.com/Playragnarok/moonlight-qt";
constexpr const char* kGitHubReleasesPageUrl = "https://github.com/Playragnarok/moonlight-qt/releases";

#if defined(Q_OS_WIN32)
bool isWindowsPortableInstall()
{
    const QString appDir = QFileInfo(QCoreApplication::applicationFilePath()).absolutePath();
    return QFile::exists(QDir(appDir).filePath(QStringLiteral("portable.dat"))) ||
           QFile::exists(QDir::currentPath() + QStringLiteral("/portable.dat"));
}
#endif

bool containsAnyToken(const QString& text, const QStringList& tokens)
{
    for (const QString& token : tokens) {
        if (text.contains(token)) {
            return true;
        }
    }
    return false;
}

QString normalizeArch()
{
    const QString arch = QSysInfo::buildCpuArchitecture().toLower();
    if (arch.contains("arm64") || arch.contains("aarch64")) {
        return QStringLiteral("arm64");
    }
    if (arch.contains("x86_64") || arch.contains("amd64")) {
        return QStringLiteral("x86_64");
    }
    if (arch == "i386" || arch == "x86") {
        return QStringLiteral("x86");
    }
    return arch;
}

QString findEnclosingMacAppBundle(const QString& executablePath)
{
    QDir dir(QFileInfo(executablePath).absolutePath());
    while (!dir.isRoot()) {
        if (dir.dirName().endsWith(QStringLiteral(".app"), Qt::CaseInsensitive)) {
            return dir.absolutePath();
        }
        if (!dir.cdUp()) {
            break;
        }
    }
    return QString();
}
} // namespace

AutoUpdateChecker::AutoUpdateChecker(QObject *parent) :
    QObject(parent),
    m_CurrentVersion(QStringLiteral(VERSION_STR)),
    m_CurrentTag(QStringLiteral("v.%1").arg(m_CurrentVersion)),
    m_PlatformLabel(buildPlatformLabel()),
    m_ReleaseUrl(QString::fromLatin1(kGitHubReleasesPageUrl))
{
    qDebug() << "Current Moonlight version:" << m_CurrentTag << "Platform:" << m_PlatformLabel;
    parseStringToVersionQuad(m_CurrentVersion, m_CurrentVersionQuad);
    Q_ASSERT(m_CurrentVersionQuad.count() > 1);
}

AutoUpdateChecker::~AutoUpdateChecker()
{
    if (m_DownloadReply) {
        m_DownloadReply->abort();
        m_DownloadReply->deleteLater();
        m_DownloadReply = nullptr;
    }
    if (m_CheckReply) {
        m_CheckReply->abort();
        m_CheckReply->deleteLater();
        m_CheckReply = nullptr;
    }
    if (m_DownloadFile) {
        m_DownloadFile->close();
        delete m_DownloadFile;
        m_DownloadFile = nullptr;
    }
}

QString AutoUpdateChecker::repoUrl() const
{
    return QString::fromLatin1(kGitHubEvoRepoUrl);
}

void AutoUpdateChecker::ensureNetworkAccessManager()
{
    if (m_Nam) {
        return;
    }

    m_Nam = new QNetworkAccessManager(this);

    // Never communicate over insecure HTTP
    m_Nam->setStrictTransportSecurityEnabled(true);

    // Allow HTTPS-safe redirects (GitHub release asset downloads redirect to CDN)
    m_Nam->setRedirectPolicy(QNetworkRequest::NoLessSafeRedirectPolicy);

#if QT_VERSION >= QT_VERSION_CHECK(5, 14, 0) && QT_VERSION < QT_VERSION_CHECK(5, 15, 1) && !defined(QT_NO_BEARERMANAGEMENT)
    QT_WARNING_PUSH
    QT_WARNING_DISABLE_DEPRECATED
    m_Nam->setNetworkAccessible(QNetworkAccessManager::Accessible);
    QT_WARNING_POP
#endif
}

void AutoUpdateChecker::releaseNetworkAccessManagerIfIdle()
{
    if (m_Nam && !m_CheckReply && !m_DownloadReply) {
        // Delete QNetworkAccessManager when idle to avoid background polling
        m_Nam->deleteLater();
        m_Nam = nullptr;
    }
}

QNetworkRequest AutoUpdateChecker::createGitHubRequest(const QUrl& url, const QByteArray& acceptHeader) const
{
    QNetworkRequest request(url);
#if QT_VERSION >= QT_VERSION_CHECK(5, 15, 0)
    request.setAttribute(QNetworkRequest::Http2AllowedAttribute, true);
#else
    request.setAttribute(QNetworkRequest::HTTP2AllowedAttribute, true);
#endif
    request.setRawHeader("User-Agent",
                         QStringLiteral("Moonlight-Evolution/%1 (%2)").arg(m_CurrentVersion, m_PlatformLabel).toUtf8());
    if (!acceptHeader.isEmpty()) {
        request.setRawHeader("Accept", acceptHeader);
    }
    return request;
}

void AutoUpdateChecker::start()
{
#if defined(Q_OS_WIN32) || defined(Q_OS_DARWIN) || defined(STEAM_LINK) || defined(APP_IMAGE)
    m_ManualCheck = false;
    fetchReleases();
#else
    // On package-managed Linux installs, still allow manual checks from Settings.
    Q_UNUSED(kGitHubBranch);
#endif
}

void AutoUpdateChecker::checkForUpdates()
{
    if (m_Checking || m_Downloading || m_Installing) {
        return;
    }
    m_ManualCheck = true;
    m_ErrorMessage.clear();
    fetchReleases();
}

void AutoUpdateChecker::fetchReleases()
{
    if (m_Checking || m_Downloading || m_Installing) {
        return;
    }

    ensureNetworkAccessManager();

    m_Checking = true;
    m_ActiveRequest = RequestKind::ReleasesApi;
    m_StatusMessage = tr("Checking GitHub for updates...");
    emit stateChanged();

    QNetworkRequest request = createGitHubRequest(QUrl(QString::fromLatin1(kGitHubReleasesApi)),
                                                  QByteArrayLiteral("application/vnd.github+json"));
    request.setRawHeader("X-GitHub-Api-Version", "2022-11-28");

    m_CheckReply = m_Nam->get(request);
    connect(m_CheckReply, &QNetworkReply::finished, this, [this]() {
        QNetworkReply* reply = m_CheckReply;
        m_CheckReply = nullptr;
        if (reply) {
            handleReleasesReply(reply);
        }
    });
}

void AutoUpdateChecker::fetchBranchVersionFallback()
{
    ensureNetworkAccessManager();

    m_ActiveRequest = RequestKind::BranchVersionTxt;
    QNetworkRequest request = createGitHubRequest(QUrl(QString::fromLatin1(kGitHubEvoVersionUrl)),
                                                  QByteArrayLiteral("text/plain"));
    m_CheckReply = m_Nam->get(request);
    connect(m_CheckReply, &QNetworkReply::finished, this, [this]() {
        QNetworkReply* reply = m_CheckReply;
        m_CheckReply = nullptr;
        if (reply) {
            handleBranchVersionReply(reply);
        }
    });
}

QString AutoUpdateChecker::extractVersionString(const QString& rawTag)
{
    static const QRegularExpression kVersionRegex(QStringLiteral("(\\d+(?:\\.\\d+)+)"));
    QRegularExpressionMatch match = kVersionRegex.match(rawTag.trimmed());
    if (match.hasMatch()) {
        return match.captured(1);
    }
    return QString();
}

void AutoUpdateChecker::parseStringToVersionQuad(const QString& string, QVector<int>& version)
{
    version.clear();
    const QString cleaned = extractVersionString(string);
    const QString source = cleaned.isEmpty() ? string.trimmed() : cleaned;
    const QStringList list = source.split('.');
    for (const QString& component : std::as_const(list)) {
        bool ok = false;
        int val = component.toInt(&ok);
        if (ok) {
            version.append(val);
        }
    }
}

QString AutoUpdateChecker::getPlatform()
{
#if defined(STEAM_LINK)
    return QStringLiteral("steamlink");
#elif defined(APP_IMAGE)
    return QStringLiteral("appimage");
#elif defined(Q_OS_DARWIN)
    return QStringLiteral("macos");
#elif defined(Q_OS_WIN32)
    return QStringLiteral("windows");
#else
    return QSysInfo::productType().toLower();
#endif
}

QString AutoUpdateChecker::buildPlatformLabel()
{
    const QString arch = normalizeArch();
#if defined(STEAM_LINK)
    return QStringLiteral("Steam Link (%1)").arg(arch);
#elif defined(APP_IMAGE)
    return QStringLiteral("Linux AppImage (%1)").arg(arch);
#elif defined(Q_OS_DARWIN)
    return QStringLiteral("macOS (%1)").arg(arch);
#elif defined(Q_OS_WIN32)
    return QStringLiteral("Windows (%1)").arg(arch == "x86_64" ? QStringLiteral("x64") : arch);
#else
    return QStringLiteral("%1 (%2)").arg(QSysInfo::prettyProductName(), arch);
#endif
}

int AutoUpdateChecker::compareVersion(const QVector<int>& version1, const QVector<int>& version2)
{
    for (int i = 0;; i++) {
        const int v1Val = (i < version1.count()) ? version1[i] : 0;
        const int v2Val = (i < version2.count()) ? version2[i] : 0;
        if (i >= version1.count() && i >= version2.count()) {
            return 0;
        }
        if (v1Val < v2Val) {
            return -1;
        }
        if (v1Val > v2Val) {
            return 1;
        }
    }
}

bool AutoUpdateChecker::platformSupportsSelfInstall() const
{
#if defined(Q_OS_DARWIN) || defined(Q_OS_WIN32) || defined(APP_IMAGE)
    return true;
#else
    return false;
#endif
}

int AutoUpdateChecker::scoreAssetForPlatform(const QString& lowerName) const
{
    // Never select symbols, checksums, or source archives
    static const QStringList kIgnoredTokens = {
        QStringLiteral(".dsym"),
        QStringLiteral("dsym"),
        QStringLiteral("symbols"),
        QStringLiteral("dbgsyms"),
        QStringLiteral(".pdb"),
        QStringLiteral(".sha256"),
        QStringLiteral(".sha512"),
        QStringLiteral(".sig"),
        QStringLiteral(".asc"),
        QStringLiteral("source")
    };
    if (containsAnyToken(lowerName, kIgnoredTokens)) {
        return -1;
    }

    const QString arch = normalizeArch();
    const bool mentionsArm64 = containsAnyToken(lowerName, {QStringLiteral("arm64"), QStringLiteral("aarch64"), QStringLiteral("apple-silicon")});
    const bool mentionsX64 = containsAnyToken(lowerName, {QStringLiteral("x86_64"), QStringLiteral("amd64"), QStringLiteral("x64"), QStringLiteral("win64"), QStringLiteral("intel")});
    const bool mentionsX86Only = lowerName.contains(QStringLiteral("win32")) || lowerName.contains(QStringLiteral("i386"));

    const bool archConflict =
        (arch == "arm64" && (mentionsX64 || mentionsX86Only) && !mentionsArm64) ||
        (arch == "x86_64" && (mentionsArm64 || mentionsX86Only) && !mentionsX64) ||
        (arch == "x86" && (mentionsArm64 || mentionsX64) && !mentionsX86Only);

    const bool exactArchMatch =
        (arch == "arm64" && mentionsArm64) ||
        (arch == "x86_64" && mentionsX64) ||
        (arch == "x86" && mentionsX86Only);

    const bool isUniversal = !mentionsArm64 && !mentionsX64 && !mentionsX86Only;

#if defined(Q_OS_DARWIN)
    if (lowerName.endsWith(QStringLiteral(".exe")) ||
        lowerName.endsWith(QStringLiteral(".msi")) ||
        lowerName.endsWith(QStringLiteral(".appimage")) ||
        lowerName.endsWith(QStringLiteral(".deb")) ||
        lowerName.endsWith(QStringLiteral(".rpm")) ||
        lowerName.contains(QStringLiteral("windows")) ||
        lowerName.contains(QStringLiteral("linux")) ||
        lowerName.contains(QStringLiteral("steamlink"))) {
        return -1;
    }
    if (archConflict && !lowerName.contains(QStringLiteral("universal"))) {
        return -1;
    }

    int score = 0;
    if (lowerName.endsWith(QStringLiteral(".dmg"))) {
        score += 40;
    } else if (lowerName.endsWith(QStringLiteral(".zip")) &&
               containsAnyToken(lowerName, {QStringLiteral("mac"), QStringLiteral("osx"), QStringLiteral("darwin")})) {
        score += 15;
    } else {
        return -1;
    }

    if (containsAnyToken(lowerName, {QStringLiteral("macos"), QStringLiteral("darwin"), QStringLiteral("osx"), QStringLiteral("mac")})) {
        score += 15;
    }
    if (exactArchMatch) {
        score += 20;
    } else if (lowerName.contains(QStringLiteral("universal")) || isUniversal) {
        score += 10;
    }
    return score;

#elif defined(Q_OS_WIN32)
    if (lowerName.endsWith(QStringLiteral(".dmg")) ||
        lowerName.endsWith(QStringLiteral(".appimage")) ||
        lowerName.endsWith(QStringLiteral(".deb")) ||
        lowerName.endsWith(QStringLiteral(".rpm")) ||
        lowerName.contains(QStringLiteral("macos")) ||
        lowerName.contains(QStringLiteral("darwin")) ||
        lowerName.contains(QStringLiteral("linux")) ||
        lowerName.contains(QStringLiteral("steamlink"))) {
        return -1;
    }

    // Universal Windows installer WiX bundle installs both x64 and arm64
    const bool isInstallerExe = lowerName.endsWith(QStringLiteral(".exe")) &&
                                containsAnyToken(lowerName, {QStringLiteral("setup"), QStringLiteral("installer")});
    const bool isPortableZip = lowerName.endsWith(QStringLiteral(".zip")) &&
                               containsAnyToken(lowerName, {QStringLiteral("portable"), QStringLiteral("win")});
    const bool preferPortable = isWindowsPortableInstall();

    if (archConflict && !isInstallerExe) {
        return -1;
    }

    int score = 0;
    if (isPortableZip) {
        score += preferPortable ? 60 : 10;
    } else if (isInstallerExe) {
        score += 45;
    } else if (lowerName.endsWith(QStringLiteral(".exe"))) {
        score += 35;
    } else if (lowerName.endsWith(QStringLiteral(".msi"))) {
        score += 30;
    } else {
        return -1;
    }

    if (containsAnyToken(lowerName, {QStringLiteral("windows"), QStringLiteral("win")})) {
        score += 10;
    }
    if (exactArchMatch) {
        score += 20;
    } else if (isUniversal) {
        score += 12;
    }
    return score;

#elif defined(APP_IMAGE)
    if (!lowerName.endsWith(QStringLiteral(".appimage"))) {
        return -1;
    }
    if (archConflict) {
        return -1;
    }
    int score = 40;
    if (exactArchMatch) {
        score += 25;
    } else if (isUniversal) {
        score += 10;
    }
    if (lowerName.contains(QStringLiteral("linux"))) {
        score += 10;
    }
    return score;

#elif defined(STEAM_LINK)
    if (lowerName.endsWith(QStringLiteral(".zip")) && lowerName.contains(QStringLiteral("steamlink"))) {
        return 40;
    }
    return -1;

#else
    if (archConflict) {
        return -1;
    }
    if (lowerName.endsWith(QStringLiteral(".appimage"))) {
        return 30 + (exactArchMatch ? 20 : 0);
    }
    if (lowerName.endsWith(QStringLiteral(".deb")) || lowerName.endsWith(QStringLiteral(".rpm"))) {
        return 20 + (exactArchMatch ? 20 : 0);
    }
    return -1;
#endif
}

bool AutoUpdateChecker::selectBestAsset(const QJsonArray& assets, QJsonObject& outAsset) const
{
    int bestScore = -1;
    QJsonObject bestObj;

    for (const QJsonValue& value : assets) {
        if (!value.isObject()) {
            continue;
        }
        const QJsonObject obj = value.toObject();
        const QString name = obj.value(QStringLiteral("name")).toString();
        const QString downloadUrl = obj.value(QStringLiteral("browser_download_url")).toString();
        if (name.isEmpty() || downloadUrl.isEmpty()) {
            continue;
        }
        if (!downloadUrl.startsWith(QStringLiteral("https://"), Qt::CaseInsensitive)) {
            continue;
        }

        const int score = scoreAssetForPlatform(name.toLower());
        if (score > bestScore) {
            bestScore = score;
            bestObj = obj;
        }
    }

    if (bestScore >= 0) {
        outAsset = bestObj;
        return true;
    }
    return false;
}

void AutoUpdateChecker::handleReleasesReply(QNetworkReply* reply)
{
    reply->deleteLater();
    m_ActiveRequest = RequestKind::None;

    if (reply->error() != QNetworkReply::NoError) {
        qWarning() << "GitHub release check failed:" << reply->errorString();
        // Fall back to checking evo/app/version.txt directly
        fetchBranchVersionFallback();
        return;
    }

    QJsonParseError parseError;
    const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll(), &parseError);
    if (doc.isNull() || !doc.isArray()) {
        qWarning() << "GitHub releases JSON malformed:" << parseError.errorString();
        fetchBranchVersionFallback();
        return;
    }

    const QJsonArray releases = doc.array();
    if (releases.isEmpty()) {
        fetchBranchVersionFallback();
        return;
    }

    QVector<int> bestVersionQuad;
    QString bestVersionStr;
    QString bestTagName;
    QString bestReleaseUrl;
    QString bestNotes;
    QJsonObject bestAsset;
    bool foundAsset = false;

    for (const QJsonValue& relVal : releases) {
        if (!relVal.isObject()) {
            continue;
        }
        const QJsonObject relObj = relVal.toObject();
        if (relObj.value(QStringLiteral("draft")).toBool(false)) {
            continue;
        }

        const QString tagName = relObj.value(QStringLiteral("tag_name")).toString();
        const QString verStr = extractVersionString(tagName);
        if (verStr.isEmpty()) {
            continue;
        }

        QVector<int> relVersionQuad;
        parseStringToVersionQuad(verStr, relVersionQuad);
        if (relVersionQuad.isEmpty()) {
            continue;
        }

        if (compareVersion(relVersionQuad, m_CurrentVersionQuad) <= 0) {
            continue;
        }

        // Prefer releases with a matching OS asset, and pick the highest version
        QJsonObject candidateAsset;
        const bool hasMatchingAsset = selectBestAsset(relObj.value(QStringLiteral("assets")).toArray(), candidateAsset);

        const int cmp = bestVersionQuad.isEmpty() ? 1 : compareVersion(relVersionQuad, bestVersionQuad);
        const bool isBetter = (cmp > 0) || (cmp == 0 && hasMatchingAsset && !foundAsset);

        if (isBetter) {
            bestVersionQuad = relVersionQuad;
            bestVersionStr = verStr;
            bestTagName = tagName;
            bestReleaseUrl = relObj.value(QStringLiteral("html_url")).toString();
            bestNotes = relObj.value(QStringLiteral("body")).toString().trimmed();
            bestAsset = candidateAsset;
            foundAsset = hasMatchingAsset;
        }
    }

    if (!bestVersionStr.isEmpty()) {
        m_Checking = false;
        m_UpdateAvailable = true;
        m_LatestVersion = bestVersionStr;
        m_LatestTag = bestTagName.isEmpty() ? QStringLiteral("v.%1").arg(m_LatestVersion) : bestTagName;
        m_ReleaseUrl = bestReleaseUrl.isEmpty() ? QString::fromLatin1(kGitHubReleasesPageUrl) : bestReleaseUrl;
        m_ReleaseNotes = bestNotes;

        if (foundAsset) {
            m_DownloadUrl = bestAsset.value(QStringLiteral("browser_download_url")).toString();
            m_AssetFileName = bestAsset.value(QStringLiteral("name")).toString();
            m_AssetSize = static_cast<qint64>(bestAsset.value(QStringLiteral("size")).toDouble(0));
            const QString digest = bestAsset.value(QStringLiteral("digest")).toString().trimmed();
            if (digest.startsWith(QStringLiteral("sha256:"), Qt::CaseInsensitive)) {
                m_ExpectedSha256 = digest.mid(7).trimmed().toLower();
            } else {
                m_ExpectedSha256.clear();
            }
            m_CanSelfInstall = platformSupportsSelfInstall();
            m_StatusMessage = tr("Version %1 is ready to install for %2.").arg(m_LatestTag, m_PlatformLabel);
        } else {
            m_DownloadUrl.clear();
            m_AssetFileName.clear();
            m_AssetSize = 0;
            m_ExpectedSha256.clear();
            m_CanSelfInstall = false;
            m_StatusMessage = tr("Version %1 is available on GitHub (no package found for %2 yet).").arg(m_LatestTag, m_PlatformLabel);
        }

        qDebug() << "GitHub update available:" << m_LatestTag
                 << "asset:" << m_AssetFileName
                 << "selfInstall:" << m_CanSelfInstall;

        emit stateChanged();
        emit onUpdateAvailable(m_LatestTag, m_ReleaseUrl);
        emit checkFinished(true, m_StatusMessage);
        releaseNetworkAccessManagerIfIdle();
        return;
    }

    // No newer release found in GitHub Releases; check raw evo/app/version.txt as well
    fetchBranchVersionFallback();
}

void AutoUpdateChecker::handleBranchVersionReply(QNetworkReply* reply)
{
    reply->deleteLater();
    m_ActiveRequest = RequestKind::None;
    m_Checking = false;

    if (reply->error() == QNetworkReply::NoError) {
        const QString rawVersion = QString::fromUtf8(reply->readAll()).trimmed();
        const QString extracted = extractVersionString(rawVersion);
        if (!extracted.isEmpty()) {
            QVector<int> branchVersionQuad;
            parseStringToVersionQuad(extracted, branchVersionQuad);
            if (!branchVersionQuad.isEmpty() && compareVersion(m_CurrentVersionQuad, branchVersionQuad) < 0) {
                m_UpdateAvailable = true;
                m_LatestVersion = extracted;
                m_LatestTag = QStringLiteral("v.%1").arg(extracted);
                m_ReleaseUrl = QString::fromLatin1(kGitHubReleasesPageUrl);
                m_ReleaseNotes = tr("A newer version (%1) is available on the %2 branch. Prebuilt binaries for %3 are not yet published in GitHub Releases.")
                                     .arg(m_LatestTag, QString::fromLatin1(kGitHubBranch), m_PlatformLabel);
                m_DownloadUrl.clear();
                m_AssetFileName.clear();
                m_AssetSize = 0;
                m_ExpectedSha256.clear();
                m_CanSelfInstall = false;
                m_StatusMessage = tr("Version %1 found on GitHub.").arg(m_LatestTag);

                emit stateChanged();
                emit onUpdateAvailable(m_LatestTag, m_ReleaseUrl);
                emit checkFinished(true, m_StatusMessage);
                releaseNetworkAccessManagerIfIdle();
                return;
            }
        }

        m_UpdateAvailable = false;
        m_StatusMessage = tr("You are running the latest version (%1).").arg(m_CurrentTag);
        emit stateChanged();
        emit checkFinished(false, m_StatusMessage);
    } else {
        m_ErrorMessage = reply->errorString();
        m_StatusMessage = tr("Could not check GitHub for updates: %1").arg(m_ErrorMessage);
        qWarning() << "Fallback version check failed:" << m_ErrorMessage;
        emit stateChanged();
        emit checkFinished(false, m_StatusMessage);
    }

    releaseNetworkAccessManagerIfIdle();
}

void AutoUpdateChecker::downloadAndInstall()
{
    if (m_Downloading || m_Installing) {
        return;
    }

    if (m_DownloadUrl.isEmpty() || !m_CanSelfInstall) {
        m_ErrorMessage = tr("No installable package is available for %1.").arg(m_PlatformLabel);
        m_StatusMessage = m_ErrorMessage;
        emit stateChanged();
        emit updateFailed(m_ErrorMessage);
        return;
    }

    QUrl url(m_DownloadUrl);
    if (!url.isValid() || url.scheme().compare(QStringLiteral("https"), Qt::CaseInsensitive) != 0) {
        m_ErrorMessage = tr("Refusing to download update over an insecure URL.");
        m_StatusMessage = m_ErrorMessage;
        emit stateChanged();
        emit updateFailed(m_ErrorMessage);
        return;
    }

    // Create dedicated temp directory for this update download
    const QString baseTemp = QStandardPaths::writableLocation(QStandardPaths::TempLocation);
    const QString folderName = QStringLiteral("moonlight-evo-update-%1").arg(QDateTime::currentMSecsSinceEpoch());
    m_DownloadDir = QDir(baseTemp).filePath(folderName);
    if (!QDir().mkpath(m_DownloadDir)) {
        m_ErrorMessage = tr("Failed to create temporary update directory.");
        m_StatusMessage = m_ErrorMessage;
        emit stateChanged();
        emit updateFailed(m_ErrorMessage);
        return;
    }

    // Strip any path components from asset filename for safety
    const QString safeFileName = QFileInfo(m_AssetFileName).fileName();
    if (safeFileName.isEmpty()) {
        m_ErrorMessage = tr("Invalid update package filename.");
        m_StatusMessage = m_ErrorMessage;
        emit stateChanged();
        emit updateFailed(m_ErrorMessage);
        return;
    }

    m_DownloadFilePath = QDir(m_DownloadDir).filePath(safeFileName);
    m_DownloadFile = new QFile(m_DownloadFilePath, this);
    if (!m_DownloadFile->open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        delete m_DownloadFile;
        m_DownloadFile = nullptr;
        m_ErrorMessage = tr("Failed to write update file to temporary storage.");
        m_StatusMessage = m_ErrorMessage;
        emit stateChanged();
        emit updateFailed(m_ErrorMessage);
        return;
    }

    ensureNetworkAccessManager();

    m_CancelRequested = false;
    m_Downloading = true;
    m_ErrorMessage.clear();
    m_DownloadProgress = 0.0;
    m_BytesReceived = 0;
    m_BytesTotal = m_AssetSize;
    m_StatusMessage = tr("Downloading %1...").arg(safeFileName);
    emit stateChanged();
    emit downloadProgressChanged(0.0, 0, m_BytesTotal);

    QNetworkRequest request = createGitHubRequest(url, QByteArrayLiteral("application/octet-stream"));
    m_DownloadReply = m_Nam->get(request);

    connect(m_DownloadReply, &QNetworkReply::readyRead,
            this, &AutoUpdateChecker::handleDownloadReadyRead);
    connect(m_DownloadReply, &QNetworkReply::downloadProgress,
            this, &AutoUpdateChecker::handleDownloadProgress);
    connect(m_DownloadReply, &QNetworkReply::finished,
            this, &AutoUpdateChecker::handleDownloadFinished);
}

void AutoUpdateChecker::cancelDownload()
{
    if (m_Downloading && m_DownloadReply) {
        m_CancelRequested = true;
        m_DownloadReply->abort();
    }
}

void AutoUpdateChecker::handleDownloadReadyRead()
{
    if (!m_DownloadReply || !m_DownloadFile) {
        return;
    }
    const QByteArray chunk = m_DownloadReply->readAll();
    if (!chunk.isEmpty()) {
        if (m_DownloadFile->write(chunk) != chunk.size()) {
            m_ErrorMessage = tr("Disk write error while downloading update.");
            m_DownloadReply->abort();
        }
    }
}

void AutoUpdateChecker::handleDownloadProgress(qint64 received, qint64 total)
{
    m_BytesReceived = received;
    m_BytesTotal = (total > 0) ? total : m_AssetSize;
    if (m_BytesTotal > 0) {
        m_DownloadProgress = qBound(0.0, static_cast<double>(received) / static_cast<double>(m_BytesTotal), 1.0);
    } else {
        m_DownloadProgress = 0.0;
    }
    emit downloadProgressChanged(m_DownloadProgress, m_BytesReceived, m_BytesTotal);
}

bool AutoUpdateChecker::verifyDownloadedFile(const QString& filePath, QString& outError) const
{
    QFile file(filePath);
    if (!file.exists() || !file.open(QIODevice::ReadOnly)) {
        outError = tr("Downloaded update package could not be opened.");
        return false;
    }

    const qint64 actualSize = file.size();
    if (actualSize <= 0) {
        outError = tr("Downloaded update package is empty.");
        return false;
    }

    if (m_AssetSize > 0 && actualSize != m_AssetSize) {
        outError = tr("Downloaded update size mismatch (%1 of %2 bytes).")
                       .arg(actualSize)
                       .arg(m_AssetSize);
        return false;
    }

    if (!m_ExpectedSha256.isEmpty()) {
        QCryptographicHash hash(QCryptographicHash::Sha256);
        if (!hash.addData(&file)) {
            outError = tr("Failed to verify update checksum.");
            return false;
        }
        const QString actualSha = QString::fromLatin1(hash.result().toHex()).toLower();
        if (actualSha != m_ExpectedSha256) {
            outError = tr("Update checksum verification failed.");
            return false;
        }
    }

    return true;
}

void AutoUpdateChecker::handleDownloadFinished()
{
    QNetworkReply* reply = m_DownloadReply;
    m_DownloadReply = nullptr;

    if (reply && m_DownloadFile) {
        const QByteArray remaining = reply->readAll();
        if (!remaining.isEmpty()) {
            m_DownloadFile->write(remaining);
        }
        m_DownloadFile->flush();
        m_DownloadFile->close();
    }
    delete m_DownloadFile;
    m_DownloadFile = nullptr;

    const bool hadNetworkError = reply && (reply->error() != QNetworkReply::NoError);
    const QString networkErrStr = reply ? reply->errorString() : QString();
    const int httpStatus = reply ? reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() : 0;
    if (reply) {
        reply->deleteLater();
    }

    m_Downloading = false;
    releaseNetworkAccessManagerIfIdle();

    if (m_CancelRequested) {
        m_CancelRequested = false;
        if (!m_DownloadDir.isEmpty()) {
            QDir(m_DownloadDir).removeRecursively();
            m_DownloadDir.clear();
        }
        m_StatusMessage = tr("Update download canceled.");
        m_DownloadProgress = 0.0;
        emit stateChanged();
        emit downloadProgressChanged(0.0, 0, m_AssetSize);
        return;
    }

    if (hadNetworkError || (httpStatus >= 400)) {
        if (!m_DownloadDir.isEmpty()) {
            QDir(m_DownloadDir).removeRecursively();
            m_DownloadDir.clear();
        }
        if (m_ErrorMessage.isEmpty()) {
            m_ErrorMessage = networkErrStr.isEmpty()
                                 ? tr("Download failed (HTTP %1).").arg(httpStatus)
                                 : tr("Download failed: %1").arg(networkErrStr);
        }
        m_StatusMessage = m_ErrorMessage;
        emit stateChanged();
        emit updateFailed(m_ErrorMessage);
        return;
    }

    QString verifyError;
    if (!verifyDownloadedFile(m_DownloadFilePath, verifyError)) {
        if (!m_DownloadDir.isEmpty()) {
            QDir(m_DownloadDir).removeRecursively();
            m_DownloadDir.clear();
        }
        m_ErrorMessage = verifyError;
        m_StatusMessage = verifyError;
        emit stateChanged();
        emit updateFailed(verifyError);
        return;
    }

    m_Installing = true;
    m_DownloadProgress = 1.0;
    m_StatusMessage = tr("Installing version %1 and restarting...").arg(m_LatestVersion);
    emit stateChanged();
    emit downloadProgressChanged(1.0, m_BytesTotal > 0 ? m_BytesTotal : m_BytesReceived, m_BytesTotal > 0 ? m_BytesTotal : m_BytesReceived);

    QString installError;
    if (!launchPlatformInstaller(m_DownloadFilePath, installError)) {
        m_Installing = false;
        m_ErrorMessage = installError;
        m_StatusMessage = installError;
        emit stateChanged();
        emit updateFailed(installError);
        return;
    }

    emit installStarted();
    QCoreApplication::quit();
}

bool AutoUpdateChecker::launchPlatformInstaller(const QString& downloadedFilePath, QString& outError)
{
    const QString pidStr = QString::number(QCoreApplication::applicationPid());

#if defined(Q_OS_DARWIN)
    QString targetApp = findEnclosingMacAppBundle(QCoreApplication::applicationFilePath());
    if (targetApp.isEmpty() || targetApp.startsWith(QStringLiteral("/Volumes/"))) {
        targetApp = QStringLiteral("/Applications/Moonlight.app");
    }

    const QString scriptPath = QDir(m_DownloadDir).filePath(QStringLiteral("apply-update.sh"));
    QFile script(scriptPath);
    if (!script.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        outError = tr("Failed to create macOS updater script.");
        return false;
    }

    // All paths are passed via positional arguments ($1..$4), never interpolated into shell text.
    const QByteArray scriptContent = R"SH(#!/bin/bash
set -u
DOWNLOAD="$1"
TARGET="$2"
APP_PID="$3"
WORK_DIR="$4"

LOG_FILE="$WORK_DIR/update.log"
MOUNT_DIR="$WORK_DIR/mnt"
EXTRACT_DIR="$WORK_DIR/extract"
BACKUP_APP="${TARGET}.bak"
STAGED_APP="${TARGET}.new"

exec >> "$LOG_FILE" 2>&1
echo "[$(date)] Starting Moonlight update: $DOWNLOAD -> $TARGET (waiting for PID $APP_PID)"

# Wait for running instance to exit
for i in $(seq 1 60); do
    if ! kill -0 "$APP_PID" 2>/dev/null; then
        break
    fi
    sleep 0.5
done

cleanup() {
    if [ -d "$MOUNT_DIR" ]; then
        hdiutil detach "$MOUNT_DIR" -quiet || hdiutil detach "$MOUNT_DIR" -force -quiet || true
    fi
    rm -rf "$WORK_DIR"
}

SOURCE_APP=""
case "$DOWNLOAD" in
    *.dmg|*.DMG)
        mkdir -p "$MOUNT_DIR"
        if ! hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT_DIR" "$DOWNLOAD"; then
            echo "Failed to mount DMG; opening in Finder."
            open "$DOWNLOAD"
            exit 1
        fi
        SOURCE_APP=$(find "$MOUNT_DIR" -maxdepth 2 -name "*.app" -type d | head -n 1)
        ;;
    *.zip|*.ZIP)
        mkdir -p "$EXTRACT_DIR"
        if ! ditto -x -k "$DOWNLOAD" "$EXTRACT_DIR"; then
            echo "Failed to extract ZIP."
            open "$DOWNLOAD"
            cleanup
            exit 1
        fi
        SOURCE_APP=$(find "$EXTRACT_DIR" -maxdepth 3 -name "*.app" -type d | head -n 1)
        ;;
    *)
        echo "Unsupported macOS package format: $DOWNLOAD"
        open "$DOWNLOAD"
        cleanup
        exit 1
        ;;
esac

if [ -z "$SOURCE_APP" ] || [ ! -d "$SOURCE_APP" ]; then
    echo "No .app bundle found inside update package."
    open "$DOWNLOAD"
    cleanup
    exit 1
fi

PARENT_DIR=$(dirname "$TARGET")
mkdir -p "$PARENT_DIR" 2>/dev/null || true

if [ -w "$PARENT_DIR" ]; then
    rm -rf "$STAGED_APP" "$BACKUP_APP"
    if ! ditto "$SOURCE_APP" "$STAGED_APP"; then
        echo "Failed to copy new app bundle."
        open "$DOWNLOAD"
        cleanup
        exit 1
    fi
    xattr -dr com.apple.quarantine "$STAGED_APP" 2>/dev/null || true
    if [ -d "$TARGET" ]; then
        if ! mv "$TARGET" "$BACKUP_APP"; then
            echo "Failed to move old app bundle aside."
            rm -rf "$STAGED_APP"
            open "$DOWNLOAD"
            cleanup
            exit 1
        fi
    fi
    if mv "$STAGED_APP" "$TARGET"; then
        rm -rf "$BACKUP_APP"
        echo "Update installed successfully."
    else
        echo "Failed to move new app into place; restoring backup."
        [ -d "$BACKUP_APP" ] && mv "$BACKUP_APP" "$TARGET"
        cleanup
        exit 1
    fi
else
    # Fallback: request admin permission via standard macOS prompt
    echo "Target directory $PARENT_DIR not writable; requesting elevation."
    osascript - "$SOURCE_APP" "$TARGET" <<'APPLESCRIPT'
on run argv
    set srcApp to item 1 of argv
    set dstApp to item 2 of argv
    set cmd to "rm -rf " & quoted form of (dstApp & ".bak") & " && " & ¬
               "if [ -d " & quoted form of dstApp & " ]; then mv " & quoted form of dstApp & " " & quoted form of (dstApp & ".bak") & "; fi && " & ¬
               "ditto " & quoted form of srcApp & " " & quoted form of dstApp & " && " & ¬
               "(xattr -dr com.apple.quarantine " & quoted form of dstApp & " || true) && " & ¬
               "rm -rf " & quoted form of (dstApp & ".bak")
    do shell script cmd with administrator privileges
end run
APPLESCRIPT
    if [ $? -ne 0 ]; then
        echo "Elevated install canceled or failed; opening package."
        open "$DOWNLOAD"
        cleanup
        exit 1
    fi
fi

open -n "$TARGET"
cleanup
exit 0
)SH";

    script.write(scriptContent);
    script.close();
    QFile::setPermissions(scriptPath,
                          QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);

    const bool started = QProcess::startDetached(QStringLiteral("/bin/bash"),
                                                 {scriptPath, downloadedFilePath, targetApp, pidStr, m_DownloadDir});
    if (!started) {
        outError = tr("Failed to launch macOS updater helper.");
        return false;
    }
    return true;

#elif defined(Q_OS_WIN32)
    const QString exePath = QDir::toNativeSeparators(QCoreApplication::applicationFilePath());
    const QString appDir = QDir::toNativeSeparators(QFileInfo(exePath).absolutePath());
    const QString nativeDownload = QDir::toNativeSeparators(downloadedFilePath);
    const QString scriptPath = QDir(m_DownloadDir).filePath(QStringLiteral("apply-update.ps1"));
    const bool isPortable = isWindowsPortableInstall();

    QFile script(scriptPath);
    if (!script.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        outError = tr("Failed to create Windows updater script.");
        return false;
    }

    const QByteArray scriptContent = R"PS1(param(
    [Parameter(Mandatory=$true)][string]$Download,
    [Parameter(Mandatory=$true)][string]$AppDir,
    [Parameter(Mandatory=$true)][string]$ExePath,
    [Parameter(Mandatory=$true)][int]$AppPid,
    [Parameter(Mandatory=$true)][string]$WorkDir,
    [Parameter(Mandatory=$true)][int]$IsPortable
)

$ErrorActionPreference = 'Stop'

# Wait for running instance to exit
for ($i = 0; $i -lt 60; $i++) {
    if (-not (Get-Process -Id $AppPid -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 500
}

try {
    $ext = [System.IO.Path]::GetExtension($Download).ToLowerInvariant()
    if ($ext -eq '.exe') {
        $proc = Start-Process -FilePath $Download -ArgumentList '/install', '/passive', '/norestart' -Wait -PassThru
        if ($proc.ExitCode -ne 0 -and $proc.ExitCode -ne 3010) {
            Start-Process -FilePath $Download -Wait
        }
    } elseif ($ext -eq '.msi') {
        $msiArgs = @('/i', "`"$Download`"", '/passive', '/norestart')
        $proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList $msiArgs -Wait -PassThru
        if ($proc.ExitCode -ne 0 -and $proc.ExitCode -ne 3010) {
            Start-Process -FilePath 'msiexec.exe' -ArgumentList @('/i', "`"$Download`"") -Wait
        }
    } elseif ($ext -eq '.zip') {
        $extractDir = Join-Path $WorkDir 'extract'
        Expand-Archive -LiteralPath $Download -DestinationPath $extractDir -Force
        $newExe = Get-ChildItem -Path $extractDir -Filter 'Moonlight.exe' -Recurse | Select-Object -First 1
        if ($newExe) {
            Copy-Item -Path (Join-Path $newExe.Directory.FullName '*') -Destination $AppDir -Recurse -Force
        }
    }

    if (Test-Path $ExePath) {
        Start-Process -FilePath $ExePath
    }
} finally {
    Start-Sleep -Seconds 2
    Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
}
)PS1";

    script.write(scriptContent);
    script.close();

    const bool started = QProcess::startDetached(
        QStringLiteral("powershell.exe"),
        {QStringLiteral("-NoProfile"),
         QStringLiteral("-ExecutionPolicy"), QStringLiteral("Bypass"),
         QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"),
         QStringLiteral("-File"), QDir::toNativeSeparators(scriptPath),
         QStringLiteral("-Download"), nativeDownload,
         QStringLiteral("-AppDir"), appDir,
         QStringLiteral("-ExePath"), exePath,
         QStringLiteral("-AppPid"), pidStr,
         QStringLiteral("-WorkDir"), QDir::toNativeSeparators(m_DownloadDir),
         QStringLiteral("-IsPortable"), isPortable ? QStringLiteral("1") : QStringLiteral("0")});
    if (!started) {
        outError = tr("Failed to launch Windows updater helper.");
        return false;
    }
    return true;

#elif defined(APP_IMAGE)
    const QString targetAppImage = qEnvironmentVariable("APPIMAGE");
    if (targetAppImage.isEmpty()) {
        outError = tr("Could not determine the running AppImage path.");
        return false;
    }

    const QString scriptPath = QDir(m_DownloadDir).filePath(QStringLiteral("apply-update.sh"));
    QFile script(scriptPath);
    if (!script.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        outError = tr("Failed to create Linux AppImage updater script.");
        return false;
    }

    const QByteArray scriptContent = R"SH(#!/bin/sh
set -u
DOWNLOAD="$1"
TARGET="$2"
APP_PID="$3"
WORK_DIR="$4"

i=0
while [ "$i" -lt 60 ]; do
    if ! kill -0 "$APP_PID" 2>/dev/null; then
        break
    fi
    sleep 0.5
    i=$((i + 1))
done

chmod +x "$DOWNLOAD"
TMP_TARGET="${TARGET}.new"
BACKUP_TARGET="${TARGET}.bak"

if cp -f "$DOWNLOAD" "$TMP_TARGET" && chmod +x "$TMP_TARGET"; then
    if [ -f "$TARGET" ]; then
        cp -f "$TARGET" "$BACKUP_TARGET" 2>/dev/null || true
    fi
    if mv -f "$TMP_TARGET" "$TARGET"; then
        rm -f "$BACKUP_TARGET"
    else
        [ -f "$BACKUP_TARGET" ] && mv -f "$BACKUP_TARGET" "$TARGET"
        rm -f "$TMP_TARGET"
        rm -rf "$WORK_DIR"
        exit 1
    fi
else
    rm -f "$TMP_TARGET"
    rm -rf "$WORK_DIR"
    exit 1
fi

"$TARGET" >/dev/null 2>&1 &
rm -rf "$WORK_DIR"
exit 0
)SH";

    script.write(scriptContent);
    script.close();
    QFile::setPermissions(scriptPath,
                          QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);

    const bool started = QProcess::startDetached(QStringLiteral("/bin/sh"),
                                                 {scriptPath, downloadedFilePath, targetAppImage, pidStr, m_DownloadDir});
    if (!started) {
        outError = tr("Failed to launch Linux AppImage updater helper.");
        return false;
    }
    return true;

#else
    Q_UNUSED(downloadedFilePath);
    Q_UNUSED(pidStr);
    outError = tr("Automatic in-place update is not supported on this platform.");
    return false;
#endif
}

QString AutoUpdateChecker::formatBytes(qint64 bytes) const
{
    if (bytes <= 0) {
        return QString();
    }
    const double kb = 1024.0;
    const double mb = kb * 1024.0;
    const double gb = mb * 1024.0;
    if (bytes >= gb) {
        return QStringLiteral("%1 GB").arg(QString::number(bytes / gb, 'f', 2));
    }
    if (bytes >= mb) {
        return QStringLiteral("%1 MB").arg(QString::number(bytes / mb, 'f', 1));
    }
    if (bytes >= kb) {
        return QStringLiteral("%1 KB").arg(QString::number(bytes / kb, 'f', 0));
    }
    return QStringLiteral("%1 B").arg(bytes);
}
