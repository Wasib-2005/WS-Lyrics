#!/usr/bin/env python3
"""Automated unit & integration tests for ws-lyrics backend."""

from __future__ import annotations

import json
import os
import struct
import sys
import tempfile
import unittest
import urllib.request
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1] / "package" / "contents" / "backend"
sys.path.insert(0, str(BACKEND_DIR))

from bg_sampler import _sample_png_region, sample_background  # noqa: E402
from local_lyrics import extract_embedded_lyrics, find_local_sidecar_lyrics  # noqa: E402
from ws_lyrics_daemon import AudioStreamMonitor, WsLyricsService, make_handler  # noqa: E402
from mpris_monitor import MprisMonitor, match_ignored_app, parse_ignore_patterns  # noqa: E402
from parsers import (  # noqa: E402
    classify_media_context,
    clean_track_metadata,
    extract_youtube_video_id,
    merge_translation_lines,
    parse_lrc,
    parse_srt_or_vtt,
    parse_youtube_timedtext,
)
from providers import LyricsStore, fetch_lrclib_lyrics, fetch_youtube_captions  # noqa: E402


class TestParsers(unittest.TestCase):
    def test_standard_and_bilingual_lrc(self) -> None:
        raw = (
            "[ar:Test Artist]\n"
            "[offset:200]\n"
            "[00:05.50] First line\n"
            "[00:05.50] Primera línea\n"
            "[00:10.00][00:25.00] Chorus line\n"
        )
        lines, meta = parse_lrc(raw)
        self.assertTrue(meta["synced"])
        self.assertEqual(meta["offset_ms"], 200)
        self.assertEqual(len(lines), 3)
        self.assertEqual(lines[0]["t"], 5300)
        self.assertEqual(lines[0]["text"], "First line")
        self.assertEqual(lines[0]["translation"], "Primera línea")
        self.assertEqual(lines[1]["text"], "Chorus line")
        self.assertEqual(lines[2]["t"], 24800)

    def test_enhanced_word_lrc(self) -> None:
        raw = "[00:12.00] <00:12.00>Hello <00:12.40>karaoke <00:13.00>world\n"
        lines, meta = parse_lrc(raw)
        self.assertTrue(meta["synced"])
        self.assertEqual(lines[0]["text"], "Hello karaoke world")
        self.assertEqual(len(lines[0]["words"]), 3)
        self.assertEqual(lines[0]["words"][0]["t"], 12000)
        self.assertEqual(lines[0]["words"][1]["t"], 12400)
        self.assertEqual(lines[0]["words"][0]["d"], 400)

    def test_srt_and_vtt(self) -> None:
        vtt = (
            "WEBVTT\nKind: captions\nLanguage: en\n\n"
            "00:00:01.000 --> 00:00:03.500\n<c.colorE5E5E5>Welcome</c> everyone\n\n"
            "00:04.000 --> 00:07.000\nSecond caption\n"
        )
        lines = parse_srt_or_vtt(vtt)
        self.assertEqual(len(lines), 2)
        self.assertEqual(lines[0]["t"], 1000)
        self.assertEqual(lines[0]["d"], 2500)
        self.assertEqual(lines[0]["text"], "Welcome everyone")
        self.assertEqual(lines[1]["t"], 4000)

    def test_youtube_json3_and_xml3_and_translation(self) -> None:
        json3 = json.dumps(
            {
                "events": [
                    {
                        "tStartMs": 1000,
                        "dDurationMs": 2000,
                        "segs": [
                            {"utf8": "Never ", "tOffsetMs": 0},
                            {"utf8": "gonna ", "tOffsetMs": 400},
                            {"utf8": "give", "tOffsetMs": 900},
                        ],
                    }
                ]
            }
        )
        lines = parse_youtube_timedtext(json3)
        self.assertEqual(len(lines), 1)
        self.assertEqual(lines[0]["text"], "Never gonna give")
        self.assertEqual(len(lines[0]["words"]), 3)
        self.assertEqual(lines[0]["words"][1]["t"], 1400)

        xml3 = (
            '<?xml version="1.0" encoding="utf-8"?>'
            '<timedtext format="3"><body>'
            '<p t="1200" d="1800"><s>Nunca </s><s t="500">te rindas</s></p>'
            "</body></timedtext>"
        )
        trans = parse_youtube_timedtext(xml3)
        self.assertEqual(len(trans), 1)
        self.assertEqual(trans[0]["text"], "Nunca te rindas")

        merged = merge_translation_lines(lines, trans)
        self.assertEqual(merged[0]["translation"], "Nunca te rindas")

    def test_youtube_id_and_metadata_cleaning(self) -> None:
        self.assertEqual(
            extract_youtube_video_id("https://www.youtube.com/watch?v=dQw4w9WgXcQ"),
            "dQw4w9WgXcQ",
        )
        self.assertEqual(
            extract_youtube_video_id("", "https://i.ytimg.com/vi_webp/dQw4w9WgXcQ/maxresdefault.webp"),
            "dQw4w9WgXcQ",
        )
        cleaned = clean_track_metadata(
            "Daft Punk - Get Lucky (Official Audio) [HD] - YouTube",
            "Daft Punk - Topic",
            url="https://www.youtube.com/watch?v=12345678901",
        )
        self.assertEqual(cleaned["artist"], "Daft Punk")
        self.assertEqual(cleaned["title"], "Get Lucky")

        music_ctx = classify_media_context(
            "org.mpris.MediaPlayer2.firefox",
            "Mozilla Firefox",
            "firefox",
            "Daft Punk - Get Lucky (Official Music Video)",
            "Daft Punk - Topic",
            "",
            "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
            248_000,
        )
        self.assertTrue(music_ctx["is_youtube"])
        self.assertTrue(music_ctx["is_likely_music"])

        talk_ctx = classify_media_context(
            "org.mpris.MediaPlayer2.chromium",
            "Brave",
            "brave-browser",
            "Linux Kernel Deep Dive Tutorial & Lecture",
            "Tech Conference",
            "",
            "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
            2_400_000,
        )
        self.assertTrue(talk_ctx["is_youtube"])
        self.assertFalse(talk_ctx["is_likely_music"])


