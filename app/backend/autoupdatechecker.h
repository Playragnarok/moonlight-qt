#pragma once

#include <QObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QFile>
#include <QVector>
#include <QJsonArray>
#include <QJsonObject>

class AutoUpdateChecker : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY stateChanged)
    Q_PROPERTY(bool checking READ checking NOTIFY stateChanged)
    Q_PROPERTY(bool downloading READ downloading NOTIFY stateChanged)
    Q_PROPERTY(bool installing READ installing NOTIFY stateChanged)
    Q_PROPERTY(bool canSelfInstall READ canSelfInstall NOTIFY stateChanged)
    Q_PROPERTY(double downloadProgress READ downloadProgress NOTIFY downloadProgressChanged)
    Q_PROPERTY(qint64 bytesReceived READ bytesReceived NOTIFY downloadProgressChanged)
    Q_PROPERTY(qint64 bytesTotal READ bytesTotal NOTIFY downloadProgressChanged)
    Q_PROPERTY(QString currentVersion READ currentVersion CONSTANT)
    Q_PROPERTY(QString currentTag READ currentTag CONSTANT)
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY stateChanged)
    Q_PROPERTY(QString latestTag READ latestTag NOTIFY stateChanged)
    Q_PROPERTY(QString releaseNotes READ releaseNotes NOTIFY stateChanged)
    Q_PROPERTY(QString releaseUrl READ releaseUrl NOTIFY stateChanged)
    Q_PROPERTY(QString downloadUrl READ downloadUrl NOTIFY stateChanged)
    Q_PROPERTY(QString assetFileName READ assetFileName NOTIFY stateChanged)
    Q_PROPERTY(qint64 assetSize READ assetSize NOTIFY stateChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY stateChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY stateChanged)
    Q_PROPERTY(QString platformLabel READ platformLabel CONSTANT)
    Q_PROPERTY(QString repoUrl READ repoUrl CONSTANT)

public:
    explicit AutoUpdateChecker(QObject *parent = nullptr);
    ~AutoUpdateChecker() override;

    bool updateAvailable() const { return m_UpdateAvailable; }
    bool checking() const { return m_Checking; }
    bool downloading() const { return m_Downloading; }
    bool installing() const { return m_Installing; }
    bool canSelfInstall() const { return m_CanSelfInstall; }
    double downloadProgress() const { return m_DownloadProgress; }
    qint64 bytesReceived() const { return m_BytesReceived; }
    qint64 bytesTotal() const { return m_BytesTotal; }
    QString currentVersion() const { return m_CurrentVersion; }
    QString currentTag() const { return m_CurrentTag; }
    QString latestVersion() const { return m_LatestVersion; }
    QString latestTag() const { return m_LatestTag; }
    QString releaseNotes() const { return m_ReleaseNotes; }
    QString releaseUrl() const { return m_ReleaseUrl; }
    QString downloadUrl() const { return m_DownloadUrl; }
    QString assetFileName() const { return m_AssetFileName; }
    qint64 assetSize() const { return m_AssetSize; }
    QString statusMessage() const { return m_StatusMessage; }
    QString errorMessage() const { return m_ErrorMessage; }
    QString platformLabel() const { return m_PlatformLabel; }
    QString repoUrl() const;

    Q_INVOKABLE void start();
    Q_INVOKABLE void checkForUpdates();
    Q_INVOKABLE void downloadAndInstall();
    Q_INVOKABLE void cancelDownload();
    Q_INVOKABLE QString formatBytes(qint64 bytes) const;

signals:
    // Kept for backward compatibility with existing QML listeners
    void onUpdateAvailable(QString newVersion, QString url);

    void stateChanged();
    void checkFinished(bool hasUpdate, QString message);
    void downloadProgressChanged(double progress, qint64 received, qint64 total);
    void updateFailed(QString errorMessage);
    void installStarted();

private:
    enum class RequestKind {
        None,
        ReleasesApi,
        BranchVersionTxt
    };

    void ensureNetworkAccessManager();
    void releaseNetworkAccessManagerIfIdle();
    QNetworkRequest createGitHubRequest(const QUrl& url, const QByteArray& acceptHeader) const;

    void fetchReleases();
    void fetchBranchVersionFallback();
    void handleReleasesReply(QNetworkReply* reply);
    void handleBranchVersionReply(QNetworkReply* reply);

    void handleDownloadReadyRead();
    void handleDownloadProgress(qint64 received, qint64 total);
    void handleDownloadFinished();

    bool selectBestAsset(const QJsonArray& assets, QJsonObject& outAsset) const;
    int scoreAssetForPlatform(const QString& lowerName) const;
    bool platformSupportsSelfInstall() const;
    bool verifyDownloadedFile(const QString& filePath, QString& outError) const;
    bool launchPlatformInstaller(const QString& downloadedFilePath, QString& outError);

    static QString extractVersionString(const QString& rawTag);
    static void parseStringToVersionQuad(const QString& string, QVector<int>& version);
    static int compareVersion(const QVector<int>& version1, const QVector<int>& version2);
    static QString buildPlatformLabel();
    static QString getPlatform();

    QString m_CurrentVersion;
    QString m_CurrentTag;
    QVector<int> m_CurrentVersionQuad;
    QString m_PlatformLabel;

    QNetworkAccessManager* m_Nam = nullptr;
    QNetworkReply* m_CheckReply = nullptr;
    QNetworkReply* m_DownloadReply = nullptr;
    QFile* m_DownloadFile = nullptr;
    QString m_DownloadDir;
    QString m_DownloadFilePath;
    QString m_ExpectedSha256;
    RequestKind m_ActiveRequest = RequestKind::None;

    bool m_UpdateAvailable = false;
    bool m_Checking = false;
    bool m_Downloading = false;
    bool m_Installing = false;
    bool m_CanSelfInstall = false;
    bool m_ManualCheck = false;
    bool m_CancelRequested = false;

    double m_DownloadProgress = 0.0;
    qint64 m_BytesReceived = 0;
    qint64 m_BytesTotal = 0;

    QString m_LatestVersion;
    QString m_LatestTag;
    QString m_ReleaseNotes;
    QString m_ReleaseUrl;
    QString m_DownloadUrl;
    QString m_AssetFileName;
    qint64 m_AssetSize = 0;
    QString m_StatusMessage;
    QString m_ErrorMessage;
};
