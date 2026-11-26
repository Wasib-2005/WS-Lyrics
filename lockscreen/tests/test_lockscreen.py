#!/usr/bin/env python3
"""Automated tests for ws-lyrics KDE Plasma 6 Lock Screen plugin and C++ QML bridge."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

LOCKSCREEN_ROOT = Path(__file__).resolve().parents[1]
PKG_DIR = LOCKSCREEN_ROOT / "package"
UI_DIR = PKG_DIR / "contents" / "ui"


class TestLockScreen(unittest.TestCase):
    def test_bridge_wallpaper_palette_and_audio_visualizer_qml(self) -> None:
        from PySide6.QtGui import QColor, QImage

        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            light_img = tmp_dir / "bright.png"
            dark_img = tmp_dir / "dark.png"

            img1 = QImage(40, 40, QImage.Format_RGB32)
            img1.fill(QColor(215, 236, 255))
            img1.save(str(light_img))

            img2 = QImage(40, 40, QImage.Format_RGB32)
            img2.fill(QColor(18, 36, 78))
            img2.save(str(dark_img))

            bridge_url = (UI_DIR / "bridge").as_uri()
            probe_url = str(Path(__file__).resolve())

            script = f"""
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
import "{bridge_url}"
import "{(UI_DIR / "components").as_uri()}"
QtObject {{
    property var lightPal: LockBridge.sampleWallpaperColors("{light_img.as_uri()}")
    property var darkPal: LockBridge.sampleWallpaperColors("{dark_img.as_uri()}")
    property var fedoraPath: LockBridge.resolveWallpaperPath("/usr/share/wallpapers/Fedora/")
    property AudioVisualizer vis: AudioVisualizer {{
        width: 400
        height: 90
        bars: [0.1, 0.5, 0.9, 0.4, 0.2]
        activePlaying: true
        styleMode: "mirror"
    }}
    property ClockOverlay clk: ClockOverlay {{
        width: 320
        height: 120
        formatString: "hh[64]:mm[64]\\ndddd[20]"
    }}
}}
''', QUrl.fromLocalFile({json.dumps(probe_url)}))

assert comp.isReady(), [e.toString() for e in comp.errors()]
obj = comp.create()
assert obj is not None
def to_py(v):
    return v.toVariant() if hasattr(v, "toVariant") else v
lp = to_py(obj.property("lightPal"))
dp = to_py(obj.property("darkPal"))
fp = to_py(obj.property("fedoraPath"))
print(json.dumps({{
    "warnings": warnings,
    "light_is_light": lp["isLight"],
    "dark_is_light": dp["isLight"],
    "light_text": lp["textActive"],
    "dark_text": dp["textActive"],
    "fedora_resolved": fp,
    "light_valid": QColor(lp["textActive"]).isValid(),
    "dark_valid": QColor(dp["textActive"]).isValid(),
}}))
"""
            proc = subprocess.run([sys.executable, "-c", script], capture_output=True, text=True)
            self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}\nstdout: {proc.stdout}")
            res = json.loads(proc.stdout.strip())
            self.assertEqual(res["warnings"], [], f"QML warnings: {res['warnings']}")
            self.assertTrue(res["light_is_light"])
            self.assertFalse(res["dark_is_light"])
            self.assertTrue(res["light_valid"])
            self.assertTrue(res["dark_valid"])
            self.assertNotEqual(res["light_text"], res["dark_text"])
            if Path("/usr/share/wallpapers/Fedora/").exists():
                self.assertTrue(Path(res["fedora_resolved"]).is_file(), f"Bad Fedora resolved path: {res['fedora_resolved']}")

    def test_kscreenlocker_greet_testing_mode_fetches_lyrics_over_bridge(self) -> None:
        greet_bin = Path("/usr/libexec/kscreenlocker_greet")
        if not greet_bin.is_file():
            self.skipTest("kscreenlocker_greet not installed")

        state_requests: list[str] = []

        class MockDaemonHandler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, fmt: str, *args: object) -> None:
                return

            def do_GET(self) -> None:
                state_requests.append(self.path)
                if self.path == "/health":
                    raw = json.dumps({"ok": True}).encode()
                else:
                    raw = json.dumps(
                        {
                            "ok": True,
                            "active_player": {
                                "bus_name": "org.mpris.MediaPlayer2.spotify",
                                "identity": "Spotify",
                                "playback_status": "Playing",
                                "title": "Lock Screen Track",
                                "artist": "Test Artist",
                                "album": "Test Album",
                                "art_url": "",
                                "position_ms": 1200,
                                "duration_ms": 180000,
                                "seek_seq": 0,
                                "rate": 1.0,
                                "effective_rate": 1.0,
                            },
                            "lyrics": {
                                "status": "ok",
                                "synced": True,
                                "source": "lrclib",
                                "source_label": "LRCLIB",
                                "total_offset_ms": 0,
                                "lines": [
                                    {"t": 0, "d": 2500, "text": "Line one on lock screen", "translation": "", "words": []},
                                    {"t": 2500, "d": 2500, "text": "Line two on lock screen", "translation": "", "words": []},
                                ],
                            },
                            "audio": {
                                "enabled": True,
                                "energy": 0.4,
                                "bass": 0.5,
                                "bars": [0.2, 0.6, 0.8, 0.5, 0.3, 0.2, 0.4, 0.7, 0.5, 0.3, 0.2, 0.1],
                            },
                        }
                    ).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(raw)))
                self.end_headers()
                self.wfile.write(raw)

        server = ThreadingHTTPServer(("127.0.0.1", 0), MockDaemonHandler)
        port = server.server_address[1]
        t = threading.Thread(target=server.serve_forever, daemon=True)
        t.start()

        try:
            # Verify LockBridge receives HTTP/1.1 /state directly into QML properties
            bridge_url = (UI_DIR / "bridge").as_uri()
            probe_url = str(Path(__file__).resolve())
            qscript = f"""
import json, os, time
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QUrl, QCoreApplication, QEventLoop
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine

app = QGuiApplication([])
engine = QQmlEngine()
comp = QQmlComponent(engine)
comp.setData(b'''
import QtQuick
import "{bridge_url}"
QtObject {{
    property bool ready: LockBridge.daemonReady
    property bool hasP: LockBridge.hasPlayer
    property string title: LockBridge.trackTitle
    property int lcount: LockBridge.lines.length
    property int curIdx: LockBridge.currentLineIndex
    Component.onCompleted: {{ LockBridge.setBackendPort({port}); }}
}}
''', QUrl.fromLocalFile({json.dumps(probe_url)}))
assert comp.isReady(), [e.toString() for e in comp.errors()]
obj = comp.create()
t0 = time.monotonic()
while time.monotonic() - t0 < 2.0:
    QCoreApplication.processEvents(QEventLoop.AllEvents, 40)
    if obj.property("ready") and obj.property("lcount") > 0:
        break
    time.sleep(0.02)
print(json.dumps({{
    "ready": obj.property("ready"),
    "hasP": obj.property("hasP"),
    "title": obj.property("title"),
    "lcount": obj.property("lcount"),
    "curIdx": obj.property("curIdx"),
}}))
"""
            qproc = subprocess.run([sys.executable, "-c", qscript], capture_output=True, text=True)
            self.assertEqual(qproc.returncode, 0, f"stderr: {qproc.stderr}\nstdout: {qproc.stdout}")
            qres = json.loads(qproc.stdout.strip())
            self.assertTrue(qres["ready"])
            self.assertTrue(qres["hasP"])
            self.assertEqual(qres["title"], "Lock Screen Track")
            self.assertEqual(qres["lcount"], 2)
            self.assertEqual(qres["curIdx"], 0)

            with tempfile.TemporaryDirectory() as tmp:
                tmp_dir = Path(tmp)
                cfg = tmp_dir / "cfg"
                data = tmp_dir / "data"
                cfg.mkdir()
                wp_target = data / "plasma" / "wallpapers" / "dev.wslyrics.lockscreen"
                wp_target.parent.mkdir(parents=True)
                os.symlink(PKG_DIR, wp_target)

                (cfg / "kscreenlockerrc").write_text(
                    "[Greeter]\n"
                    "WallpaperPlugin=dev.wslyrics.lockscreen\n\n"
                    "[Greeter][LnF][General]\n"
                    "alwaysShowClock=false\n\n"
                    "[Greeter][Wallpaper][dev.wslyrics.lockscreen][General]\n"
                    f"BackendPort={port}\n"
                    "VisualizerAlwaysListen=false\n",
                    encoding="utf-8",
                )
                env = dict(
                    os.environ,
                    XDG_CONFIG_HOME=str(cfg),
                    XDG_DATA_HOME=str(data),
                    QT_LOGGING_RULES="*.debug=false;qml.debug=true",
                )
                proc = subprocess.run(
                    ["timeout", "3", str(greet_bin), "--testing"],
                    env=env,
                    capture_output=True,
                    text=True,
                )
                self.assertIn(proc.returncode, (0, 124))
                self.assertNotIn("Error loading the wallpaper", proc.stderr)
                self.assertNotIn("ReferenceError:", proc.stderr)
                self.assertNotIn("TypeError:", proc.stderr)
                self.assertIn("/state", state_requests, f"LockBridge did not poll mock daemon! stderr={proc.stderr}")
        finally:
            server.shutdown()
            server.server_close()

    def test_scene_collapses_empty_lyrics_and_all_styles_and_visualizers(self) -> None:
        comp_url = (UI_DIR / "components").as_uri()
        bridge_url = (UI_DIR / "bridge").as_uri()
        probe_url = str(Path(__file__).resolve())

        qscript = f"""
import json, os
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
import "{bridge_url}"
import "{comp_url}"

Item {{
    width: 1280
    height: 720

    property var mockCfg: ({{
        Image: "/usr/share/wallpapers/Fedora/",
        PreviewImage: "null",
        Color: "#0B0E17",
        FillMode: 2,
        WallpaperBlur: false,
        BlurRadius: 18,
        BgDimming: 0.28,
        ShowAlbumBackdrop: true,
        AlbumBackdropOpacity: 0.34,
        ShowClock: true,
        ClockFormat: "hh[84]:mm[84]\\ndddd[22]",
        ClockBaseSize: 64,
        ClockAlignment: "center",
        ClockFontFamily: "",
        ClockFontWeight: 700,
        DynamicColors: true,
        CustomTextColor: "#F8FAFC",
        CustomAccentColor: "#8B5CF6",
        ShowLyrics: true,
        LyricsStyle: "multiline",
        LyricsFontSize: 26,
        LyricsAlignment: "center",
        ShowTrackBadge: true,
        ShowTranslation: true,
        KaraokeSweep: true,
        LyricsCrossfade: true,
        LyricsEdgeFade: true,
        LyricsZoomFocus: true,
        LyricsDepthBlur: true,
        LyricsBassPulse: true,
        NeonGlow: false,
        TextOutline: true,
        TextOutlineColor: "",
        TextOutlineWidth: 3,
        LyricsBackdropOpacity: 0.18,
        ShowVisualizer: true,
        VisualizerStyle: "mirror",
        VisualizerHeight: 96,
        VisualizerBarCount: 28,
        VisualizerBarRadius: 6,
        VisualizerSensitivity: 1.2,
        VisualizerGlow: true,
        VisualizerReflection: true,
        VisualizerHideIdle: false,
        VisualizerAlwaysListen: true,
        BackendPort: 47321
    }})

    property bool simHasPlayer: false
    property string simStatus: "idle"
    property var simLines: []

    property QtObject mockBridge: QtObject {{
        readonly property bool hasPlayer: simHasPlayer
        readonly property bool isPlaying: simHasPlayer
        readonly property string trackTitle: simHasPlayer ? "Demo Track" : ""
        readonly property string trackArtist: simHasPlayer ? "Artist" : ""
        readonly property string playerIdentity: "Elisa"
        readonly property string artUrl: ""
        readonly property string sourceName: simLines.length > 0 ? "lrclib" : ""
        readonly property string sourceLabel: simLines.length > 0 ? "LRCLIB" : ""
        readonly property string lyricsStatus: simStatus
        readonly property bool isSynced: true
        readonly property var lines: simLines
        readonly property int currentLineIndex: simLines.length > 0 ? 0 : -1
        readonly property real lineProgress: 0.5
        readonly property int effectivePositionMs: 1200
        readonly property var audioBars: [0.3, 0.7, 0.5, 0.8, 0.4, 0.6]
        readonly property real audioEnergy: 0.55
        readonly property real audioBass: 0.65
        function resolveWallpaperPath(v) {{ return LockBridge.resolveWallpaperPath(v); }}
        function sampleWallpaperColors(v) {{ return LockBridge.sampleWallpaperColors(v); }}
    }}

    LockScreenScene {{
        id: scene
        anchors.fill: parent
        cfg: mockCfg
        bridge: mockBridge
    }}

    readonly property bool sceneHasLyrics: scene.hasDisplayableLyrics
}}
''', QUrl.fromLocalFile({json.dumps(probe_url)}))

