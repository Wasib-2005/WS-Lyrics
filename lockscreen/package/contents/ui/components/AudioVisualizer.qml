import QtQuick
import QtQuick.Effects

Item {
    id: visRoot

    property var bars: []
    property real energy: 0.0
    property real bass: 0.0
    property bool activePlaying: false
    property string styleMode: "mirror" // "mirror" | "wave" | "bars" | "peaks" | "ribbon" | "orb"
    property color accentColor: "#8B5CF6"
    property color secondaryColor: "#38BDF8"
    property bool neonGlow: true
    property bool reflectionEnabled: false
    property int barCount: 28
    property int barRadius: 6
    property real sensitivity: 1.2
    property real barSpacing: 5
    property real minBarHeight: 4

    readonly property int effectiveBars: Math.max(8, Math.min(28, barCount))
    property real idlePhase: 0.0
    property var peakValues: [
        0,0,0,0,0,0,0,0,0,0,0,0,0,0,
        0,0,0,0,0,0,0,0,0,0,0,0,0,0
    ]

    readonly property bool isCanvasMode: styleMode === "ribbon" || styleMode === "orb"

    implicitHeight: 96
    implicitWidth: 520

    function barLevelAt(idx) {
        var count = visRoot.effectiveBars;
        var srcIdx = idx;
        if (visRoot.styleMode === "wave") {
            var half = (count - 1) / 2.0;
            var distNorm = Math.abs(idx - half) / Math.max(1.0, half);
            srcIdx = Math.min(27, Math.round(distNorm * 27));
        } else if (count < 28 && count > 1) {
            srcIdx = Math.min(27, Math.round(idx * 27.0 / (count - 1)));
        }
        var rawVal = (visRoot.bars && visRoot.bars.length > srcIdx) ? Number(visRoot.bars[srcIdx] || 0) * visRoot.sensitivity : 0.0;
        var synthVal = (visRoot.activePlaying && visRoot.energy < 0.02)
            ? (0.14 + 0.24 * (0.5 + 0.5 * Math.sin(visRoot.idlePhase + idx * 0.42)))
            : 0.0;
        return Math.max(0.0, Math.min(1.0, Math.max(rawVal, synthVal)));
    }

    onBarsChanged: {
        if (styleMode === "peaks") {
            var next = peakValues.slice();
            for (var i = 0; i < 28; i++) {
                var lv = barLevelAt(i);
                if (lv >= next[i]) {
                    next[i] = lv;
                } else {
                    next[i] = Math.max(lv, next[i] - 0.022);
                }
            }
            peakValues = next;
        }
        if (isCanvasMode) {
            visCanvas.requestPaint();
        }
    }

    onStyleModeChanged: if (isCanvasMode) visCanvas.requestPaint()
    onAccentColorChanged: if (isCanvasMode) visCanvas.requestPaint()
    onSecondaryColorChanged: if (isCanvasMode) visCanvas.requestPaint()

    Timer {
        interval: 33
        repeat: true
        running: visRoot.visible && (visRoot.activePlaying || visRoot.styleMode === "peaks" || visRoot.isCanvasMode)
        onTriggered: {
            if (visRoot.activePlaying && visRoot.energy < 0.02) {
                visRoot.idlePhase += 0.14;
            }
            if (visRoot.styleMode === "peaks") {
                var next = visRoot.peakValues.slice();
                var dirty = false;
                for (var i = 0; i < 28; i++) {
                    var lv = visRoot.barLevelAt(i);
                    if (lv >= next[i]) {
                        if (next[i] !== lv) dirty = true;
                        next[i] = lv;
                    } else if (next[i] > lv) {
                        next[i] = Math.max(lv, next[i] - 0.018);
                        dirty = true;
                    }
                }
                if (dirty) visRoot.peakValues = next;
            }
            if (visRoot.isCanvasMode) {
                visCanvas.requestPaint();
            }
        }
    }

    Item {
        id: visualLayer
        anchors.fill: parent
        visible: !visRoot.neonGlow

        // Bar-based visualizers: mirror, wave, bars, peaks
        Row {
            id: barsRow
            anchors.fill: parent
            visible: !visRoot.isCanvasMode
            spacing: visRoot.barSpacing

            Repeater {
                model: visRoot.effectiveBars
                delegate: Item {
                    required property int index
                    readonly property real level: visRoot.barLevelAt(index)
                    readonly property real mainBandH: visRoot.reflectionEnabled && visRoot.styleMode === "bars"
                        ? Math.round(height * 0.72)
                        : height
                    readonly property real barW: Math.max(3, (barsRow.width - visRoot.barSpacing * (visRoot.effectiveBars - 1)) / visRoot.effectiveBars)
                    readonly property real targetH: Math.max(visRoot.minBarHeight, Math.round(mainBandH * Math.pow(level, 0.85)))
                    readonly property real peakLevel: (visRoot.peakValues && visRoot.peakValues.length > index) ? visRoot.peakValues[index] : level

                    width: barW
                    height: barsRow.height

                    Rectangle {
                        id: mainBar
                        width: parent.width
                        height: targetH
                        radius: Math.min(width / 2, visRoot.barRadius)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: (visRoot.styleMode === "bars" || visRoot.styleMode === "peaks")
                            ? (parent.mainBandH - height)
                            : Math.round((parent.height - height) / 2)
                        opacity: 0.42 + 0.58 * level

                        Behavior on height {
                            NumberAnimation { duration: 48; easing.type: Easing.OutQuad }
                        }

                        gradient: Gradient {
                            GradientStop { position: 0.0; color: visRoot.secondaryColor }
                            GradientStop { position: 0.5; color: visRoot.accentColor }
                            GradientStop { position: 1.0; color: (visRoot.styleMode === "bars" || visRoot.styleMode === "peaks") ? visRoot.accentColor : visRoot.secondaryColor }
                        }
                    }

                    // Retro peak cap for "peaks" mode
                    Rectangle {
                        visible: visRoot.styleMode === "peaks"
                        width: parent.width
                        height: 3
                        radius: 1.5
                        color: "#FFFFFF"
                        opacity: 0.9
                        y: Math.max(0, parent.mainBandH - Math.max(visRoot.minBarHeight + 3, Math.round(parent.mainBandH * Math.pow(peakLevel, 0.85))) - 4)
                    }

                    // Optional subtle reflection under "bars" mode
                    Rectangle {
                        visible: visRoot.reflectionEnabled && visRoot.styleMode === "bars"
                        width: parent.width
                        height: Math.max(2, Math.round(mainBar.height * 0.34))
                        radius: mainBar.radius
                        y: parent.mainBandH + 3
                        opacity: 0.24 * level
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: visRoot.accentColor }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }
                }
            }
        }

        // Smooth Canvas visualizers: ribbon (fluid wave) and orb (pulse radial ring)
        Canvas {
            id: visCanvas
            anchors.fill: parent
            visible: visRoot.isCanvasMode
            renderStrategy: Canvas.Threaded

            onPaint: {
                var ctx = getContext("2d");
                var w = width;
                var h = height;
                ctx.clearRect(0, 0, w, h);
                if (w <= 4 || h <= 4) return;

                var c1 = Qt.color(visRoot.accentColor);
                var c2 = Qt.color(visRoot.secondaryColor);
                var rgba1 = "rgba(" + Math.round(c1.r * 255) + "," + Math.round(c1.g * 255) + "," + Math.round(c1.b * 255) + ",0.85)";
                var rgbaFill1 = "rgba(" + Math.round(c1.r * 255) + "," + Math.round(c1.g * 255) + "," + Math.round(c1.b * 255) + ",0.32)";
                var rgbaFill2 = "rgba(" + Math.round(c2.r * 255) + "," + Math.round(c2.g * 255) + "," + Math.round(c2.b * 255) + ",0.08)";
                var rgba2 = "rgba(" + Math.round(c2.r * 255) + "," + Math.round(c2.g * 255) + "," + Math.round(c2.b * 255) + ",0.92)";

                if (visRoot.styleMode === "ribbon") {
                    var n = visRoot.effectiveBars;
                    var ptsTop = [];
                    var ptsBot = [];
                    var midY = h * 0.52;
                    for (var i = 0; i < n; i++) {
                        var x = (n > 1) ? (i * w / (n - 1)) : (w / 2);
                        var env = Math.sin(Math.PI * (i / Math.max(1, n - 1)));
                        var amp = Math.max(3, (h * 0.44) * visRoot.barLevelAt(i) * (0.35 + 0.65 * env));
                        ptsTop.push({ x: x, y: midY - amp });
                        ptsBot.push({ x: x, y: midY + amp * 0.72 });
                    }

                    var grad = ctx.createLinearGradient(0, 0, w, 0);
                    grad.addColorStop(0.0, rgbaFill2);
                    grad.addColorStop(0.5, rgbaFill1);
                    grad.addColorStop(1.0, rgbaFill2);

                    ctx.beginPath();
                    ctx.moveTo(ptsTop[0].x, ptsTop[0].y);
                    for (var j = 1; j < ptsTop.length; j++) {
                        var xc = (ptsTop[j - 1].x + ptsTop[j].x) * 0.5;
                        var yc = (ptsTop[j - 1].y + ptsTop[j].y) * 0.5;
                        ctx.quadraticCurveTo(ptsTop[j - 1].x, ptsTop[j - 1].y, xc, yc);
                    }
                    ctx.lineTo(ptsTop[ptsTop.length - 1].x, ptsTop[ptsTop.length - 1].y);
                    for (var k = ptsBot.length - 1; k >= 0; k--) {
                        if (k === ptsBot.length - 1) {
                            ctx.lineTo(ptsBot[k].x, ptsBot[k].y);
                        } else {
                            var xb = (ptsBot[k + 1].x + ptsBot[k].x) * 0.5;
                            var yb = (ptsBot[k + 1].y + ptsBot[k].y) * 0.5;
                            ctx.quadraticCurveTo(ptsBot[k + 1].x, ptsBot[k + 1].y, xb, yb);
                        }
                    }
                    ctx.closePath();
                    ctx.fillStyle = grad;
                    ctx.fill();

                    ctx.beginPath();
                    ctx.moveTo(ptsTop[0].x, ptsTop[0].y);
                    for (var m = 1; m < ptsTop.length; m++) {
                        var xm = (ptsTop[m - 1].x + ptsTop[m].x) * 0.5;
                        var ym = (ptsTop[m - 1].y + ptsTop[m].y) * 0.5;
                        ctx.quadraticCurveTo(ptsTop[m - 1].x, ptsTop[m - 1].y, xm, ym);
                    }
                    ctx.lineTo(ptsTop[ptsTop.length - 1].x, ptsTop[ptsTop.length - 1].y);
                    var strokeGrad = ctx.createLinearGradient(0, 0, w, 0);
                    strokeGrad.addColorStop(0.0, rgba2);
                    strokeGrad.addColorStop(0.5, rgba1);
                    strokeGrad.addColorStop(1.0, rgba2);
                    ctx.lineWidth = 2.6;
                    ctx.strokeStyle = strokeGrad;
                    ctx.stroke();
                } else {
                    // Radial pulse ring / orb spectrum centered cleanly
                    var cx = w * 0.5;
                    var cy = h * 0.5;
                    var baseR = Math.max(14, Math.min(w, h) * 0.24);
                    var maxSpike = Math.max(8, Math.min(w, h) * 0.24);
                    var rays = Math.max(24, visRoot.effectiveBars);

                    ctx.beginPath();
                    ctx.arc(cx, cy, baseR * (0.92 + 0.18 * visRoot.bass), 0, Math.PI * 2);
                    ctx.fillStyle = rgbaFill1;
                    ctx.fill();
                    ctx.lineWidth = 2;
                    ctx.strokeStyle = rgba2;
                    ctx.stroke();

                    ctx.lineCap = "round";
                    ctx.lineWidth = 3;
                    for (var r = 0; r < rays; r++) {
                        var ang = (r / rays) * Math.PI * 2 - Math.PI / 2;
                        var bin = Math.min(visRoot.effectiveBars - 1, Math.round((r % (rays / 2)) * (visRoot.effectiveBars - 1) / Math.max(1, rays / 2 - 1)));
                        var mag = visRoot.barLevelAt(bin);
                        var rIn = baseR + 4;
                        var rOut = rIn + 3 + mag * maxSpike;
                        ctx.beginPath();
                        ctx.moveTo(cx + Math.cos(ang) * rIn, cy + Math.sin(ang) * rIn);
                        ctx.lineTo(cx + Math.cos(ang) * rOut, cy + Math.sin(ang) * rOut);
                        ctx.strokeStyle = (r % 2 === 0) ? rgba1 : rgba2;
                        ctx.stroke();
                    }
                }
            }
        }
    }

    MultiEffect {
        anchors.fill: visualLayer
        source: visualLayer
        visible: visRoot.neonGlow
        shadowEnabled: true
        shadowColor: visRoot.accentColor
        shadowBlur: 0.58
        shadowOpacity: 0.72 + 0.26 * visRoot.bass
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 0
    }
}
