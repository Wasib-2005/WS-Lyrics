import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import "code/themes.js" as Themes
import "components"

PlasmoidItem {
    id: main

    readonly property bool onDesktop: Plasmoid.location === PlasmaCore.Types.Floating
    readonly property bool editMode: Plasmoid.containment ? (Plasmoid.containment.corona?.editMode ?? false) : false
    readonly property bool onlyLyricsMode: Boolean(Plasmoid.configuration.onlyLyricsMode)
    readonly property bool onlyLyricsDynamicColor: Boolean(Plasmoid.configuration.onlyLyricsDynamicColor)
    readonly property bool isDarkPlasma: Themes.luminance(Kirigami.Theme.backgroundColor.toString()) < 0.5

    readonly property var baseTheme: Themes.resolveTheme(
        Plasmoid.configuration.visualTheme || "adaptive_glass",
        isDarkPlasma,
        artColors.dominant.toString(),
        artColors.highlight.toString(),
        Plasmoid.configuration.customAccentColor || "#8B5CF6",
        Plasmoid.configuration.useCustomAccent,
        Plasmoid.configuration.cardOpacity || 0.78
    )

    readonly property var resolvedTheme: onlyLyricsMode
        ? Themes.resolveOnlyLyricsTheme(onlyLyricsDynamicColor, lyricsCtrl.dynamicBgColors, isDarkPlasma, baseTheme)
        : baseTheme

    function _readDynProp(obj, key) {
        return obj ? obj[key] : undefined;
    }

    readonly property var wallpaperObj: Plasmoid.containment ? Plasmoid.containment.wallpaperGraphicsObject : null
    readonly property var wallpaperConfig: _readDynProp(wallpaperObj, "configuration") || null
    readonly property real _sceneX: Kirigami.ScenePosition.x
    readonly property real _sceneY: Kirigami.ScenePosition.y
    property int _bgGrabSeq: 0
    property var _pendingBgSample: null

    function triggerBackgroundSample() {
        if (!onlyLyricsMode || !onlyLyricsDynamicColor || !lyricsCtrl.daemonReady)
            return;

        if (!onDesktop) {
            lyricsCtrl.sampleBackground("", "", 0, 0, 1, 1, false, true, Kirigami.Theme.backgroundColor.toString());
            return;
        }

        var wpRaw = main.wallpaperObj;
        var wp = wpRaw as Item;
        var rx = 0.0;
        var ry = 0.0;
        var rw = 0.35;
        var rh = 0.35;
        var hasRect = false;
        var imgUrl = "";
        var bgFallbackHex = Kirigami.Theme.backgroundColor.toString();

        var wpCfg = main.wallpaperConfig;
        if (wpCfg) {
            var wpPrev = _readDynProp(wpCfg, "PreviewImage");
            var wpImg = _readDynProp(wpCfg, "Image");
            var wpSlide = _readDynProp(wpCfg, "CurrentImage");
            if (wpPrev !== undefined && String(wpPrev || "") !== "" && String(wpPrev) !== "null") {
                imgUrl = String(wpPrev);
            } else if (wpImg !== undefined && String(wpImg || "") !== "") {
                imgUrl = String(wpImg);
            } else if (wpSlide !== undefined && String(wpSlide || "") !== "") {
                imgUrl = String(wpSlide);
            }
            var wpCol = _readDynProp(wpCfg, "Color");
            if (wpCol !== undefined && String(wpCol || "") !== "") {
                bgFallbackHex = String(wpCol);
            }
        }

        if (wp && wp.width > 0 && wp.height > 0) {
            var targetItem = main;
            var subX = 0;
            var subY = 0;
            var subW = main.width > 0 ? main.width : 300;
            var subH = main.height > 0 ? main.height : 300;

            var fr = main.fullRepresentationItem;
            var frItem = _readDynProp(fr, "sampleTargetItem") as Item;
            var frRect = _readDynProp(fr, "sampleSubRect");
            if (frItem && frRect && frRect.width > 8 && frRect.height > 8) {
                targetItem = frItem;
                subX = Math.max(0, frRect.x - 12);
                subY = Math.max(0, frRect.y - 12);
                subW = Math.max(48, frRect.width + 24);
                subH = Math.max(40, frRect.height + 24);
            }

            var pt = targetItem.mapToItem(wp, subX, subY);
            rx = Math.max(0, Math.min(0.95, pt.x / wp.width));
            ry = Math.max(0, Math.min(0.95, pt.y / wp.height));
            rw = Math.max(0.04, Math.min(1.0 - rx, subW / wp.width));
            rh = Math.max(0.04, Math.min(1.0 - ry, subH / wp.height));
            hasRect = true;

            if (lyricsCtrl.cacheDir && typeof wp.grabToImage === "function") {
                _bgGrabSeq += 1;
                var mySeq = _bgGrabSeq;
                var grabPath = lyricsCtrl.cacheDir + "/ws_lyrics_bg_" + Date.now() + ".png";
                var capRx = rx, capRy = ry, capRw = rw, capRh = rh, capImg = imgUrl, capFb = bgFallbackHex;
                _pendingBgSample = { img: capImg, rx: capRx, ry: capRy, rw: capRw, rh: capRh, fb: capFb };
                bgGrabTimeout.restart();
                var okGrab = wp.grabToImage(function (result) {
                    if (mySeq !== main._bgGrabSeq)
                        return;
                    bgGrabTimeout.stop();
                    main._pendingBgSample = null;
                    if (result && result.saveToFile(grabPath)) {
                        lyricsCtrl.sampleBackground(grabPath, capImg, capRx, capRy, capRw, capRh, true, false, capFb);
                    } else {
                        lyricsCtrl.sampleBackground("", capImg, capRx, capRy, capRw, capRh, true, false, capFb);
                    }
                }, Qt.size(192, 108));
                if (okGrab)
                    return;
                bgGrabTimeout.stop();
                _pendingBgSample = null;
            }
        }

        lyricsCtrl.sampleBackground("", imgUrl, rx, ry, rw, rh, hasRect, false, bgFallbackHex);
    }

    on_SceneXChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    on_SceneYChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onXChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onYChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onWidthChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onHeightChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onOnDesktopChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onWallpaperObjChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onWallpaperConfigChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onEditModeChanged: if (!editMode && onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onOnlyLyricsModeChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()
    onOnlyLyricsDynamicColorChanged: if (onlyLyricsMode && onlyLyricsDynamicColor) bgSampleDebounce.restart()

    Timer {
        id: bgSampleDebounce
        interval: 180
        repeat: false
        onTriggered: main.triggerBackgroundSample()
    }

    Timer {
        id: bgGrabTimeout
        interval: 450
        repeat: false
        onTriggered: {
            if (main._pendingBgSample) {
                var p = main._pendingBgSample;
                main._pendingBgSample = null;
                lyricsCtrl.sampleBackground("", p.img, p.rx, p.ry, p.rw, p.rh, true, false, p.fb);
            }
        }
    }

    Timer {
        interval: 4000
        repeat: true
        running: main.onlyLyricsMode && main.onlyLyricsDynamicColor && lyricsCtrl.daemonReady
        onTriggered: main.triggerBackgroundSample()
    }

    Connections {
        target: main.wallpaperConfig
        ignoreUnknownSignals: true
        function onValueChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
        function onImageChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
        function onPreviewImageChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
        function onCurrentImageChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
        function onColorChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
        function onSlidePathsChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
    }

    Connections {
        target: Plasmoid.configuration
        ignoreUnknownSignals: true
        function onVerticalAlignmentChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) bgSampleDebounce.restart();
        }
        function onTextAlignmentChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) bgSampleDebounce.restart();
        }
        function onDisplayModeChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) bgSampleDebounce.restart();
        }
        function onClockFormatChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) bgSampleDebounce.restart();
        }
        function onOnlyLyricsShowClockWhenIdleChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) bgSampleDebounce.restart();
        }
        function onOnlyLyricsShowClockOnPauseChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) bgSampleDebounce.restart();
        }
    }

    Connections {
        target: main.fullRepresentationItem
        ignoreUnknownSignals: true
        function onShowingClockChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) bgSampleDebounce.restart();
        }
    }

    Connections {
        target: Kirigami.Theme
        function onBackgroundColorChanged() {
            if (main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
    }

    Plasmoid.backgroundHints: {
        if (editMode)
            return PlasmaCore.Types.StandardBackground;
        if (onlyLyricsMode)
            return PlasmaCore.Types.NoBackground;
        var bgMode = Plasmoid.configuration.desktopWidgetBg || "transparent";
        if (bgMode === "standard")
            return PlasmaCore.Types.StandardBackground;
        if (bgMode === "shadow")
            return PlasmaCore.Types.ShadowBackground;
        return PlasmaCore.Types.NoBackground;
    }

    Plasmoid.status: {
        if (!onDesktop && Plasmoid.configuration.panelHideWhenIdle && !lyricsCtrl.hasPlayer && !main.expanded && !editMode) {
            if (!(onlyLyricsMode && Plasmoid.configuration.onlyLyricsShowClockWhenIdle)) {
                return PlasmaCore.Types.HiddenStatus;
            }
        }
        return PlasmaCore.Types.ActiveStatus;
    }

    toolTipMainText: lyricsCtrl.hasPlayer
        ? (lyricsCtrl.trackTitle || "ws-lyrics")
        : "ws-lyrics"
    toolTipSubText: lyricsCtrl.hasPlayer
        ? ((lyricsCtrl.trackArtist ? lyricsCtrl.trackArtist + " · " : "") + (lyricsCtrl.sourceLabel || lyricsCtrl.playerIdentity))
        : i18n("Live synced lyrics & YouTube subtitles")

    preferredRepresentation: onDesktop ? fullRepresentation : compactRepresentation

    readonly property string autoSizeMode: Plasmoid.configuration.autoSizeMode || "manual"
    readonly property bool desktopAutoW: onDesktop && (autoSizeMode === "width" || autoSizeMode === "both")
    readonly property bool desktopAutoH: onDesktop && (autoSizeMode === "height" || autoSizeMode === "both")

    Layout.minimumWidth: desktopAutoW && fullRepresentationItem ? fullRepresentationItem.Layout.minimumWidth : (onDesktop ? 100 : -1)
    Layout.preferredWidth: desktopAutoW && fullRepresentationItem ? fullRepresentationItem.Layout.preferredWidth : -1
    Layout.maximumWidth: desktopAutoW && fullRepresentationItem ? fullRepresentationItem.Layout.maximumWidth : Infinity
    Layout.minimumHeight: desktopAutoH && fullRepresentationItem ? fullRepresentationItem.Layout.minimumHeight : (onDesktop ? 44 : -1)
    Layout.preferredHeight: desktopAutoH && fullRepresentationItem ? fullRepresentationItem.Layout.preferredHeight : -1
    Layout.maximumHeight: desktopAutoH && fullRepresentationItem ? fullRepresentationItem.Layout.maximumHeight : Infinity

    Kirigami.ImageColors {
        id: artColors
        source: lyricsCtrl.artUrl !== "" ? lyricsCtrl.artUrl : ""
    }

    LyricsController {
        id: lyricsCtrl
        onDaemonReadyChanged: {
            if (daemonReady && main.onlyLyricsMode && main.onlyLyricsDynamicColor) {
                bgSampleDebounce.restart();
            }
        }
    }

    compactRepresentation: CompactRepresentation {
        controller: lyricsCtrl
        themeColors: main.resolvedTheme
        isExpanded: main.expanded
        onToggleExpanded: main.expanded = !main.expanded
    }

    fullRepresentation: FullRepresentation {
        controller: lyricsCtrl
        themeColors: main.resolvedTheme
        isPopup: !main.onDesktop
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: main.onlyLyricsMode ? i18n("Exit Only Lyrics Mode") : i18n("Only Lyrics Mode (No BG / No UI)")
            icon.name: "format-text-color"
            checkable: true
            checked: main.onlyLyricsMode
            onTriggered: Plasmoid.configuration.onlyLyricsMode = !Plasmoid.configuration.onlyLyricsMode
        },
        PlasmaCore.Action {
            text: lyricsCtrl.isPlaying ? i18n("Pause") : i18n("Play")
            icon.name: lyricsCtrl.isPlaying ? "media-playback-pause" : "media-playback-start"
            enabled: lyricsCtrl.canControl
            onTriggered: lyricsCtrl.playPause()
        },
        PlasmaCore.Action {
            text: i18n("Refresh Lyrics / Subtitles")
            icon.name: "view-refresh"
            enabled: lyricsCtrl.hasPlayer
            onTriggered: lyricsCtrl.refreshLyrics()
        },
        PlasmaCore.Action {
            text: i18n("Reset Sync Offset")
            icon.name: "edit-undo"
            enabled: lyricsCtrl.totalOffsetMs !== 0
            onTriggered: lyricsCtrl.resetOffset()
        }
    ]
}
