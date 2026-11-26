"""Lyrics and YouTube subtitle providers, SQLite cache, and per-track preferences."""

from __future__ import annotations

import contextlib
import json
import os
import re
import sqlite3
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

from local_lyrics import extract_embedded_lyrics, find_local_sidecar_lyrics, load_lyrics_file
from parsers import (
    clean_track_metadata,
    merge_translation_lines,
    parse_lrc,
    parse_youtube_timedtext,
)

_CACHE_TTL_HIT_SEC = 14 * 24 * 3600
_CACHE_TTL_MISS_SEC = 10 * 60
_USER_AGENT = "ws-lyrics/1.0 (KDE Plasma 6 Lyrics & Subtitles Widget)"


class LyricsStore:
    """Thread-safe SQLite response cache + JSON per-track preferences (offset, source, lang)."""

    def __init__(self, cache_dir: Path | None = None, config_dir: Path | None = None) -> None:
        self.cache_dir = cache_dir or Path(
            os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))
        ) / "ws-lyrics"
        self.config_dir = config_dir or Path(
            os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config"))
        ) / "ws-lyrics"
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self.config_dir.mkdir(parents=True, exist_ok=True)

        self._lock = threading.Lock()
        self._db_path = self.cache_dir / "cache.db"
        self._prefs_path = self.config_dir / "track_prefs.json"
        self._init_db()
        self._prefs: dict[str, dict[str, Any]] = self._load_prefs()

    def _connect(self) -> contextlib.closing[sqlite3.Connection]:
        return contextlib.closing(sqlite3.connect(self._db_path))

    def _init_db(self) -> None:
        with self._connect() as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS media_cache (
                    cache_key TEXT PRIMARY KEY,
                    payload TEXT NOT NULL,
                    is_hit INTEGER NOT NULL,
                    updated_at REAL NOT NULL
                )
                """
            )
            conn.commit()

    def _load_prefs(self) -> dict[str, dict[str, Any]]:
        if not self._prefs_path.is_file():
            return {}
        try:
            data = json.loads(self._prefs_path.read_text(encoding="utf-8"))
            return data if isinstance(data, dict) else {}
        except (OSError, json.JSONDecodeError):
            return {}

    def _save_prefs(self) -> None:
        tmp = self._prefs_path.with_suffix(".tmp")
        tmp.write_text(json.dumps(self._prefs, indent=2, ensure_ascii=False), encoding="utf-8")
        os.replace(tmp, self._prefs_path)

    def get_cache(self, key: str) -> dict[str, Any] | None:
        now = time.time()
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT payload, is_hit, updated_at FROM media_cache WHERE cache_key = ?", (key,)
            ).fetchone()
            if not row:
                return None
            payload_raw, is_hit, updated_at = row
            ttl = _CACHE_TTL_HIT_SEC if is_hit else _CACHE_TTL_MISS_SEC
            if now - updated_at > ttl:
                conn.execute("DELETE FROM media_cache WHERE cache_key = ?", (key,))
                conn.commit()
                return None
            try:
                return json.loads(payload_raw)
            except json.JSONDecodeError:
                return None

    def set_cache(self, key: str, payload: dict[str, Any], is_hit: bool) -> None:
        encoded = json.dumps(payload, ensure_ascii=False)
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                INSERT INTO media_cache(cache_key, payload, is_hit, updated_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(cache_key) DO UPDATE SET
                    payload = excluded.payload,
                    is_hit = excluded.is_hit,
                    updated_at = excluded.updated_at
                """,
                (key, encoded, 1 if is_hit else 0, time.time()),
            )
            conn.commit()

    def clear_cache_key(self, key: str) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM media_cache WHERE cache_key LIKE ?", (f"{key}%",))
            conn.commit()

    def clear_all_cache(self) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM media_cache")
            conn.commit()

    def get_track_pref(self, track_key: str) -> dict[str, Any]:
        with self._lock:
            return dict(self._prefs.get(track_key, {}))

    def update_track_pref(self, track_key: str, **updates: Any) -> dict[str, Any]:
        with self._lock:
            entry = dict(self._prefs.get(track_key, {}))
            for k, v in updates.items():
                if v is None or v == "":
                    entry.pop(k, None)
                else:
                    entry[k] = v
            if entry:
                self._prefs[track_key] = entry
            else:
                self._prefs.pop(track_key, None)
            self._save_prefs()
            return dict(entry)


