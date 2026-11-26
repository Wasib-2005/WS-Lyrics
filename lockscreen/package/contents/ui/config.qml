import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "code/clockFormat.js" as ClockFmt

Kirigami.FormLayout {
    id: root
    twinFormLayouts: parentLayout

    property var parentLayout
    property var configDialog
    property var wallpaperConfiguration: typeof wallpaper !== "undefined" && wallpaper ? wallpaper.configuration : null

    property string cfg_Image: "/usr/share/wallpapers/Fedora/"
    property string cfg_ImageDefault: "/usr/share/wallpapers/Fedora/"
    property string cfg_PreviewImage: "null"
    property color cfg_Color: "#0B0E17"
    property int cfg_FillMode: 2
    property alias cfg_WallpaperBlur: blurCheck.checked
    property int cfg_BlurRadius: 18
    property alias cfg_BgDimming: dimSlider.value
    property alias cfg_ShowAlbumBackdrop: albumBgCheck.checked
    property alias cfg_AlbumBackdropOpacity: albumOpacitySlider.value

    property alias cfg_ShowClock: showClockCheck.checked
    property alias cfg_ClockFormat: clockFormatEdit.text
    property alias cfg_ClockBaseSize: clockSizeSpin.value
    property string cfg_ClockAlignment: "center"
    property alias cfg_ClockFontFamily: fontFamilyField.text
    property int cfg_ClockFontWeight: 700

    property alias cfg_DynamicColors: dynamicColorCheck.checked
    property string cfg_CustomTextColor: "#F8FAFC"
    property string cfg_CustomAccentColor: "#8B5CF6"

    property alias cfg_ShowLyrics: showLyricsCheck.checked
    property string cfg_LyricsStyle: "multiline"
    property alias cfg_LyricsFontSize: lyricsSizeSpin.value
    property string cfg_LyricsAlignment: "center"
    property alias cfg_ShowTrackBadge: trackBadgeCheck.checked
    property alias cfg_ShowTranslation: translationCheck.checked
    property alias cfg_KaraokeSweep: karaokeCheck.checked
    property alias cfg_LyricsCrossfade: crossfadeCheck.checked
    property alias cfg_LyricsEdgeFade: edgeFadeCheck.checked
    property alias cfg_LyricsZoomFocus: zoomFocusCheck.checked
    property alias cfg_LyricsDepthBlur: depthBlurCheck.checked
    property alias cfg_LyricsBassPulse: bassPulseCheck.checked
    property alias cfg_NeonGlow: neonCheck.checked
    property alias cfg_TextOutline: textOutlineCheck.checked
    property string cfg_TextOutlineColor: ""
    property alias cfg_TextOutlineWidth: outlineWidthSpin.value
    property alias cfg_LyricsBackdropOpacity: lyricsBgSlider.value

    property alias cfg_ShowVisualizer: showVisCheck.checked
    property string cfg_VisualizerStyle: "mirror"
    property alias cfg_VisualizerHeight: visHeightSpin.value
    property alias cfg_VisualizerBarCount: visBarCountSpin.value
    property alias cfg_VisualizerBarRadius: visBarRadiusSpin.value
    property alias cfg_VisualizerSensitivity: visSensSlider.value
    property alias cfg_VisualizerGlow: visGlowCheck.checked
    property alias cfg_VisualizerReflection: visReflectCheck.checked
    property alias cfg_VisualizerHideIdle: visHideIdleCheck.checked
    property alias cfg_VisualizerAlwaysListen: visAlwaysListenCheck.checked
    property alias cfg_BackendPort: portSpin.value
    property alias cfg_IgnoredApps: ignoredAppsField.text

    signal configurationChanged()

    function saveConfig() {
        if (wallpaperConfiguration) {
            wallpaperConfiguration.PreviewImage = "null";
        }
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("1. Lock Screen Wallpaper")
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Wallpaper Path:")
        Layout.fillWidth: true

        QQC2.TextField {
            id: wallpaperPathField
            Layout.fillWidth: true
            text: root.cfg_Image
            onTextEdited: {
                root.cfg_Image = text;
                root.configurationChanged();
            }
        }

        QQC2.Button {
            text: i18n("Choose Image...")
            icon.name: "document-open"
            onClicked: wallpaperDialog.open()
        }
    }

    QQC2.ComboBox {
        Kirigami.FormData.label: i18n("Positioning:")
        textRole: "label"
        valueRole: "val"
        model: [
            { val: 2, label: i18n("Scaled and Cropped (Fill)") },
            { val: 1, label: i18n("Scaled, Keep Proportions (Fit)") },
            { val: 0, label: i18n("Scaled (Stretch)") },
            { val: 6, label: i18n("Centered") },
            { val: 3, label: i18n("Tiled") }
        ]
        currentIndex: {
            for (var i = 0; i < model.length; i++) {
                if (model[i].val === root.cfg_FillMode)
                    return i;
            }
            return 0;
        }
        onActivated: {
            root.cfg_FillMode = currentValue;
            root.configurationChanged();
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Wallpaper Blur:")
        QQC2.CheckBox { id: blurCheck; text: i18n("Blur background image") }
        QQC2.Slider {
            enabled: blurCheck.checked
            from: 4; to: 48; stepSize: 2
            value: root.cfg_BlurRadius
            onMoved: root.cfg_BlurRadius = Math.round(value)
        }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Background Dimming:")
        QQC2.Slider { id: dimSlider; from: 0.0; to: 0.8; stepSize: 0.02 }
        QQC2.Label { text: Math.round(dimSlider.value * 100) + "%" }
    }

    RowLayout {
        Kirigami.FormData.label: i18n("Album Art Blend:")
        QQC2.CheckBox { id: albumBgCheck; text: i18n("Softly blend playing cover art") }
        QQC2.Slider { id: albumOpacitySlider; enabled: albumBgCheck.checked; from: 0.05; to: 0.80; stepSize: 0.05 }
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("2. Clock")
    }

    QQC2.CheckBox { id: showClockCheck; Kirigami.FormData.label: i18n("Show Clock:"); text: i18n("Display custom clock on lock screen") }

    ColumnLayout {
        enabled: showClockCheck.checked
        Kirigami.FormData.label: i18n("Clock Format:")
        Layout.fillWidth: true
        spacing: 6

        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 68
            QQC2.TextArea { id: clockFormatEdit; wrapMode: TextEdit.Wrap; font.family: "monospace" }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: ClockFmt.CLOCK_PRESETS
                delegate: QQC2.Button {
                    required property var modelData
                    text: modelData.label.split(" (")[0]
                    onClicked: clockFormatEdit.text = modelData.format
                }
            }
        }
    }

    QQC2.SpinBox { id: clockSizeSpin; enabled: showClockCheck.checked; Kirigami.FormData.label: i18n("Clock Base Size:"); from: 18; to: 160; stepSize: 2 }

    RowLayout {
        enabled: showClockCheck.checked
        Kirigami.FormData.label: i18n("Clock Align:")
        QQC2.Button { text: i18n("Left"); checkable: true; checked: root.cfg_ClockAlignment === "left"; onClicked: root.cfg_ClockAlignment = "left" }
        QQC2.Button { text: i18n("Center"); checkable: true; checked: root.cfg_ClockAlignment === "center"; onClicked: root.cfg_ClockAlignment = "center" }
        QQC2.Button { text: i18n("Right"); checkable: true; checked: root.cfg_ClockAlignment === "right"; onClicked: root.cfg_ClockAlignment = "right" }
    }

    QQC2.TextField { id: fontFamilyField; Kirigami.FormData.label: i18n("Clock Font Family:"); placeholderText: i18n("System default") }
    QQC2.CheckBox { id: dynamicColorCheck; Kirigami.FormData.label: i18n("Dynamic Colors:"); text: i18n("Adapt colors from wallpaper & cover art") }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("3. Lyrics Section & Effects")
    }

    QQC2.CheckBox { id: showLyricsCheck; Kirigami.FormData.label: i18n("Show Lyrics:"); text: i18n("Display lyrics when playing (hidden when idle or no lyrics)") }

    QQC2.ComboBox {
        enabled: showLyricsCheck.checked
        Kirigami.FormData.label: i18n("Lyrics Style:")
        textRole: "label"
        valueRole: "id"
        model: [
            { id: "multiline", label: i18n("Scrolling Multi-Line") },
            { id: "spotlight", label: i18n("Active + Next Line Spotlight") },
            { id: "singleline", label: i18n("Single Giant Active Line") },
            { id: "typewriter", label: i18n("Editorial Accent Quote") }
        ]
        currentIndex: {
            for (var i = 0; i < model.length; i++) {
                if (model[i].id === root.cfg_LyricsStyle) return i;
            }
            return 0;
        }
        onActivated: root.cfg_LyricsStyle = currentValue
    }

    RowLayout {
        enabled: showLyricsCheck.checked
        Kirigami.FormData.label: i18n("Lyrics Align:")
        QQC2.Button { text: i18n("Left"); checkable: true; checked: root.cfg_LyricsAlignment === "left"; onClicked: root.cfg_LyricsAlignment = "left" }
        QQC2.Button { text: i18n("Center"); checkable: true; checked: root.cfg_LyricsAlignment === "center"; onClicked: root.cfg_LyricsAlignment = "center" }
        QQC2.Button { text: i18n("Right"); checkable: true; checked: root.cfg_LyricsAlignment === "right"; onClicked: root.cfg_LyricsAlignment = "right" }
    }

    QQC2.SpinBox { id: lyricsSizeSpin; enabled: showLyricsCheck.checked; Kirigami.FormData.label: i18n("Lyrics Font Size:"); from: 14; to: 60; stepSize: 2 }
    QQC2.CheckBox { id: trackBadgeCheck; enabled: showLyricsCheck.checked; text: i18n("Show Now Playing cover & title badge") }
    QQC2.CheckBox { id: translationCheck; enabled: showLyricsCheck.checked; text: i18n("Show translation line") }
    QQC2.CheckBox { id: karaokeCheck; enabled: showLyricsCheck.checked; text: i18n("Word-by-word karaoke sweep") }
    QQC2.CheckBox { id: crossfadeCheck; enabled: showLyricsCheck.checked; text: i18n("Smooth crossfade & slide on line change") }
    QQC2.CheckBox { id: edgeFadeCheck; enabled: showLyricsCheck.checked; text: i18n("Top & bottom edge opacity fade") }
    QQC2.CheckBox { id: zoomFocusCheck; enabled: showLyricsCheck.checked; text: i18n("Focus zoom on active line") }
    QQC2.CheckBox { id: depthBlurCheck; enabled: showLyricsCheck.checked; text: i18n("Soft depth blur on distant lines") }
    QQC2.CheckBox { id: bassPulseCheck; enabled: showLyricsCheck.checked; text: i18n("Bass beat glow pulse") }
    QQC2.CheckBox { id: neonCheck; text: i18n("Neon text halo") }
    QQC2.CheckBox { id: textOutlineCheck; text: i18n("Text outline (Clock & Lyrics)") }

    RowLayout {
        visible: textOutlineCheck.checked
        Kirigami.FormData.label: i18n("Outline Style:")
        QQC2.SpinBox {
            id: outlineWidthSpin
            from: 1
            to: 4
            value: 2
            textFromValue: function(val) { return val + " px"; }
        }
        QQC2.Button {
            text: i18n("Auto Contrast")
            checkable: true
            checked: root.cfg_TextOutlineColor.length === 0
            onClicked: root.cfg_TextOutlineColor = ""
        }
        QQC2.Button {
            text: root.cfg_TextOutlineColor.length > 0
                ? i18n("Custom (%1)", root.cfg_TextOutlineColor)
                : i18n("Pick Color...")
            onClicked: outlineColorDialog.open()
        }
    }

    RowLayout {
        enabled: showLyricsCheck.checked
        Kirigami.FormData.label: i18n("Lyrics Panel Opacity:")
        QQC2.Slider { id: lyricsBgSlider; from: 0.0; to: 0.65; stepSize: 0.02 }
        QQC2.Label { text: Math.round(lyricsBgSlider.value * 100) + "%" }
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("4. Audio Visualizer")
    }

    QQC2.CheckBox { id: showVisCheck; Kirigami.FormData.label: i18n("Show Visualizer:"); text: i18n("Display live 60 FPS PipeWire/CAVA spectrum visualizer") }

    QQC2.ComboBox {
        enabled: showVisCheck.checked
        Kirigami.FormData.label: i18n("Visualizer Style:")
        textRole: "label"
        valueRole: "id"
        model: [
            { id: "mirror", label: i18n("Symmetric Center Equalizer") },
            { id: "wave", label: i18n("Centered Bass Wave") },
            { id: "bars", label: i18n("Bottom Spectrum Bars") },
            { id: "peaks", label: i18n("Retro LED + Falling Peak Caps") },
            { id: "ribbon", label: i18n("Glowing Fluid Audio Ribbon") },
            { id: "orb", label: i18n("Radial Pulse Spectrum") }
        ]
        currentIndex: {
            for (var i = 0; i < model.length; i++) {
                if (model[i].id === root.cfg_VisualizerStyle) return i;
            }
            return 0;
        }
        onActivated: root.cfg_VisualizerStyle = currentValue
    }

    QQC2.SpinBox { id: visHeightSpin; enabled: showVisCheck.checked; Kirigami.FormData.label: i18n("Visualizer Height (px):"); from: 36; to: 220; stepSize: 8 }
    QQC2.SpinBox { id: visBarCountSpin; enabled: showVisCheck.checked; Kirigami.FormData.label: i18n("Bar Count:"); from: 8; to: 28; stepSize: 2 }
    QQC2.SpinBox { id: visBarRadiusSpin; enabled: showVisCheck.checked; Kirigami.FormData.label: i18n("Bar Roundness:"); from: 0; to: 16; stepSize: 1 }

    RowLayout {
        enabled: showVisCheck.checked
        Kirigami.FormData.label: i18n("Sensitivity:")
        QQC2.Slider { id: visSensSlider; from: 0.5; to: 2.5; stepSize: 0.1 }
        QQC2.Label { text: visSensSlider.value.toFixed(1) + "x" }
    }

    QQC2.CheckBox { id: visGlowCheck; enabled: showVisCheck.checked; text: i18n("Visualizer neon glow aura") }
    QQC2.CheckBox { id: visReflectCheck; enabled: showVisCheck.checked; text: i18n("Bottom bar reflection (Bars mode)") }
    QQC2.CheckBox { id: visAlwaysListenCheck; enabled: showVisCheck.checked; text: i18n("React to any playing system audio even without MPRIS") }
    QQC2.CheckBox { id: visHideIdleCheck; enabled: showVisCheck.checked; text: i18n("Hide visualizer when audio is paused/idle") }
    QQC2.SpinBox { id: portSpin; Kirigami.FormData.label: i18n("ws-lyrics Daemon Port:"); from: 1024; to: 65535 }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("5. Ignored Apps & Audio Filter")
    }

    QQC2.TextField {
        id: ignoredAppsField
        Kirigami.FormData.label: i18n("Ignored Apps:")
        Layout.fillWidth: true
        placeholderText: i18n("e.g. nectarlink*, kdeconnect, *cli")
    }

    QQC2.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font.pixelSize: 11
        opacity: 0.72
        text: i18n("Comma-separated names or wildcards (*, ?). Matching apps (e.g. nectarlink-desktop, nectarlink-cli with nectarlink*) will not trigger lock screen lyrics or the audio visualizer.")
    }

    FileDialog {
        id: wallpaperDialog
        title: i18n("Choose Lock Screen Wallpaper")
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.jxl *.avif *.svg)", "All files (*)"]
        onAccepted: {
            if (selectedFile) {
                root.cfg_Image = selectedFile.toString();
                if (root.wallpaperConfiguration) {
                    root.wallpaperConfiguration.PreviewImage = root.cfg_Image;
                }
                root.configurationChanged();
            }
        }
    }

    ColorDialog {
        id: outlineColorDialog
        title: i18n("Select Lock Screen Outline Color")
        selectedColor: root.cfg_TextOutlineColor.length > 0 ? root.cfg_TextOutlineColor : "#05080F"
        onAccepted: root.cfg_TextOutlineColor = selectedColor.toString()
    }
}
