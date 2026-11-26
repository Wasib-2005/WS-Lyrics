#!/usr/bin/env python3
"""ws-lyrics Studio — standalone KDE Lock Screen configurator & live preview."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

from PySide6.QtCore import Property, QObject, QProcess, QUrl, Signal, Slot
from PySide6.QtGui import QColor, QGuiApplication, QIcon, QPalette
from PySide6.QtQml import QQmlApplicationEngine, QQmlPropertyMap
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtWidgets import QApplication

PLUGIN_ID = "dev.wslyrics.lockscreen"
PLUGIN_GROUP = ("Greeter", "Wallpaper", PLUGIN_ID, "General")
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".jxl", ".avif", ".bmp"}

DEFAULTS: dict[str, Any] = {
    # Wallpaper Layer
    "Image": "/usr/share/wallpapers/Fedora/",
    "PreviewImage": "null",
    "Color": "#0B0E17",
    "FillMode": 2,
    "WallpaperBlur": False,
    "BlurRadius": 18,
    "BgDimming": 0.28,
    "ShowAlbumBackdrop": True,
    "AlbumBackdropOpacity": 0.34,
    # Clock Section
    "ShowClock": True,
    "ClockFormat": "hh[84]:mm[84] am/pm[24]\ndddd[22], MMMM dd[22]",
    "ClockBaseSize": 64,
    "ClockAlignment": "center",
    "ClockFontFamily": "",
    "ClockFontWeight": 700,
    # Colors
    "DynamicColors": True,
    "CustomTextColor": "#F8FAFC",
    "CustomAccentColor": "#8B5CF6",
    # Lyrics Section & Effects
    "ShowLyrics": True,
    "LyricsStyle": "multiline",
    "LyricsFontSize": 26,
    "LyricsAlignment": "center",
    "ShowTrackBadge": True,
    "ShowTranslation": True,
    "KaraokeSweep": True,
    "LyricsCrossfade": True,
    "LyricsEdgeFade": True,
    "LyricsZoomFocus": True,
    "LyricsDepthBlur": True,
    "LyricsBassPulse": True,
    "NeonGlow": False,
    "TextOutline": False,
    "TextOutlineColor": "",
    "TextOutlineWidth": 2,
    "LyricsBackdropOpacity": 0.18,
    # Visualizer Section & Effects
    "ShowVisualizer": True,
    "VisualizerStyle": "mirror",
    "VisualizerHeight": 96,
    "VisualizerBarCount": 28,
    "VisualizerBarRadius": 6,
    "VisualizerSensitivity": 1.2,
    "VisualizerGlow": True,
    "VisualizerReflection": False,
    "VisualizerHideIdle": False,
    "VisualizerAlwaysListen": True,
    "BackendPort": 47321,
    "IgnoredApps": "",
}

PRESETS: dict[str, dict[str, Any]] = {
    "vinyl": {
        "ShowClock": True,
        "ShowLyrics": True,
        "ShowVisualizer": True,
        "BgDimming": 0.30,
        "LyricsStyle": "multiline",
        "LyricsAlignment": "center",
        "LyricsFontSize": 26,
        "KaraokeSweep": True,
        "LyricsCrossfade": True,
        "LyricsEdgeFade": True,
        "LyricsZoomFocus": True,
        "LyricsDepthBlur": True,
        "LyricsBassPulse": True,
        "NeonGlow": False,
        "LyricsBackdropOpacity": 0.22,
        "VisualizerStyle": "mirror",
        "VisualizerHeight": 104,
        "VisualizerBarCount": 32,
        "VisualizerBarRadius": 7,
        "VisualizerSensitivity": 1.25,
        "VisualizerGlow": True,
        "VisualizerReflection": False,
    },
    "neon": {
        "ShowClock": True,
        "ShowLyrics": True,
        "ShowVisualizer": True,
        "BgDimming": 0.42,
        "LyricsStyle": "spotlight",
        "LyricsAlignment": "center",
        "LyricsFontSize": 30,
        "KaraokeSweep": True,
        "LyricsCrossfade": True,
        "LyricsEdgeFade": False,
        "LyricsZoomFocus": True,
        "LyricsDepthBlur": True,
        "LyricsBassPulse": True,
        "NeonGlow": True,
        "LyricsBackdropOpacity": 0.28,
        "VisualizerStyle": "orb",
        "VisualizerHeight": 144,
        "VisualizerBarCount": 40,
        "VisualizerBarRadius": 8,
        "VisualizerSensitivity": 1.45,
        "VisualizerGlow": True,
        "VisualizerReflection": False,
    },
    "editorial": {
        "ShowClock": True,
        "ShowLyrics": True,
        "ShowVisualizer": True,
        "BgDimming": 0.26,
        "LyricsStyle": "typewriter",
        "LyricsAlignment": "left",
        "LyricsFontSize": 28,
        "KaraokeSweep": True,
        "LyricsCrossfade": True,
        "LyricsEdgeFade": False,
        "LyricsZoomFocus": True,
        "LyricsDepthBlur": False,
        "LyricsBassPulse": False,
        "NeonGlow": False,
        "LyricsBackdropOpacity": 0.16,
        "VisualizerStyle": "ribbon",
        "VisualizerHeight": 88,
        "VisualizerBarCount": 32,
        "VisualizerBarRadius": 4,
        "VisualizerSensitivity": 1.15,
        "VisualizerGlow": True,
        "VisualizerReflection": False,
    },
    "minimal": {
        "ShowClock": True,
        "ShowLyrics": True,
        "ShowVisualizer": True,
        "BgDimming": 0.20,
        "LyricsStyle": "singleline",
        "LyricsAlignment": "center",
        "LyricsFontSize": 32,
        "KaraokeSweep": True,
        "LyricsCrossfade": True,
        "LyricsEdgeFade": False,
        "LyricsZoomFocus": True,
        "LyricsDepthBlur": False,
        "LyricsBassPulse": True,
        "NeonGlow": False,
        "LyricsBackdropOpacity": 0.08,
        "VisualizerStyle": "peaks",
        "VisualizerHeight": 80,
        "VisualizerBarCount": 24,
        "VisualizerBarRadius": 6,
        "VisualizerSensitivity": 1.1,
        "VisualizerGlow": False,
        "VisualizerReflection": False,
    },
}

CLOCK_PRESETS = [
    {"label": "12-Hour Classic", "format": "hh[84]:mm[84] am/pm[24]\ndddd[22], MMMM dd[22]"},
    {"label": "24-Hour Bold", "format": "HH[86]:mm[86]\ndddd[22], d MMMM[22]"},
    {"label": "Stacked Big Hours", "format": "HH[108]\nmm[108]\nddd[18] d MMM[18]"},
    {"label": "Compact With Seconds", "format": "HH[68]:mm[68]:ss[34]\nyyyy-MM-dd[18]"},
    {"label": "Minimal Time", "format": "h[92]:mm[92] am/pm[26]"},
]


def locate_package_ui_dir() -> Path:
    """Resolve package/contents/ui either from the source tree or installed wallpaper dir."""
    env_override = os.environ.get("LYRICPULSE_LOCK_UI_DIR")
    if env_override:
        p = Path(env_override)
        if (p / "components" / "LockScreenScene.qml").is_file():
            return p

    script_dir = Path(__file__).resolve().parent
    candidates = [
        script_dir.parent / "package" / "contents" / "ui",
        Path.home() / ".local" / "share" / "plasma" / "wallpapers" / PLUGIN_ID / "contents" / "ui",
        Path("/usr/share/plasma/wallpapers") / PLUGIN_ID / "contents" / "ui",
    ]
    for cand in candidates:
        if (cand / "components" / "LockScreenScene.qml").is_file():
            return cand
    return candidates[0]


def kscreenlocker_rc_path() -> Path:
    """Return active XDG path to kscreenlockerrc."""
    xdg_cfg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg_cfg) if xdg_cfg else (Path.home() / ".config")
    return base / "kscreenlockerrc"


def _unescape_kconfig(val: str) -> str:
    return val.replace("\\n", "\n").replace("\\t", "\t").replace("\\\\", "\\")


def _coerce_value(key: str, raw: Any) -> Any:
    """Coerce a raw INI/JS value to the schema type defined in DEFAULTS."""
    default = DEFAULTS[key]
    if isinstance(default, bool):
        if isinstance(raw, str):
            return raw.strip().lower() in ("1", "true", "yes", "on")
        return bool(raw)
    if isinstance(default, int):
        try:
            return int(round(float(raw)))
        except (TypeError, ValueError):
            return default
    if isinstance(default, float):
        try:
            return round(float(raw), 3)
        except (TypeError, ValueError):
            return default
    return str(raw) if raw is not None else default


def _format_kwrite(val: Any) -> str:
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, int):
        return str(val)
    if isinstance(val, float):
        return f"{val:.3f}".rstrip("0").rstrip(".") or "0"
    return str(val)


def parse_kscreenlockerrc(rc_path: Path) -> dict[str, dict[str, str]]:
    """Parse KDE INI sections preserving nested [Group][Subgroup] headers."""
    sections: dict[str, dict[str, str]] = {}
    if not rc_path.is_file():
        return sections
    current = ""
    for line in rc_path.read_text(encoding="utf-8", errors="replace").splitlines():
        s = line.strip()
        if not s or s.startswith("#") or s.startswith(";"):
            continue
        if s.startswith("[") and s.endswith("]"):
            current = s
            sections.setdefault(current, {})
            continue
        if "=" in s:
            k, v = s.split("=", 1)
            sections.setdefault(current, {})[k.strip()] = _unescape_kconfig(v)
    return sections


def _run_kwrite(rc_path: Path, groups: tuple[str, ...], key: str, value: str) -> None:
    cmd = ["kwriteconfig6", "--file", str(rc_path)]
    for grp in groups:
        cmd.extend(["--group", grp])
    cmd.extend(["--key", key, value])
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)


def discover_wallpapers() -> list[dict[str, str]]:
    """Collect nearby local wallpapers and system wallpaper packages for quick selection."""
    items: list[dict[str, str]] = []
    seen: set[str] = set()

    def add_item(label: str, path_str: str, thumb: str) -> None:
        if path_str in seen:
            return
        seen.add(path_str)
        items.append({
            "label": label,
            "path": path_str,
            "thumbUrl": QUrl.fromLocalFile(thumb).toString(),
        })

    # 1. User Wallhaven / Pictures folders
    for folder in (Path.home() / "Pictures" / "Wallhaven", Path.home() / "Pictures"):
        if not folder.is_dir():
            continue
        for f in sorted(folder.iterdir()):
            if f.is_file() and f.suffix.lower() in IMAGE_EXTS:
                add_item(f.stem, f"file://{f}", str(f))
            if len(items) >= 16:
                break

    # 2. Installed system wallpapers (/usr/share/wallpapers/*)
    sys_wp = Path("/usr/share/wallpapers")
    if sys_wp.is_dir():
        for d in sorted(sys_wp.iterdir()):
            imgs_dir = d / "contents" / "images"
            if not imgs_dir.is_dir():
                continue
            candidates = sorted(
                (p for p in imgs_dir.iterdir() if p.suffix.lower() in IMAGE_EXTS),
                key=lambda p: p.name,
            )
            if candidates:
                prefer = next((c for c in candidates if "1920x1080" in c.name), candidates[-1])
                add_item(d.name, f"{d}/", str(prefer))
            if len(items) >= 24:
                break

    return items


class ConfigBackend(QObject):
    """Bridge between StudioWindow.qml, live ConfigPropertyMap, and kscreenlockerrc."""

    dirtyChanged = Signal()
    lockPluginEnabledChanged = Signal()
    statusMessageChanged = Signal()
    wallpapersChanged = Signal()
    detectedAppsChanged = Signal()

    def __init__(self, cfg_map: QQmlPropertyMap, ui_dir: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._cfg_map = cfg_map
        self._ui_dir = ui_dir
        self._saved_snapshot: dict[str, Any] = dict(DEFAULTS)
        self._dirty = False
        self._lock_enabled = False
        self._status = ""
        self._suppress_dirty = False
        self._wallpapers = discover_wallpapers()
        self._detected_apps: list[str] = []

        self._cfg_map.valueChanged.connect(self._on_qml_prop_changed)
        self.loadConfig()
        self.refreshDetectedApps()

    @Property(bool, notify=dirtyChanged)
    def dirty(self) -> bool:
        return self._dirty

    @Property(bool, notify=lockPluginEnabledChanged)
    def lockPluginEnabled(self) -> bool:
        return self._lock_enabled

    @Property(str, notify=statusMessageChanged)
    def statusMessage(self) -> str:
        return self._status

    @Property(str, constant=True)
    def packageUiDirUrl(self) -> str:
        return QUrl.fromLocalFile(str(self._ui_dir)).toString()

    @Property(str, constant=True)
    def sceneQmlUrl(self) -> str:
        return QUrl.fromLocalFile(str(self._ui_dir / "components" / "LockScreenScene.qml")).toString()

    @Property(str, constant=True)
    def bridgeDirUrl(self) -> str:
        return QUrl.fromLocalFile(str(self._ui_dir / "bridge")).toString()

    @Property(str, constant=True)
    def appIconUrl(self) -> str:
        icon_file = Path(__file__).resolve().parent / "ws-lyrics.png"
        if icon_file.is_file():
            return QUrl.fromLocalFile(str(icon_file)).toString()
        wp_icon = self._ui_dir.parent / "icons" / "ws-lyrics.png"
        return QUrl.fromLocalFile(str(wp_icon)).toString() if wp_icon.is_file() else ""

    @Property("QVariantList", notify=wallpapersChanged)
    def wallpaperChoices(self) -> list[dict[str, str]]:
        return self._wallpapers

    @Property("QVariantList", notify=detectedAppsChanged)
    def detectedApps(self) -> list[str]:
        return self._detected_apps

    @Property("QVariantList", constant=True)
    def clockPresets(self) -> list[dict[str, str]]:
        return CLOCK_PRESETS

    @Property(str, constant=True)
    def rcFilePath(self) -> str:
        return str(kscreenlocker_rc_path())

    def _set_status(self, text: str) -> None:
        self._status = text
        self.statusMessageChanged.emit()

    def _recompute_dirty(self) -> None:
        now_dirty = any(
            self._cfg_map.value(k) != self._saved_snapshot.get(k)
            for k in DEFAULTS
        )
        if now_dirty != self._dirty:
            self._dirty = now_dirty
            self.dirtyChanged.emit()

    def _on_qml_prop_changed(self, key: str, _val: Any) -> None:
        if not self._suppress_dirty and key in DEFAULTS:
            self._recompute_dirty()

    def _apply_dict(self, data: dict[str, Any], update_snapshot: bool = False) -> None:
        self._suppress_dirty = True
        try:
            for k, default_val in DEFAULTS.items():
                coerced = _coerce_value(k, data.get(k, default_val))
                if update_snapshot:
                    self._saved_snapshot[k] = coerced
                if self._cfg_map.value(k) != coerced:
                    self._cfg_map.insert(k, coerced)
        finally:
            self._suppress_dirty = False
        self._recompute_dirty()

    @Slot()
    def loadConfig(self) -> None:
        """Load current lock screen settings from kscreenlockerrc into cfgMap."""
        rc_path = kscreenlocker_rc_path()
        sections = parse_kscreenlockerrc(rc_path)
        greeter = sections.get("[Greeter]", {})
        enabled = greeter.get("WallpaperPlugin") == PLUGIN_ID
        if enabled != self._lock_enabled:
            self._lock_enabled = enabled
            self.lockPluginEnabledChanged.emit()

        grp_key = "".join(f"[{p}]" for p in PLUGIN_GROUP)
        saved_sec = sections.get(grp_key, {})

        # Inherit existing KDE wallpaper if plugin Image hasn't been stored yet
        merged = dict(DEFAULTS)
        for k in DEFAULTS:
            if k in saved_sec:
                merged[k] = _coerce_value(k, saved_sec[k])
        if "Image" not in saved_sec:
            kde_img = sections.get("[Greeter][Wallpaper][org.kde.image][General]", {}).get("Image")
            if kde_img:
                merged["Image"] = kde_img

        self._apply_dict(merged, update_snapshot=True)
        self._set_status(f"Loaded settings from {rc_path.name}")

    @Slot(str, "QVariant")
    def setConfigValue(self, key: str, value: Any) -> None:
        """Coerce and update a single configuration key."""
        if key not in DEFAULTS:
            return
        coerced = _coerce_value(key, value)
        if self._cfg_map.value(key) != coerced:
            self._cfg_map.insert(key, coerced)
        self._recompute_dirty()

    @Slot(str)
    def applyPreset(self, preset_id: str) -> None:
        """Apply one of the built-in studio presets (updates preview immediately)."""
        preset = PRESETS.get(preset_id)
        if not preset:
            return
        for k, v in preset.items():
            self._cfg_map.insert(k, _coerce_value(k, v))
        self._recompute_dirty()
        names = {"vinyl": "Vinyl Stage", "neon": "Neon Concert", "editorial": "Editorial Quote", "minimal": "Minimal Focus"}
        self._set_status(f"Applied '{names.get(preset_id, preset_id)}' preset (click Save & Apply to persist)")

    @Slot()
    def resetDefaults(self) -> None:
        """Reset visual and effect keys back to main.xml defaults in memory."""
        self._apply_dict(DEFAULTS, update_snapshot=False)
        self._set_status("Reset to default style (click Save & Apply to persist)")

    @Slot(bool)
    def setLockPluginEnabled(self, enabled: bool) -> None:
        """Toggle WallpaperPlugin in kscreenlockerrc without touching SDDM."""
        rc_path = kscreenlocker_rc_path()
        rc_path.parent.mkdir(parents=True, exist_ok=True)
        backup = rc_path.with_name(rc_path.name + ".wslyrics.bak")
        if rc_path.is_file() and not backup.is_file():
            shutil.copy2(rc_path, backup)

        if enabled:
            _run_kwrite(rc_path, ("Greeter",), "WallpaperPlugin", PLUGIN_ID)
            _run_kwrite(rc_path, ("Greeter", "LnF", "General"), "alwaysShowClock", "false")
            self._set_status("Enabled ws-lyrics on Win+L Lock Screen")
        else:
            _run_kwrite(rc_path, ("Greeter",), "WallpaperPlugin", "org.kde.image")
            _run_kwrite(rc_path, ("Greeter", "LnF", "General"), "alwaysShowClock", "true")
            self._set_status("Restored stock KDE Lock Screen wallpaper")

        if self._lock_enabled != enabled:
            self._lock_enabled = enabled
            self.lockPluginEnabledChanged.emit()

    @Slot(result=bool)
    def saveConfig(self) -> bool:
        """Persist current configuration to kscreenlockerrc safely."""
        rc_path = kscreenlocker_rc_path()
        rc_path.parent.mkdir(parents=True, exist_ok=True)
        backup = rc_path.with_name(rc_path.name + ".wslyrics.bak")
        if rc_path.is_file() and not backup.is_file():
            shutil.copy2(rc_path, backup)

        existing_sections = parse_kscreenlockerrc(rc_path)
        grp_key = "".join(f"[{p}]" for p in PLUGIN_GROUP)
        on_disk = existing_sections.get(grp_key, {})

        # Ensure plugin is active when user clicks Save & Apply
        if self._lock_enabled:
            _run_kwrite(rc_path, ("Greeter",), "WallpaperPlugin", PLUGIN_ID)
            _run_kwrite(rc_path, ("Greeter", "LnF", "General"), "alwaysShowClock", "false")

        for k in DEFAULTS:
            val = _coerce_value(k, self._cfg_map.value(k))
            encoded = _format_kwrite(val)
            disk_present = k in on_disk
            disk_same = disk_present and (_coerce_value(k, on_disk[k]) == val)
            if not disk_same or k == "Image":
                _run_kwrite(rc_path, PLUGIN_GROUP, k, encoded)
            self._saved_snapshot[k] = val

        self._recompute_dirty()
        self._push_ignore_to_daemon(str(self._cfg_map.value("IgnoredApps") or ""))
        self._set_status(f"Saved & applied to {rc_path}")
        return True

    def _push_ignore_to_daemon(self, ignored_csv: str) -> None:
        """Best-effort live sync of IgnoredApps to any running ws-lyrics daemon."""
        import json
        import urllib.request

        port = int(self._cfg_map.value("BackendPort") or 47321)
        data = json.dumps({"lockIgnoredApps": ignored_csv}).encode("utf-8")
        req = urllib.request.Request(
            f"http://127.0.0.1:{port}/config",
            data=data,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=0.35):
                pass
        except Exception:
            pass

    @Slot(str)
    def addIgnorePattern(self, raw_pattern: str) -> None:
        pat = (raw_pattern or "").strip()
        if not pat:
            return
        cur = [x.strip() for x in str(self._cfg_map.value("IgnoredApps") or "").replace("\n", ",").split(",") if x.strip()]
        if not any(x.lower() == pat.lower() for x in cur):
            cur.append(pat)
            joined = ", ".join(cur)
            self.setConfigValue("IgnoredApps", joined)
            self._push_ignore_to_daemon(joined)

    @Slot(str)
    def removeIgnorePattern(self, raw_pattern: str) -> None:
        pat = (raw_pattern or "").strip().lower()
        cur = [x.strip() for x in str(self._cfg_map.value("IgnoredApps") or "").replace("\n", ",").split(",") if x.strip()]
        filtered = [x for x in cur if x.lower() != pat]
        joined = ", ".join(filtered)
        self.setConfigValue("IgnoredApps", joined)
        self._push_ignore_to_daemon(joined)

    @Slot()
    def refreshDetectedApps(self) -> None:
        """Collect running audio/media app names from daemon /apps or pactl fallback."""
        import json
        import urllib.request

        port = int(self._cfg_map.value("BackendPort") or 47321)
        found: list[str] = []
        seen: set[str] = set()

        def add_name(name: Any) -> None:
            s = str(name or "").strip()
            if s and s.lower() not in seen and s.lower() != "cava":
                seen.add(s.lower())
                found.append(s)

        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/apps", timeout=0.35) as resp:
                data = json.loads(resp.read().decode("utf-8", errors="replace"))
            for item in data.get("mpris_players", []) or []:
                add_name(item)
            for item in data.get("audio_apps", []) or []:
                add_name(item)
        except Exception:
            try:
                raw_cl = subprocess.check_output(["pactl", "-f", "json", "list", "clients"], stderr=subprocess.DEVNULL, text=True, timeout=0.6)
                for c in json.loads(raw_cl or "[]"):
                    props = c.get("properties") or {}
                    nm = props.get("application.process.binary") or props.get("application.name")
                    if nm and str(nm).lower() not in ("pipewire", "wireplumber", "pactl", "cava", "kwin_wayland", "plasmashell", "xdg-desktop-portal", "xdg-desktop-portal-kde", "uresourced", "kded6"):
                        add_name(nm)
            except Exception:
                pass

        if found != self._detected_apps:
            self._detected_apps = found
            self.detectedAppsChanged.emit()

    @Slot()
    def launchLockTest(self) -> None:
        """Save changes and launch KDE's non-locking kscreenlocker_greet --testing preview."""
        if self._dirty:
            self.saveConfig()
        greet = Path("/usr/libexec/kscreenlocker_greet")
        if not greet.is_file():
            self._set_status("kscreenlocker_greet binary not found")
            return
        started = QProcess.startDetached(str(greet), ["--testing"])
        if started:
            self._set_status("Launched live kscreenlocker_greet --testing window")
        else:
            self._set_status("Failed to launch kscreenlocker_greet --testing")

    @Slot()
    def refreshWallpapers(self) -> None:
        self._wallpapers = discover_wallpapers()
        self.wallpapersChanged.emit()