assert comp.isReady(), [e.toString() for e in comp.errors()]
root = comp.create()
assert root is not None

# 1. Idle (nothing playing) -> collapsed lyrics
idle_vis = root.property("sceneHasLyrics")

# 2. Playing audio with NO lyrics -> still collapsed lyrics
root.setProperty("simHasPlayer", True)
root.setProperty("simStatus", "not_found")
nolyr_vis = root.property("sceneHasLyrics")

# 3. Playing with synced lyrics -> visible lyrics
root.setProperty("simLines", [{{"text": "Hello lock screen", "translation": "Sub", "startMs": 0, "endMs": 4000, "words": []}}])
root.setProperty("simStatus", "ok")
active_vis = root.property("sceneHasLyrics")

# 4. Cycle through every lyric layout and visualizer mode
lyric_styles = ["multiline", "spotlight", "singleline", "typewriter"]
vis_styles = ["mirror", "wave", "bars", "peaks", "ribbon", "orb"]
for ls in lyric_styles:
    for vs in vis_styles:
        c = dict(root.property("mockCfg").toVariant() if hasattr(root.property("mockCfg"), "toVariant") else root.property("mockCfg"))
        c["LyricsStyle"] = ls
        c["VisualizerStyle"] = vs
        root.setProperty("mockCfg", c)

