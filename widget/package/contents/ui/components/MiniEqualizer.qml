import QtQuick

Item {
    id: eqRoot
    property bool playing: false
    property int barCount: 4
    property color barColor: "#8B5CF6"
    property color secondaryColor: "#EC4899"
    property var audioBars: []
    property bool realAudio: false
    property real speed: 1.0
    property real phase: 0.0

    implicitWidth: barCount * 4 + Math.max(0, barCount - 1) * 2
    implicitHeight: 16

    Timer {
        interval: 45
        repeat: true
        running: eqRoot.playing && !eqRoot.realAudio
        onTriggered: eqRoot.phase += 0.22 * eqRoot.speed
    }

    Row {
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: eqRoot.barCount
            delegate: Rectangle {
                required property int index
                width: 3
                radius: 1.5
                anchors.bottom: parent.bottom
                height: {
                    if (!eqRoot.playing)
                        return 3;
                    var norm = 0.25;
                    if (eqRoot.realAudio && eqRoot.audioBars && eqRoot.audioBars.length > index) {
                        norm = Math.max(0.18, Math.min(1.0, eqRoot.audioBars[index * 2 % eqRoot.audioBars.length]));
                    } else {
                        var f1 = Math.sin(eqRoot.phase * (1.1 + index * 0.37) + index * 1.3);
                        var f2 = Math.cos(eqRoot.phase * 0.7 - index * 0.9);
                        norm = 0.22 + 0.78 * (0.5 + 0.28 * f1 + 0.22 * f2);
                    }
                    return Math.max(3, Math.round(eqRoot.height * norm));
                }
                gradient: Gradient {
                    GradientStop { position: 0.0; color: eqRoot.secondaryColor }
                    GradientStop { position: 1.0; color: eqRoot.barColor }
                }

                Behavior on height {
                    NumberAnimation { duration: 70; easing.type: Easing.OutQuad }
                }
            }
        }
    }
}
