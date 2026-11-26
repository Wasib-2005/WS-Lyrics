import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: root

    property alias cfg_effectSmoothFocus: smoothFocusCheck.checked
    property alias cfg_effectKaraokeSweep: karaokeSweepCheck.checked
    property alias cfg_effectAmbientGlow: ambientGlowCheck.checked
    property alias cfg_effectFrostedBlur: frostedBlurCheck.checked
    property alias cfg_effectReactivePulse: reactivePulseCheck.checked
    property alias cfg_effectRealAudioReactive: realAudioCheck.checked
    property alias cfg_effectFloatingParticles: particlesCheck.checked
    property alias cfg_effectMiniEqualizer: equalizerCheck.checked
    property alias cfg_effectMarqueeScroll: marqueeCheck.checked
    property alias cfg_effectInactiveBlur: inactiveBlurCheck.checked
    property alias cfg_effectNeonGlow: neonGlowCheck.checked
    property alias cfg_effectGlowIntensity: glowSlider.value
    property alias cfg_animationSpeed: speedSlider.value

    Kirigami.FormLayout {
        Layout.fillWidth: true

        RowLayout {
            Kirigami.FormData.label: i18n("Effect Presets:")
            spacing: 8
            Button {
                text: i18n("Full Showcase")
                onClicked: {
                    smoothFocusCheck.checked = true;
                    karaokeSweepCheck.checked = true;
                    ambientGlowCheck.checked = true;
                    frostedBlurCheck.checked = true;
                    reactivePulseCheck.checked = true;
                    particlesCheck.checked = true;
                    equalizerCheck.checked = true;
                    marqueeCheck.checked = true;
                    inactiveBlurCheck.checked = true;
                    neonGlowCheck.checked = true;
                    glowSlider.value = 0.9;
                }
            }
            Button {
                text: i18n("Balanced")
                onClicked: {
                    smoothFocusCheck.checked = true;
                    karaokeSweepCheck.checked = true;
                    ambientGlowCheck.checked = true;
                    frostedBlurCheck.checked = true;
                    reactivePulseCheck.checked = true;
                    particlesCheck.checked = false;
                    equalizerCheck.checked = true;
                    marqueeCheck.checked = true;
                    inactiveBlurCheck.checked = true;
                    neonGlowCheck.checked = false;
                    glowSlider.value = 0.75;
                }
            }
            Button {
                text: i18n("Clean Minimal")
                onClicked: {
                    smoothFocusCheck.checked = true;
                    karaokeSweepCheck.checked = false;
                    ambientGlowCheck.checked = false;
                    frostedBlurCheck.checked = false;
                    reactivePulseCheck.checked = false;
                    realAudioCheck.checked = false;
                    particlesCheck.checked = false;
                    equalizerCheck.checked = false;
                    marqueeCheck.checked = true;
                    inactiveBlurCheck.checked = false;
                    neonGlowCheck.checked = false;
                }
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Text & Sync Effects")
        }

        CheckBox {
            id: karaokeSweepCheck
            Kirigami.FormData.label: i18n("Karaoke Sweep:")
            text: i18n("Progressive fill across active line (word-synced when available)")
        }

        CheckBox {
            id: smoothFocusCheck
            Kirigami.FormData.label: i18n("Smooth Focus:")
            text: i18n("Scale up active line and gently fade inactive lines")
        }

        CheckBox {
            id: inactiveBlurCheck
            Kirigami.FormData.label: i18n("Depth Blur:")
            text: i18n("Softly blur distant past and upcoming lines")
        }

        CheckBox {
            id: neonGlowCheck
            Kirigami.FormData.label: i18n("Neon Text Halo:")
            text: i18n("Add luminous accent glow behind active lyrics")
        }

        CheckBox {
            id: marqueeCheck
            Kirigami.FormData.label: i18n("Panel Marquee:")
            text: i18n("Auto-scroll long lines in panel single-line mode")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Backdrop & Audio Effects")
        }

        CheckBox {
            id: frostedBlurCheck
            Kirigami.FormData.label: i18n("Frosted Glass:")
            text: i18n("Blur album art / video thumbnail behind lyrics")
        }

        CheckBox {
            id: ambientGlowCheck
            Kirigami.FormData.label: i18n("Ambient Color Glow:")
            text: i18n("Animated color gradient blobs matching cover art")
        }

        CheckBox {
            id: reactivePulseCheck
            Kirigami.FormData.label: i18n("Reactive Pulse:")
            text: i18n("Subtle beat-driven border glow & active line breathing")
        }

        CheckBox {
            id: realAudioCheck
            Kirigami.FormData.label: i18n("Live Audio Capture:")
            text: i18n("Drive pulse & equalizer from real PipeWire/CAVA audio")
        }

        CheckBox {
            id: particlesCheck
            Kirigami.FormData.label: i18n("Floating Particles:")
            text: i18n("Drifting ambient light particles behind lyrics")
        }

        CheckBox {
            id: equalizerCheck
            Kirigami.FormData.label: i18n("Mini Equalizer:")
            text: i18n("Animated spectrum bars in panel and header while playing")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Glow Intensity:")
            Slider {
                id: glowSlider
                from: 0.0
                to: 1.5
                stepSize: 0.05
            }
            Label {
                text: Math.round(glowSlider.value * 100) + "%"
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Animation Speed:")
            Slider {
                id: speedSlider
                from: 0.5
                to: 2.0
                stepSize: 0.1
            }
            Label {
                text: speedSlider.value.toFixed(1) + "x"
            }
        }
    }
}
