"""Thread-safe multi-player MPRIS2 D-Bus monitor and playback controller."""

from __future__ import annotations

import fnmatch
import hashlib
import os
import queue
import re
import threading
import time
from typing import Any, Callable, Iterable

import dbus

from parsers import classify_media_context, clean_track_metadata

try:
    from dbus.mainloop.glib import DBusGMainLoop, threads_init
    from gi.repository import GLib

    _HAS_GLIB = True
except ImportError:
    _HAS_GLIB = False

MPRIS_PREFIX = "org.mpris.MediaPlayer2."
MPRIS_PATH = "/org/mpris/MediaPlayer2"
PLAYER_IFACE = "org.mpris.MediaPlayer2.Player"
ROOT_IFACE = "org.mpris.MediaPlayer2"
PROPS_IFACE = "org.freedesktop.DBus.Properties"

_MUSIC_IDENTITIES = (
    "spotify",
    "spotube",
    "ncspot",
    "namida",
    "elisa",
    "amberol",
    "strawberry",
    "rhythmbox",
    "audacious",
    "clementine",
    "lollypop",
    "gapless",
    "cider",
    "harmonoid",
    "tauon",
    "deadbeef",
    "youtube music",
    "pear desktop",
    "pear-desktop",
    "ytmdesktop",
)


def _to_py(val: Any) -> Any:
    if isinstance(val, dbus.Dictionary):
        return {str(k): _to_py(v) for k, v in val.items()}
    if isinstance(val, (dbus.Array, list, tuple)):
        return [_to_py(v) for v in val]
    if isinstance(val, dbus.Boolean):
        return bool(val)
    if isinstance(val, (dbus.Int16, dbus.Int32, dbus.Int64, dbus.UInt16, dbus.UInt32, dbus.UInt64)):
        return int(val)
    if isinstance(val, dbus.Double):
        return float(val)
    if isinstance(val, (dbus.String, dbus.ObjectPath, dbus.Signature)):
        return str(val)
    return val


def _extract_str_list(val: Any) -> str:
    py = _to_py(val)
    if isinstance(py, list):
        parts = [str(x).strip() for x in py if str(x).strip()]
        return ", ".join(parts)
    return str(py).strip() if py else ""


def _make_track_key(
    title: str, artist: str, yt_id: str, url: str, track_id: str
) -> str:
    if yt_id:
        return f"yt:{yt_id}"
    if track_id and "/com/spotify/track/" in track_id:
        return f"spotify:{track_id.rsplit('/', 1)[-1]}"
    if url and url.startswith("https://open.spotify.com/track/"):
        return f"spotify:{url.rstrip('/').rsplit('/', 1)[-1].split('?')[0]}"
    basis = f"{artist.lower()}|{title.lower()}|{url if url.startswith('file://') else ''}"
    digest = hashlib.sha1(basis.encode("utf-8", errors="ignore")).hexdigest()[:16]
    return f"trk:{digest}"


_MPRIS_PREFIX_LOWER = MPRIS_PREFIX.lower()
_GLOB_CHARS = set("*?[")


def parse_ignore_patterns(raw: str | Iterable[str] | None) -> list[str]:
    """Parse comma/semicolon/newline-separated ignore patterns into normalized lowercase entries."""
    chunks: list[str] = []
    if isinstance(raw, str):
        chunks = [raw]
    elif raw is not None:
        for item in raw:
            if item is not None:
                chunks.append(str(item))
    seen: set[str] = set()
    out: list[str] = []
    for chunk in chunks:
        for part in re.split(r"[,;\n]+", chunk):
            pat = part.strip().lower()
            if pat and pat not in seen:
                seen.add(pat)
                out.append(pat)
    return out


