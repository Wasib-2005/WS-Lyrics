import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: root

    property string cfg_displayMode
    property string cfg_panelDisplayMode
    property alias cfg_panelMinWidth: panelMinSpin.value
    property alias cfg_panelMaxWidth: panelMaxSpin.value
    property alias cfg_panelExpanding: panelExpandCheck.checked
    property alias cfg_panelShowArt: panelArtCheck.checked
    property alias cfg_panelShowIcon: panelIconCheck.checked
    property string cfg_panelClickAction
    property alias cfg_panelHideWhenIdle: panelHideCheck.checked

    property alias cfg_showAlbumArt: showArtCheck.checked
    property alias cfg_showHeaderInfo: showHeaderCheck.checked
    property alias cfg_showPlayerControls: showControlsCheck.checked
    property alias cfg_showOffsetControls: showOffsetCheck.checked
    property alias cfg_showSourceBadge: showBadgeCheck.checked
    property alias cfg_showTranslationLine: showTransCheck.checked

    Kirigami.FormLayout {
        Layout.fillWidth: true

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Desktop & Popup View")
        }

        ComboBox {
            Kirigami.FormData.label: i18n("Lyric Display Mode:")
            textRole: "label"
            valueRole: "id"
            model: [
                { id: "multiline", label: i18n("Multi-Line Auto-Scrolling Stage") },
                { id: "dualline", label: i18n("Dual-Line Spotlight (Current + Next)") },
                { id: "singleline", label: i18n("Single-Line Spotlight") }
            ]
            currentIndex: {
                if (root.cfg_displayMode === "dualline")
                    return 1;
                if (root.cfg_displayMode === "singleline")
                    return 2;
                return 0;
            }
            onActivated: root.cfg_displayMode = currentValue
        }

        CheckBox {
            id: showHeaderCheck
            Kirigami.FormData.label: i18n("Visible Elements:")
            text: i18n("Show track title, artist & player switcher header")
        }
        CheckBox {
            id: showArtCheck
            text: i18n("Show album art / video thumbnail")
        }
        CheckBox {
            id: showControlsCheck
            text: i18n("Show seek bar & playback buttons")
        }
        CheckBox {
            id: showOffsetCheck
            text: i18n("Show timing offset editor (-0.5 / +0.5s)")
        }
        CheckBox {
            id: showBadgeCheck
            text: i18n("Show Lyrics / CC source badge")
        }
        CheckBox {
            id: showTransCheck
            text: i18n("Show secondary / translated line")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Panel Bar")
        }

        ComboBox {
            Kirigami.FormData.label: i18n("Panel Mode:")
            textRole: "label"
            valueRole: "id"
            model: [
                { id: "singleline", label: i18n("Single-Line Pill") },
                { id: "dualline", label: i18n("Dual-Line (Lyric + Translation/Track)") },
                { id: "compact_pill", label: i18n("Minimal Pill (Text + Equalizer only)") }
            ]
            currentIndex: {
                if (root.cfg_panelDisplayMode === "dualline")
                    return 1;
                if (root.cfg_panelDisplayMode === "compact_pill")
                    return 2;
                return 0;
            }
            onActivated: root.cfg_panelDisplayMode = currentValue
        }

        SpinBox {
            id: panelMinSpin
            Kirigami.FormData.label: i18n("Panel Min Width (px):")
            from: 80
            to: 500
            stepSize: 10
        }

        SpinBox {
            id: panelMaxSpin
            Kirigami.FormData.label: i18n("Panel Max Width (px):")
            from: 140
            to: 900
            stepSize: 20
        }

        CheckBox {
            id: panelExpandCheck
            Kirigami.FormData.label: i18n("Panel Sizing:")
            text: i18n("Expand to fill remaining space in panel")
        }

        CheckBox {
            id: panelArtCheck
            text: i18n("Show cover thumbnail in panel")
        }

        CheckBox {
            id: panelIconCheck
            text: i18n("Show player icon when no thumbnail")
        }

        CheckBox {
            id: panelHideCheck
            text: i18n("Auto-hide panel widget when no player is active")
        }

        ComboBox {
            Kirigami.FormData.label: i18n("Panel Left Click:")
            textRole: "label"
            valueRole: "id"
            model: [
                { id: "popup", label: i18n("Open Full Lyrics Popup (Middle-click Play/Pause)") },
                { id: "playpause", label: i18n("Toggle Play / Pause") },
                { id: "none", label: i18n("Do Nothing") }
            ]
            currentIndex: {
                if (root.cfg_panelClickAction === "playpause")
                    return 1;
                if (root.cfg_panelClickAction === "none")
                    return 2;
                return 0;
            }
            onActivated: root.cfg_panelClickAction = currentValue
        }
    }
}
