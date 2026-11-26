import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../code/themes.js" as Themes

Item {
    id: sceneRoot

    required property var cfg
    required property var bridge

    readonly property string rawWallpaperInput: {
        var prev = String(cfg.PreviewImage || "");
        if (prev.length > 0 && prev !== "null")
            return prev;
        var img = String(cfg.Image || "");
        if (img.length > 0)
            return img;
        return "/usr/share/wallpapers/Fedora/";
    }

    readonly property string resolvedBgPath: bridge.resolveWallpaperPath(rawWallpaperInput)
    readonly property string resolvedBgUrl: resolvedBgPath.length > 0 ? ("file://" + resolvedBgPath) : ""

    property var sampledPalette: ({
        ok: true,
        isLight: false,
        bgAvg: "#0B0E17",
        textActive: "#F8FAFC",
        textSub: "#E0DCE3FF",
        textDim: "#8AF8FAFC",
        accent: "#8B5CF6",
        accentSecondary: "#38BDF8",
        shadowColor: "#CC000000"
    })

    function refreshPalette() {
        sampledPalette = bridge.sampleWallpaperColors(resolvedBgPath);
    }

    onResolvedBgPathChanged: refreshPalette()
    Component.onCompleted: refreshPalette()

    Kirigami.ImageColors {
        id: artColors
        source: (Boolean(cfg.ShowAlbumBackdrop) && bridge.artUrl !== "" && !/^https?:/i.test(bridge.artUrl))
            ? bridge.artUrl
            : ""
    }

    readonly property bool useDynColors: Boolean(cfg.DynamicColors)
    readonly property color activeTextColor: useDynColors
        ? Themes.toColor(sampledPalette.textActive, "#F8FAFC")
        : Themes.toColor(cfg.CustomTextColor, "#F8FAFC")
    readonly property color subTextColor: useDynColors
        ? Themes.toColor(sampledPalette.textSub, Themes.withAlpha(activeTextColor, 0.85))
        : Themes.withAlpha(activeTextColor, 0.82)
    readonly property color dimTextColor: useDynColors
        ? Themes.toColor(sampledPalette.textDim, Themes.withAlpha(activeTextColor, 0.48))
        : Themes.withAlpha(activeTextColor, 0.46)
    readonly property color accentCol: {
        if (!useDynColors)
            return Themes.toColor(cfg.CustomAccentColor, "#8B5CF6");
        if (bridge.hasPlayer && bridge.artUrl !== "" && artColors.highlight.a > 0)
            return Themes.mixColors(sampledPalette.accent, artColors.highlight.toString(), 0.55);
        return Themes.toColor(sampledPalette.accent, "#8B5CF6");
    }
    readonly property color secondaryAccentCol: {
        if (!useDynColors)
            return Themes.mixColors(accentCol, "#38BDF8", 0.45);
        if (bridge.hasPlayer && bridge.artUrl !== "" && artColors.dominant.a > 0)
            return Themes.mixColors(sampledPalette.accentSecondary, artColors.dominant.toString(), 0.45);
        return Themes.toColor(sampledPalette.accentSecondary, "#38BDF8");
    }
    readonly property color textShadowColor: useDynColors
        ? Themes.toColor(sampledPalette.shadowColor, "#CC000000")
        : Qt.rgba(0, 0, 0, 0.78)
    readonly property bool textOutlineOn: Boolean(cfg.TextOutline)
    readonly property color textOutlineCol: Themes.autoOutlineColor(activeTextColor, cfg.TextOutlineColor)
    readonly property int textOutlineW: Math.max(1, Math.min(4, Number(cfg.TextOutlineWidth !== undefined ? cfg.TextOutlineWidth : 2)))

    readonly property int lyricAlignEnum: {
        var al = String(cfg.LyricsAlignment || "center");
        if (al === "left") return Text.AlignLeft;
        if (al === "right") return Text.AlignRight;
        return Text.AlignHCenter;
    }

    // Only display the big lyrics section when media is active AND lyrics actually exist
    readonly property bool hasDisplayableLyrics: Boolean(cfg.ShowLyrics)
        && Boolean(bridge.hasPlayer)
        && bridge.lines && bridge.lines.length > 0
        && bridge.lyricsStatus !== "not_found"
        && bridge.lyricsStatus !== "idle"

    // 1. WALLPAPER LAYER
    Rectangle {
        anchors.fill: parent
        color: cfg.Color || "#0B0E17"
        gradient: Gradient {
            GradientStop { position: 0.0; color: cfg.Color || "#0B0E17" }
            GradientStop { position: 1.0; color: Themes.mixColors(cfg.Color || "#0B0E17", "#141B2D", 0.55) }
        }
    }

    Image {
        id: wallImage
        anchors.fill: parent
        source: sceneRoot.resolvedBgUrl
        fillMode: {
            var fm = Number(cfg.FillMode !== undefined ? cfg.FillMode : 2);
            if (fm === 0) return Image.Stretch;
            if (fm === 1) return Image.PreserveAspectFit;
            if (fm === 3) return Image.Tile;
            if (fm === 6) return Image.Pad;
            return Image.PreserveAspectCrop;
        }
        asynchronous: true
        smooth: true
        visible: status === Image.Ready && !Boolean(cfg.WallpaperBlur)
    }

    MultiEffect {
        anchors.fill: wallImage
        source: wallImage
        visible: wallImage.status === Image.Ready && Boolean(cfg.WallpaperBlur)
        blurEnabled: true
        blurMax: 64
        blur: Math.max(0.1, Math.min(1.0, Number(cfg.BlurRadius || 18) / 48.0))
    }

    Image {
        id: albumAmbient
        anchors.fill: parent
        source: (Boolean(cfg.ShowAlbumBackdrop) && bridge.hasPlayer && bridge.artUrl !== "" && !/^https?:/i.test(bridge.artUrl))
            ? bridge.artUrl
            : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: albumAmbient
        visible: albumAmbient.status === Image.Ready && Boolean(cfg.ShowAlbumBackdrop) && Boolean(bridge.hasPlayer)
        opacity: Math.max(0.0, Math.min(0.85, Number(cfg.AlbumBackdropOpacity !== undefined ? cfg.AlbumBackdropOpacity : 0.34)))
        blurEnabled: true
        blurMax: 64
        blur: 0.78
        Behavior on opacity { NumberAnimation { duration: 420 } }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, Math.max(0.0, Math.min(0.82, Number(cfg.BgDimming !== undefined ? cfg.BgDimming : 0.28))))
    }

    // FOREGROUND: Clock -> (Lyrics if available | compact chip if playing without lyrics) -> Visualizer
    ColumnLayout {
        id: foregroundCol
        anchors.fill: parent
        anchors.leftMargin: Math.round(sceneRoot.width * 0.06)
        anchors.rightMargin: Math.round(sceneRoot.width * 0.06)
        anchors.topMargin: Math.round(sceneRoot.height * 0.055)
        anchors.bottomMargin: Math.round(sceneRoot.height * 0.045)
        spacing: Math.max(14, Math.round(sceneRoot.height * 0.024))

        // 2. CLOCK SECTION
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: lockClock.implicitHeight
            visible: Boolean(cfg.ShowClock)

            ClockOverlay {
                id: lockClock
                anchors.fill: parent
                formatString: cfg.ClockFormat || "hh[84]:mm[84] am/pm[24]\ndddd[22], MMMM dd[22]"
                baseFontSize: Math.max(16, Math.min(180, Number(cfg.ClockBaseSize || 64)))
                fontFamily: cfg.ClockFontFamily || ""
                fontWeight: Number(cfg.ClockFontWeight || Font.Bold)
                textColor: sceneRoot.activeTextColor
                secondaryColor: sceneRoot.subTextColor
                shadowColor: sceneRoot.textShadowColor
                alignment: cfg.ClockAlignment || "center"
                verticalAlignment: "top"
                neonGlow: Boolean(cfg.NeonGlow)
                accentColor: sceneRoot.accentCol
                glowIntensity: 0.85
                outlineEnabled: sceneRoot.textOutlineOn
                outlineColor: sceneRoot.textOutlineCol
                outlineWidth: sceneRoot.textOutlineW
            }
        }

        // Compact minimal track pill ONLY when media is playing WITHOUT lyrics (never a big empty box)
        Rectangle {
            visible: !sceneRoot.hasDisplayableLyrics && Boolean(cfg.ShowTrackBadge) && Boolean(bridge.hasPlayer)
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: Math.min(foregroundCol.width * 0.85, npCompactRow.implicitWidth + 28)
            implicitHeight: 40
            radius: 20
            color: Qt.rgba(0.04, 0.06, 0.11, 0.42)
            border.width: 1
            border.color: Themes.withAlpha(sceneRoot.accentCol, 0.45)

            RowLayout {
                id: npCompactRow
                anchors.centerIn: parent
                width: Math.min(parent.width - 24, implicitWidth)
                spacing: 10

                Kirigami.Icon {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    source: bridge.isPlaying ? "media-playback-pause" : "media-playback-start"
                    color: sceneRoot.accentCol
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.bold: true
                    style: sceneRoot.textOutlineOn ? Text.Outline : Text.Normal
                    styleColor: sceneRoot.textOutlineCol
                    color: sceneRoot.activeTextColor
                    text: bridge.trackArtist
                        ? (bridge.trackTitle + "  ·  " + bridge.trackArtist)
                        : (bridge.trackTitle || bridge.playerIdentity)
                }
            }
        }

        // 3. BIG LYRICS SECTION (hidden cleanly whenever nothing is playing OR no lyrics exist)
        Item {
            id: lyricsSection
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.maximumWidth: Math.min(sceneRoot.width * 0.88, 920)
            Layout.alignment: Qt.AlignHCenter
            visible: sceneRoot.hasDisplayableLyrics

            readonly property string styleMode: String(cfg.LyricsStyle || "multiline")
            readonly property int lyricSize: Math.max(14, Math.min(64, Number(cfg.LyricsFontSize || 26)))
            readonly property real bassEnergy: Boolean(cfg.LyricsBassPulse) ? Number(bridge.audioBass || 0) : 0.0
            readonly property bool edgeFadeOn: Boolean(cfg.LyricsEdgeFade) && styleMode === "multiline" && Boolean(bridge.isSynced)

            Rectangle {
                id: lyricsCardBg
                anchors.fill: parent
                radius: 24
                color: Qt.rgba(0.04, 0.06, 0.11, Math.max(0.0, Math.min(0.75, Number(cfg.LyricsBackdropOpacity !== undefined ? cfg.LyricsBackdropOpacity : 0.18))))
                border.width: Number(cfg.LyricsBackdropOpacity !== undefined ? cfg.LyricsBackdropOpacity : 0.18) > 0.02 ? 1 : 0
                border.color: Qt.rgba(sceneRoot.activeTextColor.r, sceneRoot.activeTextColor.g, sceneRoot.activeTextColor.b, 0.14)
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.max(14, Math.round(sceneRoot.height * 0.02))
                spacing: 12

                // Now Playing badge
                Rectangle {
                    visible: Boolean(cfg.ShowTrackBadge) && Boolean(bridge.hasPlayer)
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: Math.min(lyricsSection.width - 32, npRow.implicitWidth + 24)
                    implicitHeight: 38
                    radius: 19
                    color: Qt.rgba(0, 0, 0, 0.34)
                    border.width: 1
                    border.color: Themes.withAlpha(sceneRoot.accentCol, 0.45)

                    RowLayout {
                        id: npRow
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 20, implicitWidth)
                        spacing: 9

                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 6
                            clip: true
                            color: Themes.withAlpha(sceneRoot.accentCol, 0.25)

                            Image {
                                id: npArtImg
                                anchors.fill: parent
                                source: (bridge.artUrl !== "" && !/^https?:/i.test(bridge.artUrl)) ? bridge.artUrl : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: source !== "" && status === Image.Ready
                            }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                visible: !npArtImg.visible
                                source: bridge.isPlaying ? "media-playback-pause" : "media-playback-start"
                                color: sceneRoot.accentCol
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.pixelSize: 13
                            font.bold: true
                            style: sceneRoot.textOutlineOn ? Text.Outline : Text.Normal
                            styleColor: sceneRoot.textOutlineCol
                            color: sceneRoot.activeTextColor
                            text: bridge.trackArtist
                                ? (bridge.trackTitle + "  ·  " + bridge.trackArtist)
                                : (bridge.trackTitle || bridge.playerIdentity)
                        }

                        Rectangle {
                            visible: (bridge.sourceLabel || "") !== ""
                            implicitWidth: srcLbl.implicitWidth + 12
                            implicitHeight: 20
                            radius: 10
                            color: Themes.withAlpha(sceneRoot.accentCol, 0.28)
                            Text {
                                id: srcLbl
                                anchors.centerIn: parent
                                text: bridge.sourceName === "youtube_cc" ? "CC" : (bridge.isSynced ? "♪ Synced" : "Text")
                                font.pixelSize: 10
                                font.bold: true
                                color: sceneRoot.activeTextColor
                            }
                        }
                    }
                }

                // Multi-line synced view with optional Top/Bottom Edge Gradient Fade
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: Boolean(bridge.isSynced) && lyricsSection.styleMode === "multiline"

                    Item {
                        id: edgeMaskRect
                        anchors.fill: parent
                        visible: false
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#00000000" }
                                GradientStop { position: 0.14; color: "#FFFFFFFF" }
                                GradientStop { position: 0.86; color: "#FFFFFFFF" }
                                GradientStop { position: 1.0; color: "#00000000" }
                            }
                        }
                    }

                    ShaderEffectSource {
                        id: edgeMaskTex
                        sourceItem: edgeMaskRect
                        live: true
                        hideSource: true
                    }

                    ListView {
                        id: lockLyricsList
                        anchors.fill: parent
                        visible: !lyricsSection.edgeFadeOn
                        clip: true
                        interactive: false
                        spacing: 14
                        model: bridge.lines
                        currentIndex: bridge.currentLineIndex
                        preferredHighlightBegin: Math.max(0, height * 0.36)
                        preferredHighlightEnd: Math.max(0, height * 0.64)
                        highlightRangeMode: ListView.StrictlyEnforceRange
                        highlightMoveDuration: 360
                        highlightMoveVelocity: -1

                        delegate: Item {
                            id: lockLineDel
                            required property var modelData
                            required property int index
                            readonly property bool isCur: index === bridge.currentLineIndex
                            readonly property int dist: bridge.currentLineIndex < 0 ? Math.min(3, index + 1) : Math.abs(index - bridge.currentLineIndex)

                            width: lockLyricsList.width
                            height: lyricLineItem.implicitHeight + 6

                            KaraokeText {
                                id: lyricLineItem
                                width: parent.width
                                text: modelData.text || ""
                                translation: modelData.translation || ""
                                words: modelData.words || []
                                isCurrent: lockLineDel.isCur
                                isPast: bridge.currentLineIndex >= 0 && index < bridge.currentLineIndex
                                lineDistance: lockLineDel.dist
                                progress: lockLineDel.isCur ? bridge.lineProgress : 0.0
                                effectivePosMs: bridge.effectivePositionMs
                                activeColor: sceneRoot.activeTextColor
                                dimColor: sceneRoot.dimTextColor
                                subColor: sceneRoot.subTextColor
                                accentColor: sceneRoot.accentCol
                                shadowColor: sceneRoot.textShadowColor
                                fontSize: lyricsSection.lyricSize
                                fontWeight: Font.Bold
                                alignment: sceneRoot.lyricAlignEnum
                                contextOpacity: 0.42
                                showTranslation: Boolean(cfg.ShowTranslation)
                                smoothFocus: Boolean(cfg.LyricsZoomFocus)
                                karaokeSweep: Boolean(cfg.KaraokeSweep)
                                inactiveBlur: Boolean(cfg.LyricsDepthBlur)
                                neonGlow: Boolean(cfg.NeonGlow)
                                noCardBg: true
                                pulseEnergy: lyricsSection.bassEnergy
                                glowIntensity: 0.85
                                outlineEnabled: sceneRoot.textOutlineOn
                                outlineColor: sceneRoot.textOutlineCol
                                outlineWidth: sceneRoot.textOutlineW
                            }
                        }
                    }

                    MultiEffect {
                        anchors.fill: lockLyricsList
                        source: lockLyricsList
                        visible: lyricsSection.edgeFadeOn
                        maskEnabled: true
                        maskSource: edgeMaskTex
                    }
                }

                // Spotlight / Single-line / Editorial Typewriter synced view with Crossfade & Slide effect
                Item {
                    id: spotlightStage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: Boolean(bridge.isSynced) && lyricsSection.styleMode !== "multiline"

                    readonly property int curIdx: bridge.currentLineIndex
                    readonly property var curObj: (curIdx >= 0 && curIdx < bridge.lines.length) ? bridge.lines[curIdx] : null
                    readonly property var nextObj: (curIdx + 1 >= 0 && curIdx + 1 < bridge.lines.length)
                        ? bridge.lines[curIdx + 1]
                        : (curIdx < 0 && bridge.lines.length > 0 ? bridge.lines[0] : null)

                    property real animShiftY: 0
                    property real animOpacity: 1.0

                    onCurIdxChanged: {
                        if (Boolean(cfg.LyricsCrossfade)) {
                            lineEnterAnim.restart();
                        } else {
                            animShiftY = 0;
                            animOpacity = 1.0;
                        }
                    }

                    ParallelAnimation {
                        id: lineEnterAnim
                        NumberAnimation {
                            target: spotlightStage
                            property: "animShiftY"
                            from: 18
                            to: 0
                            duration: 280
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: spotlightStage
                            property: "animOpacity"
                            from: 0.25
                            to: 1.0
                            duration: 260
                            easing.type: Easing.OutCubic
                        }
                    }

                    Item {
                        anchors.centerIn: parent
                        width: parent.width
                        height: spotInnerCol.implicitHeight
                        opacity: spotlightStage.animOpacity
                        transform: Translate { y: spotlightStage.animShiftY }

                        ColumnLayout {
                            id: spotInnerCol
                            anchors.fill: parent
                            spacing: 18

                        // Editorial left-bar accent when in "typewriter" style
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 16

                            Rectangle {
                                visible: lyricsSection.styleMode === "typewriter"
                                Layout.preferredWidth: 5
                                Layout.preferredHeight: Math.max(40, mainSpotText.implicitHeight)
                                radius: 2.5
                                color: sceneRoot.accentCol
                            }

                            KaraokeText {
                                id: mainSpotText
                                Layout.fillWidth: true
                                visible: spotlightStage.curObj !== null
                                text: spotlightStage.curObj ? (spotlightStage.curObj.text || "♪") : ""
                                translation: spotlightStage.curObj ? (spotlightStage.curObj.translation || "") : ""
                                words: spotlightStage.curObj ? (spotlightStage.curObj.words || []) : []
                                isCurrent: true
                                progress: bridge.lineProgress
                                effectivePosMs: bridge.effectivePositionMs
                                activeColor: sceneRoot.activeTextColor
                                dimColor: sceneRoot.dimTextColor
                                subColor: sceneRoot.subTextColor
                                accentColor: sceneRoot.accentCol
                                shadowColor: sceneRoot.textShadowColor
                                fontSize: Math.round(lyricsSection.lyricSize * (lyricsSection.styleMode === "singleline" ? 1.32 : 1.18))
                                fontWeight: Font.Bold
                                alignment: lyricsSection.styleMode === "typewriter" ? Text.AlignLeft : sceneRoot.lyricAlignEnum
                                showTranslation: Boolean(cfg.ShowTranslation)
                                smoothFocus: Boolean(cfg.LyricsZoomFocus)
                                karaokeSweep: Boolean(cfg.KaraokeSweep)
                                inactiveBlur: false
                                neonGlow: Boolean(cfg.NeonGlow)
                                noCardBg: true
                                pulseEnergy: lyricsSection.bassEnergy
                                glowIntensity: 0.9
                                outlineEnabled: sceneRoot.textOutlineOn
                                outlineColor: sceneRoot.textOutlineCol
                                outlineWidth: sceneRoot.textOutlineW
                            }
                        }

                            Text {
                                Layout.fillWidth: true
                                visible: (lyricsSection.styleMode === "spotlight" || lyricsSection.styleMode === "typewriter") && spotlightStage.nextObj !== null
                                text: spotlightStage.nextObj ? (spotlightStage.nextObj.text || "") : ""
                                wrapMode: Text.WordWrap
                                horizontalAlignment: lyricsSection.styleMode === "typewriter" ? Text.AlignLeft : sceneRoot.lyricAlignEnum
                                font.pixelSize: Math.max(14, Math.round(lyricsSection.lyricSize * 0.80))
                                style: sceneRoot.textOutlineOn ? Text.Outline : Text.Normal
                                styleColor: sceneRoot.textOutlineCol
                                color: sceneRoot.dimTextColor
                                opacity: 0.72
                            }
                        }
                    }
                }

                // Unsynced plain lyrics view
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !Boolean(bridge.isSynced)
                    clip: true
                    spacing: 12
                    model: bridge.lines
                    delegate: Text {
                        required property var modelData
                        width: ListView.view.width
                        wrapMode: Text.WordWrap
                        horizontalAlignment: sceneRoot.lyricAlignEnum
                        font.pixelSize: lyricsSection.lyricSize
                        font.bold: true
                        style: sceneRoot.textOutlineOn ? Text.Outline : Text.Normal
                        styleColor: sceneRoot.textOutlineCol
                        color: sceneRoot.activeTextColor
                        text: modelData.text || ""
                    }
                }
            }
        }

        // Balance Clock (top) and Visualizer (bottom) whenever Lyrics section is hidden
        Item {
            Layout.fillHeight: true
            visible: !lyricsSection.visible
        }

        // 4. VISUALIZER SECTION
        Item {
            Layout.fillWidth: true
            Layout.maximumWidth: Math.min(sceneRoot.width * 0.78, 780)
            Layout.preferredHeight: Math.max(36, Math.min(220, Number(cfg.VisualizerHeight || 96)))
            Layout.alignment: Qt.AlignHCenter
            visible: Boolean(cfg.ShowVisualizer)
                && (!Boolean(cfg.VisualizerHideIdle) || Boolean(bridge.isPlaying) || Number(bridge.audioEnergy || 0) > 0.02)

            AudioVisualizer {
                anchors.fill: parent
                bars: bridge.audioBars
                energy: Number(bridge.audioEnergy || 0)
                bass: Number(bridge.audioBass || 0)
                activePlaying: Boolean(bridge.isPlaying)
                styleMode: String(cfg.VisualizerStyle || "mirror")
                barCount: Number(cfg.VisualizerBarCount || 28)
                barRadius: Number(cfg.VisualizerBarRadius !== undefined ? cfg.VisualizerBarRadius : 6)
                sensitivity: Number(cfg.VisualizerSensitivity || 1.2)
                neonGlow: Boolean(cfg.VisualizerGlow !== undefined ? cfg.VisualizerGlow : true) || Boolean(cfg.NeonGlow)
                reflectionEnabled: Boolean(cfg.VisualizerReflection)
                accentColor: sceneRoot.accentCol
                secondaryColor: sceneRoot.secondaryAccentCol
            }
        }
    }
}
