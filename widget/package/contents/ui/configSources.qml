import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: root

    property string cfg_youtubeMode
    property alias cfg_preferredSubtitleLang: prefLangField.text
    property alias cfg_translationLang: transLangField.text
    property alias cfg_enableLrclib: lrclibCheck.checked
    property alias cfg_enableYouTubeCaptions: ytCaptionsCheck.checked
    property alias cfg_enableYouTubeSearchFallback: ytSearchCheck.checked
    property alias cfg_enableLocalFiles: localFilesCheck.checked
    property alias cfg_enableEmbeddedTags: embeddedTagsCheck.checked
    property alias cfg_customLyricsDirs: customDirsField.text

    Kirigami.FormLayout {
        Layout.fillWidth: true

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("YouTube & YouTube Music")
        }

        ComboBox {
            Kirigami.FormData.label: i18n("YouTube Mode:")
            textRole: "label"
            valueRole: "id"
            model: [
                { id: "smart", label: i18n("Smart Mode (Synced Lyrics for music, CC Subtitles for videos)") },
                { id: "lyrics", label: i18n("Prefer Song Lyrics (LRCLIB)") },
                { id: "subtitles", label: i18n("Prefer YouTube Subtitles / CC") }
            ]
            currentIndex: {
                if (root.cfg_youtubeMode === "lyrics")
                    return 1;
                if (root.cfg_youtubeMode === "subtitles")
                    return 2;
                return 0;
            }
            onActivated: root.cfg_youtubeMode = currentValue
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Preferred Subtitle Language:")
            TextField {
                id: prefLangField
                placeholderText: "en, ja, ko, es, bn, auto..."
                implicitWidth: 120
            }
            Label {
                opacity: 0.72
                text: i18n("ISO code (e.g. en, ja, bn) or 'auto'")
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Second Line Translation:")
            TextField {
                id: transLangField
                placeholderText: i18n("Optional (e.g. en)")
                implicitWidth: 120
            }
            Label {
                opacity: 0.72
                text: i18n("Auto-translate YouTube CC as second line")
            }
        }

        CheckBox {
            id: ytCaptionsCheck
            Kirigami.FormData.label: i18n("YouTube Providers:")
            text: i18n("Enable YouTube Captions / Subtitles (word-synced when available)")
        }

        CheckBox {
            id: ytSearchCheck
            text: i18n("Resolve YouTube video ID by title search if browser hides URL")
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.75
            font: Kirigami.Theme.smallFont
            text: i18n("Tip: Firefox, Brave & Chrome work automatically via YouTube thumbnail IDs and search fallback. Installing the Plasma Browser Integration browser extension provides exact URLs on any video/tab.")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Music Players & Local Lyrics")
        }

        CheckBox {
            id: lrclibCheck
            Kirigami.FormData.label: i18n("Online Lyrics:")
            text: i18n("Fetch synced & plain lyrics from LRCLIB (Spotify, YouTube Music, Namida, etc.)")
        }

        CheckBox {
            id: localFilesCheck
            Kirigami.FormData.label: i18n("Local Files:")
            text: i18n("Load sidecar .lrc / .srt / .vtt files next to media or in custom folders")
        }

        CheckBox {
            id: embeddedTagsCheck
            text: i18n("Read embedded lyrics inside MP3 (USLT/SYLT), FLAC, OGG, Opus & M4A tags")
        }

        TextField {
            id: customDirsField
            Kirigami.FormData.label: i18n("Extra Lyrics Folders:")
            Layout.fillWidth: true
            placeholderText: "~/Lyrics,~/Music/Lyrics,~/.lyrics"
        }
    }
}
