import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import "code/clockFormat.js" as ClockFmt
import "code/themes.js" as Themes
import "components"

Item {
    id: compactRoot

    required property var controller
    required property var themeColors
    required property bool isExpanded

    signal toggleExpanded()

    readonly property bool isHorizontal: Plasmoid.formFactor !== PlasmaCore.Types.Vertical
    readonly property bool onlyLyrics: Boolean(Plasmoid.configuration.onlyLyricsMode)
    readonly property bool hasLyricsData: controller.hasPlayer && controller.lines && controller.lines.length > 0 && controller.lyricsStatus !== "not_found" && controller.lyricsStatus !== "idle"
    readonly property bool pausedClockTrigger: Boolean(Plasmoid.configuration.onlyLyricsShowClockOnPause) && !controller.isPlaying
    readonly property bool hasDisplayableLyrics: hasLyricsData && !(onlyLyrics && pausedClockTrigger)
    readonly property string panelMode: Plasmoid.configuration.panelDisplayMode || "singleline"
    readonly property bool showArt: !onlyLyrics && Plasmoid.configuration.panelShowArt && panelMode !== "compact_pill"
    readonly property bool showIcon: !onlyLyrics && Plasmoid.configuration.panelShowIcon && (!showArt || controller.artUrl === "")
    readonly property int maxPanelWidth: Math.max(120, Plasmoid.configuration.panelMaxWidth || 380)
    readonly property int minPanelWidth: Math.max(80, Math.min(maxPanelWidth, Plasmoid.configuration.panelMinWidth || 140))
    readonly property bool textOutlineOn: Boolean(Plasmoid.configuration.effectTextOutline)
    readonly property color textOutlineCol: Themes.autoOutlineColor(themeColors.textActive, Plasmoid.configuration.effectTextOutlineColor)

    property var panelClockDate: new Date()

    Timer {
        interval: ClockFmt.usesSeconds(Plasmoid.configuration.clockFormat) ? 1000 : 1500
        repeat: true
        running: compactRoot.onlyLyrics && Plasmoid.configuration.onlyLyricsShowClockWhenIdle && !compactRoot.hasDisplayableLyrics
        triggeredOnStart: true
        onTriggered: compactRoot.panelClockDate = new Date()
    }

    readonly property string activeLineText: {
        if (onlyLyrics) {
            if (hasDisplayableLyrics) {
                if (controller.isSynced && controller.currentLineIndex >= 0 && controller.currentLineIndex < controller.lines.length) {
                    var onlyTxt = controller.lines[controller.currentLineIndex].text || "";
                    if (onlyTxt.trim().length > 0)
                        return onlyTxt;
                }
                if (!controller.isSynced && controller.lines.length > 0) {
                    return controller.lines[0].text || "";
                }
                if (controller.trackTitle)
                    return controller.trackTitle;
            }
            if (Plasmoid.configuration.onlyLyricsShowClockWhenIdle) {
                return ClockFmt.formatPlainLine(Plasmoid.configuration.clockFormat, panelClockDate);
            }
            return "";
        }

        if (!controller.hasPlayer)
            return i18n("ws-lyrics");
        if (controller.isSynced && controller.currentLineIndex >= 0 && controller.currentLineIndex < controller.lines.length) {
            var txt = controller.lines[controller.currentLineIndex].text || "";
            if (txt.trim().length > 0)
                return txt;
        }
        if (controller.trackTitle) {
            return controller.trackArtist ? (controller.trackTitle + " — " + controller.trackArtist) : controller.trackTitle;
        }
        return i18n("No media playing");
    }

    readonly property string secondaryLineText: {
        if (onlyLyrics || panelMode !== "dualline" || !controller.hasPlayer)
            return "";
        if (controller.isSynced && controller.currentLineIndex >= 0 && controller.currentLineIndex < controller.lines.length) {
            var cur = controller.lines[controller.currentLineIndex];
            if (Plasmoid.configuration.showTranslationLine && cur.translation)
                return cur.translation;
            if (controller.currentLineIndex + 1 < controller.lines.length)
                return controller.lines[controller.currentLineIndex + 1].text || "";
        }
        return controller.trackArtist ? (controller.trackTitle + " · " + controller.trackArtist) : controller.playerIdentity;
    }

    readonly property string autoMode: Plasmoid.configuration.autoSizeMode || "manual"
    readonly property bool autoPanelWidth: autoMode === "width" || autoMode === "both"
    readonly property bool autoPanelHeight: autoMode === "height" || autoMode === "both"
    readonly property int effectiveMaxWidth: autoPanelWidth
        ? Math.max(maxPanelWidth, Plasmoid.configuration.maxAutoWidth || 680)
        : maxPanelWidth

    Layout.minimumWidth: isHorizontal ? (autoPanelWidth ? Math.min(minPanelWidth, pillRow.implicitWidth + 16) : minPanelWidth) : Kirigami.Units.iconSizes.medium
    Layout.maximumWidth: isHorizontal ? (Plasmoid.configuration.panelExpanding ? -1 : effectiveMaxWidth) : -1
    Layout.preferredWidth: isHorizontal ? Math.min(effectiveMaxWidth, Math.max(autoPanelWidth ? 40 : minPanelWidth, pillRow.implicitWidth + 24)) : parent.width
    Layout.fillWidth: !isHorizontal || Plasmoid.configuration.panelExpanding
    Layout.fillHeight: isHorizontal && !autoPanelHeight
    Layout.minimumHeight: isHorizontal ? (autoPanelHeight ? Math.max(24, pillRow.implicitHeight + 8) : -1) : Kirigami.Units.iconSizes.medium
    Layout.preferredHeight: isHorizontal ? (autoPanelHeight ? Math.max(24, pillRow.implicitHeight + 8) : parent.height) : Kirigami.Units.iconSizes.large

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        z: 0
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: function (mouse) {
            if (mouse.button === Qt.MiddleButton) {
                if (controller.canControl) {
                    controller.playPause();
                }
                return;
            }
            var act = Plasmoid.configuration.panelClickAction || "popup";
            if (act === "playpause") {
                if (controller.canControl) {
                    controller.playPause();
                }
            } else if (act === "popup") {
                compactRoot.toggleExpanded();
            }
        }
    }

    Rectangle {
        id: pillBg
        z: 1
        anchors.fill: parent
        anchors.margins: 2
        radius: Math.min(height / 2, Plasmoid.configuration.visualTheme === "dynamic_island" ? 20 : 12)
        color: {
            if (compactRoot.onlyLyrics || Plasmoid.configuration.visualTheme === "ultra_minimal") {
                return (hoverArea.containsMouse || iconMouse.containsMouse || compactRoot.isExpanded) && !compactRoot.onlyLyrics
                    ? Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.14)
                    : "transparent";
            }
            if (Plasmoid.configuration.visualTheme === "dynamic_island") {
                return themeColors.cardBg;
            }
            return hoverArea.containsMouse || iconMouse.containsMouse || compactRoot.isExpanded
                ? Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.22)
                : themeColors.pillBg;
        }
        border.width: !compactRoot.onlyLyrics && (Plasmoid.configuration.visualTheme === "dynamic_island" || hoverArea.containsMouse || iconMouse.containsMouse || compactRoot.isExpanded) ? 1 : 0
        border.color: (Plasmoid.configuration.effectReactivePulse && controller.isPlaying)
            ? Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.35 + 0.4 * controller.pulseEnergy)
            : themeColors.cardBorder

        Behavior on color { ColorAnimation { duration: 180 } }

        RowLayout {
            id: pillRow
            anchors.fill: parent
            anchors.leftMargin: compactRoot.onlyLyrics ? 4 : 8
            anchors.rightMargin: compactRoot.onlyLyrics ? 4 : 8
            spacing: 7

            // Art thumbnail or interactive Play / Pause button
            Rectangle {
                id: panelActionBtn
                visible: (compactRoot.showArt && controller.artUrl !== "") || compactRoot.showIcon
                Layout.preferredWidth: Math.max(18, Math.min(24, pillBg.height - 8))
                Layout.preferredHeight: Layout.preferredWidth
                Layout.alignment: Qt.AlignVCenter
                radius: 5
                color: (iconMouse.containsMouse && controller.canControl)
                    ? Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.28)
                    : Qt.rgba(1, 1, 1, 0.08)
                clip: true

                Image {
                    id: panelArtImg
                    anchors.fill: parent
                    source: compactRoot.showArt ? controller.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: compactRoot.showArt && controller.artUrl !== "" && status === Image.Ready
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.55)
                    visible: panelArtImg.visible && iconMouse.containsMouse && controller.canControl
                }

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: parent.width - 4
                    height: parent.height - 4
                    visible: !panelArtImg.visible || (iconMouse.containsMouse && controller.canControl)
                    source: controller.isPlaying ? "media-playback-pause" : "media-playback-start"
                    color: (panelArtImg.visible && iconMouse.containsMouse) ? "#FFFFFF" : themeColors.accent
                }

                MouseArea {
                    id: iconMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: controller.hasPlayer && controller.canControl
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: function (mouse) {
                        mouse.accepted = true;
                        controller.playPause();
                    }
                }
            }

            // Equalizer bars when playing
            MiniEqualizer {
                visible: !compactRoot.onlyLyrics && Plasmoid.configuration.effectMiniEqualizer && controller.isPlaying && compactRoot.isHorizontal
                playing: controller.isPlaying
                barCount: 4
                barColor: themeColors.accent
                secondaryColor: themeColors.accentSecondary
                audioBars: controller.audioBars
                realAudio: Plasmoid.configuration.effectRealAudioReactive
                speed: Plasmoid.configuration.animationSpeed
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: Math.min(16, Math.max(10, pillBg.height - 12))
            }

            // Lyric / Subtitle / Clock text
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0
                visible: compactRoot.isHorizontal

                MarqueeLabel {
                    id: mainMarquee
                    Layout.fillWidth: true
                    text: compactRoot.activeLineText
                    textColor: themeColors.textActive
                    dimColor: themeColors.textDim
                    accentColor: themeColors.accent
                    karaokeSweep: Plasmoid.configuration.effectKaraokeSweep && compactRoot.hasDisplayableLyrics && controller.isSynced && controller.currentLineIndex >= 0
                    progress: controller.lineProgress
                    marqueeEnabled: Plasmoid.configuration.effectMarqueeScroll
                    neonGlow: Plasmoid.configuration.effectNeonGlow
                    glowIntensity: Plasmoid.configuration.effectGlowIntensity
                    fontFamily: Plasmoid.configuration.fontFamily
                    fontSize: Plasmoid.configuration.panelFontSize || 13
                    fontWeight: Plasmoid.configuration.fontWeight || Font.Bold
                    alignment: Plasmoid.configuration.textAlignment || "center"
                    animationSpeed: Plasmoid.configuration.animationSpeed
                    outlineEnabled: compactRoot.textOutlineOn
                    outlineColor: compactRoot.textOutlineCol
                    outlineWidth: Math.min(2, Number(Plasmoid.configuration.effectTextOutlineWidth || 2))
                }

                Text {
                    visible: !compactRoot.onlyLyrics && compactRoot.panelMode === "dualline" && compactRoot.secondaryLineText.length > 0
                    Layout.fillWidth: true
                    text: compactRoot.secondaryLineText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    horizontalAlignment: {
                        var al = Plasmoid.configuration.textAlignment || "center";
                        if (al === "left")
                            return Text.AlignLeft;
                        if (al === "right")
                            return Text.AlignRight;
                        return Text.AlignHCenter;
                    }
                    font.family: Plasmoid.configuration.fontFamily
                    font.pixelSize: Math.max(9, (Plasmoid.configuration.panelFontSize || 13) - 3)
                    style: compactRoot.textOutlineOn ? Text.Outline : Text.Normal
                    styleColor: compactRoot.textOutlineCol
                    color: themeColors.textSub
                }
            }

            // Compact source badge (CC / Synced)
            Rectangle {
                visible: !compactRoot.onlyLyrics && Plasmoid.configuration.showSourceBadge && compactRoot.isHorizontal && controller.hasPlayer && controller.sourceName !== "" && compactRoot.panelMode !== "compact_pill"
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: badgeTxt.implicitWidth + 8
                implicitHeight: badgeTxt.implicitHeight + 3
                radius: 6
                color: Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.22)
                border.width: 1
                border.color: Qt.rgba(themeColors.accent.r, themeColors.accent.g, themeColors.accent.b, 0.45)

                Text {
                    id: badgeTxt
                    anchors.centerIn: parent
                    text: controller.sourceName === "youtube_cc" ? "CC" : (controller.isSynced ? "♪" : "TXT")
                    font.pixelSize: 9
                    font.bold: true
                    color: themeColors.accent
                }
            }
        }
    }
}
