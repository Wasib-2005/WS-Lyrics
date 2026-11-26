#include "lockbridge.h"

#include <QColor>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlExtensionPlugin>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QUrl>

#include <algorithm>
#include <cmath>
#include <vector>

namespace {

struct RgbColor {
    double r = 0.0;
    double g = 0.0;
    double b = 0.0;
};

double relLuminance(double r, double g, double b) {
    auto lin = [](double ch) -> double {
        double c = std::clamp(ch / 255.0, 0.0, 1.0);
        return (c <= 0.03928) ? (c / 12.92) : std::pow((c + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
}

double contrastRatio(double l1, double l2) {
    double hi = std::max(l1, l2);
    double lo = std::min(l1, l2);
    return (hi + 0.05) / (lo + 0.05);
}

QColor fromHsvF(double h, double s, double v, double a = 1.0) {
    double hh = h - std::floor(h);
    if (hh < 0.0) hh += 1.0;
    return QColor::fromHsvF(static_cast<float>(hh),
                            static_cast<float>(std::clamp(s, 0.0, 1.0)),
                            static_cast<float>(std::clamp(v, 0.0, 1.0)),
                            static_cast<float>(std::clamp(a, 0.0, 1.0)));
}

QString toHexRgb(const QColor &c) {
    return QString::asprintf("#%02X%02X%02X", c.red(), c.green(), c.blue());
}

QString toHexArgb(const QColor &c, double alpha) {
    int ai = std::clamp(static_cast<int>(std::lround(alpha * 255.0)), 0, 255);
    return QString::asprintf("#%02X%02X%02X%02X", ai, c.red(), c.green(), c.blue());
}

QString findLargestImageInDir(const QDir &dir) {
    static const QStringList kExts = {
        QStringLiteral("*.png"), QStringLiteral("*.jpg"), QStringLiteral("*.jpeg"),
        QStringLiteral("*.webp"), QStringLiteral("*.jxl"), QStringLiteral("*.avif")
    };
    QFileInfo bestFile;
    qint64 bestScore = -1;

    const QStringList subCandidates = {
        QStringLiteral("contents/images"),
        QStringLiteral("contents/images_dark"),
        QStringLiteral(".")
    };
    for (const QString &sub : subCandidates) {
        QDir d(dir.filePath(sub));
        if (!d.exists()) continue;
        const QFileInfoList entries = d.entryInfoList(kExts, QDir::Files | QDir::Readable);
        for (const QFileInfo &fi : entries) {
            qint64 score = fi.fileName().contains(QStringLiteral("1920x1080")) ? 1000000000LL : fi.size();
            if (score > bestScore) {
                bestScore = score;
                bestFile = fi;
            }
        }
        if (bestScore >= 0) break;
    }
    return bestFile.exists() ? bestFile.absoluteFilePath() : QString();
}

} // namespace

LockBridge::LockBridge(QObject *parent)
    : QObject(parent)
    , m_socket(new QTcpSocket(this))
    , m_pollTimer(new QTimer(this))
    , m_syncTimer(new QTimer(this))
    , m_decayTimer(new QTimer(this)) {
    for (int i = 0; i < kBarCount; ++i) {
        m_smoothedBars[i] = 0.0;
        m_audioBars.append(0.0);
    }

    connect(m_socket, &QTcpSocket::connected, this, &LockBridge::onSocketConnected);
    connect(m_socket, &QTcpSocket::readyRead, this, &LockBridge::onSocketReadyRead);
    connect(m_socket, &QTcpSocket::readChannelFinished, this, &LockBridge::onSocketFinished);
    connect(m_socket, &QTcpSocket::disconnected, this, &LockBridge::onSocketFinished);
    connect(m_socket, &QTcpSocket::errorOccurred, this, &LockBridge::onSocketError);

    m_pollTimer->setInterval(300);
    connect(m_pollTimer, &QTimer::timeout, this, &LockBridge::pollDaemon);
    m_pollTimer->start();

    m_syncTimer->setInterval(30);
    connect(m_syncTimer, &QTimer::timeout, this, &LockBridge::onSyncTick);

    m_decayTimer->setInterval(33);
    connect(m_decayTimer, &QTimer::timeout, this, &LockBridge::onAudioDecayTick);
    m_decayTimer->start();

    QTimer::singleShot(10, this, &LockBridge::pollDaemon);
}

LockBridge::~LockBridge() {
    stopCava();
}

double LockBridge::effectivePositionMs() const {
    return std::max(0.0, m_livePosMs + m_totalOffsetMs);
}

void LockBridge::setVisualizerActive(bool active) {
    if (m_visualizerActive == active) return;
    m_visualizerActive = active;
    emit visualizerActiveChanged();
    syncCavaLifecycle();
}

void LockBridge::setListenAlways(bool always) {
    if (m_listenAlways == always) return;
    m_listenAlways = always;
    emit listenAlwaysChanged();
    syncCavaLifecycle();
}

void LockBridge::setPluginDir(const QString &dir) {
    if (m_pluginDir == dir) return;
    m_pluginDir = dir;
    emit pluginDirChanged();
}

void LockBridge::setIgnoredApps(const QString &apps) {
    if (m_ignoredApps == apps) return;
    m_ignoredApps = apps;
    m_ignoredConfigPending = true;
    emit ignoredAppsChanged();
    if (m_daemonReady) {
        sendIgnoredAppsConfig();
    }
}

void LockBridge::sendIgnoredAppsConfig() {
    m_ignoredConfigPending = false;
    QTcpSocket *sock = new QTcpSocket(this);
    const QByteArray payload = QJsonDocument(QJsonObject{
        { QStringLiteral("lockIgnoredApps"), m_ignoredApps }
    }).toJson(QJsonDocument::Compact);

    connect(sock, &QTcpSocket::connected, this, [sock, payload]() {
        const QByteArray req =
            "POST /config HTTP/1.1\r\n"
            "Host: 127.0.0.1\r\n"
            "Content-Type: application/json\r\n"
            "Content-Length: " + QByteArray::number(payload.size()) + "\r\n"
            "Connection: close\r\n\r\n" + payload;
        sock->write(req);
        sock->flush();
    });
    connect(sock, &QTcpSocket::readyRead, sock, [sock]() {
        sock->readAll();
    });
    connect(sock, &QTcpSocket::disconnected, sock, &QObject::deleteLater);
    connect(sock, &QTcpSocket::errorOccurred, sock, &QObject::deleteLater);
    QTimer::singleShot(1500, sock, &QObject::deleteLater);
    sock->connectToHost(QStringLiteral("127.0.0.1"), static_cast<quint16>(m_port));
}

void LockBridge::setBackendPort(int port) {
    if (port <= 0 || port == m_port) return;
    m_port = port;
    forceRefresh();
}

void LockBridge::forceRefresh() {
    if (m_requestInFlight && m_requestAge.elapsed() > 1200) {
        m_socket->abort();
        m_requestInFlight = false;
    }
    pollDaemon();
}

void LockBridge::pollDaemon() {
    if (m_requestInFlight) {
        if (m_requestAge.elapsed() > 1600) {
            m_socket->abort();
            m_requestInFlight = false;
        } else {
            return;
        }
    }
    if (m_socket->state() != QAbstractSocket::UnconnectedState) {
        m_socket->abort();
    }

    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    if (nowMs - m_lastHealthPingMs > 25000 && m_daemonReady) {
        m_lastHealthPingMs = nowMs;
        m_pendingPath = QStringLiteral("/health");
    } else {
        m_pendingPath = QStringLiteral("/state");
    }

    m_httpBuf.clear();
    m_requestInFlight = true;
    m_requestAge.restart();
    m_socket->connectToHost(QStringLiteral("127.0.0.1"), static_cast<quint16>(m_port));
}

void LockBridge::onSocketConnected() {
    const QByteArray req =
        "GET " + m_pendingPath.toUtf8() + " HTTP/1.1\r\n"
        "Host: 127.0.0.1\r\n"
        "Connection: close\r\n\r\n";
    m_socket->write(req);
    m_socket->flush();
}

void LockBridge::onSocketReadyRead() {
    if (!m_requestInFlight) return;
    m_httpBuf.append(m_socket->readAll());
    const int sep = m_httpBuf.indexOf("\r\n\r\n");
    if (sep < 0) return;

    const QByteArray hdrs = m_httpBuf.left(sep);
    int contentLen = -1;
    for (const QByteArray &line : hdrs.split('\n')) {
        const QByteArray lower = line.trimmed().toLower();
        if (lower.startsWith("content-length:")) {
            bool ok = false;
            const int v = lower.mid(15).trimmed().toInt(&ok);
            if (ok && v >= 0) {
                contentLen = v;
            }
            break;
        }
    }
    if (contentLen >= 0 && m_httpBuf.size() >= sep + 4 + contentLen) {
        onSocketFinished();
        if (m_socket->state() != QAbstractSocket::UnconnectedState) {
            m_socket->disconnectFromHost();
        }
    }
}

void LockBridge::onSocketFinished() {
    if (!m_requestInFlight) return;
    m_httpBuf.append(m_socket->readAll());
    m_requestInFlight = false;

    const int sep = m_httpBuf.indexOf("\r\n\r\n");
    if (sep >= 0) {
        const QByteArray body = m_httpBuf.mid(sep + 4);
        if (m_pendingPath == QLatin1String("/state") && !body.isEmpty()) {
            applyStateJson(body);
        } else if (m_pendingPath == QLatin1String("/health")) {
            m_pendingPath = QStringLiteral("/state");
            QTimer::singleShot(25, this, &LockBridge::pollDaemon);
        }
    }
    m_httpBuf.clear();
}

void LockBridge::onSocketError(QAbstractSocket::SocketError err) {
    if (err == QAbstractSocket::RemoteHostClosedError) {
        onSocketFinished();
        return;
    }
    m_requestInFlight = false;
    m_httpBuf.clear();
    if (err == QAbstractSocket::ConnectionRefusedError) {
        if (m_daemonReady) {
            m_daemonReady = false;
            emit stateChanged();
        }
        tryLaunchDaemon();
    }
}

void LockBridge::tryLaunchDaemon() {
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    if (nowMs - m_lastLaunchAttemptMs < 5000) {
        return;
    }
    m_lastLaunchAttemptMs = nowMs;

    QStringList candidates;
    const QString dataHome = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    if (!dataHome.isEmpty()) {
        candidates << dataHome + QStringLiteral("/plasma/plasmoids/dev.wslyrics.plasma/contents/backend/launch_daemon.py");
        candidates << dataHome + QStringLiteral("/plasma/wallpapers/dev.wslyrics.lockscreen/contents/backend/launch_daemon.py");
    }
    if (!m_pluginDir.isEmpty()) {
        candidates << m_pluginDir + QStringLiteral("/../../backend/launch_daemon.py");
        candidates << m_pluginDir + QStringLiteral("/../../../widget/package/contents/backend/launch_daemon.py");
    }

    for (const QString &cand : std::as_const(candidates)) {
        QFileInfo fi(cand);
        if (fi.isFile()) {
            QProcess::startDetached(
                QStringLiteral("python3"),
                { fi.canonicalFilePath(), QString::number(m_port) }
            );
            return;
        }
    }
}

void LockBridge::applyStateJson(const QByteArray &jsonBytes) {
    QJsonParseError perr{};
    const QJsonDocument doc = QJsonDocument::fromJson(jsonBytes, &perr);
    if (perr.error != QJsonParseError::NoError || !doc.isObject()) {
        return;
    }
    const QJsonObject root = doc.object();
    if (!root.value(QStringLiteral("ok")).toBool()) {
        return;
    }

    const bool wasReady = m_daemonReady;
    m_daemonReady = true;

    const QJsonValue apVal = root.value(QStringLiteral("active_player"));
    const QJsonObject ap = apVal.isObject() ? apVal.toObject() : QJsonObject();
    const bool newHasPlayer = apVal.isObject() && !ap.isEmpty();

    const QString prevTrackKey = m_trackKey;
    const bool prevWasPlaying = m_isPlaying;

    if (newHasPlayer) {
        m_hasPlayer = true;
        m_playbackStatus = ap.value(QStringLiteral("playback_status")).toString(QStringLiteral("Stopped"));
        m_isPlaying = (m_playbackStatus == QLatin1String("Playing"));
        m_playerIdentity = ap.value(QStringLiteral("identity")).toString();
        m_trackKey = ap.value(QStringLiteral("track_key")).toString();
        m_trackTitle = ap.value(QStringLiteral("title")).toString();
        if (m_trackTitle.isEmpty()) {
            m_trackTitle = ap.value(QStringLiteral("raw_title")).toString();
        }
        m_trackArtist = ap.value(QStringLiteral("artist")).toString();
        if (m_trackArtist.isEmpty()) {
            m_trackArtist = ap.value(QStringLiteral("raw_artist")).toString();
        }
        m_trackAlbum = ap.value(QStringLiteral("album")).toString();
        m_artUrl = ap.value(QStringLiteral("art_url")).toString();
        m_durationMs = ap.value(QStringLiteral("duration_ms")).toDouble(0.0);
        m_playbackRate = ap.value(QStringLiteral("rate")).toDouble(1.0);
        if (m_playbackRate <= 0.0) m_playbackRate = 1.0;
        m_effectiveRate = ap.value(QStringLiteral("effective_rate")).toDouble(m_playbackRate);

        const double newPos = ap.value(QStringLiteral("position_ms")).toDouble(0.0);
        const int seq = ap.value(QStringLiteral("seek_seq")).toInt(0);
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        const bool trackChanged = (prevTrackKey != m_trackKey);
        const bool seekChanged = (m_lastSeekSeq >= 0 && seq != m_lastSeekSeq);
        const bool playingChanged = (prevWasPlaying != m_isPlaying);

        if (trackChanged || !m_isPlaying || seekChanged || playingChanged) {
            m_basePosMs = newPos;
            m_lastSyncEpochMs = now;
            m_livePosMs = newPos;
            m_behindCount = 0;
        } else {
            const double rateVal = (m_behindCount >= 2) ? 0.0 : m_effectiveRate;
            const double currentEst = std::max(m_livePosMs, m_basePosMs + (now - m_lastSyncEpochMs) * rateVal);
            const double delta = newPos - currentEst;
            if (delta > 400.0 || delta < -1800.0) {
                m_basePosMs = newPos;
                m_lastSyncEpochMs = now;
                m_livePosMs = newPos;
                m_behindCount = 0;
            } else if (delta > 120.0) {
                m_basePosMs = std::max(m_livePosMs, newPos);
                m_lastSyncEpochMs = now;
                m_livePosMs = std::max(m_livePosMs, newPos);
                m_behindCount = 0;
            } else if (delta < -350.0) {
                m_behindCount += 1;
                if (m_behindCount >= 2 && newPos < m_lastBackendPosMs - 400.0) {
                    m_basePosMs = newPos;
                    m_lastSyncEpochMs = now;
                    m_livePosMs = newPos;
                    m_behindCount = 0;
                } else if (m_behindCount >= 2) {
                    m_basePosMs = m_livePosMs;
                    m_lastSyncEpochMs = now;
                }
            } else if (m_behindCount > 0) {
                m_basePosMs = m_livePosMs;
                m_lastSyncEpochMs = now;
                m_behindCount = 0;
            }
        }
        m_lastSeekSeq = seq;
        m_lastBackendPosMs = newPos;
        m_wasPlaying = m_isPlaying;
    } else {
        m_hasPlayer = false;
        m_isPlaying = false;
        m_wasPlaying = false;
        m_playbackStatus = QStringLiteral("Stopped");
        m_playerIdentity.clear();
        m_trackKey.clear();
        m_trackTitle.clear();
        m_trackArtist.clear();
        m_trackAlbum.clear();
        m_artUrl.clear();
        m_durationMs = 0.0;
        m_basePosMs = 0.0;
        m_livePosMs = 0.0;
        m_lastBackendPosMs = 0.0;
        m_lastSeekSeq = -1;
        m_behindCount = 0;
    }

    const QJsonObject lyr = root.value(QStringLiteral("lyrics")).toObject();
    m_lyricsStatus = lyr.value(QStringLiteral("status")).toString(QStringLiteral("idle"));
    m_isSynced = lyr.value(QStringLiteral("synced")).toBool(false);
    m_sourceName = lyr.value(QStringLiteral("source")).toString();
    m_sourceLabel = lyr.value(QStringLiteral("source_label")).toString();
    m_totalOffsetMs = lyr.value(QStringLiteral("total_offset_ms")).toDouble(0.0);

    const QVariantList incomingLines = lyr.value(QStringLiteral("lines")).toArray().toVariantList();
    if (incomingLines != m_lines || !wasReady) {
        m_lines = incomingLines;
    }

    // Fallback daemon audio bars if CAVA process has not emitted a recent frame
    const QJsonObject aud = root.value(QStringLiteral("audio")).toObject();
    const bool newSuppressed = aud.value(QStringLiteral("suppressed_by_ignore")).toBool(false);
    m_audioSuppressedByIgnore = newSuppressed;

    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    if (m_audioSuppressedByIgnore) {
        bool cleared = false;
        for (int i = 0; i < kBarCount; ++i) {
            if (m_smoothedBars[i] > 0.0) {
                m_smoothedBars[i] = 0.0;
                cleared = true;
            }
        }
        if (cleared) publishBars();
    } else if (!m_cavaProc && nowMs - m_lastCavaFrameMs > 250) {
        const QJsonArray barsArr = aud.value(QStringLiteral("bars")).toArray();
        if (aud.value(QStringLiteral("enabled")).toBool() && !barsArr.isEmpty()) {
            const int srcCount = barsArr.size();
            for (int i = 0; i < kBarCount; ++i) {
                const double pos = (srcCount > 1) ? (i * static_cast<double>(srcCount - 1) / (kBarCount - 1)) : 0.0;
                const int lo = static_cast<int>(std::floor(pos));
                const int hi = std::min(srcCount - 1, lo + 1);
                const double frac = pos - lo;
                const double val = barsArr[lo].toDouble() * (1.0 - frac) + barsArr[hi].toDouble() * frac;
                m_smoothedBars[i] = m_smoothedBars[i] * 0.45 + std::clamp(val, 0.0, 1.0) * 0.55;
            }
            publishBars();
        }
    }

    if (m_ignoredConfigPending || (!wasReady && !m_ignoredApps.isEmpty())) {
        sendIgnoredAppsConfig();
        QTimer::singleShot(45, this, &LockBridge::forceRefresh);
    }

    m_pollTimer->setInterval(m_isPlaying ? 280 : 900);
    if (m_isPlaying && !m_syncTimer->isActive()) {
        m_syncTimer->start();
    } else if (!m_isPlaying && m_syncTimer->isActive()) {
        m_syncTimer->stop();
    }

    syncCavaLifecycle();
    recomputeSync();
    emit stateChanged();
}

void LockBridge::onSyncTick() {
    if (!m_isPlaying) {
        m_syncTimer->stop();
        return;
    }
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const double rate = (m_behindCount >= 2) ? 0.0 : m_effectiveRate;
    const double nextPos = m_basePosMs + (now - m_lastSyncEpochMs) * rate;
    m_livePosMs = std::max(m_livePosMs, nextPos);
    if (m_durationMs > 0.0 && m_livePosMs > m_durationMs) {
        m_livePosMs = m_durationMs;
    }
    recomputeSync();
}

void LockBridge::recomputeSync() {
    if (m_lines.isEmpty() || !m_isSynced) {
        if (m_currentLineIndex != -1 || m_lineProgress != 0.0) {
            m_currentLineIndex = -1;
            m_lineProgress = 0.0;
            emit syncChanged();
        }
        return;
    }

    const double pos = effectivePositionMs();
    int lo = 0;
    int hi = m_lines.size() - 1;
    int idx = -1;

    while (lo <= hi) {
        const int mid = (lo + hi) >> 1;
        const QVariantMap row = m_lines.at(mid).toMap();
        if (row.value(QStringLiteral("t")).toDouble() <= pos) {
            idx = mid;
            lo = mid + 1;
        } else {
            hi = mid - 1;
        }
    }

    double progress = 0.0;
    if (idx >= 0) {
        const QVariantMap line = m_lines.at(idx).toMap();
        const QVariantList words = line.value(QStringLiteral("words")).toList();
        if (!words.isEmpty()) {
            double totalChars = 0.0;
            double doneChars = 0.0;
            for (const QVariant &wv : words) {
                const QVariantMap w = wv.toMap();
                totalChars += std::max(1, static_cast<int>(w.value(QStringLiteral("text")).toString().length()));
            }
            for (const QVariant &wv : words) {
                const QVariantMap w = wv.toMap();
                const double len = std::max(1, static_cast<int>(w.value(QStringLiteral("text")).toString().length()));
                const double wStart = w.value(QStringLiteral("t")).toDouble();
                const double wDur = std::max(20.0, w.value(QStringLiteral("d"), 300.0).toDouble());
                if (pos >= wStart + wDur) {
                    doneChars += len;
                } else if (pos > wStart) {
                    doneChars += len * ((pos - wStart) / wDur);
                    break;
                } else {
                    break;
                }
            }
            progress = totalChars > 0.0 ? std::clamp(doneChars / totalChars, 0.0, 1.0) : 0.0;
        } else {
            const double start = line.value(QStringLiteral("t")).toDouble();
            const double dur = std::max(400.0, line.value(QStringLiteral("d"), 3000.0).toDouble());
            progress = std::clamp((pos - start) / dur, 0.0, 1.0);
        }
    }

    m_currentLineIndex = idx;
    m_lineProgress = progress;
    emit syncChanged();
}

void LockBridge::syncCavaLifecycle() {
    const bool wantCava = m_visualizerActive && !m_audioSuppressedByIgnore && (m_isPlaying || m_listenAlways);
    if (wantCava) {
        if (!m_cavaProc) {
            startCava();
        }
    } else {
        if (m_cavaProc) {
            stopCava();
        }
    }
}

void LockBridge::startCava() {
    stopCava();
    const QString cavaBin = QStandardPaths::findExecutable(QStringLiteral("cava"));
    if (cavaBin.isEmpty()) {
        return;
    }

    QTemporaryFile tmp(QDir::tempPath() + QStringLiteral("/ws_lyrics_lock_cava_XXXXXX.conf"));
    tmp.setAutoRemove(false);
    if (!tmp.open()) {
        return;
    }
    const QByteArray cfg =
        "[general]\n"
        "framerate = 60\n"
        "bars = 28\n"
        "autosens = 1\n"
        "sleep_timer = 2\n"
        "[output]\n"
        "method = raw\n"
        "raw_target = /dev/stdout\n"
        "data_format = ascii\n"
        "ascii_max_range = 100\n"
        "[smoothing]\n"
        "noise_reduction = 66\n";
    tmp.write(cfg);
    tmp.flush();
    m_cavaConfPath = tmp.fileName();
    tmp.close();

    m_cavaProc = new QProcess(this);
    m_cavaProc->setProcessChannelMode(QProcess::SeparateChannels);
    connect(m_cavaProc, &QProcess::readyReadStandardOutput, this, &LockBridge::onCavaOutput);
    connect(m_cavaProc, &QProcess::finished, this, &LockBridge::onCavaFinished);
    m_cavaProc->start(cavaBin, { QStringLiteral("-p"), m_cavaConfPath });
}

void LockBridge::stopCava() {
    if (m_cavaProc) {
        QProcess *proc = m_cavaProc;
        m_cavaProc = nullptr;
        proc->disconnect(this);
        if (proc->state() != QProcess::NotRunning) {
            proc->terminate();
            if (!proc->waitForFinished(300)) {
                proc->kill();
                proc->waitForFinished(200);
            }
        }
        proc->deleteLater();
    }
    if (!m_cavaConfPath.isEmpty()) {
        QFile::remove(m_cavaConfPath);
        m_cavaConfPath.clear();
    }
}

void LockBridge::onCavaFinished() {
    stopCava();
}

void LockBridge::onCavaOutput() {
    if (!m_cavaProc) return;
    QByteArray latestLine;
    while (m_cavaProc->canReadLine()) {
        const QByteArray line = m_cavaProc->readLine().trimmed();
        if (!line.isEmpty()) {
            latestLine = line;
        }
    }
    if (latestLine.isEmpty()) return;

    const QList<QByteArray> parts = latestLine.split(';');
    double vals[kBarCount]{};
    int count = 0;
    for (const QByteArray &part : parts) {
        if (part.isEmpty()) continue;
        bool ok = false;
        const int v = part.toInt(&ok);
        if (ok && count < kBarCount) {
            vals[count++] = std::clamp(v / 100.0, 0.0, 1.0);
        }
    }
    if (count == 0) return;

    m_lastCavaFrameMs = QDateTime::currentMSecsSinceEpoch();
    for (int i = 0; i < kBarCount; ++i) {
        const double target = vals[i];
        const double alpha = (target > m_smoothedBars[i]) ? 0.62 : 0.30;
        m_smoothedBars[i] = m_smoothedBars[i] * (1.0 - alpha) + target * alpha;
    }
    publishBars();
}

void LockBridge::onAudioDecayTick() {
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    if (m_audioSuppressedByIgnore) {
        bool zeroed = false;
        for (int i = 0; i < kBarCount; ++i) {
            if (m_smoothedBars[i] > 0.0) {
                m_smoothedBars[i] = 0.0;
                zeroed = true;
            }
        }
        if (zeroed) publishBars();
        return;
    }
    if (m_cavaProc && (nowMs - m_lastCavaFrameMs) < 90) {
        return;
    }
    bool changed = false;
    for (int i = 0; i < kBarCount; ++i) {
        if (m_smoothedBars[i] > 0.004) {
            m_smoothedBars[i] *= 0.80;
            if (m_smoothedBars[i] < 0.004) m_smoothedBars[i] = 0.0;
            changed = true;
        }
    }
    if (changed) {
        publishBars();
    }
}

void LockBridge::publishBars() {
    double bassSum = 0.0;
    double totalSum = 0.0;
    for (int i = 0; i < kBarCount; ++i) {
        const double rounded = std::round(m_smoothedBars[i] * 1000.0) / 1000.0;
        m_audioBars[i] = rounded;
        totalSum += rounded;
        if (i < 5) bassSum += rounded;
    }
    m_audioBass = std::min(1.0, bassSum / 5.0);
    m_audioEnergy = std::min(1.0, totalSum / kBarCount);
    emit audioChanged();
}

QString LockBridge::resolveWallpaperPath(const QString &urlOrPath) {
    QString raw = urlOrPath.trimmed();
    if (raw.isEmpty() || raw == QLatin1String("null")) {
        return {};
    }
    // Strip KDE dynamic fragments like #dark / #light / #day-night
    const int frag = raw.indexOf(QLatin1Char('#'));
    if (frag > 0 && (raw.startsWith(QLatin1String("file://")) || raw.startsWith(QLatin1Char('/')))) {
        raw = raw.left(frag);
    }
    QString local = raw;
    if (raw.startsWith(QLatin1String("file://"))) {
        local = QUrl(raw).toLocalFile();
    }
    QFileInfo fi(local);
    if (fi.isDir()) {
        return findLargestImageInDir(QDir(local));
    }
    return fi.isFile() ? fi.absoluteFilePath() : QString();
}

QVariantMap LockBridge::sampleWallpaperColors(const QString &urlOrPath) {
    const QString path = resolveWallpaperPath(urlOrPath);
    QImage img;
    if (!path.isEmpty()) {
        img.load(path);
    }

    double sumR = 18.0, sumG = 24.0, sumB = 38.0;
    double effLum = 0.06;
    if (!img.isNull() && img.width() > 0 && img.height() > 0) {
        const QImage small = img.scaled(24, 24, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        std::vector<double> lums;
        lums.reserve(small.width() * small.height());
        double rAcc = 0.0, gAcc = 0.0, bAcc = 0.0;
        int n = 0;
        for (int y = 0; y < small.height(); ++y) {
            for (int x = 0; x < small.width(); ++x) {
                const QColor c = small.pixelColor(x, y);
                if (c.alpha() < 16) continue;
                rAcc += c.red();
                gAcc += c.green();
                bAcc += c.blue();
                lums.push_back(relLuminance(c.red(), c.green(), c.blue()));
                ++n;
            }
        }
        if (n > 0) {
            sumR = rAcc / n;
            sumG = gAcc / n;
            sumB = bAcc / n;
            std::sort(lums.begin(), lums.end());
            const double p75 = lums[std::min(lums.size() - 1, lums.size() * 3 / 4)];
            double mean = 0.0;
            for (double v : lums) mean += v;
            mean /= static_cast<double>(lums.size());
            effLum = 0.6 * mean + 0.4 * p75;
        }
    }

    QColor avgCol(static_cast<int>(std::lround(sumR)),
                  static_cast<int>(std::lround(sumG)),
                  static_cast<int>(std::lround(sumB)));
    float fh = 0.0f, fs = 0.0f, fv = 0.0f;
    avgCol.getHsvF(&fh, &fs, &fv);
    double h = (fh < 0.0f) ? 0.72 : static_cast<double>(fh);
    double s = static_cast<double>(fs);

    const bool isLight = effLum > 0.45;
    QColor textActive;
    QColor accent;
    QColor shadow;

    if (isLight) {
        const double inkSat = (s >= 0.12) ? std::min(0.88, std::max(0.55, s * 1.15)) : s * 0.35;
        textActive = QColor(14, 18, 28);
        for (double candV : { effLum > 0.65 ? 0.30 : 0.22, 0.24, 0.17, 0.11 }) {
            QColor cand = fromHsvF(h, inkSat, candV);
            if (contrastRatio(effLum, relLuminance(cand.red(), cand.green(), cand.blue())) >= 6.0) {
                textActive = cand;
                break;
            }
        }
        accent = fromHsvF(h, std::max(0.65, std::min(0.95, s + 0.35)), 0.48);
        if (contrastRatio(effLum, relLuminance(accent.red(), accent.green(), accent.blue())) < 4.2) {
            accent = fromHsvF(h, 0.85, 0.28);
        }
        shadow = QColor(255, 255, 255, effLum > 0.62 ? 140 : 90);
    } else {
        if (s >= 0.12) {
            double sat = std::min(0.60, std::max(0.28, s * 0.85));
            const double minLum = (effLum <= 0.25) ? 0.72 : 0.80;
            textActive = fromHsvF(h, sat, 1.0);
            while (relLuminance(textActive.red(), textActive.green(), textActive.blue()) < minLum && sat > 0.20) {
                sat = std::max(0.20, sat * 0.82);
                textActive = fromHsvF(h, sat, 1.0);
            }
        } else {
            textActive = QColor(248, 250, 252);
        }
        accent = fromHsvF(h, std::max(0.58, std::min(0.92, s + 0.28)), 0.98);
        if (contrastRatio(effLum, relLuminance(accent.red(), accent.green(), accent.blue())) < 3.6) {
            accent = (s < 0.12) ? QColor(167, 139, 250) : fromHsvF(h, 0.34, 1.0);
        }
        shadow = QColor(0, 0, 0, 210);
    }

    const QColor textSub(
        static_cast<int>(std::lround(0.70 * textActive.red() + 0.30 * accent.red())),
        static_cast<int>(std::lround(0.70 * textActive.green() + 0.30 * accent.green())),
        static_cast<int>(std::lround(0.70 * textActive.blue() + 0.30 * accent.blue()))
    );
    const QColor accentSec = fromHsvF(h + 0.08, 0.72, isLight ? 0.46 : 0.96);

    return {
        { QStringLiteral("ok"), true },
        { QStringLiteral("isLight"), isLight },
        { QStringLiteral("bgAvg"), toHexRgb(avgCol) },
        { QStringLiteral("textActive"), toHexRgb(textActive) },
        { QStringLiteral("textSub"), toHexArgb(textSub, 0.88) },
        { QStringLiteral("textDim"), toHexArgb(textActive, 0.54) },
        { QStringLiteral("accent"), toHexRgb(accent) },
        { QStringLiteral("accentSecondary"), toHexRgb(accentSec) },
        { QStringLiteral("shadowColor"), toHexArgb(shadow, shadow.alphaF()) },
    };
}

class WsLyricsLockPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID "org.qt-project.Qt.QQmlExtensionInterface/1.0")
public:
    void registerTypes(const char *uri) override {
        qmlRegisterSingletonType<LockBridge>(
            uri, 1, 0, "LockBridge",
            [](QQmlEngine *, QJSEngine *) -> QObject * {
                return new LockBridge();
            });
    }
};

#include "lockbridge.moc"