def _http_get_json(url: str, headers: dict[str, str] | None = None, timeout: float = 8.0) -> Any:
    hdrs = {"User-Agent": _USER_AGENT, "Accept": "application/json"}
    if headers:
        hdrs.update(headers)
    req = urllib.request.Request(url, headers=hdrs)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read().decode("utf-8", errors="replace")
        return json.loads(raw)


def _http_get_text(url: str, headers: dict[str, str] | None = None, timeout: float = 8.0) -> str:
    hdrs = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0 Safari/537.36"}
    if headers:
        hdrs.update(headers)
    req = urllib.request.Request(url, headers=hdrs)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", errors="replace")


def _http_post_json(
    url: str, body: dict[str, Any], headers: dict[str, str] | None = None, timeout: float = 8.0
) -> Any:
    hdrs = {"Content-Type": "application/json", "User-Agent": _USER_AGENT}
    if headers:
        hdrs.update(headers)
    req = urllib.request.Request(url, data=json.dumps(body).encode("utf-8"), headers=hdrs)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read().decode("utf-8", errors="replace")
        return json.loads(raw)


def _token_overlap_score(a: str, b: str) -> float:
    ta = set(re.findall(r"\w+", (a or "").lower()))
    tb = set(re.findall(r"\w+", (b or "").lower()))
    if not ta or not tb:
        return 0.0
    return len(ta & tb) / max(len(ta), len(tb))


def fetch_lrclib_lyrics(
    title: str,
    artist: str,
    primary_artist: str = "",
    album: str = "",
    duration_ms: int = 0,
    store: LyricsStore | None = None,
) -> dict[str, Any] | None:
    """Query LRCLIB /api/get and ranked /api/search for synced or plain lyrics."""
    if not title:
        return None

    dur_sec = int(round(duration_ms / 1000)) if duration_ms > 0 else 0
    cache_key = f"lrclib:{artist.lower()}|{title.lower()}|{dur_sec // 5}"
    if store:
        cached = store.get_cache(cache_key)
        if cached is not None:
            return cached if cached.get("status") != "miss" else None

    result: dict[str, Any] | None = None

    # 1. Exact lookup when artist & title are present
    if artist:
        params: dict[str, Any] = {"track_name": title, "artist_name": artist}
        if album:
            params["album_name"] = album
        if dur_sec > 0:
            params["duration"] = dur_sec
        url = "https://lrclib.net/api/get?" + urllib.parse.urlencode(params)
        try:
            item = _http_get_json(url, timeout=7.0)
            result = _lrclib_item_to_result(item)
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ValueError):
            pass

    # 2. Ranked search fallback
    if result is None:
        search_queries: list[dict[str, str]] = []
        if artist:
            search_queries.append({"track_name": title, "artist_name": artist})
        if primary_artist and primary_artist.lower() != artist.lower():
            search_queries.append({"track_name": title, "artist_name": primary_artist})
        q_str = f"{artist} {title}".strip() if artist else title
        search_queries.append({"q": q_str})

        best_item = None
        best_score = -999.0
        for params in search_queries:
            url = "https://lrclib.net/api/search?" + urllib.parse.urlencode(params)
            try:
                items = _http_get_json(url, timeout=7.0)
            except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ValueError):
                continue
            if not isinstance(items, list) or not items:
                continue

            for item in items[:15]:
                score = _score_lrclib_candidate(item, title, artist or primary_artist, dur_sec)
                if score > best_score:
                    best_score = score
                    best_item = item
            if best_score >= 45.0:
                break

        if best_item and best_score >= 12.0:
            result = _lrclib_item_to_result(best_item)

    if store:
        if result:
            store.set_cache(cache_key, result, is_hit=True)
        else:
            store.set_cache(cache_key, {"status": "miss"}, is_hit=False)
    return result


def _score_lrclib_candidate(item: dict[str, Any], title: str, artist: str, dur_sec: int) -> float:
    has_synced = bool((item.get("syncedLyrics") or "").strip())
    has_plain = bool((item.get("plainLyrics") or "").strip())
    is_inst = bool(item.get("instrumental"))
    if not (has_synced or has_plain or is_inst):
        return -100.0

    score = 0.0
    if has_synced:
        score += 42.0
    elif has_plain:
        score += 14.0
    elif is_inst:
        score += 10.0

    cand_title = item.get("trackName") or item.get("name") or ""
    cand_artist = item.get("artistName") or ""
    score += 32.0 * _token_overlap_score(title, cand_title)
    if artist:
        score += 24.0 * _token_overlap_score(artist, cand_artist)

    cand_dur = item.get("duration") or 0
    if dur_sec > 0 and cand_dur:
        diff = abs(float(cand_dur) - dur_sec)
        if diff <= 2.5:
            score += 35.0
        elif diff <= 6.0:
            score += 20.0
        elif diff <= 12.0:
            score += 5.0
        elif diff > 25.0:
            score -= 35.0
    return score