def match_ignored_app(candidates: Iterable[str | None], patterns: Iterable[str]) -> bool:
    """Return True if any app identifier matches an ignore pattern (supports *, ?, [ glob wildcards)."""
    pats = [p.strip().lower() for p in patterns if p and p.strip()]
    if not pats:
        return False

    expanded: list[str] = []
    raw_buses: list[str] = []
    for raw in candidates:
        if not raw:
            continue
        val = str(raw).strip().lower()
        if not val:
            continue
        if val.startswith(_MPRIS_PREFIX_LOWER):
            raw_buses.append(val)
            short = val[len(_MPRIS_PREFIX_LOWER):]
            if short:
                expanded.append(short)
                base_bus = short.split(".instance", 1)[0]
                if base_bus and base_bus != short:
                    expanded.append(base_bus)
            continue
        expanded.append(val)
        if "/" in val:
            bn = os.path.basename(val)
            if bn:
                expanded.append(bn)
        if " " in val:
            expanded.extend(tok for tok in val.split() if tok)
            compact = "".join(val.split())
            if compact:
                expanded.append(compact)

    if not expanded and not raw_buses:
        return False

    for pat in pats:
        has_glob = any(ch in _GLOB_CHARS for ch in pat)
        pool = raw_buses + expanded if pat.startswith("org.mpris.") else expanded
        for cand in pool:
            if has_glob:
                if fnmatch.fnmatchcase(cand, pat):
                    return True
            elif pat in cand:
                return True
    return False


