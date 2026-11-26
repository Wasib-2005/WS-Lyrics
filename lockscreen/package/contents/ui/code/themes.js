.pragma library

function toColor(val, fallback) {
    var def = (fallback !== undefined && fallback !== null) ? fallback : Qt.rgba(1, 1, 1, 1);
    if (val === undefined || val === null || val === "") {
        return (typeof def === "object" && typeof def.r === "number") ? def : Qt.color(String(def));
    }
    if (typeof val === "object" && typeof val.r === "number") {
        return val;
    }
    var s = String(val).trim();
    var m = /^rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)$/i.exec(s);
    if (m) {
        var r = Math.max(0, Math.min(255, Number(m[1]))) / 255.0;
        var g = Math.max(0, Math.min(255, Number(m[2]))) / 255.0;
        var b = Math.max(0, Math.min(255, Number(m[3]))) / 255.0;
        var a = m[4] !== undefined ? Math.max(0, Math.min(1, Number(m[4]))) : 1.0;
        return Qt.rgba(r, g, b, a);
    }
    try {
        return Qt.color(s);
    } catch (e) {
        return (typeof def === "object" && typeof def.r === "number") ? def : Qt.rgba(1, 1, 1, 1);
    }
}

function withAlpha(val, alpha) {
    var c = toColor(val);
    return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, alpha)));
}

function mixColors(c1, c2, t) {
    var a = toColor(c1);
    var b = toColor(c2);
    var k = Math.max(0, Math.min(1, t));
    return Qt.rgba(
        a.r + (b.r - a.r) * k,
        a.g + (b.g - a.g) * k,
        a.b + (b.b - a.b) * k,
        a.a + (b.a - a.a) * k
    );
}

function luminance(val) {
    var c = toColor(val);
    return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
}

function autoOutlineColor(textColor, customColorStr) {
    var custom = String(customColorStr || "").trim();
    if (custom.length > 0 && custom.toLowerCase() !== "auto") {
        return toColor(custom, Qt.rgba(0.02, 0.03, 0.06, 0.94));
    }
    return luminance(textColor) > 0.45
        ? Qt.rgba(0.02, 0.03, 0.06, 0.94)
        : Qt.rgba(0.98, 0.99, 1.0, 0.92);
}
