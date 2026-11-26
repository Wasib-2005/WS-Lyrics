#!/usr/bin/env python3
"""ws-lyrics local HTTP daemon: MPRIS2 monitor, lyrics/YouTube CC resolver, and optional audio pulse."""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

_BACKEND_DIR = Path(__file__).resolve().parent
if str(_BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(_BACKEND_DIR))

from bg_sampler import sample_background
from mpris_monitor import MprisMonitor, match_ignored_app, parse_ignore_patterns
from providers import LyricsStore, resolve_media_lyrics

_IDLE_SHUTDOWN_SEC = 180.0
_LOCKSCREEN_GROUP = "[Greeter][Wallpaper][dev.wslyrics.lockscreen][General]"


def _read_lockscreen_ignored_apps() -> str:
    """Read IgnoredApps stored in kscreenlockerrc so daemon enforces it before Win+L triggers."""
    xdg_cfg = os.environ.get("XDG_CONFIG_HOME")
    rc = (Path(xdg_cfg) if xdg_cfg else (Path.home() / ".config")) / "kscreenlockerrc"
    if not rc.is_file():
        return ""
    in_group = False
    for raw_line in rc.read_text(encoding="utf-8", errors="replace").splitlines():
        s = raw_line.strip()
        if not s or s.startswith("#") or s.startswith(";"):
            continue
        if s.startswith("[") and s.endswith("]"):
            in_group = (s == _LOCKSCREEN_GROUP)
            continue
        if in_group and "=" in s:
            k, v = s.split("=", 1)
            if k.strip() == "IgnoredApps":
                return v.replace("\\n", "\n").replace("\\t", "\t").replace("\\\\", "\\").strip()
    return ""


