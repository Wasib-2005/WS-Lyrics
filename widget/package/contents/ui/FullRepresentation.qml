import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import "code/themes.js" as Themes
import "components"

Item {
    id: fullRoot

    required property var controller
    required property var themeColors
    property bool isPopup: false

    property bool quickDrawerOpen: false
    property bool userScrolledAway: false
    property int textAlignEnum: {
        var al = Plasmoid.configuration.textAlignment || "center";
        if (al === "left")
            return Text.AlignLeft;
        if (al === "right")
            return Text.AlignRight;
        return Text.AlignHCenter;
    }

    readonly property string displayMode: Plasmoid.configuration.displayMode || "multiline"
    readonly property bool onlyLyrics: Boolean(Plasmoid.configuration.onlyLyricsMode)
    readonly property bool hasLyricsData: controller.hasPlayer && controller.lines && controller.lines.length > 0 && controller.lyricsStatus !== "not_found" && controller.lyricsStatus !== "idle"
    readonly property bool pausedClockTrigger: Boolean(Plasmoid.configuration.onlyLyricsShowClockOnPause) && !controller.isPlaying
    readonly property bool hasDisplayableLyrics: hasLyricsData && !(onlyLyrics && pausedClockTrigger)
    readonly property bool showingClock: onlyLyrics && Boolean(Plasmoid.configuration.onlyLyricsShowClockWhenIdle) && !hasDisplayableLyrics
    readonly property bool isMinimalUnboxed: !themeColors.hasCardBg || onlyLyrics
    readonly property bool showChrome: !onlyLyrics && (!isMinimalUnboxed || rootHover.hovered || quickDrawerOpen)
    readonly property string vAlign: Plasmoid.configuration.verticalAlignment || "middle"
    readonly property string autoMode: Plasmoid.configuration.autoSizeMode || "manual"
    readonly property bool autoWidthActive: !isPopup && (autoMode === "width" || autoMode === "both")
    readonly property bool autoHeightActive: !isPopup && (autoMode === "height" || autoMode === "both")
    readonly property int stageFontSize: Plasmoid.configuration.fontSize || 18

    readonly property Item sampleTargetItem: showingClock ? desktopClock : stage
    readonly property rect sampleSubRect: {
        if (showingClock && desktopClock.contentBounds.width > 4 && desktopClock.contentBounds.height > 4) {
            return desktopClock.contentBounds;
        }
        var sw = stage.width > 0 ? stage.width : fullRoot.width;
        var sh = stage.height > 0 ? stage.height : fullRoot.height;
        if (displayMode !== "multiline" && sh > 160) {
            var bandH = Math.min(sh, Math.max(80, Math.round(sh * 0.34)));
            var bandY = vAlign === "top" ? 0 : (vAlign === "bottom" ? Math.max(0, sh - bandH) : Math.round((sh - bandH) / 2));
            return Qt.rect(0, bandY, sw, bandH);
        }
        return Qt.rect(0, 0, sw, sh);
    }

    readonly property string activeMeasureMainText: {
        if (!hasDisplayableLyrics)
            return "";
        if (controller.isSynced && controller.currentLineIndex >= 0 && controller.currentLineIndex < controller.lines.length) {
            return controller.lines[controller.currentLineIndex].text || "♪";
        }
        if (controller.lines.length > 0)
            return controller.lines[0].text || "♪";
        return controller.trackTitle ? ("♪ " + controller.trackTitle) : "♪";
    }
    readonly property string activeMeasureTransText: {
        if (!hasDisplayableLyrics || !Plasmoid.configuration.showTranslationLine)
            return "";
        if (controller.isSynced && controller.currentLineIndex >= 0 && controller.currentLineIndex < controller.lines.length) {
            return controller.lines[controller.currentLineIndex].translation || "";
        }
        return "";
    }
    readonly property string activeMeasureNextText: {
        if (!hasDisplayableLyrics || displayMode !== "dualline")
            return "";
        var idx = controller.currentLineIndex;
        if (idx >= 0 && idx + 1 < controller.lines.length)
            return controller.lines[idx + 1].text || "";
        if (idx < 0 && controller.lines.length > 0)
            return controller.lines[0].text || "";
        return "";
    }

    readonly property int maxAutoW: Math.max(180, Plasmoid.configuration.maxAutoWidth || 680)
    readonly property int maxAutoH: Math.max(100, Plasmoid.configuration.maxAutoHeight || 520)
    readonly property int contentPad: onlyLyrics ? 34 : 50
    readonly property bool textOutlineOn: Boolean(Plasmoid.configuration.effectTextOutline)
    readonly property color textOutlineCol: Themes.autoOutlineColor(themeColors.textActive, Plasmoid.configuration.effectTextOutlineColor)
    readonly property int textOutlineW: Math.max(1, Math.min(4, Number(Plasmoid.configuration.effectTextOutlineWidth || 2)))

    readonly property real desiredAutoW: {
        if (onlyLyrics && !hasDisplayableLyrics && Plasmoid.configuration.onlyLyricsShowClockWhenIdle) {
            return Math.min(maxAutoW, Math.max(100, Math.ceil(desktopClock.implicitWidth) + contentPad));
        }
        if (!hasDisplayableLyrics && !onlyLyrics) {
            return 420;
        }
        var mainW = Math.max(unwrappedMain.advanceWidth, unwrappedMain.boundingRect.width);
        var subW = Math.max(unwrappedSub.advanceWidth, unwrappedSub.boundingRect.width);
        var nextW = Math.max(unwrappedNext.advanceWidth, unwrappedNext.boundingRect.width);
        var txtW = Math.max(mainW, subW, nextW);
        if (displayMode === "singleline" || displayMode === "dualline") {
            return Math.min(maxAutoW, Math.max(140, Math.ceil(txtW * 1.10) + contentPad));
        }
        return Math.min(maxAutoW, Math.max(240, Math.ceil(txtW * 1.10) + contentPad));
    }

    readonly property real desiredAutoH: {
        var chromeH = (onlyLyrics ? 16 : 34)
            + (headerBar.visible ? (headerBar.implicitHeight + 10) : 0)
            + (quickDrawer.visible ? (quickDrawer.implicitHeight + 10) : 0)
            + (footerBar.visible ? (footerBar.implicitHeight + 10) : 0);
        if (onlyLyrics && !hasDisplayableLyrics && Plasmoid.configuration.onlyLyricsShowClockWhenIdle) {
            return Math.min(maxAutoH, Math.max(44, Math.ceil(desktopClock.implicitHeight) + (onlyLyrics ? 20 : 34)));
        }
        if (!hasDisplayableLyrics && !onlyLyrics) {
            return 340;
        }
        var scaleMul = Plasmoid.configuration.effectSmoothFocus ? 1.08 : 1.02;
        if (displayMode === "singleline") {
            var transH = activeMeasureTransText.length > 0 ? (wrappedTrans.implicitHeight + 6) : 0;
            return Math.min(maxAutoH, Math.max(48, Math.ceil(wrappedMain.implicitHeight * scaleMul + transH) + chromeH));
        }
        if (displayMode === "dualline") {
            var transH2 = activeMeasureTransText.length > 0 ? (wrappedTrans.implicitHeight + 6) : 0;
            var nextH = activeMeasureNextText.length > 0 ? (wrappedNext.implicitHeight + 14) : 0;
            return Math.min(maxAutoH, Math.max(68, Math.ceil(wrappedMain.implicitHeight * scaleMul + transH2 + nextH) + chromeH));
        }
        var perLine = Math.round(stageFontSize * 1.55 + (Plasmoid.configuration.lineSpacing || 14));
        return Math.min(maxAutoH, Math.max(140, perLine * 5 + chromeH));
    }

    property real smoothAutoW: desiredAutoW
    property real smoothAutoH: desiredAutoH
    Behavior on smoothAutoW { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on smoothAutoH { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    implicitWidth: isPopup ? 430 : (autoWidthActive ? smoothAutoW : 460)
    implicitHeight: isPopup ? 520 : (autoHeightActive ? smoothAutoH : 540)
    Layout.minimumWidth: autoWidthActive ? smoothAutoW : 100
    Layout.minimumHeight: autoHeightActive ? smoothAutoH : 44
    Layout.maximumWidth: autoWidthActive ? smoothAutoW : Infinity
    Layout.maximumHeight: autoHeightActive ? smoothAutoH : Infinity
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    TextMetrics {
        id: unwrappedMain
        font.family: Plasmoid.configuration.fontFamily
        font.pixelSize: fullRoot.stageFontSize
        font.weight: Plasmoid.configuration.fontWeight || Font.Bold
        text: fullRoot.activeMeasureMainText
    }
    TextMetrics {
        id: unwrappedSub
        font.family: Plasmoid.configuration.fontFamily
        font.pixelSize: Math.max(11, Math.round(fullRoot.stageFontSize * 0.72))
        text: fullRoot.activeMeasureTransText
    }
    TextMetrics {
        id: unwrappedNext
        font.family: Plasmoid.configuration.fontFamily
        font.pixelSize: Math.max(12, Math.round(fullRoot.stageFontSize * 0.9))
        text: fullRoot.activeMeasureNextText
    }
    Text {
        id: wrappedMain
        visible: false
        width: {
            var frameW = fullRoot.autoWidthActive
                ? (fullRoot.width > 0 ? Math.min(fullRoot.width, fullRoot.desiredAutoW) : fullRoot.desiredAutoW)
                : (fullRoot.width > 0 ? fullRoot.width : 460);
            var colW = Math.max(80, frameW - (fullRoot.onlyLyrics ? 12 : 28));
            var inset = Plasmoid.configuration.effectSmoothFocus ? Math.max(6, Math.ceil(colW * 0.035)) : 2;
            return Math.max(60, colW - inset * 2);
        }
        wrapMode: Text.WordWrap
        topPadding: 2
        bottomPadding: 2
        font.family: Plasmoid.configuration.fontFamily
        font.pixelSize: fullRoot.stageFontSize
        font.weight: Plasmoid.configuration.fontWeight || Font.Bold
        text: fullRoot.activeMeasureMainText
    }
    Text {
        id: wrappedTrans
        visible: false
        width: wrappedMain.width
        wrapMode: Text.WordWrap
        font.family: Plasmoid.configuration.fontFamily
        font.pixelSize: Math.max(11, Math.round(fullRoot.stageFontSize * 0.72))
        text: fullRoot.activeMeasureTransText
    }
    Text {
        id: wrappedNext
        visible: false
        width: wrappedMain.width
        wrapMode: Text.WordWrap
        font.family: Plasmoid.configuration.fontFamily
        font.pixelSize: Math.max(12, Math.round(fullRoot.stageFontSize * 0.9))
        text: fullRoot.activeMeasureNextText
    }

    function scrollToCurrentLine(immediate) {
        if (!controller.isSynced || controller.currentLineIndex < 0 || displayMode !== "multiline")
            return;
        if (userScrolledAway && !immediate)
            return;

        lyricsList.forceLayout();
        var item = lyricsList.itemAtIndex(controller.currentLineIndex);
        var targetY = lyricsList.contentY;
        if (item) {
            if (fullRoot.vAlign === "top") {
                targetY = item.y - 6;
            } else if (fullRoot.vAlign === "bottom") {
                targetY = item.y + item.height - lyricsList.height + 6;
            } else {
                targetY = item.y + (item.height / 2) - (lyricsList.height / 2);
            }
        } else {
            var posMode = fullRoot.vAlign === "top" ? ListView.Beginning : (fullRoot.vAlign === "bottom" ? ListView.End : ListView.Center);
            lyricsList.positionViewAtIndex(controller.currentLineIndex, posMode);
            return;
        }
        var minY = -lyricsList.topMargin;
        var maxY = Math.max(minY, lyricsList.contentHeight + lyricsList.bottomMargin - lyricsList.height);
        targetY = Math.max(minY, Math.min(maxY, targetY));

        if (immediate) {
            scrollAnim.stop();
            lyricsList.contentY = targetY;
        } else {
            scrollAnim.stop();
            scrollAnim.to = targetY;
            scrollAnim.start();
        }
    }

    Connections {
        target: controller
        function onCurrentLineIndexChanged() {
            fullRoot.scrollToCurrentLine(false);
        }
        function onTrackKeyChanged() {
            fullRoot.userScrolledAway = false;
            Qt.callLater(function () { fullRoot.scrollToCurrentLine(true); });
        }
    }

    HoverHandler {
        id: rootHover
    }

    Timer {
        id: resyncReturnTimer
        interval: 4500
        repeat: false
        onTriggered: {
            fullRoot.userScrolledAway = false;
            fullRoot.scrollToCurrentLine(false);
        }
    }

    NumberAnimation {
        id: scrollAnim
        target: lyricsList
        property: "contentY"
        duration: Math.max(140, Math.round(380 / Math.max(0.4, Plasmoid.configuration.animationSpeed || 1.0)))
        easing.type: Easing.OutCubic
    }

    // Inner visual frame respects Auto Width / Auto Height even inside a larger user-resized desktop container
    Item {
        id: visualFrame
        width: fullRoot.autoWidthActive
            ? (fullRoot.width > 0 ? Math.min(fullRoot.width, fullRoot.smoothAutoW) : fullRoot.smoothAutoW)
            : fullRoot.width
        height: fullRoot.autoHeightActive
            ? (fullRoot.height > 0 ? Math.min(fullRoot.height, fullRoot.smoothAutoH) : fullRoot.smoothAutoH)
            : fullRoot.height
        x: {
            var al = Plasmoid.configuration.textAlignment || "center";
            if (al === "left")
                return 0;
            if (al === "right")
                return Math.max(0, fullRoot.width - width);
            return Math.max(0, (fullRoot.width - width) / 2);
        }
        y: {
            if (fullRoot.vAlign === "top")
                return 0;
            if (fullRoot.vAlign === "bottom")
                return Math.max(0, fullRoot.height - height);
            return Math.max(0, (fullRoot.height - height) / 2);
        }

        // Background + Frosted Glass + Ambient Glow + Particles
        AmbientEffectsLayer {
            anchors.fill: parent
            visible: !fullRoot.onlyLyrics
            artUrl: controller.artUrl
            hasCardBg: themeColors.hasCardBg
            useArtBackdrop: themeColors.useArtBackdrop
            cardBg: themeColors.cardBg
            cardBorder: themeColors.cardBorder
            accentColor: themeColors.accent
            secondaryColor: themeColors.accentSecondary
            borderGlow: themeColors.borderGlow
            cornerRadius: Plasmoid.configuration.cornerRadius || 18
            frostedBlur: Plasmoid.configuration.effectFrostedBlur
            ambientGlow: Plasmoid.configuration.effectAmbientGlow
            reactivePulse: Plasmoid.configuration.effectReactivePulse
            floatingParticles: Plasmoid.configuration.effectFloatingParticles
            glowIntensity: Plasmoid.configuration.effectGlowIntensity
            pulseEnergy: controller.pulseEnergy
            animationSpeed: Plasmoid.configuration.animationSpeed
            playing: controller.isPlaying
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: fullRoot.onlyLyrics ? 6 : 14
            spacing: 10

        // --- TOP HEADER: Art, Track, Player Switcher, Source & Tools ---
        RowLayout {
            id: headerBar
            visible: !fullRoot.onlyLyrics && Plasmoid.configuration.showHeaderInfo
            Layout.fillWidth: true
            spacing: 10
            opacity: fullRoot.showChrome ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            // Album Art / Video Thumbnail
            Rectangle {
                visible: Plasmoid.configuration.showAlbumArt
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                radius: 10
                color: themeColors.pillBg
                border.width: 1
                border.color: themeColors.cardBorder
                clip: true

                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: 10
                    color: "#FFFFFF"
                    antialiasing: true
                    layer.enabled: true
                    visible: false
                }

                Image {
                    id: headerArtImg
                    anchors.fill: parent
                    source: controller.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: false
                }

                MultiEffect {
                    anchors.fill: parent
                    source: headerArtImg
                    maskEnabled: true
                    maskSource: artMask
                    autoPaddingEnabled: false
                    visible: controller.artUrl !== "" && headerArtImg.status === Image.Ready
                }

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    visible: controller.artUrl === ""
                    source: controller.isYouTube ? "video-x-generic" : "media-optical"
                    color: themeColors.accent
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: controller.raisePlayer()
                }
            }

            // Title + Artist + Player selector
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: controller.hasPlayer
                            ? (controller.trackTitle || i18n("Nothing playing"))
                            : i18n("ws-lyrics Ready")
                        font.pixelSize: 14
                        font.bold: true
                        elide: Text.ElideRight
                        color: themeColors.textActive
                    }

                    MiniEqualizer {
                        visible: Plasmoid.configuration.effectMiniEqualizer && controller.isPlaying
                        playing: controller.isPlaying
                        barCount: 4
                        barColor: themeColors.accent
                        secondaryColor: themeColors.accentSecondary
                        audioBars: controller.audioBars
                        realAudio: Plasmoid.configuration.effectRealAudioReactive
                        speed: Plasmoid.configuration.animationSpeed
                        implicitHeight: 14
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: controller.hasPlayer
                            ? (controller.trackArtist || controller.playerIdentity)
                            : i18n("Play music on Spotify, YouTube, VLC, Namida, Elisa...")
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        color: themeColors.textSub
                    }

                    // Player Switcher Pill
                    Rectangle {
                        visible: controller.players && controller.players.length > 0
                        implicitWidth: playerRow.implicitWidth + 12
                        implicitHeight: 20
                        radius: 10
                        color: themeColors.pillBg
                        border.width: 1
                        border.color: themeColors.cardBorder

                        RowLayout {
                            id: playerRow
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: controller.playerIdentity || "Player"
                                font.pixelSize: 10
                                font.bold: true
                                color: themeColors.textActive
                            }
                            Text {
                                visible: controller.players.length > 1
                                text: "▾"
                                font.pixelSize: 10
                                color: themeColors.accent
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: playerMenu.popup()
                        }

                        QQC2.Menu {
                            id: playerMenu
                            Repeater {
                                model: controller.players
                                delegate: QQC2.MenuItem {
                                    required property var modelData
                                    text: (modelData.is_selected ? "● " : "○ ")
                                        + (modelData.identity || modelData.bus_name)
                                        + (modelData.playback_status === "Playing" ? " ▶" : "")
                                    onTriggered: controller.selectPlayer(modelData.bus_name)
                                }
                            }
                        }
                    }
                }
            }

            // Action Buttons (Mode, Theme Drawer, More)
            RowLayout {
                spacing: 4

                // Source Switcher / Badge (Lyrics vs YouTube CC)
                Rectangle {
                    visible: Plasmoid.configuration.showSourceBadge && controller.hasPlayer && (controller.sourceLabel !== "" || controller.isYouTube)
                    implicitWidth: srcLabelRow.implicitWidth + 12
                    implicitHeight: 24
                    radius: 12
                    color: Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.22)
                    border.width: 1
                    border.color: Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.5)

                    RowLayout {
                        id: srcLabelRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: {
                                if (controller.sourceName === "youtube_cc")
                                    return "CC" + (controller.activeLang ? (" · " + controller.activeLang) : "");
                                if (controller.sourceLabel)
                                    return controller.sourceLabel.split(" ")[0];
                                return controller.isYouTube ? "YT" : "Lyrics";
                            }
                            font.pixelSize: 10
                            font.bold: true
                            color: themeColors.accent
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sourceMenu.popup()
                    }

                    QQC2.Menu {
                        id: sourceMenu
                        QQC2.MenuItem {
                            text: i18n("Auto (Smart Mode)")
                            checkable: true
                            checked: controller.sourceOverride === ""
                            onTriggered: controller.setSourceMode("")
                        }
                        QQC2.MenuItem {
                            text: i18n("Song Lyrics (LRCLIB / Local)")
                            checkable: true
                            checked: controller.sourceOverride === "lyrics"
                            onTriggered: controller.setSourceMode("lyrics")
                        }
                        QQC2.MenuItem {
                            text: i18n("YouTube Subtitles / CC")
                            enabled: controller.isYouTube
                            checkable: true
                            checked: controller.sourceOverride === "subtitles"
                            onTriggered: controller.setSourceMode("subtitles")
                        }
                        QQC2.MenuSeparator { visible: controller.availableLangs.length > 0 }
                        Repeater {
                            model: controller.availableLangs
                            delegate: QQC2.MenuItem {
                                required property var modelData
                                text: "CC: " + modelData.label + (modelData.asr ? " (auto)" : "")
                                checkable: true
                                checked: controller.activeLang === modelData.code
                                onTriggered: controller.setSubtitleLang(modelData.code)
                            }
                        }
                        QQC2.MenuSeparator {}
                        QQC2.MenuItem {
                            text: i18n("Load Local .lrc / .srt / .vtt...")
                            onTriggered: lrcFileDialog.open()
                        }
                        QQC2.MenuItem {
                            text: i18n("Refresh Lyrics / Subtitles")
                            onTriggered: controller.refreshLyrics()
                        }
                    }
                }

                // Quick Layout Mode Cycle Button
                QQC2.ToolButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    icon.name: displayMode === "multiline"
                        ? "view-list-text"
                        : (displayMode === "dualline" ? "view-split-top-bottom" : "format-text-bold")
                    icon.color: themeColors.textActive
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: i18n("Switch View: Multi-line / Dual-line / Single-line")
                    onClicked: {
                        var order = ["multiline", "dualline", "singleline"];
                        var nextIdx = (order.indexOf(displayMode) + 1) % order.length;
                        Plasmoid.configuration.displayMode = order[nextIdx];
                    }
                }

                // Quick Style & Effects Drawer Toggle
                QQC2.ToolButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    icon.name: "preferences-desktop-color"
                    icon.color: fullRoot.quickDrawerOpen ? themeColors.accent : themeColors.textActive
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: i18n("Themes & Effects")
                    onClicked: fullRoot.quickDrawerOpen = !fullRoot.quickDrawerOpen
                }
            }
        }

        // --- QUICK THEMES & EFFECTS DRAWER ---
        Rectangle {
            id: quickDrawer
            visible: !fullRoot.onlyLyrics && fullRoot.quickDrawerOpen
            Layout.fillWidth: true
            implicitHeight: drawerCol.implicitHeight + 16
            radius: 12
            color: Qt.rgba(0.05, 0.06, 0.10, 0.86)
            border.width: 1
            border.color: themeColors.cardBorder

            ColumnLayout {
                id: drawerCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: i18n("Visual Style")
                        font.pixelSize: 11
                        font.bold: true
                        color: themeColors.textActive
                    }
                    Rectangle {
                        implicitWidth: onlyBtnTxt.implicitWidth + 12
                        implicitHeight: 20
                        radius: 8
                        color: fullRoot.onlyLyrics ? themeColors.accent : Qt.rgba(1, 1, 1, 0.10)
                        border.width: 1
                        border.color: themeColors.accent
                        Text {
                            id: onlyBtnTxt
                            anchors.centerIn: parent
                            text: i18n("Only Lyrics")
                            font.pixelSize: 10
                            font.bold: true
                            color: "#FFFFFF"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                fullRoot.quickDrawerOpen = false;
                                Plasmoid.configuration.onlyLyricsMode = true;
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: i18n("Mode:")
                        font.pixelSize: 10
                        color: themeColors.textSub
                    }
                    Repeater {
                        model: [
                            { id: "multiline", label: "Multi" },
                            { id: "dualline", label: "Dual" },
                            { id: "singleline", label: "Single" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: Plasmoid.configuration.displayMode === modelData.id
                            implicitWidth: modeTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: 8
                            color: active ? themeColors.accent : Qt.rgba(1, 1, 1, 0.09)
                            Text {
                                id: modeTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 10
                                font.bold: active
                                color: "#FFFFFF"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Plasmoid.configuration.displayMode = modelData.id
                            }
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: Themes.THEME_LIST
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool selected: Plasmoid.configuration.visualTheme === modelData.id
                            implicitWidth: thmTxt.implicitWidth + 14
                            implicitHeight: 22
                            radius: 9
                            color: selected ? themeColors.accent : Qt.rgba(1, 1, 1, 0.08)
                            border.width: 1
                            border.color: selected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.14)
                            Text {
                                id: thmTxt
                                anchors.centerIn: parent
                                text: modelData.name
                                font.pixelSize: 10
                                font.bold: selected
                                color: "#FFFFFF"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Plasmoid.configuration.visualTheme = modelData.id
                            }
                        }
                    }
                }

                Text {
                    text: i18n("Effects (toggle any combination)")
                    font.pixelSize: 11
                    font.bold: true
                    color: themeColors.textActive
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [
                            { key: "effectKaraokeSweep", label: "Karaoke Sweep" },
                            { key: "effectSmoothFocus", label: "Smooth Focus" },
                            { key: "effectAmbientGlow", label: "Ambient Glow" },
                            { key: "effectFrostedBlur", label: "Frosted Blur" },
                            { key: "effectReactivePulse", label: "Reactive Pulse" },
                            { key: "effectRealAudioReactive", label: "CAVA Audio" },
                            { key: "effectFloatingParticles", label: "Particles" },
                            { key: "effectNeonGlow", label: "Neon Glow" },
                            { key: "effectTextOutline", label: "Text Outline" },
                            { key: "effectInactiveBlur", label: "Dim Blur" },
                            { key: "effectMiniEqualizer", label: "Equalizer" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool enabledVal: Boolean(Plasmoid.configuration[modelData.key])
                            implicitWidth: fxTxt.implicitWidth + 14
                            implicitHeight: 22
                            radius: 9
                            color: enabledVal ? Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.35) : Qt.rgba(1, 1, 1, 0.07)
                            border.width: 1
                            border.color: enabledVal ? themeColors.accent : Qt.rgba(1, 1, 1, 0.14)
                            Text {
                                id: fxTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 10
                                font.bold: enabledVal
                                color: "#FFFFFF"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Plasmoid.configuration[modelData.key] = !enabledVal
                            }
                        }
                    }
                }

                // Quick Alignment, Font Size & Auto-Size Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: i18n("Align:")
                        font.pixelSize: 10
                        color: themeColors.textSub
                    }
                    Repeater {
                        model: [
                            { id: "left", label: "Left" },
                            { id: "center", label: "Middle" },
                            { id: "right", label: "Right" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: (Plasmoid.configuration.textAlignment || "center") === modelData.id
                            implicitWidth: alTxt.implicitWidth + 10
                            implicitHeight: 20
                            radius: 7
                            color: active ? themeColors.accent : Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: alTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 10
                                font.bold: active
                                color: "#FFFFFF"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Plasmoid.configuration.textAlignment = modelData.id
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: i18n("Size:")
                        font.pixelSize: 10
                        color: themeColors.textSub
                    }
                    Rectangle {
                        implicitWidth: 20
                        implicitHeight: 20
                        radius: 6
                        color: Qt.rgba(1, 1, 1, 0.1)
                        Text { anchors.centerIn: parent; text: "-"; color: "#FFFFFF"; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Plasmoid.configuration.fontSize = Math.max(10, (Plasmoid.configuration.fontSize || 18) - 2)
                        }
                    }
                    Text {
                        text: (Plasmoid.configuration.fontSize || 18) + "px"
                        font.pixelSize: 10
                        font.bold: true
                        color: "#FFFFFF"
                    }
                    Rectangle {
                        implicitWidth: 20
                        implicitHeight: 20
                        radius: 6
                        color: Qt.rgba(1, 1, 1, 0.1)
                        Text { anchors.centerIn: parent; text: "+"; color: "#FFFFFF"; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Plasmoid.configuration.fontSize = Math.min(72, (Plasmoid.configuration.fontSize || 18) + 2)
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: i18n("Auto Size:")
                        font.pixelSize: 10
                        color: themeColors.textSub
                    }
                    Repeater {
                        model: [
                            { id: "manual", label: "Manual" },
                            { id: "width", label: "Auto Width" },
                            { id: "height", label: "Auto Height" },
                            { id: "both", label: "Both" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: (Plasmoid.configuration.autoSizeMode || "manual") === modelData.id
                            implicitWidth: asTxt.implicitWidth + 10
                            implicitHeight: 20
                            radius: 7
                            color: active ? themeColors.accent : Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: asTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 10
                                font.bold: active
                                color: "#FFFFFF"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Plasmoid.configuration.autoSizeMode = modelData.id
                            }
                        }
                    }
                }
            }
        }

        // --- MAIN LYRICS & SUBTITLES STAGE ---
        Item {
            id: stage
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: fullRoot.displayMode === "multiline" || !controller.isSynced

            // Clock fallback in Only Lyrics mode when no lyrics are showing
            ClockOverlay {
                id: desktopClock
                anchors.fill: parent
                visible: fullRoot.showingClock
                formatString: Plasmoid.configuration.clockFormat || "hh:mm am/pm\nddd, MMM dd"
                baseFontSize: Plasmoid.configuration.clockBaseFontSize || 32
                fontFamily: Plasmoid.configuration.fontFamily
                fontWeight: Plasmoid.configuration.fontWeight || Font.Bold
                textColor: themeColors.textActive
                secondaryColor: themeColors.textSub
                shadowColor: themeColors.shadowColor
                alignment: Plasmoid.configuration.textAlignment || "center"
                verticalAlignment: fullRoot.vAlign
                neonGlow: Plasmoid.configuration.effectNeonGlow
                accentColor: themeColors.accent
                glowIntensity: Plasmoid.configuration.effectGlowIntensity
                outlineEnabled: fullRoot.textOutlineOn
                outlineColor: fullRoot.textOutlineCol
                outlineWidth: fullRoot.textOutlineW
            }

            // State overlays: Idle / Loading / Not Found (hidden in Only Lyrics mode)
            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width * 0.86
                spacing: 10
                visible: !fullRoot.onlyLyrics && (!controller.hasPlayer || controller.lyricsStatus === "loading" || (controller.lyricsStatus === "not_found" && controller.lines.length === 0))

                QQC2.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: controller.lyricsStatus === "loading"
                    visible: running
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    font.pixelSize: 15
                    font.bold: true
                    style: fullRoot.textOutlineOn ? Text.Outline : Text.Normal
                    styleColor: fullRoot.textOutlineCol
                    color: themeColors.textActive
                    text: {
                        if (!controller.hasPlayer)
                            return i18n("No active media player detected");
                        if (controller.lyricsStatus === "loading")
                            return i18n("Finding synced lyrics & subtitles...");
                        return i18n("No synced lyrics or subtitles found");
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    font.pixelSize: 12
                    color: themeColors.textSub
                    text: {
                        if (!controller.hasPlayer)
                            return i18n("Supports Spotify, YouTube & YouTube Music (Firefox, Brave, Chrome, apps), Namida, VLC, Elisa, Amberol, MPV & more.");
                        if (controller.lyricsStatus === "loading")
                            return controller.trackTitle;
                        return i18n("You can load a local .lrc / .srt file or switch between Lyrics and YouTube CC.");
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    visible: controller.hasPlayer && controller.lyricsStatus === "not_found"
                    spacing: 8
                    QQC2.Button {
                        text: i18n("Load .lrc / .srt")
                        icon.name: "document-open"
                        onClicked: lrcFileDialog.open()
                    }
                    QQC2.Button {
                        text: i18n("Retry")
                        icon.name: "view-refresh"
                        onClicked: controller.refreshLyrics()
                    }
                }
            }

            // 1. MULTI-LINE SYNCED STAGE
            ListView {
                id: lyricsList
                anchors.fill: parent
                visible: !fullRoot.showingClock && controller.hasPlayer && controller.isSynced && controller.lines.length > 0 && fullRoot.displayMode === "multiline"
                spacing: Plasmoid.configuration.lineSpacing || 14
                topMargin: fullRoot.vAlign === "top" ? 6 : (fullRoot.vAlign === "bottom" ? Math.round(height * 0.62) : Math.round(height * 0.34))
                bottomMargin: fullRoot.vAlign === "bottom" ? 6 : (fullRoot.vAlign === "top" ? Math.round(height * 0.62) : Math.round(height * 0.38))
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: controller.lines

                onMovementStarted: {
                    fullRoot.userScrolledAway = true;
                    resyncReturnTimer.restart();
                }

                WheelHandler {
                    onWheel: {
                        fullRoot.userScrolledAway = true;
                        resyncReturnTimer.restart();
                    }
                }

                delegate: Item {
                    id: lineDelegate
                    required property var modelData
                    required property int index
                    readonly property bool isCurrent: index === controller.currentLineIndex
                    readonly property int dist: controller.currentLineIndex >= 0 ? Math.abs(index - controller.currentLineIndex) : 0

                    width: lyricsList.width
                    height: kText.implicitHeight

                    KaraokeText {
                        id: kText
                        width: parent.width
                        text: modelData.text || ""
                        translation: modelData.translation || ""
                        words: modelData.words || []
                        isCurrent: lineDelegate.isCurrent
                        isPast: controller.currentLineIndex >= 0 && index < controller.currentLineIndex
                        lineDistance: lineDelegate.dist
                        progress: lineDelegate.isCurrent ? controller.lineProgress : 0.0
                        effectivePosMs: controller.effectivePositionMs

                        activeColor: themeColors.textActive
                        dimColor: themeColors.textDim
                        subColor: themeColors.textSub
                        accentColor: themeColors.accent
                        shadowColor: themeColors.shadowColor

                        fontFamily: Plasmoid.configuration.fontFamily
                        fontSize: Plasmoid.configuration.fontSize || 18
                        fontWeight: Plasmoid.configuration.fontWeight || Font.Bold
                        alignment: fullRoot.textAlignEnum
                        contextOpacity: Plasmoid.configuration.contextLinesOpacity || 0.38
                        showTranslation: Plasmoid.configuration.showTranslationLine

                        smoothFocus: Plasmoid.configuration.effectSmoothFocus
                        karaokeSweep: Plasmoid.configuration.effectKaraokeSweep
                        inactiveBlur: Plasmoid.configuration.effectInactiveBlur
                        neonGlow: Plasmoid.configuration.effectNeonGlow
                        noCardBg: fullRoot.isMinimalUnboxed
                        glowIntensity: Plasmoid.configuration.effectGlowIntensity
                        pulseEnergy: controller.pulseEnergy
                        animationSpeed: Plasmoid.configuration.animationSpeed
                        outlineEnabled: fullRoot.textOutlineOn
                        outlineColor: fullRoot.textOutlineCol
                        outlineWidth: fullRoot.textOutlineW
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: Plasmoid.configuration.clickLineToSeek && controller.canSeek && modelData.t >= 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            fullRoot.userScrolledAway = false;
                            controller.seekToMs(Math.max(0, modelData.t - controller.totalOffsetMs));
                        }
                    }
                }
            }

            // Floating Re-sync pill when user manually scrolled
            Rectangle {
                visible: !fullRoot.onlyLyrics && fullRoot.userScrolledAway && lyricsList.visible
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: 8
                implicitWidth: resyncTxt.implicitWidth + 20
                implicitHeight: 26
                radius: 13
                color: themeColors.accent
                Text {
                    id: resyncTxt
                    anchors.centerIn: parent
                    text: i18n("↑ Re-sync to current line")
                    font.pixelSize: 11
                    font.bold: true
                    color: "#FFFFFF"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        fullRoot.userScrolledAway = false;
                        fullRoot.scrollToCurrentLine(false);
                    }
                }
            }

            // 2. SINGLE-LINE & DUAL-LINE SPOTLIGHT STAGE
            Item {
                id: spotlightStage
                anchors.fill: parent
                visible: !fullRoot.showingClock && controller.hasPlayer && controller.isSynced && controller.lines.length > 0 && (fullRoot.displayMode === "singleline" || fullRoot.displayMode === "dualline")

                readonly property int idx: controller.currentLineIndex
                readonly property var curLine: (idx >= 0 && idx < controller.lines.length) ? controller.lines[idx] : null
                readonly property var nxtLine: (idx >= 0 && idx + 1 < controller.lines.length) ? controller.lines[idx + 1] : ((idx < 0 && controller.lines.length > 0) ? controller.lines[0] : null)

                Item {
                    id: spotlightCol
                    width: parent.width
                    height: curKaraoke.height + (nextKaraoke.visible ? (12 + nextKaraoke.height) : 0)
                    y: {
                        if (fullRoot.vAlign === "top")
                            return 0;
                        if (fullRoot.vAlign === "bottom")
                            return Math.max(0, parent.height - height);
                        return Math.max(0, (parent.height - height) / 2);
                    }

                    KaraokeText {
                        id: curKaraoke
                        width: parent.width
                        text: {
                            if (spotlightStage.curLine)
                                return spotlightStage.curLine.text || "♪";
                            return controller.trackTitle ? ("♪ " + controller.trackTitle) : "♪";
                        }
                        translation: spotlightStage.curLine ? (spotlightStage.curLine.translation || "") : ""
                        words: spotlightStage.curLine ? (spotlightStage.curLine.words || []) : []
                        isCurrent: true
                        lineDistance: 0
                        progress: controller.lineProgress
                        effectivePosMs: controller.effectivePositionMs

                        activeColor: themeColors.textActive
                        dimColor: themeColors.textDim
                        subColor: themeColors.textSub
                        accentColor: themeColors.accent
                        shadowColor: themeColors.shadowColor

                        fontFamily: Plasmoid.configuration.fontFamily
                        fontSize: fullRoot.stageFontSize
                        fontWeight: Plasmoid.configuration.fontWeight || Font.Bold
                        alignment: fullRoot.textAlignEnum
                        showTranslation: Plasmoid.configuration.showTranslationLine
                        smoothFocus: Plasmoid.configuration.effectSmoothFocus
                        karaokeSweep: Plasmoid.configuration.effectKaraokeSweep
                        neonGlow: Plasmoid.configuration.effectNeonGlow
                        noCardBg: fullRoot.isMinimalUnboxed
                        glowIntensity: Plasmoid.configuration.effectGlowIntensity
                        pulseEnergy: controller.pulseEnergy
                        animationSpeed: Plasmoid.configuration.animationSpeed
                        outlineEnabled: fullRoot.textOutlineOn
                        outlineColor: fullRoot.textOutlineCol
                        outlineWidth: fullRoot.textOutlineW
                    }

                    KaraokeText {
                        id: nextKaraoke
                        y: curKaraoke.height + 12
                        visible: fullRoot.displayMode === "dualline" && spotlightStage.nxtLine !== null
                        width: parent.width
                        text: spotlightStage.nxtLine ? (spotlightStage.nxtLine.text || "") : ""
                        isCurrent: false
                        lineDistance: 1
                        activeColor: themeColors.textActive
                        dimColor: themeColors.textDim
                        subColor: themeColors.textSub
                        accentColor: themeColors.accent
                        shadowColor: themeColors.shadowColor
                        fontFamily: Plasmoid.configuration.fontFamily
                        fontSize: Math.max(12, Math.round((Plasmoid.configuration.fontSize || 18) * 0.9))
                        alignment: fullRoot.textAlignEnum
                        contextOpacity: Math.max(0.45, Plasmoid.configuration.contextLinesOpacity || 0.45)
                        smoothFocus: false
                        karaokeSweep: false
                        inactiveBlur: false
                        noCardBg: fullRoot.isMinimalUnboxed
                        outlineEnabled: fullRoot.textOutlineOn
                        outlineColor: fullRoot.textOutlineCol
                        outlineWidth: fullRoot.textOutlineW
                    }
                }
            }

            // 3. PLAIN (UNSYNCED) LYRICS FALLBACK VIEW
            ListView {
                anchors.fill: parent
                visible: !fullRoot.showingClock && controller.hasPlayer && !controller.isSynced && controller.lines.length > 0
                spacing: 8
                clip: true
                model: controller.lines

                header: Text {
                    width: parent ? parent.width : 200
                    horizontalAlignment: fullRoot.textAlignEnum
                    text: i18n("Unsynced Lyrics")
                    font.pixelSize: 11
                    font.bold: true
                    style: fullRoot.textOutlineOn ? Text.Outline : Text.Normal
                    styleColor: fullRoot.textOutlineCol
                    color: themeColors.accent
                    bottomPadding: 8
                }

                delegate: Text {
                    required property var modelData
                    width: ListView.view.width
                    wrapMode: Text.WordWrap
                    horizontalAlignment: fullRoot.textAlignEnum
                    text: modelData.text || ""
                    font.family: Plasmoid.configuration.fontFamily
                    font.pixelSize: Math.max(13, (Plasmoid.configuration.fontSize || 18) - 2)
                    style: fullRoot.textOutlineOn ? Text.Outline : Text.Normal
                    styleColor: fullRoot.textOutlineCol
                    color: themeColors.textActive
                    opacity: 0.9
                }
            }
        }

        // --- BOTTOM BAR: Progress, Controls & Offset Editor ---
        ColumnLayout {
            id: footerBar
            visible: !fullRoot.onlyLyrics && controller.hasPlayer && (Plasmoid.configuration.showPlayerControls || Plasmoid.configuration.showOffsetControls)
            Layout.fillWidth: true
            spacing: 6
            opacity: fullRoot.showChrome ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            // Progress bar & timestamps
            RowLayout {
                visible: Plasmoid.configuration.showPlayerControls && controller.durationMs > 0
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: Themes.formatTimeMs(controller.livePositionMs)
                    font.pixelSize: 10
                    color: themeColors.textSub
                }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: 14

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: 2
                        color: Qt.rgba(1, 1, 1, 0.16)

                        Rectangle {
                            width: controller.durationMs > 0
                                ? Math.min(parent.width, parent.width * (controller.livePositionMs / controller.durationMs))
                                : 0
                            height: parent.height
                            radius: 2
                            color: themeColors.accent
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: controller.canSeek && controller.durationMs > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: function (mouse) {
                            var frac = Math.max(0, Math.min(1, mouse.x / width));
                            controller.seekToMs(frac * controller.durationMs);
                        }
                    }
                }

                Text {
                    text: Themes.formatTimeMs(controller.durationMs)
                    font.pixelSize: 10
                    color: themeColors.textSub
                }
            }

            // Transport controls + Sync Offset Editor
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    visible: Plasmoid.configuration.showPlayerControls
                    spacing: 2

                    QQC2.ToolButton {
                        implicitWidth: 28
                        implicitHeight: 28
                        enabled: controller.canGoPrevious
                        icon.name: "media-skip-backward"
                        icon.color: themeColors.textActive
                        onClicked: controller.previous()
                    }
                    QQC2.ToolButton {
                        implicitWidth: 32
                        implicitHeight: 32
                        enabled: controller.canControl
                        icon.name: controller.isPlaying ? "media-playback-pause" : "media-playback-start"
                        icon.color: themeColors.accent
                        onClicked: controller.playPause()
                    }
                    QQC2.ToolButton {
                        implicitWidth: 28
                        implicitHeight: 28
                        enabled: controller.canGoNext
                        icon.name: "media-skip-forward"
                        icon.color: themeColors.textActive
                        onClicked: controller.next()
                    }
                }

                Item { Layout.fillWidth: true }

                // Offset Editor Pill: -0.5s -0.1s [ +0.2s ] +0.1s +0.5s Reset
                Rectangle {
                    visible: Plasmoid.configuration.showOffsetControls
                    implicitWidth: offsetRow.implicitWidth + 10
                    implicitHeight: 24
                    radius: 12
                    color: themeColors.pillBg
                    border.width: 1
                    border.color: themeColors.cardBorder

                    RowLayout {
                        id: offsetRow
                        anchors.centerIn: parent
                        spacing: 3

                        Repeater {
                            model: [
                                { delta: -500, label: "-0.5" },
                                { delta: -100, label: "-0.1" }
                            ]
                            delegate: QQC2.ToolButton {
                                required property var modelData
                                implicitWidth: 28
                                implicitHeight: 20
                                padding: 0
                                contentItem: Text {
                                    text: modelData.label
                                    font.pixelSize: 10
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: themeColors.textSub
                                }
                                onClicked: controller.adjustOffset(modelData.delta)
                            }
                        }

                        Text {
                            readonly property real secVal: controller.totalOffsetMs / 1000.0
                            text: (secVal > 0 ? "+" : "") + secVal.toFixed(1) + "s"
                            font.pixelSize: 10
                            font.bold: true
                            color: controller.totalOffsetMs === 0 ? themeColors.textActive : themeColors.accent
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: controller.resetOffset()
                            }
                        }

                        Repeater {
                            model: [
                                { delta: 100, label: "+0.1" },
                                { delta: 500, label: "+0.5" }
                            ]
                            delegate: QQC2.ToolButton {
                                required property var modelData
                                implicitWidth: 28
                                implicitHeight: 20
                                padding: 0
                                contentItem: Text {
                                    text: modelData.label
                                    font.pixelSize: 10
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: themeColors.textSub
                                }
                                onClicked: controller.adjustOffset(modelData.delta)
                            }
                        }
                    }
                }
            }
        }
        }
    }

    FileDialog {
        id: lrcFileDialog
        title: i18n("Select Lyrics or Subtitle File")
        nameFilters: ["Lyrics & Subtitles (*.lrc *.srt *.vtt)", "All files (*)"]
        onAccepted: {
            if (selectedFile) {
                controller.loadLrcFile(selectedFile.toString());
            }
        }
    }
}
