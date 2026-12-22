#pragma once

#include "nvhttp.h"
#include "nvaddress.h"

#include <QReadWriteLock>
#include <QSettings>
#include <QVector>

class CopySafeReadWriteLock : public QReadWriteLock
{
public:
    CopySafeReadWriteLock() = default;

    // Don't actually copy the QReadWriteLock
    CopySafeReadWriteLock(const CopySafeReadWriteLock&) : QReadWriteLock() {}
    CopySafeReadWriteLock& operator=(const CopySafeReadWriteLock &) { return *this; }
};

class NvComputer
{
    friend class PcMonitorThread;
    friend class ComputerManager;
    friend class PendingQuitTask;

private:
    void sortAppList();

    bool updateAppList(QVector<NvApp> newAppList);

    bool pendingQuit;

public:
    NvComputer() = default;

    // Caller is responsible for synchronizing read access to the other host
    NvComputer(const NvComputer&) = default;

    // Caller is responsible for synchronizing read access to the other host
    NvComputer& operator=(const NvComputer &) = default;

    explicit NvComputer(NvHTTP& http, QString serverInfo);

    explicit NvComputer(QSettings& settings);

    void
    setRemoteAddress(QHostAddress);

    bool
    update(const NvComputer& that);

    bool
    wake() const;

    enum ReachabilityType
    {
        RI_UNKNOWN,
        RI_LAN,
        RI_VPN,
    };

    ReachabilityType
    getActiveAddressReachability() const;

    QVector<NvAddress>
    uniqueAddresses() const;

    void
    serialize(QSettings& settings, bool serializeApps) const;

    // Caller is responsible for synchronizing read access to both hosts
    bool
    isEqualSerialized(const NvComputer& that) const;

    enum PairState
    {
        PS_UNKNOWN,
        PS_PAIRED,
        PS_NOT_PAIRED
    };

    enum ComputerState
    {
        CS_UNKNOWN,
        CS_ONLINE,
        CS_OFFLINE
    };

    enum HostOS
    {
        OS_UNKNOWN = 0,
        OS_WINDOWS = 1,
        OS_MACOS = 2,
        OS_LINUX = 3,
        OS_LINUX_UBUNTU = 4,
        OS_LINUX_FEDORA = 5,
        OS_LINUX_DEBIAN = 6,
        OS_LINUX_ARCH = 7,
        OS_LINUX_STEAMOS = 8,
        OS_LINUX_BAZZITE = 9,
        OS_LINUX_MANJARO = 10,
        OS_LINUX_MINT = 11,
        OS_LINUX_POPOS = 12,
        OS_LINUX_NIXOS = 13,
        OS_LINUX_OPENSUSE = 14,
        OS_LINUX_CACHYOS = 15
    };

    HostOS effectiveHostOs() const;
    static QString hostOsToString(HostOS os);
    static QString hostOsDisplayName(HostOS os);
    static HostOS stringToHostOs(const QString& osStr);
    static HostOS detectHostOs(const QString& serverInfo,
                               bool isNvidiaServerSoftware,
                               const QString& gpuModel,
                               const QString& hostname);

    // Ephemeral traits
    ComputerState state;
    PairState pairState;
    NvAddress activeAddress;
    uint16_t activeHttpsPort;
    int currentGameId;
    QString gfeVersion;
    QString appVersion;
    QVector<NvDisplayMode> displayModes;
    int maxLumaPixelsHEVC;
    int serverCodecModeSupport;
    QString gpuModel;
    bool isSupportedServerVersion;
    HostOS detectedOs;

    // Persisted traits
    NvAddress localAddress;
    NvAddress remoteAddress;
    NvAddress ipv6Address;
    NvAddress manualAddress;
    QByteArray macAddress;
    QString name;
    bool hasCustomName;
    QString uuid;
    QSslCertificate serverCert;
    QVector<NvApp> appList;
    bool isNvidiaServerSoftware;
    HostOS hostOsOverride;
    // Remember to update isEqualSerialized() when adding fields here!

    // Synchronization
    mutable CopySafeReadWriteLock lock;

private:
    uint16_t externalPort;
};