del root, comp, engine
print(json.dumps({{
    "warnings": warnings,
    "idle_vis": idle_vis,
    "nolyr_vis": nolyr_vis,
    "active_vis": active_vis,
}}))
"""
        proc = subprocess.run([sys.executable, "-c", qscript], capture_output=True, text=True)
        self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}\nstdout: {proc.stdout}")
        res = json.loads(proc.stdout.strip().splitlines()[-1])
        self.assertEqual(res["warnings"], [], f"Unexpected QML warnings: {res['warnings']}")
        self.assertFalse(res["idle_vis"])
        self.assertFalse(res["nolyr_vis"])
        self.assertTrue(res["active_vis"])

    def test_studio_control_app_config_roundtrip_and_ui(self) -> None:
        app_dir = LOCKSCREEN_ROOT / "app"
        with tempfile.TemporaryDirectory() as tmp:
            cfg_home = Path(tmp) / "xdg_cfg"
            cfg_home.mkdir()

            script = f"""
import json, os, sys
os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["XDG_CONFIG_HOME"] = {json.dumps(str(cfg_home))}
sys.path.insert(0, {json.dumps(str(app_dir))})

import ws_lyrics_app as app_mod
from PySide6.QtCore import QCoreApplication, QEventLoop
from PySide6.QtGui import QGuiApplication
from PySide6.QtQuickControls2 import QQuickStyle

