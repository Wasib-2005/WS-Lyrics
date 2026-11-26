import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: root

    property alias cfg_clickLineToSeek: clickSeekCheck.checked
    property string cfg_playerPriority
    property alias cfg_ignoredPlayers: ignoredField.text
    property alias cfg_globalOffsetMs: globalOffsetSpin.value
    property alias cfg_rememberPerTrackOffset: perTrackOffsetCheck.checked
    property alias cfg_backendPort: portSpin.value
    property alias cfg_debugMode: debugCheck.checked

    Kirigami.FormLayout {
        Layout.fillWidth: true

        CheckBox {
            id: clickSeekCheck
            Kirigami.FormData.label: i18n("Interaction:")
            text: i18n("Click any synced lyric or subtitle line to seek to that timestamp")
        }

        ComboBox {
            Kirigami.FormData.label: i18n("Player Priority:")
            textRole: "label"
            valueRole: "id"
            model: [
                { id: "auto", label: i18n("Auto (Prefer currently playing, slight music-app preference)") },
                { id: "prefer_music", label: i18n("Prefer Music Apps (Spotify, Namida, Elisa, etc. over browsers)") },
                { id: "prefer_playing", label: i18n("Strictly Active Playing Player") }
            ]
            currentIndex: {
                if (root.cfg_playerPriority === "prefer_music")
                    return 1;
                if (root.cfg_playerPriority === "prefer_playing")
                    return 2;
                return 0;
            }
            onActivated: root.cfg_playerPriority = currentValue
        }

        TextField {
            id: ignoredField
            Kirigami.FormData.label: i18n("Ignored Apps / Players:")
            Layout.fillWidth: true
            placeholderText: i18n("e.g. nectarlink*, kdeconnect, *cli")
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font.pixelSize: 11
            opacity: 0.72
            text: i18n("Supports * and ? wildcards (for example, nectarlink* ignores nectarlink-desktop and nectarlink-cli). Matching apps are ignored for lyrics and audio reactive visuals on both the widget and lock screen.")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Timing & Cache")
        }

        SpinBox {
            id: globalOffsetSpin
            Kirigami.FormData.label: i18n("Global Timing Offset (ms):")
            from: -15000
            to: 15000
            stepSize: 100
        }

        CheckBox {
            id: perTrackOffsetCheck
            Kirigami.FormData.label: i18n("Per-Track Offset:")
            text: i18n("Remember offset adjustments separately for each song or video")
        }

        SpinBox {
            id: portSpin
            Kirigami.FormData.label: i18n("Backend Port:")
            from: 1024
            to: 65535
        }

        CheckBox {
            id: debugCheck
            Kirigami.FormData.label: i18n("Diagnostics:")
            text: i18n("Enable verbose logging")
        }

        Button {
            Kirigami.FormData.label: i18n("Lyrics Cache:")
            text: i18n("Clear Cached Lyrics & Subtitles")
            icon.name: "edit-clear"
            onClicked: {
                var xhr = new XMLHttpRequest();
                xhr.open("POST", "http://127.0.0.1:" + root.cfg_backendPort + "/control", true);
                xhr.setRequestHeader("Content-Type", "application/json");
                xhr.send(JSON.stringify({ action: "clear_cache" }));
                clearNotice.visible = true;
            }
        }

        Label {
            id: clearNotice
            visible: false
            text: i18n("Cache cleared.")
            color: Kirigami.Theme.positiveTextColor
        }
    }
}