class MprisMonitor:
    """Monitors all MPRIS2 D-Bus players on one dedicated thread with reactive D-Bus signals."""

    def __init__(self, on_track_changed: Callable[[dict[str, Any] | None], None] | None = None) -> None:
        self._on_track_changed = on_track_changed
        self._lock = threading.Lock()
        self._players: dict[str, dict[str, Any]] = {}
        self._selected_bus: str = ""
        self._ignored_players: list[str] = []
        self._priority_mode: str = "auto"  # "auto" | "prefer_music" | "prefer_playing"
        self._last_emitted_track_key: str = ""
        self._cmd_queue: queue.Queue[tuple[str, dict[str, Any], queue.Queue[Any] | None]] = queue.Queue()
        self._stop_event = threading.Event()
        self._thread: threading.Thread | None = None
        self._bus: dbus.SessionBus | None = None
        self._main_loop: Any = None
        self._pos_timer_id: int = 0

    def start(self) -> None:
        if self._thread and self._thread.is_alive():
            return
        self._stop_event.clear()
        self._thread = threading.Thread(target=self._run_loop, name="mpris-dbus", daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._stop_event.set()
        if _HAS_GLIB and self._main_loop is not None:
            try:
                GLib.idle_add(self._quit_main_loop)
            except Exception:
                pass

    def _quit_main_loop(self) -> bool:
        if self._pos_timer_id:
            GLib.source_remove(self._pos_timer_id)
            self._pos_timer_id = 0
        if self._main_loop is not None:
            self._main_loop.quit()
        return False

    def configure(self, priority_mode: str = "auto", ignored_csv: str | Iterable[str] = "") -> None:
        with self._lock:
            self._priority_mode = priority_mode or "auto"
            self._ignored_players = parse_ignore_patterns(ignored_csv)

    def select_player(self, bus_name: str) -> None:
        with self._lock:
            self._selected_bus = bus_name or ""
        self._emit_if_track_changed()

    def control(self, action: str, payload: dict[str, Any] | None = None) -> dict[str, Any]:
        resp_q: queue.Queue[Any] = queue.Queue(maxsize=1)
        self._cmd_queue.put((action, payload or {}, resp_q))
        if _HAS_GLIB:
            try:
                GLib.idle_add(self._drain_commands_idle)
            except Exception:
                pass
        try:
            return resp_q.get(timeout=2.5)
        except queue.Empty:
            return {"ok": False, "error": "dbus control timeout"}

    def get_snapshot(self) -> dict[str, Any]:
        """Return all players and active player snapshot with interpolated position."""
        now_ms = int(time.monotonic() * 1000)
        with self._lock:
            players_copy = [dict(p) for p in self._players.values()]
            ignored = list(self._ignored_players)
            selected_bus = self._selected_bus
            priority_mode = self._priority_mode

        visible = [p for p in players_copy if not self._is_ignored(p, ignored)]
        visible = self._deduplicate_browser_players(visible)
        visible.sort(key=lambda p: (self._player_rank(p, priority_mode), p.get("identity", "")), reverse=True)

        active = None
        if selected_bus:
            for p in visible:
                if p["bus_name"] == selected_bus:
                    active = p
                    break
        if active is None and visible:
            active = visible[0]

        if active:
            active = dict(active)
            active["position_ms"] = self._interpolated_pos_ms(active, now_ms)
            base_rate = float(active.get("rate", 1.0) or 1.0)
            scale = float(active.get("soft_rate_scale", 1.0))
            active["effective_rate"] = base_rate * scale

        summary_players = [
            {
                "bus_name": p["bus_name"],
                "identity": p.get("identity", p["bus_name"]),
                "desktop_entry": p.get("desktop_entry", ""),
                "playback_status": p.get("playback_status", "Stopped"),
                "title": p.get("title", ""),
                "artist": p.get("artist", ""),
                "art_url": p.get("art_url", ""),
                "is_youtube": p.get("is_youtube", False),
                "is_selected": bool(active and p["bus_name"] == active["bus_name"]),
            }
            for p in visible
        ]
        return {"players": summary_players, "active": active}

    @staticmethod
    def _interpolated_pos_ms(player: dict[str, Any], now_ms: int) -> int:
        base_ms = int(player.get("position_ms", 0))
        if player.get("playback_status") == "Playing":
            updated_at = int(player.get("pos_updated_ms", now_ms))
            rate = float(player.get("rate", 1.0) or 1.0) * float(player.get("soft_rate_scale", 1.0))
            elapsed = max(0, now_ms - updated_at)
            est = base_ms + int(elapsed * rate)
            dur = int(player.get("duration_ms", 0) or 0)
            if dur > 0:
                est = min(est, dur)
            return max(0, est)
        return max(0, base_ms)

    @staticmethod
    def _apply_position_sample(
        entry: dict[str, Any],
        raw_pos_ms: int,
        now_ms: int,
        prev: dict[str, Any] | None,
        *,
        is_seek: bool = False,
    ) -> None:
        """Update playback anchor smoothly without backward rewinds from stale/quantized browser ticks."""
        raw_pos = max(0, int(raw_pos_ms))
        if is_seek or prev is None or prev.get("track_key") != entry.get("track_key"):
            seq = (int(prev.get("seek_seq", 0)) + 1) if (is_seek and prev is not None) else 0
            entry["position_ms"] = raw_pos
            entry["pos_updated_ms"] = now_ms
            entry["raw_pos_ms"] = raw_pos
            entry["raw_pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = 1.0
            entry["seek_seq"] = seq
            return

        seq = int(prev.get("seek_seq", 0))
        prev_raw = int(prev.get("raw_pos_ms", prev.get("position_ms", 0)))
        playing_now = entry.get("playback_status") == "Playing"
        playing_prev = prev.get("playback_status") == "Playing"

        if not playing_now:
            if abs(raw_pos - prev_raw) > 250:
                seq += 1
            entry["position_ms"] = raw_pos
            entry["pos_updated_ms"] = now_ms
            entry["raw_pos_ms"] = raw_pos
            entry["raw_pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = 1.0
            entry["seek_seq"] = seq
            return

        if not playing_prev:
            entry["position_ms"] = raw_pos
            entry["pos_updated_ms"] = now_ms
            entry["raw_pos_ms"] = raw_pos
            entry["raw_pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = 1.0
            entry["seek_seq"] = seq
            return

        cur_est = MprisMonitor._interpolated_pos_ms(prev, now_ms)

        # Genuine backward seek or extended stall (>2.2s)
        if raw_pos < prev_raw - 450 or (cur_est - raw_pos) > 2200:
            entry["position_ms"] = raw_pos
            entry["pos_updated_ms"] = now_ms
            entry["raw_pos_ms"] = raw_pos
            entry["raw_pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = 1.0
            entry["seek_seq"] = seq + 1
            return

        # Genuine forward skip (>450ms ahead)
        if raw_pos > cur_est + 450:
            entry["position_ms"] = raw_pos
            entry["pos_updated_ms"] = now_ms
            entry["raw_pos_ms"] = raw_pos
            entry["raw_pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = 1.0
            entry["seek_seq"] = seq + 1
            return

        entry["seek_seq"] = seq
        entry["raw_pos_ms"] = raw_pos
        if raw_pos == prev_raw:
            entry["raw_pos_updated_ms"] = int(prev.get("raw_pos_updated_ms", now_ms))
            lag = max(0, cur_est - raw_pos)
            # Slow/hold progression if quantized/buffering position lags far behind, without stepping back
            new_scale = 0.0 if lag > 1000 else (0.85 if lag > 350 else 1.0)
            entry["position_ms"] = cur_est
            entry["pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = new_scale
            return

        entry["raw_pos_updated_ms"] = now_ms
        if raw_pos >= cur_est:
            entry["position_ms"] = raw_pos
            entry["pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = 1.0
        else:
            lag = cur_est - raw_pos
            entry["position_ms"] = cur_est
            entry["pos_updated_ms"] = now_ms
            entry["soft_rate_scale"] = 0.85 if lag > 350 else 1.0

    @staticmethod
    def _is_ignored(p: dict[str, Any], ignored: Iterable[str]) -> bool:
        return match_ignored_app(
            (p.get("bus_name", ""), p.get("identity", ""), p.get("desktop_entry", "")),
            ignored,
        )

    @staticmethod
    def _deduplicate_browser_players(players: list[dict[str, Any]]) -> list[dict[str, Any]]:
        """Prefer plasma-browser-integration over raw Firefox/Chrome MPRIS when playing the same item."""
        pbi = [p for p in players if "plasma-browser-integration" in p["bus_name"].lower()]
        if not pbi:
            return players

        pbi_titles = {p.get("raw_title", "").strip().lower() for p in pbi if p.get("raw_title")}
        filtered: list[dict[str, Any]] = []
        for p in players:
            bus_l = p["bus_name"].lower()
            if "plasma-browser-integration" not in bus_l and any(
                b in bus_l for b in ("firefox", "chromium", "chrome", "brave", "vivaldi", "edge", "zen")
            ):
                t_l = p.get("raw_title", "").strip().lower()
                if t_l and t_l in pbi_titles:
                    continue
            filtered.append(p)
        return filtered

    @staticmethod
    def _player_rank(p: dict[str, Any], priority_mode: str) -> int:
        status = p.get("playback_status", "Stopped")
        score = 0
        if status == "Playing":
            score += 1000
        elif status == "Paused":
            score += 300

        if p.get("raw_title"):
            score += 50

        comb = " ".join(
            [p.get("bus_name", ""), p.get("identity", ""), p.get("desktop_entry", "")]
        ).lower()
        if "plasma-browser-integration" in comb:
            score += 40
        is_music_app = any(m in comb for m in _MUSIC_IDENTITIES)
        if priority_mode == "prefer_music" and is_music_app:
            score += 400
        elif priority_mode == "auto" and is_music_app:
            score += 20
        return score

    # --- D-Bus Thread ---

    def _run_loop(self) -> None:
        if _HAS_GLIB:
            threads_init()
            DBusGMainLoop(set_as_default=True)
        self._bus = dbus.SessionBus()
        self._discover_all_players()

        if _HAS_GLIB:
            self._bus.add_signal_receiver(
                self._on_name_owner_changed,
                dbus_interface="org.freedesktop.DBus",
                signal_name="NameOwnerChanged",
            )
            self._bus.add_signal_receiver(
                self._on_properties_changed,
                dbus_interface=PROPS_IFACE,
                signal_name="PropertiesChanged",
                path=MPRIS_PATH,
                sender_keyword="sender",
            )
            self._bus.add_signal_receiver(
                self._on_seeked,
                dbus_interface=PLAYER_IFACE,
                signal_name="Seeked",
                path=MPRIS_PATH,
                sender_keyword="sender",
            )

            self._main_loop = GLib.MainLoop()
            self._sync_pos_timer()
            self._drain_commands()
            if not self._stop_event.is_set():
                self._main_loop.run()
        else:
            while not self._stop_event.is_set():
                self._discover_all_players()
                self._poll_all_metadata()
                self._drain_commands()
                self._stop_event.wait(0.75)

    def _drain_commands_idle(self) -> bool:
        self._drain_commands()
        return False

    def _on_pos_timer(self) -> bool:
        if self._stop_event.is_set():
            self._pos_timer_id = 0
            return False
        self._poll_positions()
        with self._lock:
            any_playing = any(p.get("playback_status") == "Playing" for p in self._players.values())
        if not any_playing:
            self._pos_timer_id = 0
            return False
        return True

    def _sync_pos_timer(self) -> None:
        if not _HAS_GLIB:
            return
        with self._lock:
            any_playing = any(p.get("playback_status") == "Playing" for p in self._players.values())
        if any_playing and not self._pos_timer_id:
            self._pos_timer_id = GLib.timeout_add(750, self._on_pos_timer)
        elif not any_playing and self._pos_timer_id:
            GLib.source_remove(self._pos_timer_id)
            self._pos_timer_id = 0

    def _drain_commands(self) -> None:
        while True:
            try:
                action, payload, resp_q = self._cmd_queue.get_nowait()
            except queue.Empty:
                break
            res = self._execute_control(action, payload)
            if resp_q is not None:
                resp_q.put(res)

    def _execute_control(self, action: str, payload: dict[str, Any]) -> dict[str, Any]:
        if not self._bus:
            return {"ok": False, "error": "no session bus"}

        snap = self.get_snapshot()
        target_bus = payload.get("bus_name") or (snap["active"]["bus_name"] if snap["active"] else "")
        if not target_bus:
            return {"ok": False, "error": "no active player"}

        try:
            obj = self._bus.get_object(target_bus, MPRIS_PATH)
            player = dbus.Interface(obj, PLAYER_IFACE)
            root_iface = dbus.Interface(obj, ROOT_IFACE)
            if action == "play_pause":
                player.PlayPause()
            elif action == "play":
                player.Play()
            elif action == "pause":
                player.Pause()
            elif action == "next":
                player.Next()
            elif action == "previous":
                player.Previous()
            elif action == "raise":
                root_iface.Raise()
            elif action == "seek":
                target_ms = max(0, int(payload.get("position_ms", 0)))
                target_us = dbus.Int64(target_ms * 1000)
                with self._lock:
                    p_info = dict(self._players.get(target_bus, {}))
                track_id = p_info.get("track_id", "")
                did_seek = False
                if track_id and track_id.startswith("/"):
                    try:
                        player.SetPosition(dbus.ObjectPath(track_id), target_us)
                        did_seek = True
                    except dbus.DBusException:
                        did_seek = False
                if not did_seek:
                    cur_ms = self._interpolated_pos_ms(p_info, int(time.monotonic() * 1000))
                    delta_us = dbus.Int64((target_ms - cur_ms) * 1000)
                    player.Seek(delta_us)
                with self._lock:
                    if target_bus in self._players:
                        now_ms = int(time.monotonic() * 1000)
                        self._apply_position_sample(
                            self._players[target_bus], target_ms, now_ms, self._players[target_bus], is_seek=True
                        )
            else:
                return {"ok": False, "error": f"unknown action: {action}"}
            self._refresh_player(target_bus)
            return {"ok": True}
        except dbus.DBusException as exc:
            return {"ok": False, "error": str(exc)}

    def _on_name_owner_changed(self, name: str, old_owner: str, new_owner: str) -> None:
        name_s = str(name)
        if not name_s.startswith(MPRIS_PREFIX):
            return
        if new_owner:
            self._refresh_player(name_s)
        else:
            with self._lock:
                self._players.pop(name_s, None)
            self._sync_pos_timer()
            self._emit_if_track_changed()

    def _on_properties_changed(
        self, interface: str, changed: dict[str, Any], invalidated: list[str], sender: str = ""
    ) -> None:
        if str(interface) != PLAYER_IFACE or not sender:
            return
        bus_name = self._resolve_sender_bus(str(sender))
        if not bus_name:
            return
        self._refresh_player(bus_name)

    def _on_seeked(self, position_us: int, sender: str = "") -> None:
        bus_name = self._resolve_sender_bus(str(sender))
        if not bus_name:
            return
        now_ms = int(time.monotonic() * 1000)
        with self._lock:
            if bus_name in self._players:
                self._apply_position_sample(
                    self._players[bus_name], max(0, int(position_us) // 1000), now_ms, self._players[bus_name], is_seek=True
                )

    def _resolve_sender_bus(self, sender: str) -> str:
        if sender.startswith(MPRIS_PREFIX):
            return sender
        with self._lock:
            for bus_name, info in self._players.items():
                if info.get("unique_name") == sender:
                    return bus_name
        return ""

    def _discover_all_players(self) -> None:
        if not self._bus:
            return
        try:
            names = [str(n) for n in self._bus.list_names() if str(n).startswith(MPRIS_PREFIX)]
        except dbus.DBusException:
            return

        with self._lock:
            stale = [b for b in self._players if b not in names]
            for b in stale:
                self._players.pop(b, None)

        for bus_name in names:
            if bus_name not in self._players:
                self._refresh_player(bus_name)

    def _poll_all_metadata(self) -> None:
        with self._lock:
            buses = list(self._players.keys())
        for bus_name in buses:
            self._refresh_player(bus_name)

    def _poll_positions(self) -> None:
        if not self._bus:
            return
        with self._lock:
            playing = [
                b for b, p in self._players.items() if p.get("playback_status") == "Playing"
            ]
        for bus_name in playing:
            try:
                obj = self._bus.get_object(bus_name, MPRIS_PATH)
                props = dbus.Interface(obj, PROPS_IFACE)
                pos_us = int(props.Get(PLAYER_IFACE, "Position"))
                now_ms = int(time.monotonic() * 1000)
                with self._lock:
                    if bus_name in self._players:
                        self._apply_position_sample(
                            self._players[bus_name], max(0, pos_us // 1000), now_ms, self._players[bus_name]
                        )
            except dbus.DBusException:
                pass

    def _refresh_player(self, bus_name: str) -> None:
        if not self._bus:
            return
        try:
            unique_name = str(self._bus.get_name_owner(bus_name))
            obj = self._bus.get_object(bus_name, MPRIS_PATH)
            props = dbus.Interface(obj, PROPS_IFACE)
            root_props = _to_py(props.GetAll(ROOT_IFACE))
            player_props = _to_py(props.GetAll(PLAYER_IFACE))
        except dbus.DBusException:
            with self._lock:
                self._players.pop(bus_name, None)
            self._emit_if_track_changed()
            return

        meta = player_props.get("Metadata", {}) or {}
        raw_title = str(meta.get("xesam:title") or "").strip()
        raw_artist = _extract_str_list(meta.get("xesam:artist") or meta.get("xesam:albumArtist"))
        raw_album = str(meta.get("xesam:album") or "").strip()
        art_url = str(meta.get("mpris:artUrl") or "").strip()
        url = str(meta.get("xesam:url") or "").strip()
        track_id = str(meta.get("mpris:trackid") or "").strip()
        as_text = str(meta.get("xesam:asText") or "").strip()
        length_us = int(meta.get("mpris:length") or 0)
        duration_ms = max(0, length_us // 1000) if length_us > 1000 else max(0, length_us)
        pos_us = int(player_props.get("Position") or 0)
        pos_ms = max(0, pos_us // 1000)

        identity = str(root_props.get("Identity") or bus_name.replace(MPRIS_PREFIX, ""))
        desktop_entry = str(root_props.get("DesktopEntry") or "")

        ctx = classify_media_context(
            bus_name, identity, desktop_entry, raw_title, raw_artist, url, art_url, duration_ms
        )
        cleaned = clean_track_metadata(raw_title, raw_artist, raw_album, url)
        track_key = (
            _make_track_key(cleaned["title"], cleaned["artist"], ctx["youtube_id"], url, track_id)
            if (raw_title or url)
            else ""
        )

        now_ms = int(time.monotonic() * 1000)
        entry = {
            "bus_name": bus_name,
            "unique_name": unique_name,
            "identity": identity,
            "desktop_entry": desktop_entry,
            "playback_status": str(player_props.get("PlaybackStatus") or "Stopped"),
            "rate": float(player_props.get("Rate") or 1.0),
            "can_control": bool(player_props.get("CanControl", True)),
            "can_play": bool(player_props.get("CanPlay", True)),
            "can_pause": bool(player_props.get("CanPause", True)),
            "can_go_next": bool(player_props.get("CanGoNext", False)),
            "can_go_previous": bool(player_props.get("CanGoPrevious", False)),
            "can_seek": bool(player_props.get("CanSeek", False)),
            "raw_title": raw_title,
            "raw_artist": raw_artist,
            "title": cleaned["title"] or raw_title,
            "artist": cleaned["artist"] or raw_artist,
            "album": raw_album,
            "art_url": art_url,
            "url": url,
            "track_id": track_id,
            "as_text": as_text,
            "duration_ms": duration_ms,
            "position_ms": pos_ms,
            "pos_updated_ms": now_ms,
            "track_key": track_key,
            **ctx,
        }
        with self._lock:
            prev = self._players.get(bus_name)
            self._apply_position_sample(entry, pos_ms, now_ms, prev, is_seek=False)
            self._players[bus_name] = entry
        self._sync_pos_timer()
        self._emit_if_track_changed()

    def _emit_if_track_changed(self) -> None:
        snap = self.get_snapshot()
        active = snap["active"]
        key = active["track_key"] if active else ""
        if key != self._last_emitted_track_key:
            self._last_emitted_track_key = key
            if self._on_track_changed:
                self._on_track_changed(active)
