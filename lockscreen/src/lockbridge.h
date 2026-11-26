#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QProcess>
#include <QQmlEngine>
#include <QTcpSocket>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

class LockBridge : public QObject {
    Q_OBJECT

    Q_PROPERTY(bool daemonReady READ daemonReady NOTIFY stateChanged)
    Q_PROPERTY(bool hasPlayer READ hasPlayer NOTIFY stateChanged)
    Q_PROPERTY(bool isPlaying READ isPlaying NOTIFY stateChanged)
    Q_PROPERTY(QString playbackStatus READ playbackStatus NOTIFY stateChanged)
    Q_PROPERTY(QString playerIdentity READ playerIdentity NOTIFY stateChanged)
    Q_PROPERTY(QString trackTitle READ trackTitle NOTIFY stateChanged)
    Q_PROPERTY(QString trackArtist READ trackArtist NOTIFY stateChanged)
    Q_PROPERTY(QString trackAlbum READ trackAlbum NOTIFY stateChanged)
    Q_PROPERTY(QString artUrl READ artUrl NOTIFY stateChanged)
    Q_PROPERTY(QString sourceName READ sourceName NOTIFY stateChanged)
    Q_PROPERTY(QString sourceLabel READ sourceLabel NOTIFY stateChanged)
    Q_PROPERTY(QString lyricsStatus READ lyricsStatus NOTIFY stateChanged)
    Q_PROPERTY(bool isSynced READ isSynced NOTIFY stateChanged)
    Q_PROPERTY(QVariantList lines READ lines NOTIFY stateChanged)
    Q_PROPERTY(double durationMs READ durationMs NOTIFY stateChanged)

    Q_PROPERTY(double effectivePositionMs READ effectivePositionMs NOTIFY syncChanged)
    Q_PROPERTY(int currentLineIndex READ currentLineIndex NOTIFY syncChanged)
    Q_PROPERTY(double lineProgress READ lineProgress NOTIFY syncChanged)

    Q_PROPERTY(QVariantList audioBars READ audioBars NOTIFY audioChanged)
    Q_PROPERTY(double audioEnergy READ audioEnergy NOTIFY audioChanged)
    Q_PROPERTY(double audioBass READ audioBass NOTIFY audioChanged)
    Q_PROPERTY(bool visualizerActive READ visualizerActive WRITE setVisualizerActive NOTIFY visualizerActiveChanged)
    Q_PROPERTY(bool listenAlways READ listenAlways WRITE setListenAlways NOTIFY listenAlwaysChanged)
    Q_PROPERTY(QString pluginDir READ pluginDir WRITE setPluginDir NOTIFY pluginDirChanged)
    Q_PROPERTY(QString ignoredApps READ ignoredApps WRITE setIgnoredApps NOTIFY ignoredAppsChanged)
    Q_PROPERTY(bool audioSuppressedByIgnore READ audioSuppressedByIgnore NOTIFY stateChanged)

public:
    explicit LockBridge(QObject *parent = nullptr);
    ~LockBridge() override;

    bool daemonReady() const { return m_daemonReady; }
    bool hasPlayer() const { return m_hasPlayer; }
    bool isPlaying() const { return m_isPlaying; }
    QString playbackStatus() const { return m_playbackStatus; }
    QString playerIdentity() const { return m_playerIdentity; }
    QString trackTitle() const { return m_trackTitle; }
    QString trackArtist() const { return m_trackArtist; }
    QString trackAlbum() const { return m_trackAlbum; }
    QString artUrl() const { return m_artUrl; }
    QString sourceName() const { return m_sourceName; }
    QString sourceLabel() const { return m_sourceLabel; }
    QString lyricsStatus() const { return m_lyricsStatus; }
    bool isSynced() const { return m_isSynced; }
    QVariantList lines() const { return m_lines; }
    double durationMs() const { return m_durationMs; }

    double effectivePositionMs() const;
    int currentLineIndex() const { return m_currentLineIndex; }
    double lineProgress() const { return m_lineProgress; }

