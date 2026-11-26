import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string text: ""
    property string translation: ""
    property var words: []
    property bool isCurrent: false
    property bool isPast: false
    property int lineDistance: 0
    property real progress: 0.0
    property real effectivePosMs: 0.0

    property color activeColor: "#FFFFFF"
    property color dimColor: Qt.rgba(1, 1, 1, 0.42)
    property color subColor: Qt.rgba(0.85, 0.92, 1, 0.8)
    property color accentColor: "#8B5CF6"
    property color shadowColor: Qt.rgba(0, 0, 0, 0.75)

    property string fontFamily: ""
    property int fontSize: 18
    property int fontWeight: Font.Bold
    property int alignment: Text.AlignHCenter
    property real contextOpacity: 0.38
    property bool showTranslation: true

    // Effect toggles
    property bool smoothFocus: true
    property bool karaokeSweep: true
    property bool inactiveBlur: true
    property bool neonGlow: false
    property bool noCardBg: false
    property real glowIntensity: 0.75
    property real pulseEnergy: 0.0
    property real animationSpeed: 1.0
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
    readonly property color inactiveOutlineColor: Qt.rgba(outlineColor.r, outlineColor.g, outlineColor.b, outlineColor.a * 0.65)
    readonly property bool useMultiEffectShadow: (isCurrent && (neonGlow || noCardBg)) || (!isCurrent && noCardBg) || (!isCurrent && inactiveBlur && lineDistance >= 2)

    implicitHeight: mainLineWrap.implicitHeight + (transText.visible ? (4 + transText.implicitHeight) : 0)
    height: implicitHeight
    width: parent ? parent.width : 300

    function escapeHtml(str) {
        return (str || "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;");
    }

    function buildWordRichText() {
        var txt = root.text || "";
        if (!root.isCurrent || !root.karaokeSweep || txt.length === 0) {
            return escapeHtml(txt);
        }
        var activeHex = Qt.color(root.activeColor).toString();
        var dimHex = Qt.color(root.dimColor).toString();
        var accentHex = Qt.color(root.accentColor).toString();

        // If true word timestamps are present (Enhanced LRC or YouTube timedtext), highlight word-by-word!
        if (root.words && root.words.length > 0) {
            var htmlOut = "";
            var pos = root.effectivePosMs;
            for (var i = 0; i < root.words.length; i++) {
                var w = root.words[i];
                var wText = w.text || "";
                var wStart = w.t;
                var wDur = Math.max(20, w.d || 300);
                if (pos >= wStart + wDur) {
                    htmlOut += "<span style=\"color:" + activeHex + ";\">" + escapeHtml(wText) + "</span>";
                } else if (pos >= wStart) {
                    var frac = Math.max(0, Math.min(1, (pos - wStart) / wDur));
                    var leadSpaces = wText.length - wText.replace(/^\s+/, "").length;
                    var coreWord = wText.slice(leadSpaces);
                    if (coreWord.length === 0) {
                        htmlOut += "<span style=\"color:" + activeHex + ";\">" + escapeHtml(wText) + "</span>";
                    } else {
                        var splitCore = Math.max(1, Math.min(coreWord.length, Math.round(coreWord.length * frac)));
                        var litPart = wText.slice(0, leadSpaces + splitCore);
                        var remPart = wText.slice(leadSpaces + splitCore);
                        htmlOut += "<span style=\"color:" + accentHex + ";\">" + escapeHtml(litPart) + "</span>";
                        if (remPart.length > 0) {
                            htmlOut += "<span style=\"color:" + dimHex + ";\">" + escapeHtml(remPart) + "</span>";
                        }
                    }
                } else {
                    htmlOut += "<span style=\"color:" + dimHex + ";\">" + escapeHtml(wText) + "</span>";
                }
            }
            return htmlOut;
        }

        // Interpolate character-by-character across wrapped multi-line lyrics
        var len = txt.length;
        var litCount = Math.max(0, Math.min(len, Math.round(len * root.progress)));
        var head = txt.slice(0, litCount);
        var tail = txt.slice(litCount);
        return "<span style=\"color:" + activeHex + ";\">" + escapeHtml(head) + "</span>"
             + "<span style=\"color:" + dimHex + ";\">" + escapeHtml(tail) + "</span>";
    }

    scale: {
        if (!smoothFocus)
            return 1.0;
        if (isCurrent) {
            return 1.04 + 0.025 * pulseEnergy;
        }
        return Math.max(0.88, 0.96 - Math.min(3, lineDistance) * 0.02);
    }
    transformOrigin: {
        if (alignment === Text.AlignLeft)
            return Item.Left;
        if (alignment === Text.AlignRight)
            return Item.Right;
        return Item.Center;
    }

    opacity: {
        if (isCurrent)
            return 1.0;
        var distDecay = Math.max(0.28, 1.0 - Math.max(0, lineDistance - 1) * 0.16);
        return Math.max(0.14, contextOpacity * distDecay);
    }

    Behavior on scale {
        NumberAnimation {
            duration: Math.max(90, Math.round(240 / Math.max(0.4, root.animationSpeed)))
            easing.type: Easing.OutCubic
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: Math.max(90, Math.round(260 / Math.max(0.4, root.animationSpeed)))
            easing.type: Easing.OutCubic
        }
    }

    readonly property real safeInset: root.smoothFocus ? Math.max(6, Math.ceil((parent ? parent.width : 300) * 0.035)) : 2

    Item {
        id: contentCol
        x: root.safeInset
        width: Math.max(40, parent.width - root.safeInset * 2)
        height: root.implicitHeight

        Item {
            id: mainLineWrap
            width: parent.width
            implicitHeight: mainText.implicitHeight
            height: implicitHeight

            // Separate plain probe prevents any text <-> lineCount binding loop
            Text {
                id: lineCountProbe
                visible: false
                width: parent.width
                wrapMode: Text.WordWrap
                topPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                bottomPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                text: root.text
                font.family: root.fontFamily
                font.pixelSize: root.fontSize
                font.weight: root.isCurrent ? root.fontWeight : Font.Medium
            }

            // Extra multi-pixel crisp stroke backing when outlineWidth >= 2
            Repeater {
                model: root.outlineOffsets
                delegate: Text {
                    required property var modelData
                    x: modelData[0]
                    y: modelData[1]
                    z: -2
                    width: parent.width
                    wrapMode: Text.WordWrap
                    topPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                    bottomPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                    horizontalAlignment: root.alignment
                    textFormat: Text.PlainText
                    text: root.text
                    font.family: root.fontFamily
                    font.pixelSize: root.fontSize
                    font.weight: root.isCurrent ? root.fontWeight : Font.Medium
                    style: Text.Outline
                    styleColor: root.isCurrent ? root.outlineColor : root.inactiveOutlineColor
                    color: root.isCurrent ? root.outlineColor : root.inactiveOutlineColor
                }
            }

            // Fast exact pixel sweep for single-line non-word-timed lines; rich word sweep for wrapped/word-timed lines
            readonly property bool usePixelSweep: root.isCurrent && root.karaokeSweep && lineCountProbe.lineCount === 1 && (!root.words || root.words.length === 0)

            Text {
                id: mainText
                width: parent.width
                wrapMode: Text.WordWrap
                topPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                bottomPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                horizontalAlignment: root.alignment
                textFormat: mainLineWrap.usePixelSweep ? Text.PlainText : (root.isCurrent && root.karaokeSweep ? Text.RichText : Text.PlainText)
                text: mainLineWrap.usePixelSweep ? root.text : (root.isCurrent && root.karaokeSweep ? root.buildWordRichText() : root.text)
                font.family: root.fontFamily
                font.pixelSize: root.fontSize
                font.weight: root.isCurrent ? root.fontWeight : Font.Medium
                style: root.outlineEnabled ? Text.Outline : Text.Normal
                styleColor: root.isCurrent ? root.outlineColor : root.inactiveOutlineColor
                color: {
                    if (!root.isCurrent)
                        return root.dimColor;
                    if (mainLineWrap.usePixelSweep)
                        return root.dimColor;
                    return root.activeColor;
                }
                visible: !root.useMultiEffectShadow && !mainLineWrap.usePixelSweep
            }

            // Pixel-smooth clip sweep layer for single-line desktop/spotlight mode
            Item {
                anchors.fill: mainText
                visible: mainLineWrap.usePixelSweep

                Text {
                    id: pixelBase
                    width: parent.width
                    topPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                    bottomPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                    horizontalAlignment: root.alignment
                    text: root.text
                    font.family: root.fontFamily
                    font.pixelSize: root.fontSize
                    font.weight: root.fontWeight
                    style: root.outlineEnabled ? Text.Outline : Text.Normal
                    styleColor: root.outlineColor
                    color: root.dimColor
                    visible: !root.useMultiEffectShadow
                }

                MultiEffect {
                    anchors.fill: pixelBase
                    source: pixelBase
                    visible: root.useMultiEffectShadow
                    shadowEnabled: root.noCardBg || (root.isCurrent && root.neonGlow)
                    shadowColor: root.neonGlow && root.isCurrent ? root.accentColor : root.shadowColor
                    shadowBlur: root.neonGlow ? Math.min(1.0, 0.55 * root.glowIntensity) : 0.45
                    shadowOpacity: root.neonGlow ? Math.min(1.0, 0.85 * root.glowIntensity) : 0.85
                    shadowVerticalOffset: root.neonGlow ? 0 : 2
                }

                Item {
                    id: sweepMask
                    readonly property real baseX: {
                        if (root.alignment === Text.AlignHCenter)
                            return Math.max(0, (parent.width - pixelBase.paintedWidth) / 2);
                        if (root.alignment === Text.AlignRight)
                            return Math.max(0, parent.width - pixelBase.paintedWidth);
                        return 0;
                    }
                    readonly property real leftBleed: root.progress > 0.001 ? 8 : 0
                    readonly property real rightBleed: root.progress >= 0.985 ? 8 : 0
                    y: -8
                    height: parent.height + 16
                    x: baseX - leftBleed
                    width: Math.max(0, Math.min(pixelBase.paintedWidth + leftBleed + rightBleed, pixelBase.paintedWidth * root.progress + leftBleed + rightBleed))
                    clip: true

                    Text {
                        id: pixelLit
                        x: -sweepMask.x
                        y: 8
                        width: sweepMask.parent.width
                        topPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                        bottomPadding: root.outlineEnabled ? (2 + root.clampedOutlineW) : 2
                        horizontalAlignment: root.alignment
                        text: root.text
                        font.family: root.fontFamily
                        font.pixelSize: root.fontSize
                        font.weight: root.fontWeight
                        style: root.outlineEnabled ? Text.Outline : Text.Normal
                        styleColor: root.outlineColor
                        color: root.activeColor
                        visible: !(root.neonGlow || root.noCardBg)
                    }

                    MultiEffect {
                        anchors.fill: pixelLit
                        source: pixelLit
                        visible: root.neonGlow || root.noCardBg
                        shadowEnabled: true
                        shadowColor: root.neonGlow ? root.accentColor : root.shadowColor
                        shadowBlur: root.neonGlow ? Math.min(1.0, 0.65 * root.glowIntensity) : 0.45
                        shadowOpacity: root.neonGlow ? Math.min(1.0, 0.95 * root.glowIntensity) : 0.85
                        shadowVerticalOffset: root.neonGlow ? 0 : 2
                    }
                }
            }

            // MultiEffect for wrapped active/inactive blur & glow
            MultiEffect {
                anchors.fill: mainText
                source: mainText
                visible: root.useMultiEffectShadow && !mainLineWrap.usePixelSweep
                blurEnabled: !root.isCurrent && root.inactiveBlur && root.lineDistance >= 2
                blurMax: 16
                blur: Math.min(0.42, Math.max(0, root.lineDistance - 1) * 0.12)
                shadowEnabled: (root.isCurrent && root.neonGlow) || root.noCardBg
                shadowColor: (root.isCurrent && root.neonGlow) ? root.accentColor : root.shadowColor
                shadowBlur: (root.isCurrent && root.neonGlow) ? Math.min(1.0, 0.6 * root.glowIntensity) : 0.45
                shadowOpacity: (root.isCurrent && root.neonGlow) ? Math.min(1.0, 0.9 * root.glowIntensity) : 0.85
                shadowVerticalOffset: (root.isCurrent && root.neonGlow) ? 0 : 2
            }
        }

        Text {
            id: transText
            y: mainLineWrap.height + 4
            visible: root.showTranslation && (root.translation || "").length > 0
            width: parent.width
            wrapMode: Text.WordWrap
            horizontalAlignment: root.alignment
            text: root.translation
            font.family: root.fontFamily
            font.pixelSize: Math.max(11, Math.round(root.fontSize * 0.72))
            font.weight: Font.Normal
            topPadding: root.outlineEnabled ? 2 : 0
            bottomPadding: root.outlineEnabled ? 2 : 0
            style: root.outlineEnabled ? Text.Outline : Text.Normal
            styleColor: root.isCurrent ? root.outlineColor : root.inactiveOutlineColor
            color: root.isCurrent ? root.subColor : root.dimColor
            opacity: root.isCurrent ? 0.95 : 0.75

            Repeater {
                model: root.outlineOffsets
                delegate: Text {
                    required property var modelData
                    x: modelData[0]
                    y: modelData[1]
                    z: -1
                    width: transText.width
                    wrapMode: Text.WordWrap
                    horizontalAlignment: transText.horizontalAlignment
                    topPadding: transText.topPadding
                    bottomPadding: transText.bottomPadding
                    text: transText.text
                    font: transText.font
                    style: Text.Outline
                    styleColor: root.isCurrent ? root.outlineColor : root.inactiveOutlineColor
                    color: root.isCurrent ? root.outlineColor : root.inactiveOutlineColor
                }
            }
        }
    }
}
