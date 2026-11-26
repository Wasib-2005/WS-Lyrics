"""Samples wallpaper or panel background color behind the widget and computes high-contrast dynamic colors."""

from __future__ import annotations

import colorsys
import os
import re
import struct
import zlib
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlparse


def _url_to_path(url: str) -> Path | None:
    if not url:
        return None
    if url.startswith("file://"):
        return Path(unquote(urlparse(url).path))
    p = Path(os.path.expanduser(url))
    return p if p.exists() else None


def _hex_to_rgb(hex_str: str) -> tuple[int, int, int] | None:
    s = (hex_str or "").strip().lstrip("#")
    if len(s) == 8:
        s = s[2:]
    if len(s) != 6:
        return None
    try:
        return int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)
    except ValueError:
        return None


def _rgb_to_hex(r: float, g: float, b: float) -> str:
    ri = max(0, min(255, int(round(r))))
    gi = max(0, min(255, int(round(g))))
    bi = max(0, min(255, int(round(b))))
    return f"#{ri:02X}{gi:02X}{bi:02X}"


def _rgba_str(r: float, g: float, b: float, a: float) -> str:
    ri = max(0, min(255, int(round(r))))
    gi = max(0, min(255, int(round(g))))
    bi = max(0, min(255, int(round(b))))
    aa = max(0.0, min(1.0, float(a)))
    return f"rgba({ri}, {gi}, {bi}, {aa:.2f})"


def _argb_hex(r: float, g: float, b: float, a: float) -> str:
    """Format RGBA components as Qt-compatible #AARRGGBB hex."""
    ri = max(0, min(255, int(round(r))))
    gi = max(0, min(255, int(round(g))))
    bi = max(0, min(255, int(round(b))))
    ai = max(0, min(255, int(round(max(0.0, min(1.0, float(a))) * 255.0))))
    return f"#{ai:02X}{ri:02X}{gi:02X}{bi:02X}"


def _rel_luminance(r: float, g: float, b: float) -> float:
    def lin(ch: float) -> float:
        c = max(0.0, min(1.0, ch / 255.0))
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4

    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)