def _apply_dark_palette(app: QGuiApplication) -> None:
    palette = QPalette()
    bg = QColor("#0E111A")
    surface = QColor("#161B28")
    text = QColor("#F1F5F9")
    muted = QColor("#94A3B8")
    accent = QColor("#8B5CF6")
    palette.setColor(QPalette.Window, bg)
    palette.setColor(QPalette.WindowText, text)
    palette.setColor(QPalette.Base, surface)
    palette.setColor(QPalette.AlternateBase, QColor("#1E2436"))
    palette.setColor(QPalette.ToolTipBase, surface)
    palette.setColor(QPalette.ToolTipText, text)
    palette.setColor(QPalette.Text, text)
    palette.setColor(QPalette.Button, QColor("#1F2638"))
    palette.setColor(QPalette.ButtonText, text)
    palette.setColor(QPalette.Highlight, accent)
    palette.setColor(QPalette.HighlightedText, QColor("#FFFFFF"))
    palette.setColor(QPalette.PlaceholderText, muted)
    app.setPalette(palette)


def create_engine_and_window(_app: QGuiApplication | None = None, headless: bool = False) -> tuple[QQmlApplicationEngine, ConfigBackend, QQmlPropertyMap]:
    """Build QQmlApplicationEngine with ConfigBackend + StudioWindow.qml."""
    ui_dir = locate_package_ui_dir()
    engine = QQmlApplicationEngine()
    cfg_map = QQmlPropertyMap.create(engine)
    backend = ConfigBackend(cfg_map, ui_dir, parent=engine)

    engine.rootContext().setContextProperty("cfgMap", cfg_map)
    engine.rootContext().setContextProperty("appBackend", backend)

    studio_qml = Path(__file__).resolve().parent / "StudioWindow.qml"
    if not headless:
        engine.load(QUrl.fromLocalFile(str(studio_qml)))
    return engine, backend, cfg_map


def main() -> int:
    QQuickStyle.setStyle("Fusion")
    app = QApplication(sys.argv)
    app.setApplicationName("ws-lyrics Studio")
    app.setDesktopFileName("dev.wslyrics.studio")
    _apply_dark_palette(app)

    icon_path = Path(__file__).resolve().parent / "ws-lyrics.png"
    if icon_path.is_file():
        app.setWindowIcon(QIcon(str(icon_path)))

    engine, _backend, _cfg_map = create_engine_and_window(app, headless=False)
    try:
        if not engine.rootObjects():
            return 1
        return app.exec()
    finally:
        for obj in engine.rootObjects():
            obj.setProperty("visible", False)
            obj.deleteLater()
        app.processEvents()
        del _cfg_map, _backend, engine


if __name__ == "__main__":
    raise SystemExit(main())
