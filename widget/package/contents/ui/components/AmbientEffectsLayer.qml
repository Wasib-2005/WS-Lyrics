import QtQuick
import QtQuick.Effects

Item {
    id: fxRoot

    property string artUrl: ""
    property bool hasCardBg: true
    property bool useArtBackdrop: true
    property color cardBg: Qt.rgba(0.08, 0.1, 0.16, 0.78)
    property color cardBorder: Qt.rgba(1, 1, 1, 0.15)
    property color accentColor: "#8B5CF6"
    property color secondaryColor: "#EC4899"
    property color borderGlow: Qt.rgba(0.55, 0.36, 0.96, 0.5)
    property int cornerRadius: 18

    property bool frostedBlur: true
    property bool ambientGlow: true
    property bool reactivePulse: true
    property bool floatingParticles: false
    property real glowIntensity: 0.75
    property real pulseEnergy: 0.0
    property real animationSpeed: 1.0
    property bool playing: false

    property real driftPhase: 0.0

    Timer {
        interval: 50
        repeat: true
        running: fxRoot.visible && (fxRoot.ambientGlow || fxRoot.floatingParticles) && (fxRoot.playing || fxRoot.floatingParticles)
        onTriggered: fxRoot.driftPhase += 0.025 * fxRoot.animationSpeed
    }

    // Anti-aliased rounded mask used to clip all backdrop layers (blur, scrim, blobs, particles) cleanly
    Rectangle {
        id: roundedMask
        anchors.fill: parent
        radius: fxRoot.cornerRadius
        color: "#FFFFFF"
        antialiasing: true
        smooth: true
        layer.enabled: true
        layer.smooth: true
        visible: false
    }

    // Offscreen backdrop source clipped to bounding rect, then rounded-masked by MultiEffect
    Item {
        id: backdropContent
        anchors.fill: parent
        clip: true
        layer.enabled: true
        layer.smooth: true
        visible: false

        // Base solid/translucent card color
        Rectangle {
            anchors.fill: parent
            color: fxRoot.hasCardBg ? fxRoot.cardBg : "transparent"
        }

        // 1. Frosted blurred album art / YouTube thumbnail backdrop
        Item {
            anchors.fill: parent
            visible: fxRoot.hasCardBg && fxRoot.useArtBackdrop && fxRoot.frostedBlur && fxRoot.artUrl !== ""
            opacity: 0.48
            clip: true

            Image {
                id: artImg
                anchors.fill: parent
                source: fxRoot.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
            }

            MultiEffect {
                anchors.fill: artImg
                source: artImg
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: 64
                blur: 0.92
                brightness: -0.18
            }

            // Contrast scrim so lyrics always stay crisp
            Rectangle {
                anchors.fill: parent
                color: fxRoot.cardBg
                opacity: 0.62
            }
        }

        // 2. Adaptive drifting ambient glow blobs
        Item {
            anchors.fill: parent
            visible: fxRoot.ambientGlow && (fxRoot.hasCardBg || fxRoot.glowIntensity > 0.2)
            opacity: (fxRoot.hasCardBg ? 0.55 : 0.28) * Math.min(1.4, fxRoot.glowIntensity)
            clip: true

            Rectangle {
                id: blob1
                width: parent.width * 0.72
                height: width
                radius: width / 2
                x: parent.width * (0.1 + 0.16 * Math.sin(fxRoot.driftPhase)) - width * 0.3
                y: parent.height * (0.15 + 0.14 * Math.cos(fxRoot.driftPhase * 0.8)) - height * 0.3
                scale: 1.0 + (fxRoot.reactivePulse && fxRoot.playing ? 0.18 * fxRoot.pulseEnergy : 0.0)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(fxRoot.accentColor.r, fxRoot.accentColor.g, fxRoot.accentColor.b, 0.55) }
                    GradientStop { position: 0.65; color: Qt.rgba(fxRoot.accentColor.r, fxRoot.accentColor.g, fxRoot.accentColor.b, 0.16) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            Rectangle {
                id: blob2
                width: parent.width * 0.68
                height: width
                radius: width / 2
                x: parent.width * (0.75 + 0.14 * Math.cos(fxRoot.driftPhase * 0.9)) - width * 0.5
                y: parent.height * (0.78 + 0.14 * Math.sin(fxRoot.driftPhase * 1.1)) - height * 0.5
                scale: 1.0 + (fxRoot.reactivePulse && fxRoot.playing ? 0.20 * fxRoot.pulseEnergy : 0.0)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(fxRoot.secondaryColor.r, fxRoot.secondaryColor.g, fxRoot.secondaryColor.b, 0.48) }
                    GradientStop { position: 0.65; color: Qt.rgba(fxRoot.secondaryColor.r, fxRoot.secondaryColor.g, fxRoot.secondaryColor.b, 0.12) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }

        // 3. Floating ambient particle orbs
        Item {
            anchors.fill: parent
            visible: fxRoot.floatingParticles
            clip: true

            Repeater {
                model: 14
                delegate: Rectangle {
                    required property int index
                    readonly property real seedA: (index * 1.618) % 1.0
                    readonly property real seedB: (index * 2.718) % 1.0
                    readonly property real speedMul: 0.55 + (index % 5) * 0.18
                    width: 4 + (index % 4) * 3
                    height: width
                    radius: width / 2
                    x: (parent.width * ((seedA + fxRoot.driftPhase * 0.04 * speedMul) % 1.0))
                    y: (parent.height * (1.0 - ((seedB + fxRoot.driftPhase * 0.055 * speedMul) % 1.0)))
                    color: (index % 2 === 0) ? fxRoot.accentColor : fxRoot.secondaryColor
                    opacity: (0.18 + 0.25 * (0.5 + 0.5 * Math.sin(fxRoot.driftPhase * 2 + index))) * (0.7 + 0.6 * fxRoot.pulseEnergy)
                }
            }
        }
    }

    // Smooth anti-aliased rounded mask output
    MultiEffect {
        anchors.fill: parent
        source: backdropContent
        maskEnabled: true
        maskSource: roundedMask
        autoPaddingEnabled: false
    }

    // Crisp anti-aliased card border drawn cleanly on top
    Rectangle {
        anchors.fill: parent
        radius: fxRoot.cornerRadius
        color: "transparent"
        antialiasing: true
        visible: fxRoot.hasCardBg
        border.width: 1
        border.color: {
            if (fxRoot.reactivePulse && fxRoot.playing) {
                return Qt.tint(fxRoot.cardBorder, Qt.rgba(fxRoot.accentColor.r, fxRoot.accentColor.g, fxRoot.accentColor.b, 0.25 + 0.45 * fxRoot.pulseEnergy * fxRoot.glowIntensity));
            }
            return fxRoot.cardBorder;
        }
    }

    // Outer subtle reactive aura border glow
    Rectangle {
        anchors.fill: parent
        radius: fxRoot.cornerRadius
        color: "transparent"
        antialiasing: true
        visible: fxRoot.hasCardBg && fxRoot.reactivePulse && fxRoot.playing && fxRoot.glowIntensity > 0.05
        border.width: 2
        border.color: Qt.rgba(
            fxRoot.borderGlow.r,
            fxRoot.borderGlow.g,
            fxRoot.borderGlow.b,
            Math.min(0.85, (0.16 + 0.48 * fxRoot.pulseEnergy) * fxRoot.glowIntensity)
        )
    }
}
