.pragma library

var THEME_LIST = [
    { id: "adaptive_glass", name: "Adaptive Plasma Glass", desc: "Frosted glass tinted dynamically by album art & KDE theme" },
    { id: "apple_music", name: "Apple / Spotify Stage", desc: "Bold lyrics over a lush blurred album backdrop" },
    { id: "ultra_minimal", name: "Ultra-Minimal Floating", desc: "Borderless floating text with clean shadow & glow" },
    { id: "dynamic_island", name: "Dynamic Island Pill", desc: "Obsidian pill container with luminous accent edge" },
    { id: "neon_cyber", name: "Neon Synthwave", desc: "Midnight gradient card with vibrant cyan/magenta glow" },
    { id: "warm_vinyl", name: "Warm Vinyl Retro", desc: "Cozy espresso dark card with warm amber lyrics" }
];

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
        if (typeof def === "object" && typeof def.r === "number") {
            return def;
        }
        try {
            return Qt.color(String(def));
        } catch (e2) {
            return Qt.rgba(1, 1, 1, 1);
        }
    }
}

function withAlpha(colorStr, alpha) {
    var c = toColor(colorStr);
    return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, alpha)));
}

function mixColors(c1Str, c2Str, t) {
    var a = toColor(c1Str);
    var b = toColor(c2Str);
    var k = Math.max(0, Math.min(1, t));
    return Qt.rgba(
        a.r + (b.r - a.r) * k,
        a.g + (b.g - a.g) * k,
        a.b + (b.b - a.b) * k,
        a.a + (b.a - a.a) * k
    );
}

function luminance(colorStr) {
    var c = toColor(colorStr);
    return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
}

function resolveTheme(themeId, isDarkPlasma, artDominant, artHighlight, customAccent, useCustomAccent, cardOpacity) {
    var accent = useCustomAccent ? customAccent : (artHighlight || artDominant || "#8B5CF6");
    if (luminance(accent) < 0.18) {
        accent = mixColors(accent, "#A78BFA", 0.55).toString();
    }
    var opacity = Math.max(0.08, Math.min(1.0, cardOpacity));

    if (themeId === "apple_music") {
        return {
            id: themeId,
            hasCardBg: true,
            useArtBackdrop: true,
            cardBg: Qt.rgba(0.06, 0.06, 0.09, Math.min(0.92, opacity + 0.08)),
            cardBorder: withAlpha("#FFFFFF", 0.14),
            textActive: "#FFFFFF",
            textDim: Qt.rgba(1, 1, 1, 0.45),
            textSub: Qt.rgba(0.92, 0.94, 1, 0.78),
            accent: accent,
            accentSecondary: mixColors(accent, "#F472B6", 0.45),
            pillBg: Qt.rgba(1, 1, 1, 0.12),
            shadowColor: Qt.rgba(0, 0, 0, 0.7),
            borderGlow: withAlpha(accent, 0.45)
        };
    }

    if (themeId === "ultra_minimal") {
        return {
            id: themeId,
            hasCardBg: false,
            useArtBackdrop: false,
            cardBg: Qt.rgba(0, 0, 0, 0),
            cardBorder: Qt.rgba(0, 0, 0, 0),
            textActive: "#FFFFFF",
            textDim: Qt.rgba(1, 1, 1, 0.55),
            textSub: Qt.rgba(0.92, 0.96, 1, 0.85),
            accent: accent,
            accentSecondary: mixColors(accent, "#38BDF8", 0.4),
            pillBg: Qt.rgba(0.07, 0.08, 0.11, 0.52),
            shadowColor: Qt.rgba(0, 0, 0, 0.85),
            borderGlow: withAlpha(accent, 0.65)
        };
    }

    if (themeId === "dynamic_island") {
        return {
            id: themeId,
            hasCardBg: true,
            useArtBackdrop: false,
            cardBg: Qt.rgba(0.035, 0.035, 0.045, Math.max(0.84, opacity)),
            cardBorder: Qt.rgba(1, 1, 1, 0.16),
            textActive: "#F9FAFB",
            textDim: Qt.rgba(0.75, 0.78, 0.85, 0.46),
            textSub: Qt.rgba(0.85, 0.9, 1, 0.75),
            accent: accent,
            accentSecondary: mixColors(accent, "#22D3EE", 0.5),
            pillBg: Qt.rgba(1, 1, 1, 0.10),
            shadowColor: Qt.rgba(0, 0, 0, 0.8),
            borderGlow: withAlpha(accent, 0.55)
        };
    }

    if (themeId === "neon_cyber") {
        var neonPrimary = useCustomAccent ? customAccent : "#00F5D4";
        var neonSecondary = "#F72585";
        return {
            id: themeId,
            hasCardBg: true,
            useArtBackdrop: true,
            cardBg: Qt.rgba(0.05, 0.03, 0.14, Math.max(0.78, opacity)),
            cardBorder: withAlpha(neonPrimary, 0.55),
            textActive: "#F0FDFA",
            textDim: Qt.rgba(0.68, 0.74, 0.96, 0.42),
            textSub: "#F9A8D4",
            accent: neonPrimary,
            accentSecondary: neonSecondary,
            pillBg: Qt.rgba(0.15, 0.08, 0.32, 0.65),
            shadowColor: Qt.rgba(0, 0, 0, 0.85),
            borderGlow: withAlpha(neonSecondary, 0.72)
        };
    }

    if (themeId === "warm_vinyl") {
        var amber = useCustomAccent ? customAccent : "#F59E0B";
        return {
            id: themeId,
            hasCardBg: true,
            useArtBackdrop: true,
            cardBg: Qt.rgba(0.11, 0.08, 0.06, Math.max(0.82, opacity)),
            cardBorder: withAlpha("#FDE68A", 0.22),
            textActive: "#FEF3C7",
            textDim: Qt.rgba(0.95, 0.85, 0.70, 0.40),
            textSub: "#FCD34D",
            accent: amber,
            accentSecondary: "#FB7185",
            pillBg: Qt.rgba(0.96, 0.62, 0.04, 0.16),
            shadowColor: Qt.rgba(0, 0, 0, 0.75),
            borderGlow: withAlpha(amber, 0.5)
        };
    }

    // Default: adaptive_glass
    var baseGlass = isDarkPlasma
        ? mixColors("#0D111A", artDominant || "#1E1B4B", 0.24)
        : mixColors("#141926", artDominant || "#312E81", 0.22);
    return {
        id: "adaptive_glass",
        hasCardBg: true,
        useArtBackdrop: true,
        cardBg: Qt.rgba(baseGlass.r, baseGlass.g, baseGlass.b, opacity),
        cardBorder: withAlpha("#FFFFFF", 0.16),
        textActive: "#FFFFFF",
        textDim: Qt.rgba(0.90, 0.93, 1, 0.42),
        textSub: Qt.rgba(0.85, 0.92, 1, 0.80),
        accent: accent,
        accentSecondary: mixColors(accent, "#38BDF8", 0.45),
        pillBg: Qt.rgba(1, 1, 1, 0.11),
        shadowColor: Qt.rgba(0, 0, 0, 0.65),
        borderGlow: withAlpha(accent, 0.5)
    };
}

