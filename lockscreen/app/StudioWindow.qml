import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts

QQC2.ApplicationWindow {
    id: studioWin

    width: 1380
    height: 840
    minimumWidth: 1120
    minimumHeight: 700
    visible: true
    title: "ws-lyrics Studio"
    color: "#0A0D14"

    // "demo" | "live" | "empty"
    property string previewMode: "demo"
    property var liveBridge: null
    property bool bridgeLoaded: false
    readonly property var sceneItem: sceneLoader.item

    // Simulated audio & lyric state for instant live effect previews
    property int demoPosMs: 1200
    property int demoLineIdx: 0
    property real demoLineProg: 0.0
    property var demoBars: []
    property real demoEnergy: 0.48
    property real demoBass: 0.56

    readonly property var demoLines: [
        {
            text: "Midnight reflections across quiet glass",
            translation: "Under neon shadows, the city slows down",
            t: 0,
            d: 4000,
            words: [
                { text: "Midnight", t: 0, d: 900 },
                { text: " reflections", t: 900, d: 1050 },
                { text: " across", t: 1950, d: 650 },
                { text: " quiet", t: 2600, d: 650 },
                { text: " glass", t: 3250, d: 750 }
            ]
        },
        {
            text: "Every beat paints light in the dark",
            translation: "Frequencies rise along the horizon",
            t: 4000,
            d: 4000,
            words: [
                { text: "Every", t: 4000, d: 650 },
                { text: " beat", t: 4650, d: 650 },
                { text: " paints", t: 5300, d: 750 },
                { text: " light", t: 6050, d: 700 },
                { text: " in", t: 6750, d: 350 },
                { text: " the", t: 7100, d: 350 },
                { text: " dark", t: 7450, d: 550 }
            ]
        },
        {
            text: "Echoes drift through open frequencies",
            translation: "Carrying melody past the midnight line",
            t: 8000,
            d: 4000,
            words: [
                { text: "Echoes", t: 8000, d: 800 },
                { text: " drift", t: 8800, d: 700 },
                { text: " through", t: 9500, d: 700 },
                { text: " open", t: 10200, d: 750 },
                { text: " frequencies", t: 10950, d: 1050 }
            ]
        },
        {
            text: "Hold the rhythm till the static clears",
            translation: "",
            t: 12000,
            d: 4000,
            words: [
                { text: "Hold", t: 12000, d: 650 },
                { text: " the", t: 12650, d: 450 },
                { text: " rhythm", t: 13100, d: 800 },
                { text: " till", t: 13900, d: 600 },
                { text: " the", t: 14500, d: 350 },
                { text: " static", t: 14850, d: 550 },
                { text: " clears", t: 15400, d: 600 }
            ]
        },
        {
            text: "Sunlight waits beyond the morning haze",
            translation: "Soft chords fade into clear air",
            t: 16000,
            d: 4000,
            words: [
                { text: "Sunlight", t: 16000, d: 900 },
                { text: " waits", t: 16900, d: 650 },
                { text: " beyond", t: 17550, d: 750 },
                { text: " the", t: 18300, d: 350 },
                { text: " morning", t: 18650, d: 700 },
                { text: " haze", t: 19350, d: 650 }
            ]
        }
    ]

    function initBridge() {
        var zeroBars = [];
        for (var i = 0; i < 28; i++) zeroBars.push(0.28 + 0.18 * Math.sin(i * 0.45));
        demoBars = zeroBars;

        try {
            var qml = 'import QtQuick\nimport "' + appBackend.bridgeDirUrl + '"\nQtObject {\n    readonly property var lb: LockBridge\n}\n';
            var holder = Qt.createQmlObject(qml, studioWin, "StudioLockBridgeLoader");
            var readLb = function(obj) { return obj ? obj.lb : null; };
            var lbObj = readLb(holder);
            if (lbObj) {
                liveBridge = lbObj;
                liveBridge.pluginDir = appBackend.bridgeDirUrl.replace(/^file:\/\//, "");
                liveBridge.setBackendPort(Number(cfgMap.BackendPort || 47321));
                liveBridge.visualizerActive = (previewMode === "live");
                liveBridge.listenAlways = Boolean(cfgMap.VisualizerAlwaysListen);
                liveBridge.ignoredApps = String(cfgMap.IgnoredApps || "");
                liveBridge.forceRefresh();
                bridgeLoaded = true;
            }
        } catch (err) {
            console.warn("Could not load LockBridge singleton:", err);
        }
        sceneLoader.setSource(appBackend.sceneQmlUrl, {
            "cfg": cfgMap,
            "bridge": studioBridge
        });
    }

    Component.onCompleted: initBridge()

    Connections {
        target: cfgMap
        function onValueChanged(key, val) {
            if (key === "IgnoredApps" && studioWin.liveBridge) {
                studioWin.liveBridge.ignoredApps = String(val || "");
            } else if (key === "VisualizerAlwaysListen" && studioWin.liveBridge) {
                studioWin.liveBridge.listenAlways = Boolean(val);
            }
        }
    }

    onPreviewModeChanged: {
        if (liveBridge) {
            liveBridge.visualizerActive = (previewMode === "live") && Boolean(cfgMap.ShowVisualizer);
            if (previewMode === "live") {
                liveBridge.forceRefresh();
            }
        }
    }

    Timer {
        interval: 22
        repeat: true
        running: studioWin.visible && studioWin.previewMode === "demo"
        onTriggered: {
            var nextMs = (studioWin.demoPosMs + 22) % 20000;
            studioWin.demoPosMs = nextMs;
            var idx = Math.floor(nextMs / 4000);
            studioWin.demoLineIdx = idx;
            studioWin.demoLineProg = (nextMs - idx * 4000) / 4000.0;

            var t = nextMs / 1000.0;
            var beat = Math.pow(Math.max(0, Math.sin(t * 2.13 * Math.PI)), 2.2);
            var bars = [];
            var eSum = 0;
            var bSum = 0;
            for (var i = 0; i < 28; i++) {
                var norm = i / 27.0;
                var bassEnv = Math.exp(-norm * 3.1) * beat * 0.85;
                var mid = Math.max(0.06, 0.34 + 0.28 * Math.sin(t * 4.4 + i * 0.58) + 0.16 * Math.cos(t * 7.1 - i * 0.35));
                var v = Math.min(1.0, Math.max(0.05, mid * 0.65 + bassEnv));
                bars.push(v);
                eSum += v;
                if (i < 6) bSum += v;
            }
            studioWin.demoBars = bars;
            studioWin.demoEnergy = eSum / 28.0;
            studioWin.demoBass = bSum / 6.0;
        }
    }

    // Adapter matching LockBridge's public interface for LockScreenScene
    QtObject {
        id: studioBridge

        readonly property bool isLive: studioWin.previewMode === "live" && studioWin.liveBridge !== null
        readonly property bool isEmpty: studioWin.previewMode === "empty"

        readonly property bool hasPlayer: {
            if (isEmpty) return true;
            if (isLive) return Boolean(studioWin.liveBridge.hasPlayer);
            return true;
        }
        readonly property bool isPlaying: {
            if (isEmpty) return false;
            if (isLive) return Boolean(studioWin.liveBridge.isPlaying);
            return true;
        }
        readonly property string trackTitle: {
            if (isEmpty) return "Ambient Instrumental Track";
            if (isLive) return String(studioWin.liveBridge.trackTitle || "");
            return "Midnight Frequencies (Demo)";
        }
        readonly property string trackArtist: {
            if (isEmpty) return "No lyrics available (compact badge only)";
            if (isLive) return String(studioWin.liveBridge.trackArtist || "");
            return "ws-lyrics Ensemble";
        }
        readonly property string playerIdentity: {
            if (isLive) return String(studioWin.liveBridge.playerIdentity || "");
            return "ws-lyrics Studio";
        }
        readonly property string artUrl: {
            if (isLive) return String(studioWin.liveBridge.artUrl || "");
            return "";
        }
        readonly property string sourceName: {
            if (isEmpty) return "";
            if (isLive) return String(studioWin.liveBridge.sourceName || "");
            return "demo";
        }
        readonly property string sourceLabel: {
            if (isEmpty) return "";
            if (isLive) return String(studioWin.liveBridge.sourceLabel || "");
            return "Studio Demo";
        }
        readonly property string lyricsStatus: {
            if (isEmpty) return "not_found";
            if (isLive) return String(studioWin.liveBridge.lyricsStatus || "idle");
            return "ok";
        }
        readonly property bool isSynced: {
            if (isEmpty) return false;
            if (isLive) return Boolean(studioWin.liveBridge.isSynced);
            return true;
        }
        readonly property var lines: {
            if (isEmpty) return [];
            if (isLive) return studioWin.liveBridge.lines || [];
            return studioWin.demoLines;
        }
        readonly property int currentLineIndex: {
            if (isEmpty) return -1;
            if (isLive) return Number(studioWin.liveBridge.currentLineIndex);
            return studioWin.demoLineIdx;
        }
        readonly property real lineProgress: {
            if (isEmpty) return 0;
            if (isLive) return Number(studioWin.liveBridge.lineProgress);
            return studioWin.demoLineProg;
        }
        readonly property int effectivePositionMs: {
            if (isEmpty) return 0;
            if (isLive) return Number(studioWin.liveBridge.effectivePositionMs);
            return studioWin.demoPosMs;
        }
        readonly property var audioBars: {
            if (isEmpty) return [];
            if (isLive) return studioWin.liveBridge.audioBars || [];
            return studioWin.demoBars;
        }
        readonly property real audioEnergy: {
            if (isEmpty) return 0.0;
            if (isLive) return Number(studioWin.liveBridge.audioEnergy);
            return studioWin.demoEnergy;
        }
        readonly property real audioBass: {
            if (isEmpty) return 0.0;
            if (isLive) return Number(studioWin.liveBridge.audioBass);
            return studioWin.demoBass;
        }
        readonly property bool audioSuppressedByIgnore: {
            if (isEmpty) return false;
            if (isLive) return Boolean(studioWin.liveBridge.audioSuppressedByIgnore);
            return false;
        }

        function resolveWallpaperPath(pathOrUrl) {
            if (studioWin.liveBridge)
                return studioWin.liveBridge.resolveWallpaperPath(pathOrUrl);
            var s = String(pathOrUrl || "");
            return s.replace(/^file:\/\//, "");
        }

        function sampleWallpaperColors(pathOrUrl) {
            if (studioWin.liveBridge)
                return studioWin.liveBridge.sampleWallpaperColors(pathOrUrl);
            return {
                ok: true,
                isLight: false,
                bgAvg: "#0B0E17",
                textActive: "#F8FAFC",
                textSub: "#E0DCE3FF",
                textDim: "#8AF8FAFC",
                accent: "#8B5CF6",
                accentSecondary: "#38BDF8",
                shadowColor: "#CC000000"
            };
        }
    }

    component InspectorPage: QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 0
        implicitHeight: 0
        contentWidth: availableWidth
        clip: true
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
        QQC2.ScrollBar.vertical.policy: QQC2.ScrollBar.AsNeeded
    }

    component StudioPillButton: QQC2.Button {
        id: pillBtn
        property bool active: false
        property color activeColor: "#6D28D9"
        property color activeBorder: "#A78BFA"
        property color idleColor: "#1A2234"
        property color idleBorder: "#2A354E"
        leftPadding: 12
        rightPadding: 12
        topPadding: 6
        bottomPadding: 6
        contentItem: QQC2.Label {
            text: pillBtn.text
            font: pillBtn.font
            color: pillBtn.active ? "#FFFFFF" : "#E2E8F0"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            implicitWidth: 64
            implicitHeight: 30
            radius: 7
            color: pillBtn.active ? pillBtn.activeColor : (pillBtn.hovered ? "#253048" : pillBtn.idleColor)
            border.width: 1
            border.color: pillBtn.active ? pillBtn.activeBorder : pillBtn.idleBorder
        }
    }

    // Reusable UI Building Blocks
    component SectionCard: Rectangle {
        default property alias body: innerCol.data
        property string heading: ""
        Layout.fillWidth: true
        implicitHeight: innerCol.implicitHeight + 28
        radius: 12
        color: "#131824"
        border.width: 1
        border.color: "#222A3D"

        ColumnLayout {
            id: innerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            QQC2.Label {
                visible: heading.length > 0
                text: heading
                font.pixelSize: 13
                font.bold: true
                color: "#E2E8F0"
                Layout.bottomMargin: 2
            }
        }
    }

    component ToggleOption: RowLayout {
        property string label: ""
        property string sublabel: ""
        property string cfgKey: ""
        Layout.fillWidth: true
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            QQC2.Label {
                text: label
                color: "#F1F5F9"
                font.pixelSize: 13
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                visible: sublabel.length > 0
                text: sublabel
                color: "#8896AE"
                font.pixelSize: 11
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
        }

        QQC2.Switch {
            checked: cfgKey.length > 0 ? Boolean(cfgMap[cfgKey]) : false
            onToggled: if (cfgKey.length > 0) appBackend.setConfigValue(cfgKey, checked)
        }
    }

    component SliderOption: ColumnLayout {
        property string label: ""
        property string suffix: ""
        property string cfgKey: ""
        property real minVal: 0
        property real maxVal: 100
        property real stepVal: 1
        property bool isFloat: false
        Layout.fillWidth: true
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                text: label
                color: "#E2E8F0"
                font.pixelSize: 13
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: {
                    var v = Number(cfgMap[cfgKey] !== undefined ? cfgMap[cfgKey] : minVal);
                    if (isFloat) {
                        return (suffix === "%" ? Math.round(v * 100) + "%" : v.toFixed(2) + suffix);
                    }
                    return Math.round(v) + suffix;
                }
                color: "#A78BFA"
                font.pixelSize: 12
                font.bold: true
            }
        }

        QQC2.Slider {
            Layout.fillWidth: true
            from: minVal
            to: maxVal
            stepSize: stepVal
            value: Number(cfgMap[cfgKey] !== undefined ? cfgMap[cfgKey] : minVal)
            onMoved: {
                var val = isFloat ? Number(value.toFixed(3)) : Math.round(value);
                appBackend.setConfigValue(cfgKey, val);
            }
        }
    }

    component ChoiceCard: Rectangle {
        id: cardRoot
        property string title: ""
        property string subtitle: ""
        property bool selected: false
        signal clicked()

        Layout.fillWidth: true
        implicitHeight: cardCol.implicitHeight + 18
        radius: 10
        color: selected ? "#231B44" : (cardMouse.containsMouse ? "#1B2233" : "#0F131D")
        border.width: selected ? 2 : 1
        border.color: selected ? "#8B5CF6" : "#273147"

        Behavior on color { ColorAnimation { duration: 130 } }

        ColumnLayout {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 10
            spacing: 2

            QQC2.Label {
                text: cardRoot.title
                font.pixelSize: 13
                font.bold: true
                color: cardRoot.selected ? "#DDD6FE" : "#F1F5F9"
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            QQC2.Label {
                visible: cardRoot.subtitle.length > 0
                text: cardRoot.subtitle
                font.pixelSize: 11
                color: cardRoot.selected ? "#C4B5FD" : "#7F8EA7"
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cardRoot.clicked()
        }
    }

    FileDialog {
        id: wallpaperDialog
        title: "Choose Lock Screen Wallpaper"
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.jxl *.bmp)", "All files (*)"]
        onAccepted: {
            appBackend.setConfigValue("Image", selectedFile.toString());
            appBackend.setConfigValue("PreviewImage", "null");
        }
    }

    ColorDialog {
        id: textColorDialog
        title: "Select Lyrics & Clock Text Color"
        selectedColor: String(cfgMap.CustomTextColor || "#F8FAFC")
        onAccepted: appBackend.setConfigValue("CustomTextColor", selectedColor.toString())
    }

    ColorDialog {
        id: accentColorDialog
        title: "Select Accent Glow Color"
        selectedColor: String(cfgMap.CustomAccentColor || "#8B5CF6")
        onAccepted: appBackend.setConfigValue("CustomAccentColor", selectedColor.toString())
    }

    ColorDialog {
        id: outlineColorDialog
        title: "Select Text Outline Color"
        selectedColor: String(cfgMap.TextOutlineColor || "").length > 0 ? String(cfgMap.TextOutlineColor) : "#05080F"
        onAccepted: appBackend.setConfigValue("TextOutlineColor", selectedColor.toString())
    }

    // Top Application Header
    header: Rectangle {
        height: 60
        color: "#0E131F"
        border.width: 1
        border.color: "#1E2638"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 14

            RowLayout {
                spacing: 10
                Image {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    source: appBackend.appIconUrl
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    visible: source !== ""
                }
                ColumnLayout {
                    spacing: 0
                    QQC2.Label {
                        text: "ws-lyrics Studio"
                        font.pixelSize: 16
                        font.bold: true
                        color: "#F8FAFC"
                    }
                    QQC2.Label {
                        text: "Win+L Lock Screen Customizer (kscreenlocker only)"
                        font.pixelSize: 11
                        color: "#7E8CA4"
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Quick Studio Presets
            QQC2.Label {
                text: "Presets:"
                color: "#94A3B8"
                font.pixelSize: 12
            }

            Repeater {
                model: [
                    { id: "vinyl", name: "Vinyl Stage" },
                    { id: "neon", name: "Neon Concert" },
                    { id: "editorial", name: "Editorial Quote" },
                    { id: "minimal", name: "Minimal Focus" }
                ]
                delegate: QQC2.Button {
                    required property var modelData
                    text: modelData.name
                    font.pixelSize: 12
                    onClicked: appBackend.applyPreset(modelData.id)
                }
            }

            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 26; color: "#273248" }

            QQC2.Switch {
                text: "Active on Win+L"
                checked: appBackend.lockPluginEnabled
                onToggled: appBackend.setLockPluginEnabled(checked)
            }
        }
    }

    // Main Split Studio Body
    RowLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 16

        // LEFT: Live Scaled 1080p Lock Screen Preview Stage
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 58
            spacing: 10

            // Preview Source Switcher Bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: 10
                color: "#111622"
                border.width: 1
                border.color: "#222B3F"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    QQC2.Label {
                        text: "Preview Source:"
                        color: "#94A3B8"
                        font.pixelSize: 12
                    }

                    Repeater {
                        model: [
                            { id: "demo", label: "Demo Lyrics & Spectrum" },
                            { id: "live", label: "Live Player" },
                            { id: "empty", label: "No Lyrics / Idle" }
                        ]
                        delegate: StudioPillButton {
                            required property var modelData
                            active: studioWin.previewMode === modelData.id
                            text: modelData.label
                            font.pixelSize: 12
                            onClicked: studioWin.previewMode = modelData.id
                        }
                    }

                    Item { Layout.fillWidth: true }

                    QQC2.Label {
                        text: studioWin.sceneItem && studioWin.sceneItem.hasDisplayableLyrics
                            ? "Lyrics Section: Visible"
                            : "Lyrics Section: Hidden"
                        font.pixelSize: 11
                        font.bold: true
                        color: studioWin.sceneItem && studioWin.sceneItem.hasDisplayableLyrics ? "#34D399" : "#FBBF24"
                    }
                }
            }

            // Virtual 1920x1080 Canvas Frame
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: "#06080E"
                border.width: 1
                border.color: "#222B3F"
                clip: true

                Item {
                    id: stageViewport
                    anchors.fill: parent
                    anchors.margins: 10

                    readonly property real fitScale: Math.max(0.12, Math.min(width / 1920.0, height / 1080.0))

                    Item {
                        width: 1920
                        height: 1080
                        anchors.centerIn: parent
                        scale: stageViewport.fitScale

                        Rectangle {
                            anchors.fill: parent
                            color: "#080B12"
                            radius: 16
                            border.width: 2
                            border.color: Qt.rgba(1, 1, 1, 0.16)
                            clip: true

                            Loader {
                                id: sceneLoader
                                anchors.fill: parent
                            }
                        }
                    }
                }
            }

            // Live Palette Swatch & Status Footer under Preview
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 9
                color: "#111622"
                border.width: 1
                border.color: "#1E2638"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    QQC2.Label {
                        text: "Adaptive Palette:"
                        color: "#8896AE"
                        font.pixelSize: 11
                    }

                    Repeater {
                        model: studioWin.sceneItem
                            ? [
                                { name: "Text", col: studioWin.sceneItem.activeTextColor },
                                { name: "Accent", col: studioWin.sceneItem.accentCol },
                                { name: "Wave", col: studioWin.sceneItem.secondaryAccentCol }
                            ]
                            : []
                        delegate: RowLayout {
                            required property var modelData
                            spacing: 5
                            Rectangle {
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14
                                radius: 7
                                color: modelData.col
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.35)
                            }
                            QQC2.Label {
                                text: modelData.name
                                color: "#CBD5E1"
                                font.pixelSize: 11
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    QQC2.Label {
                        text: appBackend.statusMessage
                        color: "#94A3B8"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.maximumWidth: 380
                    }
                }
            }
        }

        // RIGHT: Categorized Control Tabs
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 42
            radius: 14
            color: "#0F1420"
            border.width: 1
            border.color: "#222B3F"

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                QQC2.TabBar {
                    id: inspectorTabs
                    Layout.fillWidth: true

                    QQC2.TabButton { text: "Wallpaper" }
                    QQC2.TabButton { text: "Clock" }
                    QQC2.TabButton { text: "Lyrics & Effects" }
                    QQC2.TabButton { text: "Visualizer" }
                    QQC2.TabButton { text: "App Filter" }
                }

                StackLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    currentIndex: inspectorTabs.currentIndex

                    // TAB 0: Wallpaper & Colors
                    InspectorPage {
                        ColumnLayout {
                            width: parent.width
                            spacing: 12

                            SectionCard {
                                Layout.margins: 12
                                Layout.bottomMargin: 0
                                heading: "Wallpaper Gallery & Image"

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Repeater {
                                        model: appBackend.wallpaperChoices
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool picked: String(cfgMap.Image || "") === modelData.path
                                            width: 116
                                            height: 70
                                            radius: 8
                                            clip: true
                                            color: "#0B0E17"
                                            border.width: picked ? 2 : 1
                                            border.color: picked ? "#8B5CF6" : "#2B364D"

                                            Image {
                                                anchors.fill: parent
                                                source: modelData.thumbUrl
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                sourceSize.width: 240
                                                sourceSize.height: 150
                                            }
                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                height: 22
                                                color: Qt.rgba(0, 0, 0, 0.68)
                                                QQC2.Label {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 6
                                                    anchors.rightMargin: 6
                                                    text: modelData.label
                                                    font.pixelSize: 10
                                                    color: "#F1F5F9"
                                                    verticalAlignment: Text.AlignVCenter
                                                    elide: Text.ElideRight
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    appBackend.setConfigValue("Image", modelData.path);
                                                    appBackend.setConfigValue("PreviewImage", "null");
                                                }
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    QQC2.TextField {
                                        Layout.fillWidth: true
                                        text: String(cfgMap.Image || "")
                                        placeholderText: "/path/to/wallpaper.png"
                                        onEditingFinished: appBackend.setConfigValue("Image", text)
                                    }
                                    QQC2.Button {
                                        text: "Browse..."
                                        onClicked: wallpaperDialog.open()
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    QQC2.Label { text: "Scale Mode:"; color: "#CBD5E1"; Layout.fillWidth: true }
                                    QQC2.ComboBox {
                                        model: [
                                            { val: 2, label: "Fill (Cropped)" },
                                            { val: 1, label: "Fit (Keep Aspect)" },
                                            { val: 0, label: "Stretch" },
                                            { val: 6, label: "Centered" },
                                            { val: 3, label: "Tiled" }
                                        ]
                                        textRole: "label"
                                        currentIndex: {
                                            var fm = Number(cfgMap.FillMode !== undefined ? cfgMap.FillMode : 2);
                                            for (var i = 0; i < model.length; i++)
                                                if (model[i].val === fm) return i;
                                            return 0;
                                        }
                                        onActivated: function(idx) {
                                            appBackend.setConfigValue("FillMode", model[idx].val);
                                        }
                                    }
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                Layout.bottomMargin: 0
                                heading: "Backdrop Atmosphere"

                                SliderOption {
                                    label: "Background Dimming"
                                    cfgKey: "BgDimming"
                                    minVal: 0.0
                                    maxVal: 0.85
                                    stepVal: 0.02
                                    isFloat: true
                                    suffix: "%"
                                }
                                ToggleOption {
                                    label: "Blur Lock Wallpaper"
                                    cfgKey: "WallpaperBlur"
                                }
                                SliderOption {
                                    visible: Boolean(cfgMap.WallpaperBlur)
                                    label: "Blur Radius"
                                    cfgKey: "BlurRadius"
                                    minVal: 2
                                    maxVal: 48
                                    stepVal: 1
                                    suffix: " px"
                                }
                                ToggleOption {
                                    label: "Album Art Ambient Tint"
                                    sublabel: "Blends album artwork subtly behind the wallpaper while playing"
                                    cfgKey: "ShowAlbumBackdrop"
                                }
                                SliderOption {
                                    visible: Boolean(cfgMap.ShowAlbumBackdrop)
                                    label: "Album Tint Strength"
                                    cfgKey: "AlbumBackdropOpacity"
                                    minVal: 0.0
                                    maxVal: 0.80
                                    stepVal: 0.02
                                    isFloat: true
                                    suffix: "%"
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                heading: "Color Adaptation"

                                ToggleOption {
                                    label: "Dynamic Contrast Colors"
                                    sublabel: "Samples wallpaper brightness & vibrance automatically for crisp legibility"
                                    cfgKey: "DynamicColors"
                                }

                                RowLayout {
                                    visible: !Boolean(cfgMap.DynamicColors)
                                    Layout.fillWidth: true
                                    spacing: 10
                                    QQC2.Button {
                                        Layout.fillWidth: true
                                        text: "Text Color: " + String(cfgMap.CustomTextColor || "#F8FAFC")
                                        onClicked: textColorDialog.open()
                                    }
                                    QQC2.Button {
                                        Layout.fillWidth: true
                                        text: "Accent Glow: " + String(cfgMap.CustomAccentColor || "#8B5CF6")
                                        onClicked: accentColorDialog.open()
                                    }
                                }
                            }
                        }
                    }

                    // TAB 1: Clock
                    InspectorPage {
                        ColumnLayout {
                            width: parent.width
                            spacing: 12

                            SectionCard {
                                Layout.margins: 12
                                Layout.bottomMargin: 0
                                heading: "Clock Visibility & Format"

                                ToggleOption {
                                    label: "Show Lock Screen Clock"
                                    cfgKey: "ShowClock"
                                }

                                QQC2.Label { text: "Clock Format Preset:"; color: "#CBD5E1"; font.pixelSize: 12 }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Repeater {
                                        model: appBackend.clockPresets
                                        delegate: QQC2.Button {
                                            required property var modelData
                                            text: modelData.label
                                            font.pixelSize: 11
                                            onClicked: appBackend.setConfigValue("ClockFormat", modelData.format)
                                        }
                                    }
                                }

                                QQC2.Label { text: "Custom Format Pattern (supports [size] per token):"; color: "#94A3B8"; font.pixelSize: 11 }
                                QQC2.TextArea {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 68
                                    text: String(cfgMap.ClockFormat || "")
                                    onEditingFinished: appBackend.setConfigValue("ClockFormat", text)
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                heading: "Typography & Alignment"

                                SliderOption {
                                    label: "Clock Base Size"
                                    cfgKey: "ClockBaseSize"
                                    minVal: 28
                                    maxVal: 132
                                    stepVal: 2
                                    suffix: " px"
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    QQC2.Label { text: "Alignment:"; color: "#CBD5E1"; Layout.fillWidth: true }
                                    Repeater {
                                        model: [
                                            { val: "left", label: "Left" },
                                            { val: "center", label: "Center" },
                                            { val: "right", label: "Right" }
                                        ]
                                        delegate: StudioPillButton {
                                            required property var modelData
                                            active: String(cfgMap.ClockAlignment || "center") === modelData.val
                                            text: modelData.label
                                            font.pixelSize: 11
                                            onClicked: appBackend.setConfigValue("ClockAlignment", modelData.val)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    QQC2.Label { text: "Font Weight:"; color: "#CBD5E1"; Layout.fillWidth: true }
                                    QQC2.ComboBox {
                                        model: [
                                            { val: 200, label: "Thin (200)" },
                                            { val: 300, label: "Light (300)" },
                                            { val: 400, label: "Regular (400)" },
                                            { val: 600, label: "DemiBold (600)" },
                                            { val: 700, label: "Bold (700)" },
                                            { val: 900, label: "Black (900)" }
                                        ]
                                        textRole: "label"
                                        currentIndex: {
                                            var fw = Number(cfgMap.ClockFontWeight || 700);
                                            for (var i = 0; i < model.length; i++)
                                                if (model[i].val === fw) return i;
                                            return 4;
                                        }
                                        onActivated: function(idx) {
                                            appBackend.setConfigValue("ClockFontWeight", model[idx].val);
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    QQC2.Label { text: "Font Family:"; color: "#CBD5E1"; Layout.fillWidth: true }
                                    QQC2.ComboBox {
                                        model: ["", "Inter", "Noto Sans", "JetBrains Mono", "Space Grotesk", "Montserrat"]
                                        displayText: currentText === "" ? "System Default" : currentText
                                        currentIndex: {
                                            var f = String(cfgMap.ClockFontFamily || "");
                                            var idx = model.indexOf(f);
                                            return idx >= 0 ? idx : 0;
                                        }
                                        onActivated: function(idx) {
                                            appBackend.setConfigValue("ClockFontFamily", model[idx]);
                                        }
                                    }
                                }

                                ToggleOption {
                                    label: "Text Outline (Clock & Lyrics)"
                                    sublabel: "Sharp contrasting outline around clock and lyrics text"
                                    cfgKey: "TextOutline"
                                }
                            }
                        }
                    }

                    // TAB 2: Lyrics & Effects
                    InspectorPage {
                        ColumnLayout {
                            width: parent.width
                            spacing: 12

                            SectionCard {
                                Layout.margins: 12
                                Layout.bottomMargin: 0
                                heading: "Text Outline (Clock & Lyrics)"

                                ToggleOption {
                                    label: "Enable Text Outline"
                                    sublabel: "Adds a crisp contrasting outline around clock digits, lyrics, and titles"
                                    cfgKey: "TextOutline"
                                }
                                SliderOption {
                                    visible: Boolean(cfgMap.TextOutline)
                                    label: "Outline Thickness"
                                    cfgKey: "TextOutlineWidth"
                                    minVal: 1
                                    maxVal: 4
                                    stepVal: 1
                                    suffix: " px"
                                }
                                RowLayout {
                                    visible: Boolean(cfgMap.TextOutline)
                                    Layout.fillWidth: true
                                    spacing: 8
                                    QQC2.Label {
                                        text: "Outline Color:"
                                        color: "#CBD5E1"
                                        font.pixelSize: 12
                                        Layout.fillWidth: true
                                    }
                                    StudioPillButton {
                                        active: String(cfgMap.TextOutlineColor || "").length === 0
                                        text: "Auto Contrast"
                                        font.pixelSize: 11
                                        onClicked: appBackend.setConfigValue("TextOutlineColor", "")
                                    }
                                    QQC2.Button {
                                        text: String(cfgMap.TextOutlineColor || "").length > 0
                                            ? String(cfgMap.TextOutlineColor)
                                            : "Custom..."
                                        font.pixelSize: 11
                                        onClicked: outlineColorDialog.open()
                                    }
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.bottomMargin: 0
                                heading: "Lyrics Display Style"

                                ToggleOption {
                                    label: "Show Lyrics on Lock Screen"
                                    sublabel: "Automatically hides the large box when idle or when the current track has no lyrics"
                                    cfgKey: "ShowLyrics"
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    ChoiceCard {
                                        title: "Multi-Line Scroll"
                                        subtitle: "Auto-centered active line with surrounding verses"
                                        selected: String(cfgMap.LyricsStyle || "multiline") === "multiline"
                                        onClicked: appBackend.setConfigValue("LyricsStyle", "multiline")
                                    }
                                    ChoiceCard {
                                        title: "Spotlight Stage"
                                        subtitle: "Enlarged active lyric + soft upcoming line preview"
                                        selected: String(cfgMap.LyricsStyle || "") === "spotlight"
                                        onClicked: appBackend.setConfigValue("LyricsStyle", "spotlight")
                                    }
                                    ChoiceCard {
                                        title: "Minimal Single Line"
                                        subtitle: "Ultra-clean oversized hero line with zero distractions"
                                        selected: String(cfgMap.LyricsStyle || "") === "singleline"
                                        onClicked: appBackend.setConfigValue("LyricsStyle", "singleline")
                                    }
                                    ChoiceCard {
                                        title: "Editorial Quote"
                                        subtitle: "Left-accent stripe magazine quote + translation"
                                        selected: String(cfgMap.LyricsStyle || "") === "typewriter"
                                        onClicked: appBackend.setConfigValue("LyricsStyle", "typewriter")
                                    }
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                Layout.bottomMargin: 0
                                heading: "Animation & Visual Effects"

                                ToggleOption {
                                    label: "Karaoke Word-by-Word Sweep"
                                    sublabel: "Highlights syllables and words dynamically across synced lines"
                                    cfgKey: "KaraokeSweep"
                                }
                                ToggleOption {
                                    label: "Smooth Crossfade & Slide Transition"
                                    sublabel: "Fluid upward slide & opacity fade when advancing lines"
                                    cfgKey: "LyricsCrossfade"
                                }
                                ToggleOption {
                                    label: "Top & Bottom Gradient Edge Fade"
                                    sublabel: "Silky mask fading scrolling lines at the edges (Multi-line)"
                                    cfgKey: "LyricsEdgeFade"
                                }
                                ToggleOption {
                                    label: "Active Line Zoom Focus"
                                    sublabel: "Subtly scales up the currently sung verse"
                                    cfgKey: "LyricsZoomFocus"
                                }
                                ToggleOption {
                                    label: "Inactive Line Depth Blur"
                                    sublabel: "Atmospheric depth-of-field blur on non-active verses"
                                    cfgKey: "LyricsDepthBlur"
                                }
                                ToggleOption {
                                    label: "Bass Beat Glow Pulse"
                                    sublabel: "Subtly pulses active lyric glow intensity with low-end music energy"
                                    cfgKey: "LyricsBassPulse"
                                }
                                ToggleOption {
                                    label: "Neon Luminance Halo"
                                    cfgKey: "NeonGlow"
                                }
                                ToggleOption {
                                    label: "Show Translations"
                                    cfgKey: "ShowTranslation"
                                }
                                ToggleOption {
                                    label: "Show Playing Track Pill"
                                    cfgKey: "ShowTrackBadge"
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                heading: "Layout Sizing"

                                RowLayout {
                                    Layout.fillWidth: true
                                    QQC2.Label { text: "Lyrics Alignment:"; color: "#CBD5E1"; Layout.fillWidth: true }
                                    Repeater {
                                        model: [
                                            { val: "left", label: "Left" },
                                            { val: "center", label: "Center" },
                                            { val: "right", label: "Right" }
                                        ]
                                        delegate: StudioPillButton {
                                            required property var modelData
                                            active: String(cfgMap.LyricsAlignment || "center") === modelData.val
                                            text: modelData.label
                                            font.pixelSize: 11
                                            onClicked: appBackend.setConfigValue("LyricsAlignment", modelData.val)
                                        }
                                    }
                                }

                                SliderOption {
                                    label: "Lyrics Font Size"
                                    cfgKey: "LyricsFontSize"
                                    minVal: 16
                                    maxVal: 48
                                    stepVal: 1
                                    suffix: " px"
                                }
                                SliderOption {
                                    label: "Frosted Card Backdrop"
                                    cfgKey: "LyricsBackdropOpacity"
                                    minVal: 0.0
                                    maxVal: 0.70
                                    stepVal: 0.02
                                    isFloat: true
                                    suffix: "%"
                                }
                            }
                        }
                    }

                    // TAB 3: Visualizer
                    InspectorPage {
                        ColumnLayout {
                            width: parent.width
                            spacing: 12

                            SectionCard {
                                Layout.margins: 12
                                Layout.bottomMargin: 0
                                heading: "Visualizer Effect Style"

                                ToggleOption {
                                    label: "Show Audio Spectrum Visualizer"
                                    cfgKey: "ShowVisualizer"
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    ChoiceCard {
                                        title: "Symmetrical Mirror"
                                        subtitle: "Center-expanding glowing frequency bars"
                                        selected: String(cfgMap.VisualizerStyle || "mirror") === "mirror"
                                        onClicked: appBackend.setConfigValue("VisualizerStyle", "mirror")
                                    }
                                    ChoiceCard {
                                        title: "Harmonic Wave"
                                        subtitle: "Dual vertical waveform from center axis"
                                        selected: String(cfgMap.VisualizerStyle || "") === "wave"
                                        onClicked: appBackend.setConfigValue("VisualizerStyle", "wave")
                                    }
                                    ChoiceCard {
                                        title: "Classic Spectrum"
                                        subtitle: "Clean ground-up vertical level bars"
                                        selected: String(cfgMap.VisualizerStyle || "") === "bars"
                                        onClicked: appBackend.setConfigValue("VisualizerStyle", "bars")
                                    }
                                    ChoiceCard {
                                        title: "Rising Peaks"
                                        subtitle: "Spectrum bars + floating gravity peak caps"
                                        selected: String(cfgMap.VisualizerStyle || "") === "peaks"
                                        onClicked: appBackend.setConfigValue("VisualizerStyle", "peaks")
                                    }
                                    ChoiceCard {
                                        title: "Silk Ribbon"
                                        subtitle: "Smooth layered spline waves with gradient fill"
                                        selected: String(cfgMap.VisualizerStyle || "") === "ribbon"
                                        onClicked: appBackend.setConfigValue("VisualizerStyle", "ribbon")
                                    }
                                    ChoiceCard {
                                        title: "Sonic Halo Orb"
                                        subtitle: "Radial bass-reactive circular halo ring"
                                        selected: String(cfgMap.VisualizerStyle || "") === "orb"
                                        onClicked: appBackend.setConfigValue("VisualizerStyle", "orb")
                                    }
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                Layout.bottomMargin: 0
                                heading: "Geometry & Audio Response"

                                SliderOption {
                                    label: "Visualizer Height"
                                    cfgKey: "VisualizerHeight"
                                    minVal: 48
                                    maxVal: 220
                                    stepVal: 4
                                    suffix: " px"
                                }
                                SliderOption {
                                    label: "Bar Density"
                                    cfgKey: "VisualizerBarCount"
                                    minVal: 12
                                    maxVal: 48
                                    stepVal: 2
                                    suffix: " bars"
                                }
                                SliderOption {
                                    label: "Corner Roundness"
                                    cfgKey: "VisualizerBarRadius"
                                    minVal: 0
                                    maxVal: 16
                                    stepVal: 1
                                    suffix: " px"
                                }
                                SliderOption {
                                    label: "Bass Sensitivity"
                                    cfgKey: "VisualizerSensitivity"
                                    minVal: 0.5
                                    maxVal: 2.5
                                    stepVal: 0.05
                                    isFloat: true
                                    suffix: "x"
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                heading: "Visualizer Extras"

                                ToggleOption {
                                    label: "Ambient Gradient Glow"
                                    cfgKey: "VisualizerGlow"
                                }
                                ToggleOption {
                                    label: "Glass Floor Reflection"
                                    sublabel: "Draws an upside-down shimmering reflection under linear bars"
                                    cfgKey: "VisualizerReflection"
                                }
                                ToggleOption {
                                    label: "Hide When Audio Is Silent"
                                    cfgKey: "VisualizerHideIdle"
                                }
                                ToggleOption {
                                    label: "Listen Always (System Audio)"
                                    sublabel: "React to any sound on your desktop even without a tagged MPRIS player"
                                    cfgKey: "VisualizerAlwaysListen"
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    QQC2.Label { text: "Daemon Port:"; color: "#CBD5E1"; Layout.fillWidth: true }
                                    QQC2.SpinBox {
                                        from: 1024
                                        to: 65535
                                        value: Number(cfgMap.BackendPort || 47321)
                                        onValueModified: {
                                            appBackend.setConfigValue("BackendPort", value);
                                            if (studioWin.liveBridge)
                                                studioWin.liveBridge.setBackendPort(value);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // TAB 4: Ignored Apps & Audio Stream Filter
                    InspectorPage {
                        ColumnLayout {
                            width: parent.width
                            spacing: 12

                            SectionCard {
                                Layout.margins: 12
                                Layout.bottomMargin: 0
                                heading: "Ignored Apps & Wildcard Patterns"

                                QQC2.Label {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: 12
                                    color: "#94A3B8"
                                    text: "Add app names or glob wildcards (*, ?). Example: nectarlink* ignores nectarlink, nectarlink-desktop, and nectarlink-cli — preventing both lyrics and audio output from triggering the widget or lock screen."
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    QQC2.TextField {
                                        id: newPatternInput
                                        Layout.fillWidth: true
                                        placeholderText: "e.g. nectarlink*, kdeconnect, *cli"
                                        onAccepted: {
                                            appBackend.addIgnorePattern(text);
                                            text = "";
                                        }
                                    }
                                    QQC2.Button {
                                        text: "+ Add Rule"
                                        onClicked: {
                                            appBackend.addIgnorePattern(newPatternInput.text);
                                            newPatternInput.text = "";
                                        }
                                    }
                                }

                                QQC2.Label {
                                    text: "Active Pattern List (comma-separated):"
                                    color: "#CBD5E1"
                                    font.pixelSize: 12
                                }
                                QQC2.TextField {
                                    Layout.fillWidth: true
                                    text: String(cfgMap.IgnoredApps || "")
                                    placeholderText: "No apps ignored yet"
                                    onEditingFinished: appBackend.setConfigValue("IgnoredApps", text)
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Repeater {
                                        model: String(cfgMap.IgnoredApps || "")
                                            .split(/[,;\n]+/)
                                            .map(function(s) { return s.trim(); })
                                            .filter(function(s) { return s.length > 0; })
                                        delegate: Rectangle {
                                            required property string modelData
                                            implicitWidth: chipRow.implicitWidth + 16
                                            implicitHeight: 28
                                            radius: 14
                                            color: "#2E1A47"
                                            border.width: 1
                                            border.color: "#8B5CF6"

                                            RowLayout {
                                                id: chipRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                QQC2.Label {
                                                    text: modelData
                                                    color: "#EDE9FE"
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                }
                                                QQC2.Label {
                                                    text: "✕"
                                                    color: "#C4B5FD"
                                                    font.pixelSize: 11
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: appBackend.removeIgnorePattern(modelData)
                                            }
                                        }
                                    }
                                }
                            }

                            SectionCard {
                                Layout.margins: 12
                                Layout.topMargin: 0
                                heading: "Detected Active Media & Audio Apps"

                                RowLayout {
                                    Layout.fillWidth: true
                                    QQC2.Label {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        font.pixelSize: 11
                                        color: "#8896AE"
                                        text: studioWin.liveBridge && studioWin.liveBridge.audioSuppressedByIgnore
                                            ? "Currently suppressing audio output from ignored app(s)."
                                            : "Click any detected app below to ignore it immediately:"
                                    }
                                    QQC2.Button {
                                        text: "Scan Apps"
                                        onClicked: appBackend.refreshDetectedApps()
                                    }
                                }

                                QQC2.Label {
                                    visible: appBackend.detectedApps.length === 0
                                    text: "No active third-party media/audio streams detected right now."
                                    color: "#64748B"
                                    font.pixelSize: 12
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Repeater {
                                        model: appBackend.detectedApps
                                        delegate: QQC2.Button {
                                            required property string modelData
                                            text: "+ " + modelData
                                            font.pixelSize: 11
                                            onClicked: appBackend.addIgnorePattern(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Bottom Action Footer
    footer: Rectangle {
        height: 58
        color: "#0E131F"
        border.width: 1
        border.color: "#1E2638"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 12

            QQC2.Label {
                text: appBackend.dirty
                    ? "Unsaved changes — preview updated live"
                    : ("Synced with " + appBackend.rcFilePath)
                color: appBackend.dirty ? "#FBBF24" : "#94A3B8"
                font.pixelSize: 12
                Layout.fillWidth: true
                elide: Text.ElideMiddle
            }

            QQC2.Button {
                text: "Reset Defaults"
                onClicked: appBackend.resetDefaults()
            }

            QQC2.Button {
                text: "Test Lock Screen (Win+L Preview)"
                onClicked: appBackend.launchLockTest()
            }

            StudioPillButton {
                active: appBackend.dirty
                activeColor: "#7C3AED"
                idleColor: "#1E293B"
                idleBorder: "#334155"
                text: appBackend.dirty ? "Save & Apply *" : "Saved"
                font.bold: true
                onClicked: appBackend.saveConfig()
            }
        }
    }
}
