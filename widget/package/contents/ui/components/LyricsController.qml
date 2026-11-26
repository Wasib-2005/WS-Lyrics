import QtQuick
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid

Item {
    id: ctrl

    property int backendPort: Plasmoid.configuration.backendPort || 47321
    property bool daemonReady: false
    property bool launchAttempted: false
    property string cacheDir: ""
    property var dynamicBgColors: null

    // Live player & track properties
    property var players: []
    property var activePlayer: null
    property bool hasPlayer: activePlayer !== null && activePlayer !== undefined
    property string busName: hasPlayer ? (activePlayer.bus_name || "") : ""
    property string playerIdentity: hasPlayer ? (activePlayer.identity || "") : ""
    property string playbackStatus: hasPlayer ? (activePlayer.playback_status || "Stopped") : "Stopped"
    property bool isPlaying: playbackStatus === "Playing"
    property real playbackRate: hasPlayer ? (activePlayer.rate || 1.0) : 1.0
    property bool canSeek: hasPlayer ? Boolean(activePlayer.can_seek) : false
    property bool canControl: hasPlayer ? Boolean(activePlayer.can_control) : false
    property bool canGoNext: hasPlayer ? Boolean(activePlayer.can_go_next) : false
    property bool canGoPrevious: hasPlayer ? Boolean(activePlayer.can_go_previous) : false

    property string trackKey: hasPlayer ? (activePlayer.track_key || "") : ""
    property string trackTitle: hasPlayer ? (activePlayer.title || activePlayer.raw_title || "") : ""
    property string trackArtist: hasPlayer ? (activePlayer.artist || activePlayer.raw_artist || "") : ""
    property string trackAlbum: hasPlayer ? (activePlayer.album || "") : ""
    property string artUrl: hasPlayer ? (activePlayer.art_url || "") : ""
    property real durationMs: hasPlayer ? (activePlayer.duration_ms || 0) : 0
    property bool isYouTube: hasPlayer ? Boolean(activePlayer.is_youtube) : false
    property bool isLikelyMusic: hasPlayer ? Boolean(activePlayer.is_likely_music) : false
    property string youtubeId: {
        if (!hasPlayer)
            return "";
        return lyricsState.resolved_youtube_id || activePlayer.youtube_id || "";
    }

    // Smooth 60fps interpolated playback clock
    property real effectiveRate: hasPlayer ? (activePlayer.effective_rate !== undefined ? activePlayer.effective_rate : (activePlayer.rate || 1.0)) : 1.0
    property real basePositionMs: 0
    property real lastSyncEpochMs: Date.now()
    property real livePositionMs: 0
    property real effectivePositionMs: Math.max(0, livePositionMs + totalOffsetMs)
    property int lastSeekSeq: -1
    property real lastBackendPosMs: 0
    property bool wasPlaying: false
    property int behindCount: 0
    property int fetchSeqSent: 0
    property int fetchSeqHandled: 0

    // Lyrics / subtitle state
    property var lyricsState: ({
        status: "idle",
        lines: [],
        synced: false,
        source: "",
        source_label: "",
        available_sources: [],
        available_langs: [],
        active_lang: "",
        offset_ms: 0,
        global_offset_ms: 0,
        total_offset_ms: 0,
        source_override: ""
    })
    property string lyricsStatus: lyricsState.status || "idle"
    property var lines: lyricsState.lines || []
    property bool isSynced: Boolean(lyricsState.synced)
    property string sourceName: lyricsState.source || ""
    property string sourceLabel: lyricsState.source_label || ""
    property var availableSources: lyricsState.available_sources || []
    property var availableLangs: lyricsState.available_langs || []
    property string activeLang: lyricsState.active_lang || ""
    property int trackOffsetMs: lyricsState.offset_ms || 0
    property int globalOffsetMs: lyricsState.global_offset_ms || 0
    property int totalOffsetMs: lyricsState.total_offset_ms || 0
    property string sourceOverride: lyricsState.source_override || ""

    // Active line & karaoke progress
    property int currentLineIndex: -1
    property real lineProgress: 0.0

    // Audio / synthetic pulse energy (0..1)
    property real audioEnergy: 0.0
    property real audioBass: 0.0
    property var audioBars: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property bool audioSuppressedByIgnore: Boolean(audioState.suppressed_by_ignore)
    property real pulsePhase: 0.0
    property real pulseEnergy: {
        if (!isPlaying || audioSuppressedByIgnore)
            return 0.0;
        if (Plasmoid.configuration.effectRealAudioReactive && audioState.enabled) {
            return Math.min(1.0, Math.max(audioEnergy, audioBass * 0.9));
        }
        return 0.35 + 0.35 * (0.5 + 0.5 * Math.sin(pulsePhase));
    }
    property var audioState: ({ enabled: false, suppressed_by_ignore: false, energy: 0, bass: 0, bars: [] })

    readonly property string launcherScriptPath: {
        var raw = Qt.resolvedUrl("../../backend/launch_daemon.py").toString();
        return decodeURIComponent(raw.replace(/^file:\/\//, ""));
    }

    function baseUrl() {
        return "http://127.0.0.1:" + backendPort;
    }

    function launchDaemon() {
        var cmd = "python3 \"" + launcherScriptPath.replace(/"/g, "\\\"") + "\" " + (Plasmoid.configuration.backendPort || 47321);
        launcherSource.connectSource(cmd);
    }

    P5Support.DataSource {
        id: launcherSource
        engine: "executable"
        connectedSources: []
        onNewData: function (source, data) {
            var exitCode = data["exit code"];
            var stdout = (data["stdout"] || "").trim();
            disconnectSource(source);
            if (exitCode === 0 && stdout.length > 0) {
                try {
                    var parsed = JSON.parse(stdout);
                    if (parsed.port) {
                        ctrl.backendPort = parsed.port;
                    }
                    if (parsed.cache_dir) {
                        ctrl.cacheDir = parsed.cache_dir;
                    }
                    ctrl.daemonReady = true;
                    ctrl.pushConfig();
                    ctrl.fetchState();
                } catch (e) {
                    ctrl.daemonReady = false;
                }
            }
        }
    }

    function fetchState() {
        fetchSeqSent += 1;
        var reqSeq = fetchSeqSent;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", baseUrl() + "/state", true);
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            if (reqSeq < ctrl.fetchSeqHandled)
                return;
            if (xhr.status === 200) {
                try {
                    var data = JSON.parse(xhr.responseText);
                    if (data && data.ok) {
                        ctrl.fetchSeqHandled = reqSeq;
                        ctrl.daemonReady = true;
                        ctrl.applySnapshot(data);
                    }
                } catch (e) {}
            } else if (xhr.status === 0) {
                ctrl.daemonReady = false;
                ctrl.launchDaemon();
            }
        };
        xhr.send();
    }

    function applySnapshot(data) {
        if (data.cache_dir) {
            cacheDir = data.cache_dir;
        }
        players = data.players || [];
        var prevTrack = trackKey;
        var prevWasPlaying = wasPlaying;
        activePlayer = data.active_player || null;
        lyricsState = data.lyrics || lyricsState;
        audioState = data.audio || audioState;
        audioEnergy = audioState.energy || 0;
        audioBass = audioState.bass || 0;
        audioBars = audioState.bars || audioBars;

        if (activePlayer) {
            var newPos = activePlayer.position_ms || 0;
            var seq = activePlayer.seek_seq !== undefined ? activePlayer.seek_seq : 0;
            var now = Date.now();
            var trackChanged = (prevTrack !== trackKey);
            var seekChanged = (lastSeekSeq >= 0 && seq !== lastSeekSeq);
            var playingChanged = (prevWasPlaying !== isPlaying);

            if (trackChanged || !isPlaying || seekChanged || playingChanged) {
                basePositionMs = newPos;
                lastSyncEpochMs = now;
                livePositionMs = newPos;
                behindCount = 0;
            } else {
                var rateVal = behindCount >= 2 ? 0.0 : effectiveRate;
                var currentEst = Math.max(livePositionMs, basePositionMs + (now - lastSyncEpochMs) * rateVal);
                var delta = newPos - currentEst;
                if (delta > 400 || delta < -1800) {
                    basePositionMs = newPos;
                    lastSyncEpochMs = now;
                    livePositionMs = newPos;
                    behindCount = 0;
                } else if (delta > 120) {
                    basePositionMs = Math.max(livePositionMs, newPos);
                    lastSyncEpochMs = now;
                    livePositionMs = Math.max(livePositionMs, newPos);
                    behindCount = 0;
                } else if (delta < -350) {
                    behindCount += 1;
                    if (behindCount >= 2 && newPos < lastBackendPosMs - 400) {
                        basePositionMs = newPos;
                        lastSyncEpochMs = now;
                        livePositionMs = newPos;
                        behindCount = 0;
                    } else if (behindCount >= 2) {
                        // Anchor at current livePositionMs so syncTimer holds without jumping backward
                        basePositionMs = livePositionMs;
                        lastSyncEpochMs = now;
                    }
                } else if (behindCount > 0) {
                    basePositionMs = livePositionMs;
                    lastSyncEpochMs = now;
                    behindCount = 0;
                }
            }
            lastSeekSeq = seq;
            lastBackendPosMs = newPos;
            wasPlaying = isPlaying;
        } else {
            basePositionMs = 0;
            livePositionMs = 0;
            lastSeekSeq = -1;
            lastBackendPosMs = 0;
            wasPlaying = false;
            behindCount = 0;
        }
        recomputeSync();
    }

    function recomputeSync() {
        var list = lines;
        if (!list || list.length === 0 || !isSynced) {
            currentLineIndex = -1;
            lineProgress = 0.0;
            return;
        }

        var pos = effectivePositionMs;
        var lo = 0;
        var hi = list.length - 1;
        var idx = -1;

        while (lo <= hi) {
            var mid = (lo + hi) >> 1;
            if (list[mid].t <= pos) {
                idx = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }

        currentLineIndex = idx;
        if (idx < 0) {
            lineProgress = 0.0;
            return;
        }

        var line = list[idx];
        var words = line.words;
        if (words && words.length > 0) {
            var totalChars = 0;
            var doneChars = 0;
            for (var i = 0; i < words.length; i++) {
                var wLen = Math.max(1, (words[i].text || "").length);
                totalChars += wLen;
            }
            for (var j = 0; j < words.length; j++) {
                var w = words[j];
                var len = Math.max(1, (w.text || "").length);
                var wStart = w.t;
                var wDur = Math.max(20, w.d || 300);
                if (pos >= wStart + wDur) {
                    doneChars += len;
                } else if (pos > wStart) {
                    doneChars += len * ((pos - wStart) / wDur);
                    break;
                } else {
                    break;
                }
            }
            lineProgress = Math.max(0.0, Math.min(1.0, totalChars > 0 ? (doneChars / totalChars) : 0.0));
        } else {
            var dur = Math.max(400, line.d || 3000);
            lineProgress = Math.max(0.0, Math.min(1.0, (pos - line.t) / dur));
        }
    }

    function sendPost(path, payload, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", baseUrl() + path, true);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            if (callback)
                callback(xhr.status, xhr.responseText);
            if (path === "/control")
                fetchState();
        };
        xhr.send(JSON.stringify(payload || {}));
    }

    function pushConfig() {
        if (!daemonReady)
            return;
        sendPost("/config", {
            youtubeMode: Plasmoid.configuration.youtubeMode,
            preferredSubtitleLang: Plasmoid.configuration.preferredSubtitleLang,
            translationLang: Plasmoid.configuration.translationLang,
            enableLrclib: Plasmoid.configuration.enableLrclib,
            enableLocalFiles: Plasmoid.configuration.enableLocalFiles,
            enableEmbeddedTags: Plasmoid.configuration.enableEmbeddedTags,
            enableYouTubeCaptions: Plasmoid.configuration.enableYouTubeCaptions,
            enableYouTubeSearchFallback: Plasmoid.configuration.enableYouTubeSearchFallback,
            customLyricsDirs: Plasmoid.configuration.customLyricsDirs,
            playerPriority: Plasmoid.configuration.playerPriority,
            ignoredPlayers: Plasmoid.configuration.ignoredPlayers,
            globalOffsetMs: Plasmoid.configuration.globalOffsetMs,
            rememberPerTrackOffset: Plasmoid.configuration.rememberPerTrackOffset,
            effectRealAudioReactive: Plasmoid.configuration.effectRealAudioReactive
        });
    }

    function playPause() { sendPost("/control", { action: "play_pause" }); }
    function next() { sendPost("/control", { action: "next" }); }
    function previous() { sendPost("/control", { action: "previous" }); }
    function raisePlayer() { sendPost("/control", { action: "raise" }); }
    function selectPlayer(bus) { sendPost("/control", { action: "select_player", bus_name: bus }); }
    function seekToMs(ms) {
        var clamped = Math.max(0, Math.round(ms));
        basePositionMs = clamped;
        lastSyncEpochMs = Date.now();
        livePositionMs = clamped;
        lastBackendPosMs = clamped;
        behindCount = 0;
        recomputeSync();
        sendPost("/control", { action: "seek", position_ms: clamped });
    }
    function adjustOffset(deltaMs) { sendPost("/control", { action: "set_offset", delta_ms: deltaMs }); }
    function resetOffset() { sendPost("/control", { action: "set_offset", offset_ms: 0 }); }
    function setSourceMode(src) { sendPost("/control", { action: "set_source", source: src }); }
    function setSubtitleLang(lang) { sendPost("/control", { action: "set_lang", lang: lang }); }
    function loadLrcFile(path) { sendPost("/control", { action: "load_lrc_file", path: path }); }
    function refreshLyrics() { sendPost("/control", { action: "refresh" }); }
    function clearCache() { sendPost("/control", { action: "clear_cache" }); }
    function sampleBackground(grabPath, imageUrl, rx, ry, rw, rh, hasExplicitRect, panelMode, fallbackBgHex) {
        if (!daemonReady)
            return;
        sendPost("/sample_bg", {
            grab_path: grabPath || "",
            image_url: imageUrl || "",
            rx: rx,
            ry: ry,
            rw: rw,
            rh: rh,
            has_explicit_rect: Boolean(hasExplicitRect),
            panel_mode: Boolean(panelMode),
            fallback_bg: fallbackBgHex || ""
        }, function (status, respText) {
            if (status === 200) {
                try {
                    var parsed = JSON.parse(respText);
                    if (parsed && parsed.ok) {
                        ctrl.dynamicBgColors = parsed;
                    }
                } catch (e) {}
            }
        });
    }

    // Backend state poll timer
    Timer {
        id: pollTimer
        interval: {
            if (!ctrl.daemonReady)
                return 1500;
            if (ctrl.isPlaying && Plasmoid.configuration.effectRealAudioReactive)
                return 100;
            if (ctrl.isPlaying)
                return 400;
            return ctrl.hasPlayer ? 1000 : 1500;
        }
        repeat: true
        running: true
        onTriggered: ctrl.fetchState()
    }

    // 60fps smooth lyric & karaoke clock while playing
    Timer {
        id: syncTimer
        interval: 25
        repeat: true
        running: ctrl.isPlaying
        onTriggered: {
            var now = Date.now();
            var activeRate = ctrl.behindCount >= 2 ? 0.0 : ctrl.effectiveRate;
            var nextPos = ctrl.basePositionMs + (now - ctrl.lastSyncEpochMs) * activeRate;
            ctrl.livePositionMs = Math.max(ctrl.livePositionMs, nextPos);
            if (ctrl.durationMs > 0 && ctrl.livePositionMs > ctrl.durationMs) {
                ctrl.livePositionMs = ctrl.durationMs;
            }
            ctrl.pulsePhase += 0.14 * (Plasmoid.configuration.animationSpeed || 1.0);
            ctrl.recomputeSync();
        }
    }

    // React to Plasma configuration updates immediately
    Connections {
        target: Plasmoid.configuration
        function onYoutubeModeChanged() { ctrl.pushConfig(); }
        function onPreferredSubtitleLangChanged() { ctrl.pushConfig(); }
        function onTranslationLangChanged() { ctrl.pushConfig(); }
        function onEnableLrclibChanged() { ctrl.pushConfig(); }
        function onEnableLocalFilesChanged() { ctrl.pushConfig(); }
        function onEnableEmbeddedTagsChanged() { ctrl.pushConfig(); }
        function onEnableYouTubeCaptionsChanged() { ctrl.pushConfig(); }
        function onEnableYouTubeSearchFallbackChanged() { ctrl.pushConfig(); }
        function onCustomLyricsDirsChanged() { ctrl.pushConfig(); }
        function onPlayerPriorityChanged() { ctrl.pushConfig(); }
        function onIgnoredPlayersChanged() { ctrl.pushConfig(); }
        function onGlobalOffsetMsChanged() { ctrl.pushConfig(); }
        function onRememberPerTrackOffsetChanged() { ctrl.pushConfig(); }
        function onEffectRealAudioReactiveChanged() { ctrl.pushConfig(); }
    }

    Component.onCompleted: {
        launchDaemon();
        fetchState();
    }
}