def _contrast_ratio(l1: float, l2: float) -> float:
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def _find_plasma_applet_wallpaper_and_rect() -> tuple[Path | None, tuple[float, float, float, float] | None]:
    """Read Plasma 6 desktop-appletsrc to find dev.wslyrics.plasma containment wallpaper & geometry."""
    rc_path = Path(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config"))) / "plasma-org.kde.plasma.desktop-appletsrc"
    if not rc_path.is_file():
        return None, None
    try:
        raw = rc_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None, None

    # Parse INI-like sections safely
    sections: dict[str, dict[str, str]] = {}
    cur = ""
    for line in raw.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        if s.startswith("[") and s.endswith("]"):
            cur = s[1:-1]
            sections.setdefault(cur, {})
        elif "=" in s and cur:
            k, v = s.split("=", 1)
            sections[cur][k.strip()] = v.strip()

    containment_id = ""
    applet_id = ""
    for sec_name, kv in sections.items():
        m = re.fullmatch(r"Containments\]\[(\d+)\]\[Applets\]\[(\d+)", sec_name)
        if m and kv.get("plugin") == "dev.wslyrics.plasma":
            containment_id, applet_id = m.group(1), m.group(2)
            break

    if not containment_id:
        return None, None

    c_sec = sections.get(f"Containments][{containment_id}", {})
    wp_plugin = c_sec.get("wallpaperplugin", "org.kde.image")
    wp_sec = sections.get(f"Containments][{containment_id}][Wallpaper][{wp_plugin}][General", {})
    img_url = wp_sec.get("Image") or wp_sec.get("SlidePaths") or ""
    img_path = _url_to_path(img_url)
    if img_path and img_path.is_dir():
        img_path = None

    # Extract Applet-ID geometry (x,y,w,h,rot) from ItemGeometries-WxH
    norm_rect: tuple[float, float, float, float] | None = None
    for k, v in c_sec.items():
        if k.startswith("ItemGeometries-"):
            dim_m = re.match(r"ItemGeometries-(\d+)x(\d+)", k)
            if not dim_m:
                continue
            sw, sh = float(dim_m.group(1)), float(dim_m.group(2))
            app_m = re.search(rf"Applet-{applet_id}:([0-9.\-]+),([0-9.\-]+),([0-9.\-]+),([0-9.\-]+)", v)
            if app_m and sw > 0 and sh > 0:
                ax, ay, aw, ah = map(float, app_m.groups())
                norm_rect = (
                    max(0.0, min(0.95, ax / sw)),
                    max(0.0, min(0.95, ay / sh)),
                    max(0.05, min(1.0, aw / sw)),
                    max(0.05, min(1.0, ah / sh)),
                )
                break

    return img_path, norm_rect


def _aggregate_samples(
    samples: list[tuple[float, float, float]]
) -> tuple[tuple[float, float, float], tuple[float, float, float], float] | None:
    if not samples:
        return None
    sum_r = sum_g = sum_b = 0.0
    lums: list[float] = []
    best_sat = -1.0
    best_rgb = (139.0, 92.0, 246.0)
    for r, g, b in samples:
        sum_r += r
        sum_g += g
        sum_b += b
        lums.append(_rel_luminance(r, g, b))
        _, sat, val = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        score = sat * (0.4 + 0.6 * val)
        if score > best_sat:
            best_sat = score
            best_rgb = (r, g, b)
    count = len(samples)
    avg_rgb = (sum_r / count, sum_g / count, sum_b / count)
    lums.sort()
    p75 = lums[min(len(lums) - 1, int(len(lums) * 0.75))]
    mean_lum = sum(lums) / len(lums)
    eff_lum = 0.6 * mean_lum + 0.4 * p75
    return avg_rgb, best_rgb, eff_lum


def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def _sample_png_region(
    img_path: Path, rx: float, ry: float, rw: float, rh: float
) -> tuple[tuple[float, float, float], tuple[float, float, float], float] | None:
    """Decode small 8-bit RGB/RGBA PNGs in pure stdlib Python to avoid loading PySide6."""
    try:
        if img_path.stat().st_size > 2 * 1024 * 1024:
            return None
        data = img_path.read_bytes()
    except OSError:
        return None

    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n":
        return None

    pos = 8
    w = h = bit_depth = color_type = interlace = 0
    idat_chunks: list[bytes] = []
    while pos + 8 <= len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        pos += 8
        if pos + length + 4 > len(data):
            return None
        payload = data[pos : pos + length]
        pos += length + 4
        if ctype == b"IHDR" and len(payload) >= 13:
            w, h, bit_depth, color_type, _, _, interlace = struct.unpack(">IIBBBBB", payload[:13])
        elif ctype == b"IDAT":
            idat_chunks.append(payload)
        elif ctype == b"IEND":
            break

    if w <= 0 or h <= 0 or bit_depth != 8 or interlace != 0 or color_type not in (2, 6):
        return None
    bpp = 3 if color_type == 2 else 4
    stride = w * bpp

    try:
        raw = zlib.decompress(b"".join(idat_chunks))
    except zlib.error:
        return None
    if len(raw) < h * (stride + 1):
        return None

    x0 = max(0, min(w - 1, int(rx * w)))
    y0 = max(0, min(h - 1, int(ry * h)))
    cw = max(1, min(w - x0, int(max(0.04, rw) * w)))
    ch = max(1, min(h - y0, int(max(0.04, rh) * h)))
    y_end = min(h, y0 + ch)
    step_x = max(1, cw // 24)
    step_y = max(1, ch // 24)

    prev_row = bytearray(stride)
    samples: list[tuple[float, float, float]] = []

    for y in range(y_end):
        row_start = y * (stride + 1)
        ftype = raw[row_start]
        src = raw[row_start + 1 : row_start + 1 + stride]
        cur_row = bytearray(stride)

        if ftype == 0:
            cur_row[:] = src
        elif ftype == 1:
            for i in range(stride):
                left = cur_row[i - bpp] if i >= bpp else 0
                cur_row[i] = (src[i] + left) & 0xFF
        elif ftype == 2:
            for i in range(stride):
                cur_row[i] = (src[i] + prev_row[i]) & 0xFF
        elif ftype == 3:
            for i in range(stride):
                left = cur_row[i - bpp] if i >= bpp else 0
                cur_row[i] = (src[i] + ((left + prev_row[i]) >> 1)) & 0xFF
        elif ftype == 4:
            for i in range(stride):
                left = cur_row[i - bpp] if i >= bpp else 0
                up = prev_row[i]
                up_left = prev_row[i - bpp] if i >= bpp else 0
                cur_row[i] = (src[i] + _paeth(left, up, up_left)) & 0xFF
        else:
            return None

        if y >= y0 and ((y - y0) % step_y == 0):
            for x in range(x0, x0 + cw, step_x):
                off = x * bpp
                if bpp == 4 and cur_row[off + 3] < 16:
                    continue
                samples.append((float(cur_row[off]), float(cur_row[off + 1]), float(cur_row[off + 2])))
        prev_row = cur_row

    if not samples:
        return None
    return _aggregate_samples(samples)


def _sample_qimage_region(
    img_path: Path, rx: float, ry: float, rw: float, rh: float
) -> tuple[tuple[float, float, float], tuple[float, float, float], float] | None:
    if not img_path.is_file():
        return None
    if img_path.suffix.lower() == ".png":
        png_res = _sample_png_region(img_path, rx, ry, rw, rh)
        if png_res is not None:
            return png_res

    try:
        from PySide6.QtGui import QImage
    except ImportError:
        return None

    img = QImage(str(img_path))
    if img.isNull() or img.width() <= 0 or img.height() <= 0:
        return None

    w, h = img.width(), img.height()
    x0 = max(0, min(w - 1, int(rx * w)))
    y0 = max(0, min(h - 1, int(ry * h)))
    cw = max(1, min(w - x0, int(max(0.04, rw) * w)))
    ch = max(1, min(h - y0, int(max(0.04, rh) * h)))

    crop = img.copy(x0, y0, cw, ch).scaled(24, 24)
    samples: list[tuple[float, float, float]] = []
    for py in range(crop.height()):
        for px in range(crop.width()):
            c = crop.pixelColor(px, py)
            if c.alpha() < 16:
                continue
            samples.append((float(c.red()), float(c.green()), float(c.blue())))

    if not samples:
        return None
    return _aggregate_samples(samples)


def compute_dynamic_palette(
    avg_rgb: tuple[float, float, float],
    vibrant_rgb: tuple[float, float, float],
    eff_lum: float,
) -> dict[str, Any]:
    """Build accessible, wallpaper-harmonized text, dim, accent, and shadow colors."""
    ar, ag, ab = avg_rgb
    vr, vg, vb = vibrant_rgb
    ah, avg_s, _ = colorsys.rgb_to_hsv(ar / 255.0, ag / 255.0, ab / 255.0)
    vh, vs, _ = colorsys.rgb_to_hsv(vr / 255.0, vg / 255.0, vb / 255.0)
    if avg_s >= 0.14:
        h, s = ah, avg_s
    elif vs >= 0.15:
        h, s = vh, vs
    else:
        h, s = ah, avg_s

    is_light = eff_lum > 0.42

    if is_light:
        # Deep jewel ink matching the background hue, stepping down value only as needed for >= 6.0:1 contrast
        ink_sat = min(0.88, max(0.55, s * 1.15)) if s >= 0.12 else s * 0.35
        text_rgb = (14.0, 18.0, 28.0)
        for cand_v in (0.30 if eff_lum > 0.65 else 0.22, 0.24, 0.17, 0.11):
            fr, fg, fb = colorsys.hsv_to_rgb(h, ink_sat, cand_v)
            cand = (fr * 255.0, fg * 255.0, fb * 255.0)
            if _contrast_ratio(eff_lum, _rel_luminance(*cand)) >= 6.0:
                text_rgb = cand
                break
        if _contrast_ratio(eff_lum, _rel_luminance(*text_rgb)) < 6.0:
            fr, fg, fb = colorsys.hsv_to_rgb(h, min(0.55, ink_sat), 0.08)
            cand = (fr * 255.0, fg * 255.0, fb * 255.0)
            text_rgb = cand if _contrast_ratio(eff_lum, _rel_luminance(*cand)) >= 6.0 else (12.0, 16.0, 24.0)

        # Vibrant deep accent with good contrast on light backgrounds
        acc_r, acc_g, acc_b = colorsys.hsv_to_rgb(h, max(0.65, min(0.95, s + 0.35)), 0.46)
        accent_rgb = (acc_r * 255.0, acc_g * 255.0, acc_b * 255.0)
        if _contrast_ratio(eff_lum, _rel_luminance(*accent_rgb)) < 4.2:
            acc_r, acc_g, acc_b = colorsys.hsv_to_rgb(h, 0.85, 0.28)
            accent_rgb = (acc_r * 255.0, acc_g * 255.0, acc_b * 255.0)

        sub_rgb = tuple(0.70 * t + 0.30 * a for t, a in zip(text_rgb, accent_rgb))
        dim_hex = _argb_hex(*text_rgb, 0.52)
        sub_hex = _argb_hex(*sub_rgb, 0.86)
        shadow_hex = _argb_hex(255.0, 255.0, 255.0, 0.55 if eff_lum > 0.62 else 0.35)
    else:
        # Luminous pastel ink harmonized with the background hue without collapsing colored regions to plain white
        if s >= 0.12:
            sat = min(0.62, max(0.30, s * 0.85))
            min_lum = 0.70 if eff_lum <= 0.25 else 0.78
            fr, fg, fb = colorsys.hsv_to_rgb(h, sat, 1.0)
            text_rgb = (fr * 255.0, fg * 255.0, fb * 255.0)
            while _rel_luminance(*text_rgb) < min_lum and sat > 0.20:
                sat = max(0.20, sat * 0.82)
                fr, fg, fb = colorsys.hsv_to_rgb(h, sat, 1.0)
                text_rgb = (fr * 255.0, fg * 255.0, fb * 255.0)
        else:
            text_rgb = (248.0, 250.0, 252.0)

        # Vibrant luminous accent for dark backgrounds (preserving hue on low-lum colors like blue/red)
        acc_r, acc_g, acc_b = colorsys.hsv_to_rgb(h, max(0.58, min(0.92, s + 0.28)), 0.98)
        accent_rgb = (acc_r * 255.0, acc_g * 255.0, acc_b * 255.0)
        if _contrast_ratio(eff_lum, _rel_luminance(*accent_rgb)) < 3.6:
            acc_r, acc_g, acc_b = colorsys.hsv_to_rgb(h, min(0.60, max(0.32, s * 0.75)), 1.0)
            accent_rgb = (acc_r * 255.0, acc_g * 255.0, acc_b * 255.0)
        if _contrast_ratio(eff_lum, _rel_luminance(*accent_rgb)) < 3.4:
            if s < 0.12:
                accent_rgb = (224.0, 231.0, 255.0)
            else:
                ar2, ag2, ab2 = colorsys.hsv_to_rgb(h, 0.34, 1.0)
                accent_rgb = (ar2 * 255.0, ag2 * 255.0, ab2 * 255.0)

        sub_rgb = tuple(0.70 * t + 0.30 * a for t, a in zip(text_rgb, accent_rgb))
        dim_hex = _argb_hex(*text_rgb, 0.54)
        sub_hex = _argb_hex(*sub_rgb, 0.88)
        shadow_hex = _argb_hex(0.0, 0.0, 0.0, 0.82)

    sec_h = (h + 0.08) % 1.0
    sr, sg, sb = colorsys.hsv_to_rgb(sec_h, 0.72, 0.45 if is_light else 0.94)

    return {
        "ok": True,
        "is_light_bg": is_light,
        "bg_luminance": round(eff_lum, 3),
        "bg_avg": _rgb_to_hex(*avg_rgb),
        "text_active": _rgb_to_hex(*text_rgb),
        "text_dim": dim_hex,
        "text_sub": sub_hex,
        "accent": _rgb_to_hex(*accent_rgb),
        "accent_secondary": _rgb_to_hex(sr * 255.0, sg * 255.0, sb * 255.0),
        "shadow_color": shadow_hex,
    }


def _parse_color_fallback(raw: str) -> tuple[int, int, int] | None:
    """Parse #RRGGBB, #AARRGGBB, or Plasma 'R,G,B' color strings."""
    s = raw.strip()
    if not s:
        return None
    if s.startswith("#"):
        h = s[1:]
        if len(h) == 8:
            try:
                return int(h[2:4], 16), int(h[4:6], 16), int(h[6:8], 16)
            except ValueError:
                return None
        return _hex_to_rgb(s)
    if "," in s:
        parts = [p.strip() for p in s.split(",")]
        if len(parts) >= 3:
            try:
                return (
                    max(0, min(255, int(float(parts[0])))),
                    max(0, min(255, int(float(parts[1])))),
                    max(0, min(255, int(float(parts[2])))),
                )
            except ValueError:
                return None
    return _hex_to_rgb(s)


def sample_background(payload: dict[str, Any]) -> dict[str, Any]:
    """Sample background behind widget via QML grab file, wallpaper path, appletsrc, or fallback hex."""
    rx = float(payload.get("rx", 0.0))
    ry = float(payload.get("ry", 0.0))
    rw = float(payload.get("rw", 0.25))
    rh = float(payload.get("rh", 0.35))

    grab_path_str = str(payload.get("grab_path") or "").strip()
    image_url = str(payload.get("image_url") or "").strip()
    fallback_bg = str(payload.get("fallback_bg") or "").strip()

    sampled = None
    if grab_path_str:
        gp = Path(grab_path_str)
        sampled = _sample_qimage_region(gp, rx, ry, rw, rh)
        # Clean up temporary grab file after sampling
        try:
            if gp.is_file() and "ws_lyrics_bg_" in gp.name:
                gp.unlink()
        except OSError:
            pass

    if sampled is None and image_url:
        img_p = _url_to_path(image_url)
        if img_p:
            sampled = _sample_qimage_region(img_p, rx, ry, rw, rh)

    if sampled is None and not payload.get("panel_mode"):
        rc_img, rc_rect = _find_plasma_applet_wallpaper_and_rect()
        if rc_img:
            if rc_rect and (rw <= 0 or rw >= 0.99):
                rx, ry, rw, rh = rc_rect
            elif rc_rect and not payload.get("has_explicit_rect"):
                rx, ry, rw, rh = rc_rect
            sampled = _sample_qimage_region(rc_img, rx, ry, rw, rh)

    if sampled is not None:
        return compute_dynamic_palette(*sampled)

    rgb = _parse_color_fallback(fallback_bg) or (24, 24, 32)
    lum = _rel_luminance(*rgb)
    rgb_f = (float(rgb[0]), float(rgb[1]), float(rgb[2]))
    return compute_dynamic_palette(
        rgb_f,
        rgb_f,
        lum,
    )