def _lrclib_item_to_result(item: dict[str, Any]) -> dict[str, Any] | None:
    if not isinstance(item, dict):
        return None
    if item.get("instrumental"):
        return {
            "status": "instrumental",
            "lines": [{"t": 0, "d": 60000, "text": "♪ Instrumental ♪", "translation": "", "words": []}],
            "synced": True,
            "source": "lrclib",
            "source_label": "LRCLIB (Instrumental)",
        }

    synced_raw = (item.get("syncedLyrics") or "").strip()
    plain_raw = (item.get("plainLyrics") or "").strip()
    if synced_raw:
        lines, meta = parse_lrc(synced_raw)
        if lines:
            return {
                "status": "ok",
                "lines": lines,
                "synced": bool(meta.get("synced")),
                "source": "lrclib",
                "source_label": "LRCLIB Synced",
            }
    if plain_raw:
        lines, _ = parse_lrc(plain_raw)
        if lines:
            return {
                "status": "ok",
                "lines": lines,
                "synced": False,
                "source": "lrclib",
                "source_label": "LRCLIB Plain",
            }
    return None


def search_youtube_video_id(
    title: str, artist: str = "", duration_ms: int = 0, store: LyricsStore | None = None
) -> str:
    """Resolve YouTube video ID via Innertube search when MPRIS lacks URL/ytimg thumbnail."""
    query = f"{title} {artist}".strip()
    if not query:
        return ""

    cache_key = f"ytsearch:{query.lower()}|{duration_ms // 10000}"
    if store:
        cached = store.get_cache(cache_key)
        if cached is not None:
            return cached.get("video_id", "")

    try:
        data = _http_post_json(
            "https://www.youtube.com/youtubei/v1/search?prettyPrint=false",
            {
                "context": {
                    "client": {"clientName": "WEB", "clientVersion": "2.20250101.00.00"}
                },
                "query": query,
            },
            headers={
                "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0 Safari/537.36"
            },
            timeout=7.0,
        )
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ValueError):
        return ""

    candidates = _extract_search_videos(data)
    target_sec = duration_ms / 1000.0 if duration_ms > 0 else 0.0
    best_id = ""
    best_score = -1.0

    for vid_info in candidates[:8]:
        score = 20.0 * _token_overlap_score(title, vid_info["title"])
        if artist:
            score += 12.0 * _token_overlap_score(artist, vid_info["channel"])
        if target_sec > 0 and vid_info["dur_sec"] > 0:
            diff = abs(vid_info["dur_sec"] - target_sec)
            if diff <= 4:
                score += 20.0
            elif diff <= 12:
                score += 8.0
            elif diff > 30:
                score -= 15.0
        if score > best_score:
            best_score = score
            best_id = vid_info["id"]

    if best_score < 8.0:
        best_id = candidates[0]["id"] if candidates else ""

    if store:
        store.set_cache(cache_key, {"video_id": best_id}, is_hit=bool(best_id))
    return best_id


def _extract_search_videos(node: Any) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []

    def walk(obj: Any) -> None:
        if isinstance(obj, dict):
            vr = obj.get("videoRenderer")
            if isinstance(vr, dict) and vr.get("videoId"):
                title_runs = vr.get("title", {}).get("runs", [])
                title_txt = "".join(r.get("text", "") for r in title_runs)
                owner_runs = vr.get("ownerText", {}).get("runs", [])
                chan_txt = "".join(r.get("text", "") for r in owner_runs)
                dur_txt = vr.get("lengthText", {}).get("simpleText", "")
                results.append(
                    {
                        "id": vr["videoId"],
                        "title": title_txt,
                        "channel": chan_txt,
                        "dur_sec": _parse_mmss_duration(dur_txt),
                    }
                )
                return
            for v in obj.values():
                walk(v)
        elif isinstance(obj, list):
            for item in obj:
                walk(item)

    walk(node)
    return results


def _parse_mmss_duration(text: str) -> float:
    if not text:
        return 0.0
    parts = [p for p in text.strip().split(":") if p.isdigit()]
    if len(parts) == 2:
        return int(parts[0]) * 60 + int(parts[1])
    if len(parts) == 3:
        return int(parts[0]) * 3600 + int(parts[1]) * 60 + int(parts[2])
    return 0.0


