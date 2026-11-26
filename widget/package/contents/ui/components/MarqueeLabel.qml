import QtQuick
import QtQuick.Effects

Item {
    id: root
    property string text: ""
    property color textColor: "#FFFFFF"
    property color dimColor: Qt.rgba(1, 1, 1, 0.45)
    property color accentColor: "#8B5CF6"
    property bool karaokeSweep: true
    property real progress: 0.0
    property bool marqueeEnabled: true
    property bool neonGlow: false
    property real glowIntensity: 0.75
    property string fontFamily: ""
    property int fontSize: 13
    property int fontWeight: Font.Bold
    property string alignment: "center"
    property real animationSpeed: 1.0
    property bool outlineEnabled: false
    property color outlineColor: Qt.rgba(0.02, 0.03, 0.06, 0.94)
    property int outlineWidth: 1

    readonly property real textWidth: baseLabel.implicitWidth
    readonly property bool overflows: textWidth > width + 2

    function restX() {
        if (overflows || alignment === "left")
            return 0;
        if (alignment === "right")
            return Math.max(0, width - textWidth);
        return Math.max(0, (width - textWidth) / 2);
    }

    implicitWidth: Math.min(textWidth + 6, 380)
    implicitHeight: baseLabel.implicitHeight + (root.outlineEnabled ? 6 : 4)
    clip: root.marqueeEnabled && root.overflows

    onTextChanged: {
        scrollAnim.stop();
        trackItem.x = restX();
        if (marqueeEnabled && overflows) {
            startDelay.restart();
        }
    }

    onOverflowsChanged: {
        scrollAnim.stop();
        trackItem.x = restX();
        if (marqueeEnabled && overflows) {
            startDelay.restart();
        }
    }

    onWidthChanged: {
        if (!overflows) {
            scrollAnim.stop();
            trackItem.x = restX();
        }
    }

    onAlignmentChanged: {
        if (!overflows) {
            trackItem.x = restX();
        }
    }

    Timer {
        id: startDelay
        interval: 900
        repeat: false
        onTriggered: {
            if (root.marqueeEnabled && root.overflows) {
                scrollAnim.restart();
            }
        }
    }

    SequentialAnimation {
        id: scrollAnim
        loops: Animation.Infinite
        PauseAnimation { duration: 700 }
        NumberAnimation {
            target: trackItem
            property: "x"
            from: 0
            to: Math.min(0, root.width - root.textWidth - 8)
            duration: Math.max(1500, Math.round((root.textWidth - root.width + 40) * 28 / Math.max(0.4, root.animationSpeed)))
            easing.type: Easing.InOutSine
        }
        PauseAnimation { duration: 1100 }
        NumberAnimation {
            target: trackItem
            property: "x"
            to: 0
            duration: Math.max(900, Math.round((root.textWidth - root.width + 40) * 16 / Math.max(0.4, root.animationSpeed)))
            easing.type: Easing.InOutSine
        }
    }

    Item {
        id: trackItem
        width: root.textWidth
        height: root.height
        x: root.restX()

        Text {
            id: baseLabel
            y: 2
            width: (!root.marqueeEnabled && root.overflows) ? root.width : implicitWidth
            text: root.text
            font.family: root.fontFamily
            font.pixelSize: root.fontSize
            font.weight: root.fontWeight
            style: root.outlineEnabled ? Text.Outline : Text.Normal
            styleColor: root.outlineColor
            color: root.karaokeSweep ? root.dimColor : root.textColor
            elide: root.marqueeEnabled ? Text.ElideNone : Text.ElideRight
            maximumLineCount: 1
            visible: !root.neonGlow || root.karaokeSweep
        }

        // Sub-pixel left-to-right karaoke fill sweep
        Item {
            id: sweepClip
            visible: root.karaokeSweep
            clip: true
            y: -4
            height: parent.height + 8
            width: Math.max(0, Math.min(baseLabel.width + 6, baseLabel.width * root.progress + (root.progress >= 0.98 ? 6 : 0)))

            Text {
                id: sweepLabel
                y: 6
                width: baseLabel.width
                text: root.text
                font.family: root.fontFamily
                font.pixelSize: root.fontSize
                font.weight: root.fontWeight
                style: root.outlineEnabled ? Text.Outline : Text.Normal
                styleColor: root.outlineColor
                color: root.textColor
                elide: baseLabel.elide
                maximumLineCount: 1
                visible: !root.neonGlow
            }

            MultiEffect {
                anchors.fill: sweepLabel
                source: sweepLabel
                visible: root.neonGlow
                shadowEnabled: true
                shadowColor: root.accentColor
                shadowBlur: Math.min(1.0, 0.45 * root.glowIntensity)
                shadowOpacity: Math.min(1.0, 0.85 * root.glowIntensity)
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
            }
        }

        MultiEffect {
            anchors.fill: baseLabel
            source: baseLabel
            visible: root.neonGlow && !root.karaokeSweep
            shadowEnabled: true
            shadowColor: root.accentColor
            shadowBlur: Math.min(1.0, 0.45 * root.glowIntensity)
            shadowOpacity: Math.min(1.0, 0.85 * root.glowIntensity)
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
        }
    }
}
