.pragma library

var CLOCK_PRESETS = [
    {
        label: "Time + Day (hh:mm am/pm / dd)",
        format: "hh:mm am/pm\ndd"
    },
    {
        label: "Dual-Size Inline (hh[48]:mm[44])",
        format: "hh[48]:mm[44]"
    },
    {
        label: "Stacked Bold (hh[48] / mm[44])",
        format: "hh[48]\nmm[44]"
    },
    {
        label: "Stacked + Date (hh[48] / mm[44] / ddd[22], MM[22])",
        format: "hh[48]\nmm[44]\nddd[22], MM[22]"
    },
    {
        label: "Editorial (hh[54]:mm[54] am/pm[18] / dddd[18], MMM[18] dd[18])",
        format: "hh[54]:mm[54] am/pm[18]\ndddd[18], MMM[18] dd[18]"
    }
];

var _TOKENS = [
    "AM/PM", "am/pm", "dddd", "MMMM", "yyyy",
    "ddd", "MMM", "AP", "ap",
    "HH", "hh", "mm", "ss", "dd", "MM", "yy",
    "H", "h", "m", "s", "d", "M"
];

function _pad2(n) {
    return n < 10 ? ("0" + n) : String(n);
}

function _evalToken(tok, date) {
    var hrs24 = date.getHours();
    var hrs12 = (hrs24 % 12) || 12;
    var mins = date.getMinutes();
    var secs = date.getSeconds();

    switch (tok) {
    case "HH": return _pad2(hrs24);
    case "H": return String(hrs24);
    case "hh": return _pad2(hrs12);
    case "h": return String(hrs12);
    case "mm": return _pad2(mins);
    case "m": return String(mins);
    case "ss": return _pad2(secs);
    case "s": return String(secs);
    case "AM/PM":
    case "AP": return hrs24 >= 12 ? "PM" : "AM";
    case "am/pm":
    case "ap": return hrs24 >= 12 ? "pm" : "am";
    case "dddd": return Qt.formatDateTime(date, "dddd");
    case "ddd": return Qt.formatDateTime(date, "ddd");
    case "dd": return _pad2(date.getDate());
    case "d": return String(date.getDate());
    case "MMMM": return Qt.formatDateTime(date, "MMMM");
    case "MMM": return Qt.formatDateTime(date, "MMM");
    case "MM": return _pad2(date.getMonth() + 1);
    case "M": return String(date.getMonth() + 1);
    case "yyyy": return String(date.getFullYear());
    case "yy": return _pad2(date.getFullYear() % 100);
    default: return tok;
    }
}

function _parseBracketSize(str, pos) {
    if (pos >= str.length || str.charAt(pos) !== "[")
        return null;
    var closeIdx = str.indexOf("]", pos + 1);
    if (closeIdx === -1 || closeIdx - pos > 5)
        return null;
    var inner = str.slice(pos + 1, closeIdx);
    if (!/^\d{1,3}$/.test(inner))
        return null;
    var sz = Math.max(8, Math.min(220, parseInt(inner, 10)));
    return { size: sz, nextPos: closeIdx + 1 };
}

function parseLines(formatStr, date, baseFontSize) {
    var raw = (formatStr && String(formatStr).trim().length > 0)
        ? String(formatStr).replace(/\\n/g, "\n")
        : "hh:mm am/pm\ndd";
    var fallbackSize = Math.max(10, baseFontSize || 32);
    var rawLines = raw.split(/\r?\n/);
    var outLines = [];

    for (var li = 0; li < rawLines.length; li++) {
        var line = rawLines[li];
        if (line.length === 0)
            continue;

        var segs = [];
        var i = 0;
        while (i < line.length) {
            // Optional single-quoted literal text e.g. 'at'
            if (line.charAt(i) === "'") {
                var endQ = line.indexOf("'", i + 1);
                if (endQ !== -1) {
                    var litText = line.slice(i + 1, endQ);
                    i = endQ + 1;
                    var qSize = _parseBracketSize(line, i);
                    if (qSize)
                        i = qSize.nextPos;
                    segs.push({ text: litText, size: qSize ? qSize.size : -1, isToken: false });
                    continue;
                }
            }

            var matchedTok = "";
            for (var ti = 0; ti < _TOKENS.length; ti++) {
                var cand = _TOKENS[ti];
                if (line.slice(i, i + cand.length) === cand) {
                    matchedTok = cand;
                    break;
                }
            }

            if (matchedTok.length > 0) {
                i += matchedTok.length;
                var bSize = _parseBracketSize(line, i);
                if (bSize)
                    i = bSize.nextPos;
                segs.push({
                    text: _evalToken(matchedTok, date),
                    size: bSize ? bSize.size : -1,
                    isToken: true
                });
            } else {
                var ch = line.charAt(i);
                i += 1;
                var cSize = _parseBracketSize(line, i);
                if (cSize) {
                    i = cSize.nextPos;
                    segs.push({ text: ch, size: cSize.size, isToken: false });
                } else if (segs.length > 0 && !segs[segs.length - 1].isToken && segs[segs.length - 1].size === -1) {
                    segs[segs.length - 1].text += ch;
                } else {
                    segs.push({ text: ch, size: -1, isToken: false });
                }
            }
        }

        // Fill unsized segments (such as ':' between hh[48] and mm[44]) from neighboring token sizes
        for (var si = 0; si < segs.length; si++) {
            if (segs[si].size !== -1)
                continue;
            if (!segs[si].isToken) {
                var prevSz = (si > 0 && segs[si - 1].size > 0) ? segs[si - 1].size : -1;
                var nextSz = -1;
                for (var ni = si + 1; ni < segs.length; ni++) {
                    if (segs[ni].size > 0) {
                        nextSz = segs[ni].size;
                        break;
                    }
                }
                if (prevSz > 0 && nextSz > 0)
                    segs[si].size = Math.min(prevSz, nextSz);
                else if (prevSz > 0)
                    segs[si].size = prevSz;
                else if (nextSz > 0)
                    segs[si].size = nextSz;
                else
                    segs[si].size = fallbackSize;
            } else {
                segs[si].size = fallbackSize;
            }
        }
        outLines.push(segs);
    }
    return outLines;
}

function formatPlainLine(formatStr, date) {
    var lines = parseLines(formatStr, date, 14);
    if (lines.length === 0)
        return "";
    var parts = [];
    for (var i = 0; i < lines[0].length; i++) {
        parts.push(lines[0][i].text);
    }
    return parts.join("");
}

function usesSeconds(formatStr) {
    return /s/.test(String(formatStr || "").replace(/'[^']*'/g, ""));
}