def _replace_query_param(url: str, key: str, value: str) -> str:
    parsed = urllib.parse.urlparse(url)
    qs = urllib.parse.parse_qs(parsed.query, keep_blank_values=True)
    qs[key] = [value]
    new_query = urllib.parse.urlencode(qs, doseq=True)
    return urllib.parse.urlunparse(parsed._replace(query=new_query))


def fetch_youtube_captions(
    video_id: str,
    preferred_lang: str = "en",
    translation_lang: str = "",
    store: LyricsStore | None = None,
) -> dict[str, Any] | None:
    """Fetch synced YouTube captions/subtitles (with optional auto-translation)."""
    if not video_id:
        return None

    lang_key = preferred_lang or "auto"
    trans_key = translation_lang or ""
    cache_key = f"ytcc2:{video_id}|{lang_key}|{trans_key}"
    if store:
        cached = store.get_cache(cache_key)
        if cached is not None:
            return cached if cached.get("status") != "miss" else None

    tracks = _fetch_yt_caption_tracks(video_id)
    if not tracks:
        if store:
            store.set_cache(cache_key, {"status": "miss"}, is_hit=False)
        return None

    chosen = _select_caption_track(tracks, preferred_lang)
    if not chosen:
        return None

    base_url = chosen["base_url"]
    json3_url = _replace_query_param(base_url, "fmt", "json3")
    raw_payload = ""
    try:
        raw_payload = _http_get_text(json3_url, timeout=8.0)
    except (urllib.error.URLError, TimeoutError):
        pass

    if not raw_payload.strip():
        try:
            raw_payload = _http_get_text(base_url, timeout=8.0)
        except (urllib.error.URLError, TimeoutError):
            return None

    lines = parse_youtube_timedtext(raw_payload)
    if not lines:
        if store:
            store.set_cache(cache_key, {"status": "miss"}, is_hit=False)
        return None

    # Optional dual-line translation
    if translation_lang and translation_lang.lower() != chosen["lang"].lower():
        trans_url = _replace_query_param(_replace_query_param(base_url, "fmt", "json3"), "tlang", translation_lang)
        try:
            trans_raw = _http_get_text(trans_url, timeout=7.0)
            trans_lines = parse_youtube_timedtext(trans_raw)
            if trans_lines:
                lines = merge_translation_lines(lines, trans_lines)
        except (urllib.error.URLError, TimeoutError):
            pass

    avail_langs = [
        {"code": t["lang"], "label": t["label"], "asr": t["is_asr"]}
        for t in tracks
    ]
    kind_label = "Auto CC" if chosen["is_asr"] else "CC"
    result = {
        "status": "ok",
        "lines": lines,
        "synced": True,
        "source": "youtube_cc",
        "source_label": f"YouTube {kind_label} ({chosen['lang']})",
        "active_lang": chosen["lang"],
        "available_langs": avail_langs,
    }
    if store:
        store.set_cache(cache_key, result, is_hit=True)
    return result


def _fetch_yt_caption_tracks(video_id: str) -> list[dict[str, Any]]:
    raw_tracks: list[dict[str, Any]] = []
    try:
        data = _http_post_json(
            "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
            {
                "context": {
                    "client": {"clientName": "ANDROID", "clientVersion": "20.10.38"}
                },
                "videoId": video_id,
            },
            headers={"User-Agent": "com.google.android.youtube/20.10.38 (Linux; U; Android 14)"},
            timeout=8.0,
        )
        raw_tracks = (
            data.get("captions", {})
            .get("playerCaptionsTracklistRenderer", {})
            .get("captionTracks", [])
        )
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ValueError):
        raw_tracks = []

    # Fallback: parse ytInitialPlayerResponse from watch page if ANDROID client returned no tracks
    if not raw_tracks:
        try:
            html_body = _http_get_text(f"https://www.youtube.com/watch?v={video_id}", timeout=8.0)
            m = re.search(r'"captionTracks":(\[.*?\])', html_body)
            if m:
                raw_tracks = json.loads(m.group(1))
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ValueError):
            pass

    parsed: list[dict[str, Any]] = []
    for t in raw_tracks:
        base_url = t.get("baseUrl", "")
        lang = t.get("languageCode", "")
        if not base_url or not lang:
            continue
        name = (
            t.get("name", {}).get("simpleText")
            or "".join(r.get("text", "") for r in t.get("name", {}).get("runs", []))
            or lang
        )
        parsed.append(
            {
                "lang": lang,
                "label": name,
                "is_asr": t.get("kind") == "asr",
                "base_url": base_url,
            }
        )
    return parsed