QQuickStyle.setStyle("Fusion")
app = QGuiApplication([])
engine, backend, cfg_map = app_mod.create_engine_and_window(None, headless=False)
for _ in range(8):
    QCoreApplication.processEvents(QEventLoop.AllEvents, 20)

root = engine.rootObjects()[0]
scene = root.property("sceneItem")
assert scene is not None

demo_lyrics_vis = bool(scene.property("hasDisplayableLyrics"))
root.setProperty("previewMode", "empty")
QCoreApplication.processEvents(QEventLoop.AllEvents, 20)
empty_lyrics_vis = bool(scene.property("hasDisplayableLyrics"))

backend.setLockPluginEnabled(True)
backend.applyPreset("neon")
backend.setConfigValue("VisualizerStyle", "ribbon")
backend.setConfigValue("LyricsStyle", "typewriter")
backend.setConfigValue("VisualizerBarCount", 36)
backend.addIgnorePattern("nectarlink*")
backend.addIgnorePattern("kdeconnect")
backend.removeIgnorePattern("kdeconnect")
backend.setConfigValue("TextOutline", True)
backend.setConfigValue("TextOutlineWidth", 3)
backend.setConfigValue("TextOutlineColor", "#22D3EE")
saved_ok = backend.saveConfig()
dirty_after_save = backend.dirty