class AudioStreamMonitor:
    """Monitors active PipeWire/PulseAudio playback streams to suppress ignored apps from CAVA."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._pactl_bin = shutil.which("pactl")
        self._patterns: list[str] = []
        self._suppressed = False
        self._ignored_streams: list[str] = []
        self._allowed_streams: list[str] = []
        self._last_scan_ts = 0.0
        self._dirty = False
        self._stop = False
        self._wake = threading.Event()
        self._sub_proc: subprocess.Popen[str] | None = None
        self._sub_thread: threading.Thread | None = None
        self._scan_thread: threading.Thread | None = None

    @staticmethod
    def _build_client_map(clients: list[dict[str, Any]]) -> dict[str, dict[str, Any]]:
        out: dict[str, dict[str, Any]] = {}
        for c in clients:
            idx = c.get("index")
            if idx is not None:
                out[str(idx)] = c.get("properties") or {}
        return out

    @classmethod
    def classify_streams(
        cls,
        sink_inputs: list[dict[str, Any]],
        clients: list[dict[str, Any]],
        patterns: list[str],
    ) -> dict[str, Any]:
        """Classify active playback streams into ignored vs allowed app names."""
        client_map = cls._build_client_map(clients)
        ignored_names: list[str] = []
        allowed_names: list[str] = []
        all_names: list[str] = []
        seen_all: set[str] = set()

        for si in sink_inputs:
            if si.get("corked", False) or si.get("mute", False):
                continue
            props = si.get("properties") or {}
            cprops = client_map.get(str(si.get("client", "")), {})
            candidates = [
                props.get("application.name"),
                props.get("application.process.binary"),
                props.get("application.id"),
                props.get("node.name"),
                props.get("media.name"),
                cprops.get("application.name"),
                cprops.get("application.process.binary"),
                cprops.get("application.id"),
            ]
            clean_cands = [str(c).strip() for c in candidates if c and str(c).strip()]
            if not clean_cands:
                continue
            # Never treat CAVA's own stream as an audio source
            if all(c.lower() == "cava" for c in clean_cands):
                continue

            display = (
                str(props.get("application.process.binary") or "")
                or str(cprops.get("application.process.binary") or "")
                or str(props.get("application.name") or "")
                or str(cprops.get("application.name") or "")
                or str(props.get("node.name") or "")
                or clean_cands[0]
            ).strip()
            if display and display.lower() not in seen_all:
                seen_all.add(display.lower())
                all_names.append(display)

            if patterns and match_ignored_app(clean_cands, patterns):
                if display and display not in ignored_names:
                    ignored_names.append(display)
            elif display and display not in allowed_names:
                allowed_names.append(display)

        suppressed = bool(patterns) and bool(ignored_names) and not bool(allowed_names)
        return {
            "suppressed_by_ignore": suppressed,
            "ignored_streams": ignored_names,
            "allowed_streams": allowed_names,
            "active_audio_apps": all_names,
        }

    def list_active_apps_now(self) -> list[str]:
        """Inspect active Pulse/PipeWire playback apps once on demand (for UI pickers)."""
        if not self._pactl_bin:
            return []
        try:
            res = self._query_and_classify([])
            return res["active_audio_apps"]
        except Exception:
            return []

    def _query_and_classify(self, patterns: list[str]) -> dict[str, Any]:
        if not self._pactl_bin:
            return {"suppressed_by_ignore": False, "ignored_streams": [], "allowed_streams": [], "active_audio_apps": []}
        try:
            si_raw = subprocess.check_output(
                [self._pactl_bin, "-f", "json", "list", "sink-inputs"],
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=1.5,
            )
            cl_raw = subprocess.check_output(
                [self._pactl_bin, "-f", "json", "list", "clients"],
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=1.5,
            )
            sink_inputs = json.loads(si_raw or "[]")
            clients = json.loads(cl_raw or "[]")
            if not isinstance(sink_inputs, list):
                sink_inputs = []
            if not isinstance(clients, list):
                clients = []
            return self.classify_streams(sink_inputs, clients, patterns)
        except Exception:
            return {"suppressed_by_ignore": False, "ignored_streams": [], "allowed_streams": [], "active_audio_apps": []}

    def _ensure_threads(self) -> None:
        if self._sub_thread is None and self._pactl_bin:
            self._sub_thread = threading.Thread(target=self._run_subscribe, name="pactl-sub", daemon=True)
            self._sub_thread.start()
        if self._scan_thread is None and self._pactl_bin:
            self._scan_thread = threading.Thread(target=self._run_scanner, name="pactl-scan", daemon=True)
            self._scan_thread.start()

    def configure(self, patterns: list[str]) -> None:
        with self._lock:
            clean = list(patterns)
            changed = clean != self._patterns
            self._patterns = clean
            if not clean:
                self._suppressed = False
                self._ignored_streams = []
                self._allowed_streams = []
            else:
                self._dirty = True
        if clean:
            self._ensure_threads()
        if changed or clean:
            self._wake.set()

    def get_state(self) -> dict[str, Any]:
        with self._lock:
            patterns = list(self._patterns)
            suppressed = self._suppressed
            ignored = list(self._ignored_streams)
            stale = bool(patterns) and (time.monotonic() - self._last_scan_ts > 0.6 or self._dirty)
        if stale and self._pactl_bin:
            self._wake.set()
        return {
            "suppressed_by_ignore": suppressed,
            "ignored_streams": ignored,
        }

    def stop(self) -> None:
        self._stop = True
        self._wake.set()
        proc = self._sub_proc
        self._sub_proc = None
        if proc is not None:
            try:
                proc.terminate()
                proc.wait(timeout=0.6)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass
            if proc.stdout:
                try:
                    proc.stdout.close()
                except Exception:
                    pass
        for t in (self._sub_thread, self._scan_thread):
            if t is not None and t.is_alive():
                t.join(timeout=1.0)
        self._sub_thread = None
        self._scan_thread = None

    def _run_subscribe(self) -> None:
        while not self._stop:
            with self._lock:
                active = bool(self._patterns)
            if not active or not self._pactl_bin:
                self._wake.wait(1.0)
                continue
            try:
                proc = subprocess.Popen(
                    [self._pactl_bin, "subscribe"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                    bufsize=1,
                )
                self._sub_proc = proc
                if proc.stdout:
                    for line in proc.stdout:
                        if self._stop:
                            break
                        if "sink-input" in line or "client" in line:
                            with self._lock:
                                self._dirty = True
                            self._wake.set()
                        with self._lock:
                            if not self._patterns:
                                break
                proc.terminate()
                proc.wait(timeout=0.5)
                if proc.stdout:
                    proc.stdout.close()
            except Exception:
                time.sleep(0.2)
            finally:
                self._sub_proc = None

    def _run_scanner(self) -> None:
        while not self._stop:
            with self._lock:
                patterns = list(self._patterns)
                is_dirty = self._dirty
            if not patterns:
                self._wake.clear()
                self._wake.wait(1.0)
                continue
            now = time.monotonic()
            if is_dirty or (now - self._last_scan_ts >= 0.8):
                self._wake.clear()
                res = self._query_and_classify(patterns)
                with self._lock:
                    cur_patterns = list(self._patterns)
                    if cur_patterns:
                        self._suppressed = bool(res["suppressed_by_ignore"])
                        self._ignored_streams = list(res["ignored_streams"])
                        self._allowed_streams = list(res["allowed_streams"])
                    else:
                        self._suppressed = False
                        self._ignored_streams = []
                        self._allowed_streams = []
                    self._last_scan_ts = time.monotonic()
                    self._dirty = False
            else:
                self._wake.clear()
                self._wake.wait(0.8)


class AudioPulseMonitor:
    """Optional low-overhead CAVA audio energy reader (active only when enabled & playing)."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._cava_bin = shutil.which("cava")
        self._enabled = False
        self._playing = False
        self._suppressed = False
        self._ignored_streams: list[str] = []
        self._energy = 0.0
        self._bass = 0.0
        self._bars = [0.0] * 12
        self._proc: subprocess.Popen[str] | None = None
        self._cfg_path: str = ""
        self._stop = False
        self._wake_event = threading.Event()
        self._thread = threading.Thread(target=self._run, name="cava-pulse", daemon=True)
        self._thread.start()

    def set_active(
        self,
        enabled: bool,
        playing: bool,
        suppressed: bool = False,
        ignored_streams: list[str] | None = None,
    ) -> None:
        want_enabled = bool(enabled) and (self._cava_bin is not None)
        want_playing = bool(playing) and not bool(suppressed)
        want_suppressed = bool(suppressed)
        with self._lock:
            changed = (
                (want_enabled != self._enabled)
                or (want_playing != self._playing)
                or (want_suppressed != self._suppressed)
            )
            self._enabled = want_enabled
            self._playing = want_playing
            self._suppressed = want_suppressed
            self._ignored_streams = list(ignored_streams or [])
            if want_suppressed:
                self._energy = 0.0
                self._bass = 0.0
                self._bars = [0.0] * 12
        if changed:
            self._wake_event.set()

    def get_state(self) -> dict[str, Any]:
        with self._lock:
            return {
                "enabled": self._enabled and not self._suppressed,
                "suppressed_by_ignore": self._suppressed,
                "ignored_streams": list(self._ignored_streams),
                "energy": 0.0 if self._suppressed else round(self._energy, 3),
                "bass": 0.0 if self._suppressed else round(self._bass, 3),
                "bars": [0.0] * 12 if self._suppressed else [round(x, 3) for x in self._bars],
            }

    def stop(self) -> None:
        self._stop = True
        self._wake_event.set()
        self._terminate_proc()
        if self._thread.is_alive():
            self._thread.join(timeout=1.0)

    def _terminate_proc(self) -> None:
        if self._proc is not None:
            try:
                self._proc.terminate()
                self._proc.wait(timeout=1.0)
            except (OSError, subprocess.TimeoutExpired):
                try:
                    self._proc.kill()
                except OSError:
                    pass
            self._proc = None
        if self._cfg_path and os.path.exists(self._cfg_path):
            try:
                os.unlink(self._cfg_path)
            except OSError:
                pass
            self._cfg_path = ""

    def _run(self) -> None:
        while not self._stop:
            with self._lock:
                should_run = self._enabled and self._playing

            if not should_run:
                self._terminate_proc()
                with self._lock:
                    self._energy = 0.0
                    self._bass = 0.0
                    self._bars = [0.0] * 12
                self._wake_event.clear()
                # Re-check under lock before blocking indefinitely
                with self._lock:
                    if not (self._enabled and self._playing) and not self._stop:
                        pass
                    else:
                        continue
                self._wake_event.wait()
                continue

            if self._proc is None or self._proc.poll() is not None:
                self._start_cava()

            if self._proc and self._proc.stdout:
                line = self._proc.stdout.readline()
                if not line:
                    self._terminate_proc()
                    self._wake_event.wait(0.25)
                    continue
                parts = [p for p in line.strip().rstrip(";").split(";") if p.isdigit()]
                if parts:
                    vals = [min(1.0, int(p) / 100.0) for p in parts[:12]]
                    while len(vals) < 12:
                        vals.append(0.0)
                    bass = sum(vals[:3]) / 3.0
                    energy = sum(vals) / len(vals)
                    with self._lock:
                        self._bars = vals
                        self._bass = self._bass * 0.45 + bass * 0.55
                        self._energy = self._energy * 0.45 + energy * 0.55
            else:
                self._wake_event.wait(0.3)

    def _start_cava(self) -> None:
        self._terminate_proc()
        cava_bin = shutil.which("cava")
        if not cava_bin:
            return
        cfg = (
            "[general]\n"
            "framerate = 30\n"
            "bars = 12\n"
            "autosens = 1\n"
            "sleep_timer = 3\n"
            "[output]\n"
            "method = raw\n"
            "raw_target = /dev/stdout\n"
            "data_format = ascii\n"
            "ascii_max_range = 100\n"
            "[smoothing]\n"
            "noise_reduction = 70\n"
        )
        try:
            fd, path = tempfile.mkstemp(prefix="ws_lyrics_cava_", suffix=".conf")
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                f.write(cfg)
            self._cfg_path = path
            self._proc = subprocess.Popen(
                [cava_bin, "-p", path],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
        except OSError:
            self._terminate_proc()


class WsLyricsService:
    """Coordinates MPRIS monitoring, async lyric/subtitle resolution, and user controls."""

    def __init__(self) -> None:
        self.store = LyricsStore()
        self.audio = AudioPulseMonitor()
        self.stream_filter = AudioStreamMonitor()
        self._lock = threading.Lock()
        self._settings: dict[str, Any] = {
            "youtubeMode": "smart",
            "preferredSubtitleLang": "en",
            "translationLang": "",
            "enableLrclib": True,
            "enableLocalFiles": True,
            "enableEmbeddedTags": True,
            "enableYouTubeCaptions": True,
            "enableYouTubeSearchFallback": True,
            "customLyricsDirs": "~/Lyrics,~/Music/Lyrics,~/.lyrics",
            "playerPriority": "auto",
            "ignoredPlayers": "",
            "lockIgnoredApps": _read_lockscreen_ignored_apps(),
            "globalOffsetMs": 0,
            "rememberPerTrackOffset": True,
            "effectRealAudioReactive": False,
        }
        self._fetch_seq = 0
        self._current_track_key = ""
        self._lyrics_state: dict[str, Any] = self._empty_lyrics_state("idle")
        self.last_client_ping = time.monotonic()

        self.monitor = MprisMonitor(on_track_changed=self._on_track_changed)
        self._apply_ignore_config()
        self.monitor.start()

    def _combined_ignored_patterns(self) -> list[str]:
        with self._lock:
            w = str(self._settings.get("ignoredPlayers", ""))
            l = str(self._settings.get("lockIgnoredApps", ""))
        return parse_ignore_patterns([w, l])

    def _apply_ignore_config(self) -> list[str]:
        with self._lock:
            priority = str(self._settings.get("playerPriority", "auto"))
            w = str(self._settings.get("ignoredPlayers", ""))
            l = str(self._settings.get("lockIgnoredApps", ""))
        patterns = parse_ignore_patterns([w, l])
        self.monitor.configure(priority_mode=priority, ignored_csv=patterns)
        self.stream_filter.configure(patterns)
        return patterns

    @staticmethod
    def _empty_lyrics_state(status: str = "idle") -> dict[str, Any]:
        return {
            "status": status,
            "lines": [],
            "synced": False,
            "source": "",
            "source_label": "",
            "available_sources": [],
            "available_langs": [],
            "active_lang": "",
            "resolved_youtube_id": "",
        }

    def _on_track_changed(self, active: dict[str, Any] | None) -> None:
        self.trigger_resolve(active)

    def trigger_resolve(self, active: dict[str, Any] | None = None, force: bool = False) -> None:
        if active is None:
            active = self.monitor.get_snapshot()["active"]

        if not active or not active.get("track_key"):
            with self._lock:
                self._fetch_seq += 1
                self._current_track_key = ""
                self._lyrics_state = self._empty_lyrics_state("idle")
            return

        track_key = active["track_key"]
        with self._lock:
            if not force and track_key == self._current_track_key and self._lyrics_state["status"] in ("loading", "ok", "instrumental"):
                return
            self._fetch_seq += 1
            seq = self._fetch_seq
            self._current_track_key = track_key
            self._lyrics_state = self._empty_lyrics_state("loading")
            settings_copy = dict(self._settings)

        track_copy = dict(active)

        def worker() -> None:
            try:
                res = resolve_media_lyrics(track_copy, settings_copy, self.store)
            except Exception as exc:  # defensive catch so background thread never dies silently
                res = {
                    **self._empty_lyrics_state("error"),
                    "error": str(exc),
                }
            with self._lock:
                if seq != self._fetch_seq:
                    return
                self._lyrics_state = res

        threading.Thread(target=worker, name="lyric-resolve", daemon=True).start()

    def update_settings(self, new_settings: dict[str, Any]) -> None:
        if not isinstance(new_settings, dict):
            return
        re_resolve_keys = {
            "youtubeMode",
            "preferredSubtitleLang",
            "translationLang",
            "enableLrclib",
            "enableLocalFiles",
            "enableEmbeddedTags",
            "enableYouTubeCaptions",
            "enableYouTubeSearchFallback",
            "customLyricsDirs",
        }
        need_resolve = False
        ignore_changed = False
        with self._lock:
            for k, v in new_settings.items():
                if k in re_resolve_keys and self._settings.get(k) != v:
                    need_resolve = True
                if k in ("ignoredPlayers", "lockIgnoredApps", "playerPriority") and self._settings.get(k) != v:
                    ignore_changed = True
                self._settings[k] = v

        self._apply_ignore_config()
        if need_resolve:
            self.trigger_resolve(force=True)
        elif ignore_changed:
            snap = self.monitor.get_snapshot()
            active = snap["active"]
            active_key = active.get("track_key", "") if active else ""
            if active_key != self._current_track_key:
                self.trigger_resolve(active, force=False)

    def handle_control(self, body: dict[str, Any]) -> dict[str, Any]:
        action = str(body.get("action") or "")
        snap = self.monitor.get_snapshot()
        active = snap["active"]
        track_key = active["track_key"] if active else ""

        if action in ("play_pause", "play", "pause", "next", "previous", "seek", "raise"):
            return self.monitor.control(action, body)

        if action == "select_player":
            self.monitor.select_player(str(body.get("bus_name") or ""))
            self.trigger_resolve(force=True)
            return {"ok": True}

        if action == "set_offset":
            delta_ms = body.get("delta_ms")
            exact_ms = body.get("offset_ms")
            remember = bool(self._settings.get("rememberPerTrackOffset", True))
            if remember and track_key:
                cur = int(self.store.get_track_pref(track_key).get("offset_ms", 0))
                new_val = int(exact_ms) if exact_ms is not None else cur + int(delta_ms or 0)
                new_val = max(-30_000, min(30_000, new_val))
                self.store.update_track_pref(track_key, offset_ms=new_val if new_val != 0 else None)
                return {"ok": True, "offset_ms": new_val}
            with self._lock:
                cur_g = int(self._settings.get("globalOffsetMs", 0))
                new_g = int(exact_ms) if exact_ms is not None else cur_g + int(delta_ms or 0)
                new_g = max(-30_000, min(30_000, new_g))
                self._settings["globalOffsetMs"] = new_g
            return {"ok": True, "global_offset_ms": new_g}

        if action == "set_source":
            source = str(body.get("source") or "")  # "" | "lyrics" | "subtitles"
            if track_key:
                self.store.update_track_pref(track_key, source_override=source or None)
                self.trigger_resolve(active, force=True)
            return {"ok": True}

        if action == "set_lang":
            lang = str(body.get("lang") or "")
            if track_key:
                self.store.update_track_pref(track_key, subtitle_lang=lang or None, source_override="subtitles")
                self.trigger_resolve(active, force=True)
            return {"ok": True}

        if action == "load_lrc_file":
            file_path = str(body.get("path") or "").strip()
            if file_path.startswith("file://"):
                from urllib.parse import unquote, urlparse

                file_path = unquote(urlparse(file_path).path)
            if track_key and file_path:
                self.store.update_track_pref(track_key, custom_lrc_path=file_path)
                self.trigger_resolve(active, force=True)
                return {"ok": True}
            return {"ok": False, "error": "missing track or file path"}

        if action == "clear_custom_lrc":
            if track_key:
                self.store.update_track_pref(track_key, custom_lrc_path=None)
                self.trigger_resolve(active, force=True)
            return {"ok": True}

        if action == "refresh":
            if active:
                if active.get("youtube_id"):
                    self.store.clear_cache_key(f"ytcc:{active['youtube_id']}")
                    self.store.clear_cache_key(f"ytcc2:{active['youtube_id']}")
                self.store.clear_cache_key(f"lrclib:{active.get('artist', '').lower()}|{active.get('title', '').lower()}")
            self.trigger_resolve(active, force=True)
            return {"ok": True}

        if action == "clear_cache":
            self.store.clear_all_cache()
            self.trigger_resolve(active, force=True)
            return {"ok": True}

        return {"ok": False, "error": f"unknown action: {action}"}

    def get_full_state(self) -> dict[str, Any]:
        self.last_client_ping = time.monotonic()
        snap = self.monitor.get_snapshot()
        active = snap["active"]
        playing = bool(active and active.get("playback_status") == "Playing")
        stream_state = self.stream_filter.get_state()
        suppressed = bool(stream_state.get("suppressed_by_ignore", False))

        with self._lock:
            settings_copy = dict(self._settings)
            lyrics_copy = dict(self._lyrics_state)
            self.audio.set_active(
                bool(settings_copy.get("effectRealAudioReactive", False)),
                playing,
                suppressed=suppressed,
                ignored_streams=stream_state.get("ignored_streams", []),
            )
            combined_patterns = parse_ignore_patterns(
                [str(settings_copy.get("ignoredPlayers", "")), str(settings_copy.get("lockIgnoredApps", ""))]
            )

        # Ensure initial resolve runs if track appeared before callback
        if active and active.get("track_key") and active["track_key"] != self._current_track_key:
            self.trigger_resolve(active)

        track_offset_ms = 0
        source_override = ""
        if active and active.get("track_key"):
            pref = self.store.get_track_pref(active["track_key"])
            track_offset_ms = int(pref.get("offset_ms", 0))
            source_override = str(pref.get("source_override", ""))

        global_offset_ms = int(settings_copy.get("globalOffsetMs", 0))
        total_offset_ms = track_offset_ms + global_offset_ms

        return {
            "ok": True,
            "server_time_ms": int(time.monotonic() * 1000),
            "cache_dir": str(self.store.cache_dir),
            "players": snap["players"],
            "active_player": active,
            "lyrics": {
                **lyrics_copy,
                "offset_ms": track_offset_ms,
                "global_offset_ms": global_offset_ms,
                "total_offset_ms": total_offset_ms,
                "source_override": source_override,
            },
            "audio": self.audio.get_state(),
            "ignored": {
                "patterns": combined_patterns,
                "widget_ignored": str(settings_copy.get("ignoredPlayers", "")),
                "lock_ignored": str(settings_copy.get("lockIgnoredApps", "")),
                "suppressed_by_ignore": suppressed,
                "ignored_streams": stream_state.get("ignored_streams", []),
            },
        }

    def get_detected_apps(self) -> dict[str, Any]:
        snap = self.monitor.get_snapshot()
        return {
            "ok": True,
            "mpris_players": [p.get("identity") or p.get("bus_name") for p in snap.get("players", [])],
            "audio_apps": self.stream_filter.list_active_apps_now(),
            "ignored": self._combined_ignored_patterns(),
        }

    def shutdown(self) -> None:
        self.monitor.stop()
        self.stream_filter.stop()
        self.audio.stop()


def make_handler(service: WsLyricsService) -> type[BaseHTTPRequestHandler]:
    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, format: str, *args: Any) -> None:  # silence stderr spam
            return

        def _send_json(self, code: int, payload: dict[str, Any]) -> None:
            raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(raw)

        def _read_json(self) -> dict[str, Any]:
            length = int(self.headers.get("Content-Length", "0") or 0)
            if length <= 0 or length > 1024 * 1024:
                return {}
            raw = self.rfile.read(length).decode("utf-8", errors="replace")
            try:
                parsed = json.loads(raw)
                return parsed if isinstance(parsed, dict) else {}
            except json.JSONDecodeError:
                return {}

        def do_GET(self) -> None:
            path = self.path.split("?", 1)[0]
            if path == "/health":
                service.last_client_ping = time.monotonic()
                self._send_json(200, {"ok": True, "pid": os.getpid(), "cache_dir": str(service.store.cache_dir)})
                return
            if path == "/state":
                self._send_json(200, service.get_full_state())
                return
            if path == "/apps":
                service.last_client_ping = time.monotonic()
                self._send_json(200, service.get_detected_apps())
                return
            self._send_json(404, {"ok": False, "error": "not found"})

        def do_POST(self) -> None:
            path = self.path.split("?", 1)[0]
            body = self._read_json()
            if path == "/config":
                service.last_client_ping = time.monotonic()
                service.update_settings(body)
                self._send_json(200, {"ok": True})
                return
            if path == "/control":
                service.last_client_ping = time.monotonic()
                res = service.handle_control(body)
                self._send_json(200 if res.get("ok") else 400, res)
                return
            if path == "/sample_bg":
                service.last_client_ping = time.monotonic()
                self._send_json(200, sample_background(body))
                return
            self._send_json(404, {"ok": False, "error": "not found"})

    return Handler