function resolveOnlyLyricsTheme(dynamicEnabled, sampledColors, isDarkPlasma, baseTheme) {
    if (dynamicEnabled && sampledColors && sampledColors.ok) {
        var fbText = sampledColors.is_light_bg ? Qt.rgba(0.06, 0.08, 0.12, 1.0) : Qt.rgba(0.98, 0.99, 1.0, 1.0);
        var fbAccent = baseTheme && baseTheme.accent ? toColor(baseTheme.accent) : Qt.color("#8B5CF6");
        var fbSec = baseTheme && baseTheme.accentSecondary ? toColor(baseTheme.accentSecondary) : fbAccent;
        var fbShadow = sampledColors.is_light_bg ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0, 0, 0, 0.78);
        var activeCol = toColor(sampledColors.text_active, fbText);
        var accentCol = toColor(sampledColors.accent, fbAccent);
        return {
            id: "only_lyrics",
            hasCardBg: false,
            useArtBackdrop: false,
            isLightBg: Boolean(sampledColors.is_light_bg),
            cardBg: Qt.rgba(0, 0, 0, 0),
            cardBorder: Qt.rgba(0, 0, 0, 0),
            textActive: activeCol,
            textDim: toColor(sampledColors.text_dim, Qt.rgba(activeCol.r, activeCol.g, activeCol.b, 0.5)),
            textSub: toColor(sampledColors.text_sub, Qt.rgba(activeCol.r, activeCol.g, activeCol.b, 0.8)),
            accent: accentCol,
            accentSecondary: toColor(sampledColors.accent_secondary, fbSec),
            pillBg: Qt.rgba(0, 0, 0, 0),
            shadowColor: toColor(sampledColors.shadow_color, fbShadow),
            borderGlow: accentCol
        };
    }
    if (dynamicEnabled) {
        var darkText = Qt.rgba(0.06, 0.08, 0.12, 1.0);
        var lightText = Qt.rgba(0.98, 0.99, 1.0, 1.0);
        var fg = isDarkPlasma ? lightText : darkText;
        return {
            id: "only_lyrics",
            hasCardBg: false,
            useArtBackdrop: false,
            isLightBg: !isDarkPlasma,
            cardBg: Qt.rgba(0, 0, 0, 0),
            cardBorder: Qt.rgba(0, 0, 0, 0),
            textActive: fg,
            textDim: Qt.rgba(fg.r, fg.g, fg.b, 0.48),
            textSub: Qt.rgba(fg.r, fg.g, fg.b, 0.80),
            accent: baseTheme.accent,
            accentSecondary: baseTheme.accentSecondary,
            pillBg: Qt.rgba(0, 0, 0, 0),
            shadowColor: isDarkPlasma ? Qt.rgba(0, 0, 0, 0.78) : Qt.rgba(1, 1, 1, 0.5),
            borderGlow: baseTheme.accent
        };
    }
    return {
        id: "only_lyrics",
        hasCardBg: false,
        useArtBackdrop: false,
        isLightBg: false,
        cardBg: Qt.rgba(0, 0, 0, 0),
        cardBorder: Qt.rgba(0, 0, 0, 0),
        textActive: baseTheme.textActive,
        textDim: baseTheme.textDim,
        textSub: baseTheme.textSub,
        accent: baseTheme.accent,
        accentSecondary: baseTheme.accentSecondary,
        pillBg: Qt.rgba(0, 0, 0, 0),
        shadowColor: baseTheme.shadowColor,
        borderGlow: baseTheme.borderGlow
    };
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

function formatTimeMs(ms) {
    var totalSec = Math.max(0, Math.floor((ms || 0) / 1000));
    var h = Math.floor(totalSec / 3600);
    var m = Math.floor((totalSec % 3600) / 60);
    var s = totalSec % 60;
    var mm = (h > 0 && m < 10) ? ("0" + m) : String(m);
    var ss = s < 10 ? ("0" + s) : String(s);
    return h > 0 ? (h + ":" + mm + ":" + ss) : (mm + ":" + ss);
}