# Close first studio window cleanly
for obj in engine.rootObjects():
    obj.setProperty("visible", False)
    obj.deleteLater()
QCoreApplication.processEvents(QEventLoop.AllEvents, 20)
del scene, root, cfg_map, backend, engine

# Reload in a fresh ConfigBackend against the same temp XDG_CONFIG_HOME
engine2, backend2, cfg_map2 = app_mod.create_engine_and_window(None, headless=True)
reloaded = {{
    "enabled": backend2.lockPluginEnabled,
    "vis_style": cfg_map2.value("VisualizerStyle"),
    "lyric_style": cfg_map2.value("LyricsStyle"),
    "bar_count": cfg_map2.value("VisualizerBarCount"),
    "neon_glow": cfg_map2.value("NeonGlow"),
    "text_outline": cfg_map2.value("TextOutline"),
    "text_outline_width": cfg_map2.value("TextOutlineWidth"),
    "text_outline_color": cfg_map2.value("TextOutlineColor"),
    "ignored_apps": cfg_map2.value("IgnoredApps"),
    "dirty": backend2.dirty,
}}
del cfg_map2, backend2, engine2

print(json.dumps({{
    "demo_lyrics_vis": demo_lyrics_vis,
    "empty_lyrics_vis": empty_lyrics_vis,
    "saved_ok": saved_ok,
    "dirty_after_save": dirty_after_save,
    "reloaded": reloaded,
}}))
"""
            proc = subprocess.run([sys.executable, "-c", script], capture_output=True, text=True)
            self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}\nstdout: {proc.stdout}")
            res = json.loads(proc.stdout.strip().splitlines()[-1])
            self.assertTrue(res["demo_lyrics_vis"])
            self.assertFalse(res["empty_lyrics_vis"])
            self.assertTrue(res["saved_ok"])
            self.assertFalse(res["dirty_after_save"])
            self.assertTrue(res["reloaded"]["enabled"])
            self.assertEqual(res["reloaded"]["vis_style"], "ribbon")
            self.assertEqual(res["reloaded"]["lyric_style"], "typewriter")
            self.assertEqual(res["reloaded"]["bar_count"], 36)
            self.assertTrue(res["reloaded"]["neon_glow"])
            self.assertTrue(res["reloaded"]["text_outline"])
            self.assertEqual(res["reloaded"]["text_outline_width"], 3)
            self.assertEqual(res["reloaded"]["text_outline_color"], "#22D3EE")
            self.assertEqual(res["reloaded"]["ignored_apps"], "nectarlink*")
            self.assertFalse(res["reloaded"]["dirty"])
            self.assertTrue((cfg_home / "kscreenlockerrc").is_file())

    def test_lockbridge_pushes_ignored_apps_and_suppresses_audio(self) -> None:
        received_configs = []

        class IgnoreMockHandler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"
            def log_message(self, fmt, *args):
                return
            def do_GET(self):
                if self.path == "/health":
                    raw = json.dumps({"ok": True}).encode("utf-8")
                else:
                    raw = json.dumps({
                        "ok": True,
                        "players": [],
                        "active_player": None,
                        "lyrics": {"status": "idle", "lines": [], "synced": False},
                        "audio": {"enabled": False, "suppressed_by_ignore": True, "energy": 0.0, "bass": 0.0, "bars": [0.0] * 12},
                    }).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(raw)))
                self.end_headers()
                self.wfile.write(raw)
            def do_POST(self):
                length = int(self.headers.get("Content-Length", "0") or 0)
                body = json.loads(self.rfile.read(length).decode("utf-8") or "{}") if length > 0 else {}
                received_configs.append(body)
                raw = json.dumps({"ok": True}).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(raw)))
                self.end_headers()
                self.wfile.write(raw)

        server = ThreadingHTTPServer(("127.0.0.1", 0), IgnoreMockHandler)
        port = server.server_address[1]
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            bridge_url = (UI_DIR / "bridge").as_uri()
            probe_url = str(Path(__file__).resolve())
            qscript = f"""