def main() -> int:
    parser = argparse.ArgumentParser(description="ws-lyrics backend daemon")
    parser.add_argument("--port", type=int, default=47321)
    parser.add_argument("--idle-timeout", type=float, default=_IDLE_SHUTDOWN_SEC)
    args = parser.parse_args()

    cache_dir = Path(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))) / "ws-lyrics"
    cache_dir.mkdir(parents=True, exist_ok=True)
    lock_path = cache_dir / "daemon.lock"
    meta_path = cache_dir / "daemon.json"

    lock_fd = open(lock_path, "w", encoding="utf-8")
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        # Another daemon instance is already running
        return 0

    service = WsLyricsService()
    handler_cls = make_handler(service)

    server = None
    for candidate_port in (args.port, 0):
        try:
            server = ThreadingHTTPServer(("127.0.0.1", candidate_port), handler_cls)
            break
        except OSError:
            continue

    if server is None:
        service.shutdown()
        return 1

    actual_port = server.server_address[1]
    meta_path.write_text(
        json.dumps({"port": actual_port, "pid": os.getpid()}), encoding="utf-8"
    )

    stop_flag = threading.Event()

    def _handle_sig(_signum: int, _frame: Any) -> None:
        stop_flag.set()

    signal.signal(signal.SIGTERM, _handle_sig)
    signal.signal(signal.SIGINT, _handle_sig)

    serve_thread = threading.Thread(target=server.serve_forever, daemon=True)
    serve_thread.start()

    try:
        while not stop_flag.wait(timeout=10.0):
            if args.idle_timeout > 0 and (time.monotonic() - service.last_client_ping) > args.idle_timeout:
                break
    finally:
        server.shutdown()
        server.server_close()
        service.shutdown()
        try:
            if meta_path.exists():
                meta_path.unlink()
        except OSError:
            pass
        lock_fd.close()

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
