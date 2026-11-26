import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../code/clockFormat.js" as ClockFmt

Item {
    id: clockRoot

    property string formatString: "hh:mm am/pm\nddd, MMM dd"
    property int baseFontSize: 32
    property string fontFamily: ""
    property int fontWeight: Font.Bold
    property color textColor: "#FFFFFF"
    property color secondaryColor: Qt.rgba(1, 1, 1, 0.82)
    property color shadowColor: Qt.rgba(0, 0, 0, 0.8)
    property string alignment: "center" // "left" | "center" | "right"
    property string verticalAlignment: "middle" // "top" | "middle" | "bottom"
    property bool neonGlow: false
    property color accentColor: "#8B5CF6"
    property real glowIntensity: 0.75
    property int lineSpacing: 4
    property bool outlineEnabled: false
    property color outlineColor: Qt.rgba(0.02, 0.03, 0.06, 0.94)
    property int outlineWidth: 2

    readonly property int clampedOutlineW: outlineEnabled ? Math.max(1, Math.min(4, outlineWidth)) : 0
    readonly property var outlineOffsets: {
        var w = clampedOutlineW;
        if (w <= 1) return [];
        var d = w - 1;
        if (d === 1) return [[-1, 0], [1, 0], [0, -1], [0, 1]];
        var diag = Math.round(d * 0.72 * 10) / 10;
        return [[-d, 0], [d, 0], [0, -d], [0, d], [-diag, -diag], [diag, -diag], [-diag, diag], [diag, diag]];
    }

    property var currentDate: new Date()
    readonly property var parsedLines: ClockFmt.parseLines(formatString, currentDate, baseFontSize)
    readonly property rect contentBounds: Qt.rect(clockCol.x, clockCol.y, clockCol.width, clockCol.height)

    implicitWidth: clockCol.implicitWidth
    implicitHeight: clockCol.implicitHeight

    Timer {
        interval: ClockFmt.usesSeconds(clockRoot.formatString) ? 1000 : 1500
        repeat: true
        running: clockRoot.visible
        triggeredOnStart: true
        onTriggered: clockRoot.currentDate = new Date()
    }

    Column {
        id: clockCol
        width: implicitWidth
        spacing: clockRoot.lineSpacing
        x: {
            if (clockRoot.alignment === "left")
                return 0;
            if (clockRoot.alignment === "right")
                return Math.max(0, clockRoot.width - width);
            return Math.max(0, (clockRoot.width - width) / 2);
        }
        y: {
            if (clockRoot.verticalAlignment === "top")
                return 0;
            if (clockRoot.verticalAlignment === "bottom")
                return Math.max(0, clockRoot.height - height);
            return Math.max(0, (clockRoot.height - height) / 2);
        }
        visible: false

        Repeater {
            model: clockRoot.parsedLines
            delegate: Item {
                id: lineContainer
                required property var modelData
                required property int index

                width: Math.max(clockCol.implicitWidth, rowLayout.implicitWidth)
                height: rowLayout.implicitHeight

                RowLayout {
                    id: rowLayout
                    spacing: 0
                    x: {
                        if (clockRoot.alignment === "left")
                            return 0;
                        if (clockRoot.alignment === "right")
                            return Math.max(0, parent.width - width);
                        return Math.max(0, (parent.width - width) / 2);
                    }

                    Repeater {
                        model: lineContainer.modelData
                        delegate: Text {
                            id: clockTok
                            required property var modelData
                            Layout.alignment: Qt.AlignBaseline
                            padding: clockRoot.outlineEnabled ? Math.max(2, clockRoot.clampedOutlineW) : 0
                            text: modelData.text
                            font.family: clockRoot.fontFamily
                            font.pixelSize: modelData.size
                            font.weight: lineContainer.index === 0 ? clockRoot.fontWeight : Font.Medium
                            style: clockRoot.outlineEnabled ? Text.Outline : Text.Normal
                            styleColor: clockRoot.outlineColor
                            color: lineContainer.index === 0 ? clockRoot.textColor : clockRoot.secondaryColor

                            Repeater {
                                model: clockRoot.outlineOffsets
                                delegate: Text {
                                    required property var modelData
                                    x: modelData[0]
                                    y: modelData[1]
                                    z: -1
                                    padding: clockTok.padding
                                    text: clockTok.text
                                    font: clockTok.font
                                    style: Text.Outline
                                    styleColor: clockRoot.outlineColor
                                    color: clockRoot.outlineColor
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    MultiEffect {
        x: clockCol.x
        y: clockCol.y
        width: clockCol.width
        height: clockCol.height
        source: clockCol
        shadowEnabled: clockRoot.neonGlow || !clockRoot.outlineEnabled
        shadowColor: clockRoot.neonGlow ? clockRoot.accentColor : clockRoot.shadowColor
        shadowBlur: clockRoot.neonGlow ? Math.min(1.0, 0.55 * clockRoot.glowIntensity) : 0.45
        shadowOpacity: clockRoot.neonGlow ? Math.min(1.0, 0.9 * clockRoot.glowIntensity) : 0.85
        shadowHorizontalOffset: 0
        shadowVerticalOffset: clockRoot.neonGlow ? 0 : 2
    }
}