def _select_caption_track(tracks: list[dict[str, Any]], preferred_lang: str) -> dict[str, Any] | None:
    if not tracks:
        return None
    pref = (preferred_lang or "en").lower()

    # Exact match, manual preferred over ASR
    if pref != "auto":
        exact = [t for t in tracks if t["lang"].lower() == pref]
        if exact:
            manual = [t for t in exact if not t["is_asr"]]
            return manual[0] if manual else exact[0]

        prefix = pref.split("-")[0]
        prefix_matches = [t for t in tracks if t["lang"].lower().startswith(prefix)]
        if prefix_matches:
            manual = [t for t in prefix_matches if not t["is_asr"]]
            return manual[0] if manual else prefix_matches[0]

    # Prefer non-ASR English or first manual track
    en_manual = [t for t in tracks if t["lang"].lower().startswith("en") and not t["is_asr"]]
    if en_manual:
        return en_manual[0]
    any_manual = [t for t in tracks if not t["is_asr"]]
    if any_manual:
        return any_manual[0]
    return tracks[0]


def fetch_plain_fallback(title: str, artist: str) -> dict[str, Any] | None:
    """Last-resort plain lyrics lookup via lyrics.ovh."""
    if not title or not artist:
        return None
    url = (
        "https://api.lyrics.ovh/v1/"
        + urllib.parse.quote(artist, safe="")
        + "/"
        + urllib.parse.quote(title, safe="")
    )
    try:
        data = _http_get_json(url, timeout=6.0)
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ValueError):
        return None
    raw = (data.get("lyrics") or "").strip() if isinstance(data, dict) else ""
    if not raw:
        return None
    lines, _ = parse_lrc(raw)
    if not lines:
        return None
    return {
        "status": "ok",
        "lines": lines,
        "synced": False,
        "source": "lyrics_ovh",
        "source_label": "Lyrics.ovh (Plain)",
    }


