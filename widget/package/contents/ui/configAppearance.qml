import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import "code/clockFormat.js" as ClockFmt
import "code/themes.js" as Themes
import "components"

KCM.SimpleKCM {
    id: root

    property alias cfg_onlyLyricsMode: onlyLyricsCheck.checked
    property alias cfg_onlyLyricsDynamicColor: dynamicColorCheck.checked
    property alias cfg_onlyLyricsShowClockWhenIdle: showClockCheck.checked
    property alias cfg_onlyLyricsShowClockOnPause: showClockOnPauseCheck.checked
    property alias cfg_clockFormat: clockFormatEdit.text
    property alias cfg_clockBaseFontSize: clockBaseSizeSpin.value
    property string cfg_visualTheme
    property string cfg_desktopWidgetBg
    property alias cfg_useCustomAccent: customAccentCheck.checked
    property string cfg_customAccentColor
    property alias cfg_cardOpacity: opacitySlider.value
    property alias cfg_cornerRadius: radiusSpin.value
    property alias cfg_fontFamily: fontFamilyField.text
    property alias cfg_fontSize: fontSizeSpin.value
    property alias cfg_panelFontSize: panelFontSizeSpin.value
    property int cfg_fontWeight
    property alias cfg_effectTextOutline: textOutlineCheck.checked
    property string cfg_effectTextOutlineColor: ""
    property alias cfg_effectTextOutlineWidth: outlineWidthSpin.value
    property alias cfg_lineSpacing: lineSpacingSpin.value
    property alias cfg_contextLinesOpacity: contextOpacitySlider.value
    property string cfg_textAlignment
    property string cfg_verticalAlignment
    property string cfg_autoSizeMode
    property alias cfg_maxAutoWidth: maxAutoWidthSpin.value
    property alias cfg_maxAutoHeight: maxAutoHeightSpin.value

    Kirigami.FormLayout {
        Layout.fillWidth: true

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Only Lyrics Mode")
        }

        CheckBox {
            id: onlyLyricsCheck
            Kirigami.FormData.label: i18n("Only Lyrics:")
            text: i18n("No background, no UI — floating lyrics text only (right-click to configure)")
        }

        CheckBox {
            id: dynamicColorCheck
            enabled: onlyLyricsCheck.checked
            Kirigami.FormData.label: i18n("Background Color:")
            text: i18n("Dynamic text color adapted to wallpaper / panel behind widget")
        }

        CheckBox {
            id: showClockCheck
            enabled: onlyLyricsCheck.checked
            Kirigami.FormData.label: i18n("No-Lyrics Fallback:")
            text: i18n("Show custom time & date when no lyrics are active")
        }

        CheckBox {
            id: showClockOnPauseCheck
            enabled: onlyLyricsCheck.checked && showClockCheck.checked
            Kirigami.FormData.label: i18n("When Paused:")
            text: i18n("Switch to clock when the song / video is paused")
        }

        ColumnLayout {
            enabled: onlyLyricsCheck.checked && showClockCheck.checked
            Kirigami.FormData.label: i18n("Clock Format:")
            Layout.fillWidth: true
            spacing: 6

            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: 82

                TextArea {
                    id: clockFormatEdit
                    wrapMode: TextEdit.Wrap
                    placeholderText: "hh:mm am/pm\nddd, MMM dd"
                    font.family: "monospace"
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: ClockFmt.CLOCK_PRESETS
                    delegate: Button {
                        required property var modelData
                        text: modelData.label.split(" (")[0]
                        ToolTip.visible: hovered
                        ToolTip.text: modelData.format.replace(/\n/g, " ↵ ")
                        onClicked: clockFormatEdit.text = modelData.format
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.74
                font: Kirigami.Theme.smallFont
                text: i18n("Tokens: hh (12h), HH (24h), mm, ss, am/pm, AM/PM, d/dd (day), ddd/dddd (weekday), M/MM/MMM/MMMM (month), yy/yyyy. Add [size] after any token, e.g. hh[48]:mm[44] or new lines.")
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(64, clockPreview.implicitHeight + 24)
                radius: 8
                color: Qt.rgba(Kirigami.Theme.backgroundColor.r, Kirigami.Theme.backgroundColor.g, Kirigami.Theme.backgroundColor.b, 0.7)
                border.width: 1
                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.2)

                ClockOverlay {
                    id: clockPreview
                    anchors.centerIn: parent
                    width: parent.width - 16
                    formatString: clockFormatEdit.text
                    baseFontSize: clockBaseSizeSpin.value
                    fontFamily: fontFamilyField.text
                    fontWeight: root.cfg_fontWeight || 700
                    textColor: Kirigami.Theme.textColor
                    secondaryColor: Kirigami.Theme.disabledTextColor
                    shadowColor: Qt.rgba(0, 0, 0, 0.25)
                    alignment: root.cfg_textAlignment || "center"
                    verticalAlignment: root.cfg_verticalAlignment || "middle"
                    outlineEnabled: textOutlineCheck.checked
                    outlineWidth: outlineWidthSpin.value
                    outlineColor: Themes.autoOutlineColor(Kirigami.Theme.textColor, root.cfg_effectTextOutlineColor)
                }
            }
        }

        SpinBox {
            id: clockBaseSizeSpin
            enabled: onlyLyricsCheck.checked && showClockCheck.checked
            Kirigami.FormData.label: i18n("Clock Default Size:")
            from: 10
            to: 160
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Text Alignment, Font Size & Auto-Sizing")
        }

        ButtonGroup { id: hAlignGroup }
        ButtonGroup { id: vAlignGroup }

        RowLayout {
            Kirigami.FormData.label: i18n("Align Text:")
            spacing: 6
            Button {
                ButtonGroup.group: hAlignGroup
                text: i18n("Left")
                checkable: true
                checked: root.cfg_textAlignment === "left"
                onToggled: if (checked) root.cfg_textAlignment = "left"
            }
            Button {
                ButtonGroup.group: hAlignGroup
                text: i18n("Middle")
                checkable: true
                checked: root.cfg_textAlignment === "center" || root.cfg_textAlignment === ""
                onToggled: if (checked) root.cfg_textAlignment = "center"
            }
            Button {
                ButtonGroup.group: hAlignGroup
                text: i18n("Right")
                checkable: true
                checked: root.cfg_textAlignment === "right"
                onToggled: if (checked) root.cfg_textAlignment = "right"
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Vertical Align:")
            spacing: 6
            Button {
                ButtonGroup.group: vAlignGroup
                text: i18n("Top")
                checkable: true
                checked: root.cfg_verticalAlignment === "top"
                onToggled: if (checked) root.cfg_verticalAlignment = "top"
            }
            Button {
                ButtonGroup.group: vAlignGroup
                text: i18n("Middle")
                checkable: true
                checked: root.cfg_verticalAlignment === "middle" || root.cfg_verticalAlignment === ""
                onToggled: if (checked) root.cfg_verticalAlignment = "middle"
            }
            Button {
                ButtonGroup.group: vAlignGroup
                text: i18n("Bottom")
                checkable: true
                checked: root.cfg_verticalAlignment === "bottom"
                onToggled: if (checked) root.cfg_verticalAlignment = "bottom"
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Lyric Font Size:")
            SpinBox {
                id: fontSizeSpin
                from: 10
                to: 72
            }
            Label {
                text: i18n("px (Desktop / Popup)")
                opacity: 0.72
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Panel Font Size:")
            SpinBox {
                id: panelFontSizeSpin
                from: 9
                to: 32
            }
            Label {
                text: i18n("px (Top / Bottom Panel)")
                opacity: 0.72
            }
        }

        ComboBox {
            Kirigami.FormData.label: i18n("Auto-Size Widget:")
            textRole: "label"
            valueRole: "id"
            model: [
                { id: "manual", label: i18n("Manual (Resize width & height freely)") },
                { id: "height", label: i18n("Auto Height (Fit height to font size & text)") },
                { id: "width", label: i18n("Auto Width (Fit width to font size & text)") },
                { id: "both", label: i18n("Auto Both (Fit both width & height)") }
            ]
            currentIndex: {
                if (root.cfg_autoSizeMode === "height")
                    return 1;
                if (root.cfg_autoSizeMode === "width")
                    return 2;
                if (root.cfg_autoSizeMode === "both")
                    return 3;
                return 0;
            }
            onActivated: root.cfg_autoSizeMode = currentValue
        }

        RowLayout {
            visible: root.cfg_autoSizeMode !== "manual" && root.cfg_autoSizeMode !== ""
            Kirigami.FormData.label: i18n("Auto-Size Limits:")
            Label { text: i18n("Max Width:") }
            SpinBox {
                id: maxAutoWidthSpin
                from: 180
                to: 1600
                stepSize: 20
            }
            Label { text: i18n("Max Height:") }
            SpinBox {
                id: maxAutoHeightSpin
                from: 100
                to: 1200
                stepSize: 20
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Theme & Colors")
        }

        ComboBox {
            id: themeCombo
            enabled: !onlyLyricsCheck.checked
            Kirigami.FormData.label: i18n("Visual Theme:")
            textRole: "name"
            valueRole: "id"
            model: Themes.THEME_LIST
            currentIndex: {
                for (var i = 0; i < Themes.THEME_LIST.length; i++) {
                    if (Themes.THEME_LIST[i].id === root.cfg_visualTheme)
                        return i;
                }
                return 0;
            }
            onActivated: root.cfg_visualTheme = currentValue
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.72
            font: Kirigami.Theme.smallFont
            text: Themes.THEME_LIST[Math.max(0, themeCombo.currentIndex)].desc
        }

        ComboBox {
            Kirigami.FormData.label: i18n("Desktop Frame:")
            textRole: "label"
            valueRole: "id"
            model: [
                { id: "transparent", label: i18n("Theme Native (No extra Plasma box)") },
                { id: "shadow", label: i18n("Transparent with Plasma Shadow") },
                { id: "standard", label: i18n("Standard KDE Plasma Background") }
            ]
            currentIndex: {
                if (root.cfg_desktopWidgetBg === "shadow")
                    return 1;
                if (root.cfg_desktopWidgetBg === "standard")
                    return 2;
                return 0;
            }
            onActivated: root.cfg_desktopWidgetBg = currentValue
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Accent Color:")
            CheckBox {
                id: customAccentCheck
                text: i18n("Use custom color (unchecked = adaptive from cover art)")
            }
        }

        RowLayout {
            enabled: customAccentCheck.checked
            Kirigami.FormData.label: i18n("Custom Accent:")
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 6
                color: root.cfg_customAccentColor
                border.width: 1
                border.color: Kirigami.Theme.textColor
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: accentColorDialog.open()
                }
            }
            TextField {
                text: root.cfg_customAccentColor
                maximumLength: 9
                onTextEdited: root.cfg_customAccentColor = text
            }
            Button {
                text: i18n("Pick...")
                onClicked: accentColorDialog.open()
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Card Opacity:")
            Slider {
                id: opacitySlider
                from: 0.1
                to: 1.0
                stepSize: 0.02
            }
            Label {
                text: Math.round(opacitySlider.value * 100) + "%"
            }
        }

        SpinBox {
            id: radiusSpin
            Kirigami.FormData.label: i18n("Corner Radius:")
            from: 0
            to: 36
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Typography")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Font Family:")
            TextField {
                id: fontFamilyField
                placeholderText: i18n("System default")
            }
            Button {
                text: i18n("Choose...")
                onClicked: fontPicker.open()
            }
        }

        ComboBox {
            Kirigami.FormData.label: i18n("Active Line Weight:")
            textRole: "label"
            valueRole: "val"
            model: [
                { val: 400, label: i18n("Regular (400)") },
                { val: 600, label: i18n("Semi-Bold (600)") },
                { val: 700, label: i18n("Bold (700)") },
                { val: 800, label: i18n("Extra-Bold (800)") }
            ]
            currentIndex: {
                var weights = [400, 600, 700, 800];
                var idx = weights.indexOf(root.cfg_fontWeight);
                return idx >= 0 ? idx : 2;
            }
            onActivated: root.cfg_fontWeight = currentValue
        }

        CheckBox {
            id: textOutlineCheck
            Kirigami.FormData.label: i18n("Text Outline:")
            text: i18n("Add crisp contrasting outline around lyrics, clock & panel text")
        }

        RowLayout {
            visible: textOutlineCheck.checked
            Kirigami.FormData.label: i18n("Outline Style:")
            spacing: 8
            SpinBox {
                id: outlineWidthSpin
                from: 1
                to: 4
                value: 2
                textFromValue: function(val) { return val + " px"; }
            }
            Button {
                checked: root.cfg_effectTextOutlineColor.length === 0
                checkable: true
                text: i18n("Auto Contrast")
                onClicked: root.cfg_effectTextOutlineColor = ""
            }
            Button {
                text: root.cfg_effectTextOutlineColor.length > 0
                    ? i18n("Color (%1)", root.cfg_effectTextOutlineColor)
                    : i18n("Custom Color...")
                onClicked: outlineColorDialog.open()
            }
        }

        SpinBox {
            id: lineSpacingSpin
            Kirigami.FormData.label: i18n("Line Spacing:")
            from: 4
            to: 40
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Inactive Line Opacity:")
            Slider {
                id: contextOpacitySlider
                from: 0.15
                to: 0.85
                stepSize: 0.02
            }
            Label {
                text: Math.round(contextOpacitySlider.value * 100) + "%"
            }
        }
    }

    ColorDialog {
        id: accentColorDialog
        selectedColor: root.cfg_customAccentColor
        onAccepted: root.cfg_customAccentColor = selectedColor.toString()
    }

    ColorDialog {
        id: outlineColorDialog
        title: i18n("Select Text Outline Color")
        selectedColor: root.cfg_effectTextOutlineColor.length > 0 ? root.cfg_effectTextOutlineColor : "#05080F"
        onAccepted: root.cfg_effectTextOutlineColor = selectedColor.toString()
    }

    FontDialog {
        id: fontPicker
        onAccepted: {
            if (selectedFont && selectedFont.family) {
                root.cfg_fontFamily = selectedFont.family;
            }
        }
    }
}