    QVariantList audioBars() const { return m_audioBars; }
    double audioEnergy() const { return m_audioEnergy; }
    double audioBass() const { return m_audioBass; }
    bool visualizerActive() const { return m_visualizerActive; }
    void setVisualizerActive(bool active);
    bool listenAlways() const { return m_listenAlways; }
    void setListenAlways(bool always);
    QString pluginDir() const { return m_pluginDir; }
    void setPluginDir(const QString &dir);
    QString ignoredApps() const { return m_ignoredApps; }
    void setIgnoredApps(const QString &apps);
    bool audioSuppressedByIgnore() const { return m_audioSuppressedByIgnore; }

    Q_INVOKABLE void setBackendPort(int port);
    Q_INVOKABLE void forceRefresh();
    Q_INVOKABLE QVariantMap sampleWallpaperColors(const QString &urlOrPath);
    Q_INVOKABLE QString resolveWallpaperPath(const QString &urlOrPath);

signals:
    void stateChanged();
    void syncChanged();
    void audioChanged();
    void visualizerActiveChanged();
    void listenAlwaysChanged();
    void pluginDirChanged();
    void ignoredAppsChanged();

private slots:
    void pollDaemon();
    void onSocketConnected();
    void onSocketReadyRead();
    void onSocketFinished();
    void onSocketError(QAbstractSocket::SocketError err);
    void onSyncTick();
    void onCavaOutput();
    void onCavaFinished();
    void onAudioDecayTick();

private:
    static constexpr int kBarCount = 28;

    void applyStateJson(const QByteArray &jsonBytes);
    void recomputeSync();
    void tryLaunchDaemon();
    void syncCavaLifecycle();
    void startCava();
    void stopCava();
    void publishBars();
    void sendIgnoredAppsConfig();

    int m_port = 47321;
    QString m_pluginDir;
    bool m_daemonReady = false;
    bool m_hasPlayer = false;
    bool m_isPlaying = false;
    bool m_wasPlaying = false;
    QString m_playbackStatus = QStringLiteral("Stopped");
    QString m_playerIdentity;
    QString m_trackKey;
    QString m_trackTitle;
    QString m_trackArtist;
    QString m_trackAlbum;
    QString m_artUrl;
    QString m_sourceName;
    QString m_sourceLabel;
    QString m_lyricsStatus = QStringLiteral("idle");
    bool m_isSynced = false;
    QVariantList m_lines;
    double m_durationMs = 0.0;
    double m_totalOffsetMs = 0.0;
    double m_playbackRate = 1.0;
    double m_effectiveRate = 1.0;

    // Monotonic clock interpolation
    double m_basePosMs = 0.0;
    qint64 m_lastSyncEpochMs = 0;
    double m_livePosMs = 0.0;
    double m_lastBackendPosMs = 0.0;
    int m_lastSeekSeq = -1;
    int m_behindCount = 0;
    int m_currentLineIndex = -1;
    double m_lineProgress = 0.0;

    // Daemon HTTP polling
    QTcpSocket *m_socket = nullptr;
    QByteArray m_httpBuf;
    QString m_pendingPath;
    bool m_requestInFlight = false;
    QElapsedTimer m_requestAge;
    qint64 m_lastLaunchAttemptMs = -100000;
    qint64 m_lastHealthPingMs = 0;
    QTimer *m_pollTimer = nullptr;
    QTimer *m_syncTimer = nullptr;

    // 60fps CAVA audio spectrum & ignored app filtering
    bool m_visualizerActive = true;
    bool m_listenAlways = false;
    QString m_ignoredApps;
    bool m_ignoredConfigPending = false;
    bool m_audioSuppressedByIgnore = false;
    QProcess *m_cavaProc = nullptr;
    QString m_cavaConfPath;
    double m_smoothedBars[kBarCount]{};
    QVariantList m_audioBars;
    double m_audioEnergy = 0.0;
    double m_audioBass = 0.0;
    QTimer *m_decayTimer = nullptr;
    qint64 m_lastCavaFrameMs = 0;
};