def resolve_media_lyrics(
    track: dict[str, Any],
    settings: dict[str, Any],
    store: LyricsStore,
) -> dict[str, Any]:
    """Resolve lyrics or YouTube subtitles using Smart Mode, local files, tags, and online APIs."""
    track_key = track.get("track_key", "")
    pref = store.get_track_pref(track_key) if track_key else {}

    custom_lrc_path = pref.get("custom_lrc_path", "")
    source_override = pref.get("source_override", "")  # "" | "lyrics" | "subtitles"
    lang_override = pref.get("subtitle_lang", "")
    preferred_lang = lang_override or settings.get("preferredSubtitleLang", "en")
    translation_lang = settings.get("translationLang", "")
    youtube_mode = settings.get("youtubeMode", "smart")  # "smart" | "lyrics" | "subtitles"
    custom_dirs = [
        d.strip()
        for d in str(settings.get("customLyricsDirs", "")).split(",")
        if d.strip()
    ]

    # 0. Explicit user-loaded .lrc/.srt/.vtt file for this track
    if custom_lrc_path:
        loaded = load_lyrics_file(Path(custom_lrc_path))
        if loaded:
            return {
                "status": "ok",
                **loaded,
                "available_sources": ["local_file"],
                "available_langs": [],
                "active_lang": "",
            }

    url = track.get("url", "")
    raw_title = track.get("raw_title", "")
    raw_artist = track.get("raw_artist", "")
    raw_album = track.get("album", "")
    duration_ms = int(track.get("duration_ms", 0) or 0)
    cleaned = clean_track_metadata(raw_title, raw_artist, raw_album, url)
    title = cleaned["title"]
    artist = cleaned["artist"]
    primary_artist = cleaned["primary_artist"]

    # 1. MPRIS xesam:asText if player itself supplied lyrics
    as_text = (track.get("as_text") or "").strip()
    if as_text:
        lines, meta = parse_lrc(as_text)
        if lines:
            return {
                "status": "ok",
                "lines": lines,
                "synced": bool(meta.get("synced")),
                "source": "mpris",
                "source_label": "Player Embedded",
                "available_sources": ["lyrics"],
                "available_langs": [],
                "active_lang": "",
            }

    # 2. Local sidecar files & embedded audio tags (for local files / Namida / Elisa / VLC / MPV)
    if settings.get("enableLocalFiles", True):
        local_res = find_local_sidecar_lyrics(
            url, title, artist, custom_dirs=custom_dirs, preferred_lang=preferred_lang
        )
        if local_res:
            return {
                "status": "ok",
                **local_res,
                "available_sources": ["lyrics"],
                "available_langs": [],
                "active_lang": "",
            }

    if settings.get("enableEmbeddedTags", True) and url.startswith("file://"):
        emb_res = extract_embedded_lyrics(url)
        if emb_res:
            return {
                "status": "ok",
                **emb_res,
                "available_sources": ["lyrics"],
                "available_langs": [],
                "active_lang": "",
            }

    is_youtube = bool(track.get("is_youtube"))
    is_likely_music = bool(track.get("is_likely_music", True))
    yt_id = track.get("youtube_id", "")

    if is_youtube and not yt_id and settings.get("enableYouTubeSearchFallback", True):
        yt_id = search_youtube_video_id(title, artist, duration_ms=duration_ms, store=store)

    # Determine order of attempts for YouTube vs standard players
    want_cc_first = False
    if is_youtube:
        if source_override == "subtitles":
            want_cc_first = True
        elif source_override == "lyrics":
            want_cc_first = False
        elif youtube_mode == "subtitles":
            want_cc_first = True
        elif youtube_mode == "lyrics":
            want_cc_first = False
        else:  # smart mode
            want_cc_first = not is_likely_music

    lyrics_res: dict[str, Any] | None = None
    cc_res: dict[str, Any] | None = None

    def try_lyrics() -> dict[str, Any] | None:
        res = None
        if settings.get("enableLrclib", True):
            res = fetch_lrclib_lyrics(
                title, artist, primary_artist=primary_artist, album=raw_album, duration_ms=duration_ms, store=store
            )
            # If title had no artist split and first attempt missed, retry raw title
            if res is None and raw_title and raw_title != title:
                res = fetch_lrclib_lyrics(
                    raw_title, raw_artist, duration_ms=duration_ms, store=store
                )
        if res is None and is_likely_music and artist:
            res = fetch_plain_fallback(title, primary_artist or artist)
        return res

    def try_cc() -> dict[str, Any] | None:
        if not (settings.get("enableYouTubeCaptions", True) and yt_id):
            return None
        return fetch_youtube_captions(
            yt_id, preferred_lang=preferred_lang, translation_lang=translation_lang, store=store
        )

    if want_cc_first:
        cc_res = try_cc()
        if cc_res is None and source_override != "subtitles":
            lyrics_res = try_lyrics()
        elif cc_res is not None and is_likely_music:
            # Also note if lyrics might exist without blocking long; fast check only if cached or user flips
            pass
    else:
        lyrics_res = try_lyrics()
        if is_youtube and yt_id and settings.get("enableYouTubeCaptions", True):
            # In Smart Mode for YouTube music, check CC if lyrics missed OR if synced wasn't found,
            # OR proactively fetch CC metadata so the user can toggle Lyrics <-> CC smoothly!
            if lyrics_res is None or not lyrics_res.get("synced") or source_override == "subtitles":
                cc_res = try_cc()
            else:
                # Quick check if cached CC exists, or mark subtitles available as toggleable source
                cc_res = None

    chosen: dict[str, Any] | None = None
    avail_sources: list[str] = []

    if want_cc_first:
        chosen = cc_res or lyrics_res
    else:
        if lyrics_res and (lyrics_res.get("synced") or cc_res is None):
            chosen = lyrics_res
        else:
            chosen = cc_res or lyrics_res

    if lyrics_res or is_likely_music:
        avail_sources.append("lyrics")
    if is_youtube and yt_id and settings.get("enableYouTubeCaptions", True):
        if "subtitles" not in avail_sources:
            avail_sources.append("subtitles")

    if chosen:
        return {
            "status": chosen.get("status", "ok"),
            "lines": chosen.get("lines", []),
            "synced": bool(chosen.get("synced")),
            "source": chosen.get("source", ""),
            "source_label": chosen.get("source_label", ""),
            "available_sources": avail_sources,
            "available_langs": chosen.get("available_langs", []),
            "active_lang": chosen.get("active_lang", ""),
            "resolved_youtube_id": yt_id,
        }

    return {
        "status": "not_found",
        "lines": [],
        "synced": False,
        "source": "",
        "source_label": "",
        "available_sources": avail_sources,
        "available_langs": [],
        "active_lang": "",
        "resolved_youtube_id": yt_id,
    }