class TestLocalAndEmbedded(unittest.TestCase):
    def test_sidecar_and_flac_embedded(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            lrc_path = tmp_dir / "test_song.lrc"
            lrc_path.write_text("[00:01.00] Sidecar line one\n[00:05.00] Line two\n", encoding="utf-8")
            audio_path = tmp_dir / "test_song.mp3"
            audio_path.write_bytes(b"")

            res = find_local_sidecar_lyrics(f"file://{audio_path}", "test_song", "Artist")
            self.assertIsNotNone(res)
            assert res is not None
            self.assertTrue(res["synced"])
            self.assertEqual(res["lines"][0]["text"], "Sidecar line one")

            # Minimal valid FLAC with VORBIS_COMMENT LYRICS tag
            flac_path = tmp_dir / "tagged.flac"
            vendor = b"ws-lyrics"
            entry = b"LYRICS=[00:02.00] Embedded FLAC lyric"
            vc_blob = (
                struct.pack("<I", len(vendor))
                + vendor
                + struct.pack("<I", 1)
                + struct.pack("<I", len(entry))
                + entry
            )
            header = bytes([0x84]) + len(vc_blob).to_bytes(3, "big")
            flac_path.write_bytes(b"fLaC" + header + vc_blob)

            emb = extract_embedded_lyrics(f"file://{flac_path}")
            self.assertIsNotNone(emb)
            assert emb is not None
            self.assertTrue(emb["synced"])
            self.assertEqual(emb["lines"][0]["text"], "Embedded FLAC lyric")


class TestProvidersAndDaemon(unittest.TestCase):
    def test_live_lrclib_and_youtube_cc(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            store = LyricsStore(cache_dir=Path(tmp) / "cache", config_dir=Path(tmp) / "cfg")
            lrc = fetch_lrclib_lyrics("Get Lucky", "Daft Punk", duration_ms=248_000, store=store)
            self.assertIsNotNone(lrc)
            assert lrc is not None
            self.assertTrue(lrc["synced"])
            self.assertGreater(len(lrc["lines"]), 5)

            yt = fetch_youtube_captions("dQw4w9WgXcQ", preferred_lang="en", store=store)
            self.assertIsNotNone(yt)
            assert yt is not None
            self.assertTrue(yt["synced"])
            self.assertGreater(len(yt["lines"]), 5)

    def test_daemon_http_and_controls(self) -> None:
        from http.server import ThreadingHTTPServer
        import threading

        service = WsLyricsService()
        server = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(service))
        port = server.server_address[1]
        t = threading.Thread(target=server.serve_forever, daemon=True)
        t.start()
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/health", timeout=3) as r:
                health = json.loads(r.read().decode())
                self.assertTrue(health["ok"])

            with urllib.request.urlopen(f"http://127.0.0.1:{port}/state", timeout=3) as r:
                state = json.loads(r.read().decode())
                self.assertTrue(state["ok"])
                self.assertIn("players", state)
                self.assertIn("lyrics", state)

            req = urllib.request.Request(
                f"http://127.0.0.1:{port}/config",
                data=json.dumps({"youtubeMode": "smart", "globalOffsetMs": 200}).encode(),
                headers={"Content-Type": "application/json"},
            )
            with urllib.request.urlopen(req, timeout=3) as r:
                self.assertTrue(json.loads(r.read().decode())["ok"])

            bg_req = urllib.request.Request(
                f"http://127.0.0.1:{port}/sample_bg",
                data=json.dumps({"panel_mode": True, "fallback_bg": "#F3F4F6"}).encode(),
                headers={"Content-Type": "application/json"},
            )
            with urllib.request.urlopen(bg_req, timeout=3) as r:
                bg_res = json.loads(r.read().decode())
                self.assertTrue(bg_res["ok"])
                self.assertTrue(bg_res["is_light_bg"])
        finally:
            server.shutdown()
            server.server_close()
            service.shutdown()


class TestBackgroundSamplerAndClockFormat(unittest.TestCase):
    def test_split_wallpaper_region_contrast(self) -> None:
        from PySide6.QtGui import QColor, QImage

        with tempfile.TemporaryDirectory() as tmp:
            img_path = Path(tmp) / "split.png"
            img = QImage(100, 100, QImage.Format_RGB32)
            # Left half bright sky, right half dark night
            for y in range(100):
                for x in range(100):
                    img.setPixelColor(x, y, QColor(235, 240, 248) if x < 50 else QColor(18, 20, 32))
            img.save(str(img_path))
            self.assertIsNotNone(_sample_png_region(img_path, 0.05, 0.1, 0.35, 0.5))

            left_pal = sample_background(
                {"image_url": str(img_path), "rx": 0.05, "ry": 0.1, "rw": 0.35, "rh": 0.5, "has_explicit_rect": True}
            )
            right_pal = sample_background(
                {"image_url": str(img_path), "rx": 0.55, "ry": 0.1, "rw": 0.35, "rh": 0.5, "has_explicit_rect": True}
            )
            self.assertTrue(left_pal["is_light_bg"])
            self.assertFalse(right_pal["is_light_bg"])
            self.assertNotEqual(left_pal["text_active"], right_pal["text_active"])

    def test_clock_format_parser_js(self) -> None:
        from PySide6.QtCore import QCoreApplication
        from PySide6.QtQml import QJSEngine

        app = QCoreApplication.instance() or QCoreApplication([])
        _ = app
        js_path = Path(__file__).resolve().parents[1] / "package" / "contents" / "ui" / "code" / "clockFormat.js"
        js_src = js_path.read_text(encoding="utf-8").replace(".pragma library", "")

        engine = QJSEngine()
        # Provide lightweight Qt.formatDateTime shim for standalone QJSEngine test
        engine.evaluate(
            """
            var Qt = {
                formatDateTime: function(d, fmt) {
                    var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
                    var fullDays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
                    var mons = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
                    var fullMons = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
                    if (fmt === "ddd") return days[d.getDay()];
                    if (fmt === "dddd") return fullDays[d.getDay()];
                    if (fmt === "MMM") return mons[d.getMonth()];
                    if (fmt === "MMMM") return fullMons[d.getMonth()];
                    return "";
                }
            };
            """
        )
        res = engine.evaluate(js_src)
        self.assertFalse(res.isError(), res.toString())

        out1 = json.loads(
            engine.evaluate('JSON.stringify(parseLines("hh[48]:mm[44]", new Date(2026, 10, 25, 17, 5, 0), 32))').toString()
        )
        self.assertEqual(len(out1), 1)
        self.assertEqual(
            [(s["text"], s["size"]) for s in out1[0]],
            [("05", 48), (":", 44), ("05", 44)],
        )

        out2 = json.loads(
            engine.evaluate(
                'JSON.stringify(parseLines("hh[48]\\nmm[44]\\nddd[22], MM[22]", new Date(2026, 10, 25, 17, 5, 0), 32))'
            ).toString()
        )
        self.assertEqual(len(out2), 3)
        self.assertEqual(out2[0][0], {"text": "05", "size": 48, "isToken": True})
        self.assertEqual(out2[1][0], {"text": "05", "size": 44, "isToken": True})
        self.assertEqual([s["text"] for s in out2[2]], ["Wed", ", ", "11"])
        self.assertEqual([s["size"] for s in out2[2]], [22, 22, 22])

        out3 = json.loads(
            engine.evaluate(
                'JSON.stringify(parseLines("hh:mm am/pm\\ndd", new Date(2026, 10, 25, 17, 5, 0), 32))'
            ).toString()
        )
        self.assertEqual("".join(s["text"] for s in out3[0]), "05:05 pm")
        self.assertEqual("".join(s["text"] for s in out3[1]), "25")

    def test_dynamic_palette_hex_colors_and_themes_js_runtime(self) -> None:
        import subprocess
        from PySide6.QtGui import QColor, QImage

        color_keys = ("text_active", "text_dim", "text_sub", "accent", "accent_secondary", "shadow_color")

        with tempfile.TemporaryDirectory() as tmp:
            # 1. Colored, neutral, and KDE R,G,B fallbacks emit strict Qt hex strings (no CSS rgba())
            dark_blue = sample_background({"panel_mode": True, "fallback_bg": "#102A6B"})
            dark_forest = sample_background({"panel_mode": True, "fallback_bg": "#244A2B"})
            dark_crimson = sample_background({"panel_mode": True, "fallback_bg": "#6B101E"})
            neutral_dark = sample_background({"panel_mode": True, "fallback_bg": "#18181B"})
            bright_mint = sample_background({"panel_mode": True, "fallback_bg": "170,245,205"})
            bright_sky = sample_background({"panel_mode": True, "fallback_bg": "#B8DCFF"})
            self.assertFalse(dark_blue["is_light_bg"])
            self.assertFalse(dark_forest["is_light_bg"])
            self.assertFalse(dark_crimson["is_light_bg"])
            self.assertFalse(neutral_dark["is_light_bg"])
            self.assertTrue(bright_mint["is_light_bg"])
            self.assertTrue(bright_sky["is_light_bg"])
            self.assertNotEqual(dark_blue["text_active"], bright_mint["text_active"])
            self.assertNotEqual(dark_blue["text_active"], dark_crimson["text_active"])
            self.assertNotEqual(dark_forest["text_active"], neutral_dark["text_active"])
            self.assertNotEqual(bright_mint["text_active"], bright_sky["text_active"])
            self.assertNotEqual(dark_blue["text_sub"], dark_crimson["text_sub"])
            self.assertNotEqual(dark_blue["accent"], dark_crimson["accent"])
            for pal in (dark_blue, dark_forest, dark_crimson, neutral_dark, bright_mint, bright_sky):
                for key in color_keys:
                    self.assertTrue(pal[key].startswith("#"), f"{key}={pal[key]} must be #RRGGBB/#AARRGGBB")
                    self.assertTrue(QColor(pal[key]).isValid(), f"Invalid QColor for {key}: {pal[key]}")

            # 2. Fully transparent PNG grab falls back gracefully instead of returning pitch-black
            trans_grab = Path(tmp) / "empty_grab.png"
            timg = QImage(32, 32, QImage.Format_ARGB32)
            timg.fill(QColor(0, 0, 0, 0))
            timg.save(str(trans_grab))
            self.assertIsNone(_sample_png_region(trans_grab, 0.0, 0.0, 1.0, 1.0))

            fb_pal = sample_background(
                {"grab_path": str(trans_grab), "panel_mode": True, "fallback_bg": "#F4F6FA"}
            )
            self.assertTrue(fb_pal["is_light_bg"])

        # 3. Verify themes.js resolveOnlyLyricsTheme in a live Qt6 QQmlEngine with QQuickView/QtQuick
        themes_path = Path(__file__).resolve().parents[1] / "package" / "contents" / "ui" / "code" / "themes.js"
        themes_url = themes_path.as_uri()
        probe_url = str(Path(__file__).resolve())
        probe_script = f"""
import json, os, sys
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine

app = QGuiApplication([])
warnings = []
engine = QQmlEngine()
engine.warnings.connect(lambda ws: warnings.extend([w.toString() for w in ws]))

comp = QQmlComponent(engine)
comp.setData(b'''
import QtQuick
import "{themes_url}" as Themes
QtObject {{
    property var darkSample: ({json.dumps(dark_blue)})
    property var lightSample: ({json.dumps(bright_mint)})
    property var legacyRgba: ({{
        ok: true, is_light_bg: false,
        text_active: "#FCFDFD",
        text_dim: "rgba(252, 252, 252, 0.50)",
        text_sub: "rgba(252, 252, 252, 0.80)",
        accent: "#60A5FA",
        accent_secondary: "#38BDF8",
        shadow_color: "rgba(0, 0, 0, 0.78)"
    }})
    property var darkTheme: Themes.resolveOnlyLyricsTheme(true, darkSample, true, ({{accent: "#8B5CF6", accentSecondary: "#38BDF8", shadowColor: "#000"}}))
    property var lightTheme: Themes.resolveOnlyLyricsTheme(true, lightSample, true, ({{accent: "#8B5CF6", accentSecondary: "#38BDF8", shadowColor: "#000"}}))
    property var legacyTheme: Themes.resolveOnlyLyricsTheme(true, legacyRgba, true, ({{accent: "#8B5CF6", accentSecondary: "#38BDF8", shadowColor: "#000"}}))
}}
''', QUrl.fromLocalFile({json.dumps(probe_url)}))

assert comp.isReady(), (str(comp.status()), [e.toString() for e in comp.errors()])
obj = comp.create()
assert obj is not None
dt = obj.property("darkTheme").toVariant()
lt = obj.property("lightTheme").toVariant()
lg = obj.property("legacyTheme").toVariant()
print(json.dumps({{
    "warnings": warnings,
    "dark_lightness": dt["textActive"].lightness() / 255.0,
    "light_lightness": lt["textActive"].lightness() / 255.0,
    "dark_is_light": dt["isLightBg"],
    "light_is_light": lt["isLightBg"],
    "legacy_dim_alpha": round(lg["textDim"].alphaF(), 2),
}}))
"""
        proc = subprocess.run([sys.executable, "-c", probe_script], capture_output=True, text=True)
        self.assertEqual(proc.returncode, 0, f"probe stderr: {proc.stderr}\nstdout: {proc.stdout}")
        res = json.loads(proc.stdout.strip())
        self.assertEqual(res["warnings"], [], f"QML runtime warnings: {res['warnings']}")
        self.assertFalse(res["dark_is_light"])
        self.assertTrue(res["light_is_light"])
        self.assertGreater(res["dark_lightness"], 0.65)
        self.assertLess(res["light_lightness"], 0.35)
        self.assertAlmostEqual(res["legacy_dim_alpha"], 0.5, places=1)

    def test_youtube_word_clamping_and_monotonic_mpris(self) -> None:
        import subprocess
        from mpris_monitor import MprisMonitor

        # 1. Rolling YouTube json3: overlapping dDurationMs, missing mid-line tOffsetMs, duplicate cues
        raw_json3 = json.dumps(
            {
                "events": [
                    {
                        "tStartMs": 240,
                        "dDurationMs": 3760,
                        "segs": [
                            {"utf8": "Cloud"},
                            {"utf8": " [music]", "tOffsetMs": 290},
                            {"utf8": " is", "tOffsetMs": 320},
                            {"utf8": " tool"},  # missing tOffsetMs mid-line must not rewind to start_ms
                            {"utf8": " now", "tOffsetMs": 1360},
                        ],
                    },
                    {
                        "tStartMs": 2159,
                        "dDurationMs": 2000,
                        "segs": [{"utf8": "Next"}, {"utf8": " line", "tOffsetMs": 300}],
                    },
                    {
                        "tStartMs": 2159,
                        "dDurationMs": 2000,
                        "segs": [{"utf8": "Next"}, {"utf8": " line", "tOffsetMs": 300}],
                    },
                ]
            }
        )
        lines = parse_youtube_timedtext(raw_json3)
        self.assertEqual(len(lines), 2)
        words = lines[0]["words"]
        for i in range(len(words) - 1):
            self.assertLess(words[i]["t"], words[i + 1]["t"])
            self.assertLessEqual(words[i]["t"] + words[i]["d"], words[i + 1]["t"])
        self.assertLessEqual(words[-1]["t"] + words[-1]["d"], lines[1]["t"])

        # 2. Quantized / delayed browser MPRIS position must advance monotonically until a real seek
        entry: dict = {
            "bus_name": "org.mpris.MediaPlayer2.plasma-browser-integration",
            "track_key": "yt:vDmjw-c_R2k",
            "playback_status": "Playing",
            "rate": 1.0,
            "duration_ms": 120000,
        }
        MprisMonitor._apply_position_sample(entry, 10000, 1000, None)
        est0 = MprisMonitor._interpolated_pos_ms(entry, 1000)

        # Unchanged frozen Position at t=1750ms must not snap back to 10000
        prev = dict(entry)
        MprisMonitor._apply_position_sample(entry, 10000, 1750, prev)
        est1 = MprisMonitor._interpolated_pos_ms(entry, 1750)
        self.assertGreaterEqual(est1, 10700)
        self.assertEqual(entry["seek_seq"], 0)

        # Delayed browser tick 11000 at t=2500ms while clock is ~11500 must not rewind
        prev = dict(entry)
        MprisMonitor._apply_position_sample(entry, 11000, 2500, prev)
        est2 = MprisMonitor._interpolated_pos_ms(entry, 2500)
        self.assertGreaterEqual(est2, est1)
        self.assertEqual(entry["seek_seq"], 0)

        # Next tick catches up smoothly
        prev = dict(entry)
        est3 = MprisMonitor._interpolated_pos_ms(entry, 3250)
        self.assertGreaterEqual(est3, est2)

        # Real user backward seek (-5s) must reset immediately and increment seek_seq
        prev = dict(entry)
        MprisMonitor._apply_position_sample(entry, 6000, 3500, prev)
        est_seek = MprisMonitor._interpolated_pos_ms(entry, 3500)
        self.assertEqual(est_seek, 6000)
        self.assertEqual(entry["seek_seq"], 1)

        # 3. Verify KaraokeText.qml rich-text word highlighting with leading space in Qt6 QQmlEngine
        kt_url = (Path(__file__).resolve().parents[1] / "package" / "contents" / "ui" / "components" / "KaraokeText.qml").as_uri()
        kt_script = f"""
import json, os
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine

app = QGuiApplication([])
warnings = []
engine = QQmlEngine()
engine.warnings.connect(lambda ws: warnings.extend([w.toString() for w in ws]))
comp = QQmlComponent(engine, QUrl("{kt_url}"))
assert comp.isReady(), [e.toString() for e in comp.errors()]
obj = comp.create()
assert obj is not None
obj.setProperty("isCurrent", True)
obj.setProperty("karaokeSweep", True)
obj.setProperty("text", "Hello world")
obj.setProperty("words", [{{"t": 1000, "d": 300, "text": "Hello"}}, {{"t": 1300, "d": 400, "text": " world"}}])
obj.setProperty("effectivePosMs", 1320)
html_mid = obj.buildWordRichText()
obj.setProperty("effectivePosMs", 1720)
html_end = obj.buildWordRichText()
print(json.dumps({{"warnings": warnings, "html_mid": html_mid, "html_end": html_end}}))
"""
        proc = subprocess.run([sys.executable, "-c", kt_script], capture_output=True, text=True)
        self.assertEqual(proc.returncode, 0, f"kt stderr: {proc.stderr}\nstdout: {proc.stdout}")
        kt_res = json.loads(proc.stdout.strip())
        self.assertEqual(kt_res["warnings"], [], f"KaraokeText warnings: {kt_res['warnings']}")
        # At 1320ms, leading space + at least first letter 'w' should be accent-highlighted without jumping back
        self.assertIn(" w</span>", kt_res["html_mid"])
        self.assertIn("orld</span>", kt_res["html_mid"])
        # At 1720ms, both words completed into active color
        self.assertNotIn("#8b5cf6", kt_res["html_end"].lower())


class TestIgnoredAppsAndAudioFilter(unittest.TestCase):
    def test_wildcard_matching_and_mpris_ignore(self) -> None:
        pats = parse_ignore_patterns("nectarlink*, kdeconnect\n*daemon")
        self.assertEqual(pats, ["nectarlink*", "kdeconnect", "*daemon"])

        self.assertTrue(match_ignored_app(["org.mpris.MediaPlayer2.nectarlink-desktop.instance12", "NectarLink Desktop"], pats))
        self.assertTrue(match_ignored_app(["/usr/bin/nectarlink-cli", "nectarlink-cli"], pats))
        self.assertTrue(match_ignored_app(["nectarlink", "NectarLink"], pats))
        self.assertTrue(match_ignored_app(["KDE Connect"], pats))
        self.assertFalse(match_ignored_app(["org.mpris.MediaPlayer2.elisa", "Elisa", "elisa"], pats))
        # Ensure org* does not accidentally match org.mpris.MediaPlayer2 prefix on unrelated apps
        self.assertFalse(match_ignored_app(["org.mpris.MediaPlayer2.elisa", "Elisa"], ["org*"]))

        # Exact prefix-free glob *-cli
        cli_only = parse_ignore_patterns("*-cli")
        self.assertTrue(match_ignored_app(["nectarlink-cli"], cli_only))
        self.assertFalse(match_ignored_app(["nectarlink-desktop"], cli_only))

    def test_audio_stream_suppression_and_merged_ignore_config(self) -> None:
        pats = parse_ignore_patterns("nectarlink*")
        clients = [
            {"index": 10, "properties": {"application.name": "NectarLink CLI", "application.process.binary": "nectarlink-cli"}},
            {"index": 20, "properties": {"application.name": "Elisa", "application.process.binary": "elisa"}},
            {"index": 30, "properties": {"application.name": "cava", "application.process.binary": "cava"}},
        ]
        # 1. Only ignored app is actively outputting sound (even if Elisa is paused/corked)
        si_ignored_only = [
            {"index": 1, "corked": False, "mute": False, "client": 10, "properties": {"node.name": "nectarlink-cli"}},
            {"index": 2, "corked": True, "mute": False, "client": 20, "properties": {"node.name": "elisa"}},
            {"index": 3, "corked": False, "mute": False, "client": 30, "properties": {"node.name": "cava"}},
        ]
        res1 = AudioStreamMonitor.classify_streams(si_ignored_only, clients, pats)
        self.assertTrue(res1["suppressed_by_ignore"])
        self.assertEqual(res1["ignored_streams"], ["nectarlink-cli"])

        # 2. Allowed player Elisa is actively playing simultaneously -> do not mute allowed music
        si_both = [
            {"index": 1, "corked": False, "mute": False, "client": 10, "properties": {"node.name": "nectarlink-cli"}},
            {"index": 2, "corked": False, "mute": False, "client": 20, "properties": {"node.name": "elisa"}},
        ]
        res2 = AudioStreamMonitor.classify_streams(si_both, clients, pats)
        self.assertFalse(res2["suppressed_by_ignore"])

        # 3. WsLyricsService merges ignoredPlayers (widget) and lockIgnoredApps (lockscreen)
        old_cache = os.environ.get("XDG_CACHE_HOME")
        old_cfg = os.environ.get("XDG_CONFIG_HOME")
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
            os.environ["XDG_CACHE_HOME"] = tmp
            os.environ["XDG_CONFIG_HOME"] = tmp
            svc = WsLyricsService()
            try:
                svc.update_settings({"ignoredPlayers": "nectarlink*", "lockIgnoredApps": "discord*"})
                self.assertEqual(svc._combined_ignored_patterns(), ["nectarlink*", "discord*"])
                svc.audio.set_active(True, True, suppressed=True, ignored_streams=["nectarlink-cli"])
                aud = svc.audio.get_state()
                self.assertTrue(aud["suppressed_by_ignore"])
                self.assertEqual(aud["energy"], 0.0)
                self.assertEqual(aud["bars"], [0.0] * 12)
            finally:
                svc.shutdown()
                if old_cache is None:
                    os.environ.pop("XDG_CACHE_HOME", None)
                else:
                    os.environ["XDG_CACHE_HOME"] = old_cache
                if old_cfg is None:
                    os.environ.pop("XDG_CONFIG_HOME", None)
                else:
                    os.environ["XDG_CONFIG_HOME"] = old_cfg

    def test_text_outline_components_and_auto_color(self) -> None:
        import subprocess

        ui_dir = Path(__file__).resolve().parents[1] / "package" / "contents" / "ui"
        comp_url = (ui_dir / "components").as_uri()
        themes_url = (ui_dir / "code" / "themes.js").as_uri()
        probe_url = str(Path(__file__).resolve())

        qscript = f"""
import json, os
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QUrl
from PySide6.QtGui import QColor, QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine

app = QGuiApplication([])
warnings = []
engine = QQmlEngine()
engine.warnings.connect(lambda ws: warnings.extend([w.toString() for w in ws]))

comp = QQmlComponent(engine)
comp.setData(b'''
import QtQuick
import "{comp_url}"
import "{themes_url}" as Themes

Item {{
    property color lightTxtOutline: Themes.autoOutlineColor("#FFFFFF", "")
    property color darkTxtOutline: Themes.autoOutlineColor("#0F172A", "")
    property color customOutline: Themes.autoOutlineColor("#FFFFFF", "#8B5CF6")

    KaraokeText {{
        width: 300
        text: "Outlined lyric line"
        translation: "Outlined subtitle"
        isCurrent: true
        outlineEnabled: true
        outlineColor: lightTxtOutline
        outlineWidth: 3
    }}

    ClockOverlay {{
        width: 240
        height: 80
        outlineEnabled: true
        outlineColor: darkTxtOutline
        outlineWidth: 3
    }}

    MarqueeLabel {{
        width: 220
        text: "Panel outlined lyric"
        outlineEnabled: true
        outlineColor: customOutline
        outlineWidth: 2
    }}
}}
''', QUrl.fromLocalFile({json.dumps(probe_url)}))

assert comp.isReady(), [e.toString() for e in comp.errors()]
obj = comp.create()
assert obj is not None
print(json.dumps({{
    "warnings": warnings,
    "light_lum": QColor(obj.property("lightTxtOutline")).lightnessF(),
    "dark_lum": QColor(obj.property("darkTxtOutline")).lightnessF(),
    "custom": QColor(obj.property("customOutline")).name(),
}}))
"""
        proc = subprocess.run([sys.executable, "-c", qscript], capture_output=True, text=True)
        self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}\nstdout: {proc.stdout}")
        res = json.loads(proc.stdout.strip())
        self.assertEqual(res["warnings"], [], f"Outline QML warnings: {res['warnings']}")
        # Light text gets dark outline; dark text gets bright outline
        self.assertLess(res["light_lum"], 0.15)
        self.assertGreater(res["dark_lum"], 0.85)
        self.assertEqual(res["custom"], "#8b5cf6")


if __name__ == "__main__":
    unittest.main(verbosity=2)