import json, os, time
os.environ["QT_QPA_PLATFORM"] = "offscreen"
from PySide6.QtCore import QUrl, QCoreApplication, QEventLoop
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine

app = QGuiApplication([])
engine = QQmlEngine()
comp = QQmlComponent(engine)
comp.setData(b'''
import QtQuick
import "{bridge_url}"
QtObject {{
    property bool ready: LockBridge.daemonReady
    property bool suppressed: LockBridge.audioSuppressedByIgnore
    property var bars: LockBridge.audioBars
    Component.onCompleted: {{
        LockBridge.ignoredApps = "nectarlink*";
        LockBridge.listenAlways = true;
        LockBridge.setBackendPort({port});
    }}
}}
''', QUrl.fromLocalFile({json.dumps(probe_url)}))
assert comp.isReady(), [e.toString() for e in comp.errors()]
obj = comp.create()
t0 = time.monotonic()
while time.monotonic() - t0 < 2.0:
    QCoreApplication.processEvents(QEventLoop.AllEvents, 40)
    if obj.property("ready") and obj.property("suppressed"):
        break
    time.sleep(0.02)
bars_py = obj.property("bars").toVariant() if hasattr(obj.property("bars"), "toVariant") else obj.property("bars")
print(json.dumps({{
    "ready": obj.property("ready"),
    "suppressed": obj.property("suppressed"),
    "max_bar": max(bars_py) if bars_py else -1,
}}))
"""
            proc = subprocess.run([sys.executable, "-c", qscript], capture_output=True, text=True)
            self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}\nstdout: {proc.stdout}")
            res = json.loads(proc.stdout.strip().splitlines()[-1])
            self.assertTrue(res["ready"])
            self.assertTrue(res["suppressed"])
            self.assertEqual(res["max_bar"], 0.0)
            self.assertTrue(any(c.get("lockIgnoredApps") == "nectarlink*" for c in received_configs), f"configs: {received_configs}")
        finally:
            server.shutdown()
            server.server_close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
