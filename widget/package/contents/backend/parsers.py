"""Parsers for LRC/ELRC, SRT, WebVTT, YouTube TimedText, and track metadata cleaning."""

from __future__ import annotations

import html
import json
import re
import xml.etree.ElementTree as ET
from typing import Any
from urllib.parse import parse_qs, urlparse

_LRC_TIME_RE = re.compile(r"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]")
_LRC_TAG_RE = re.compile(r"^\[([a-zA-Z]+):([^\]]*)\]$")
_WORD_TIME_RE = re.compile(r"<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>")
_SRT_TIME_RE = re.compile(
    r"(?:(\d{1,2}):)?(\d{1,2}):(\d{1,2})[,.](\d{1,3})\s*-->\s*(?:(\d{1,2}):)?(\d{1,2}):(\d{1,2})[,.](\d{1,3})"
)
_HTML_TAG_RE = re.compile(r"<[^>]+>")

_NOISE_PATTERNS = [
    r"\(\s*official\s*(?:music\s*)?(?:video|audio|lyric\s*video|visualizer|hd|4k|mv)\s*\)",
    r"\[\s*official\s*(?:music\s*)?(?:video|audio|lyric\s*video|visualizer|hd|4k|mv)\s*\]",
    r"\(\s*(?:lyrics?|lyric\s*video|audio|hd|4k|hq|mv|m/v|explicit|clean|remastered(?:\s*\d{4})?|full\s*song)\s*\)",
    r"\[\s*(?:lyrics?|lyric\s*video|audio|hd|4k|hq|mv|m/v|explicit|clean|remastered(?:\s*\d{4})?|full\s*song)\s*\]",
    r"\(\s*(?:feat\.?|ft\.?|featuring)\s+[^)]+\)",
    r"\[\s*(?:feat\.?|ft\.?|featuring)\s+[^\]]+\]",
    r"\s*[-|]\s*(?:official\s*(?:music\s*)?(?:video|audio|lyric\s*video)|lyrics?)\s*$",
    r"\s*(?:youtube|youtu\.be)\s*$",
]
_NOISE_RES = [re.compile(p, re.IGNORECASE) for p in _NOISE_PATTERNS]

_BROWSER_HINTS = (
    "firefox",
    "brave",
    "chromium",
    "chrome",
    "vivaldi",
    "opera",
    "edge",
    "librewolf",
    "zen",
    "floorp",
    "plasma-browser-integration",
)

_MUSIC_PLAYER_HINTS = (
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
    "musikcube",
    "nuclear",
    "youtube music",
    "pear desktop",
    "pear-desktop",
    "ytmdesktop",
    "tidal",
    "deezer",
    "apple music",
)

_MUSIC_TITLE_HINTS = (
    "official music video",
    "official audio",
    "official lyric",
    "lyric video",
    "lyrics",
    "audio only",
    "music video",
    "m/v",
    "mv",
    "visualizer",
    "vevo",
    "feat.",
    "ft.",
    "remix",
    "acoustic",
    "cover",
    "ost",
)

_SPOKEN_TITLE_HINTS = (
    "podcast",
    "episode",
    "interview",
    "tutorial",
    "course",
    "lecture",
    "documentary",
    "review",
    "unboxing",
    "gameplay",
    "walkthrough",
    "stream",
    "livestream",
    "news",
    "explained",
    "how to",
    "trailer",
    "devlog",
    "talk",
    "keynote",
    "tedx",
)


def _frac_to_ms(frac: str | None) -> int:
    if not frac:
        return 0
    if len(frac) == 1:
        return int(frac) * 100
    if len(frac) == 2:
        return int(frac) * 10
    return int(frac[:3])


def _ts_to_ms(minutes: str, seconds: str, frac: str | None) -> int:
    return int(minutes) * 60_000 + int(seconds) * 1_000 + _frac_to_ms(frac)


def _srt_ts_to_ms(h: str | None, m: str, s: str, ms: str) -> int:
    hours = int(h) if h else 0
    return hours * 3_600_000 + int(m) * 60_000 + int(s) * 1_000 + _frac_to_ms(ms)


def parse_lrc(raw: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Parse standard LRC and enhanced word-level LRC into sorted cue dictionaries."""
    if not raw or not raw.strip():
        return [], {"offset_ms": 0, "synced": False}

    lrc_offset_ms = 0
    rows: list[dict[str, Any]] = []

    for raw_line in raw.splitlines():
        line = raw_line.strip()
        if not line:
            continue

        matches = list(_LRC_TIME_RE.finditer(line))
        if not matches:
            tag_m = _LRC_TAG_RE.match(line)
            if tag_m and tag_m.group(1).lower() == "offset":
                try:
                    lrc_offset_ms = int(tag_m.group(2).strip())
                except ValueError:
                    pass
            continue

        # Remove leading/inline [mm:ss.xx] timestamps to get lyric body
        body = _LRC_TIME_RE.sub("", line).strip()
        words = _parse_enhanced_words(body)
        clean_text = _WORD_TIME_RE.sub("", body).strip()
        # Normalize extra spaces introduced when stripping inline word tags
        clean_text = re.sub(r"\s{2,}", " ", clean_text).strip()

        for m in matches:
            t_ms = _ts_to_ms(m.group(1), m.group(2), m.group(3))
            rows.append(
                {
                    "t": max(0, t_ms - lrc_offset_ms),
                    "d": 0,
                    "text": clean_text,
                    "translation": "",
                    "words": words if words else [],
                }
            )

    if not rows:
        # Unsynced plain lyrics fallback
        plain_lines = []
        for raw_line in raw.splitlines():
            txt = raw_line.strip()
            if txt and not _LRC_TAG_RE.match(txt):
                plain_lines.append(
                    {"t": -1, "d": 0, "text": txt, "translation": "", "words": []}
                )
        return plain_lines, {"offset_ms": 0, "synced": False}

    rows.sort(key=lambda item: item["t"])
    merged = _merge_same_timestamp_translations(rows)
    _fill_durations(merged)
    return merged, {"offset_ms": lrc_offset_ms, "synced": True}


def _parse_enhanced_words(body: str) -> list[dict[str, Any]]:
    """Parse <mm:ss.xx> word segments from Enhanced LRC."""
    word_matches = list(_WORD_TIME_RE.finditer(body))
    if not word_matches:
        return []

    words: list[dict[str, Any]] = []
    for idx, m in enumerate(word_matches):
        start_ms = _ts_to_ms(m.group(1), m.group(2), m.group(3))
        seg_start = m.end()
        seg_end = word_matches[idx + 1].start() if idx + 1 < len(word_matches) else len(body)
        seg_text = body[seg_start:seg_end]
        if seg_text:
            words.append({"t": start_ms, "d": 0, "text": seg_text})

    for idx in range(len(words)):
        if idx + 1 < len(words):
            words[idx]["d"] = max(80, words[idx + 1]["t"] - words[idx]["t"])
        else:
            words[idx]["d"] = 450
    return words


def _merge_same_timestamp_translations(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Merge bilingual LRC pairs sharing nearly identical timestamps (<= 50ms)."""
    if len(rows) < 2:
        return rows

    merged: list[dict[str, Any]] = []
    for row in rows:
        if (
            merged
            and abs(row["t"] - merged[-1]["t"]) <= 50
            and row["text"]
            and merged[-1]["text"]
            and not merged[-1]["translation"]
            and row["text"] != merged[-1]["text"]
        ):
            merged[-1]["translation"] = row["text"]
        else:
            merged.append(row)
    return merged


def _fill_durations(lines: list[dict[str, Any]], default_last_ms: int = 5000) -> None:
    for idx, line in enumerate(lines):
        if line.get("d", 0) > 0:
            continue
        if idx + 1 < len(lines):
            delta = lines[idx + 1]["t"] - line["t"]
            line["d"] = max(400, min(delta, 15_000))
        else:
            line["d"] = default_last_ms


def parse_srt_or_vtt(raw: str) -> list[dict[str, Any]]:
    """Parse SRT or WebVTT subtitles into normalized timed cue dictionaries."""
    if not raw or not raw.strip():
        return []

    blocks = re.split(r"\r?\n\s*\r?\n", raw.strip())
    lines: list[dict[str, Any]] = []

    for block in blocks:
        block_lines = [ln.strip() for ln in block.splitlines() if ln.strip()]
        if not block_lines:
            continue
        if block_lines[0].startswith(("WEBVTT", "Kind:", "Language:", "NOTE", "STYLE")):
            continue

        time_idx = -1
        time_match = None
        for idx, ln in enumerate(block_lines[:2]):
            m = _SRT_TIME_RE.search(ln)
            if m:
                time_idx = idx
                time_match = m
                break
        if time_match is None:
            continue

        start_ms = _srt_ts_to_ms(
            time_match.group(1), time_match.group(2), time_match.group(3), time_match.group(4)
        )
        end_ms = _srt_ts_to_ms(
            time_match.group(5), time_match.group(6), time_match.group(7), time_match.group(8)
        )
        dur_ms = max(250, end_ms - start_ms)

        raw_text_lines = block_lines[time_idx + 1 :]
        cleaned_parts = []
        for part in raw_text_lines:
            txt = html.unescape(_HTML_TAG_RE.sub("", part)).strip()
            if txt:
                cleaned_parts.append(txt)

        if not cleaned_parts:
            continue

        text = " ".join(cleaned_parts)
        text = re.sub(r"\s{2,}", " ", text).strip()

        # Deduplicate progressive YouTube VTT overlapping lines
        if lines and lines[-1]["text"] == text and abs(start_ms - lines[-1]["t"]) < 1500:
            lines[-1]["d"] = max(lines[-1]["d"], end_ms - lines[-1]["t"])
            continue

        lines.append(
            {
                "t": start_ms,
                "d": dur_ms,
                "text": text,
                "translation": "",
                "words": [],
            }
        )

    lines.sort(key=lambda item: item["t"])
    return lines


def parse_youtube_timedtext(raw: str) -> list[dict[str, Any]]:
    """Parse YouTube timedtext format='3' XML or json3 caption payload."""
    if not raw or not raw.strip():
        return []

    stripped = raw.lstrip()
    if stripped.startswith("{"):
        return _parse_youtube_json3(stripped)
    if stripped.startswith("<"):
        return _parse_youtube_xml3(stripped)
    return parse_srt_or_vtt(raw)


def _finalize_cue_words(
    words: list[dict[str, Any]], start_ms: int, dur_ms: int
) -> list[dict[str, Any]]:
    """Ensure monotonic non-overlapping word entries with realistic end boundaries."""
    if len(words) <= 1:
        return []

    merged: list[dict[str, Any]] = []
    for w in words:
        wt = int(w["t"])
        wtxt = str(w.get("text") or "")
        if not wtxt:
            continue
        if merged and wt <= merged[-1]["t"]:
            merged[-1]["text"] += wtxt
        else:
            merged.append({"t": wt, "d": 0, "text": wtxt})

    if len(merged) <= 1:
        return []

    end_t = start_ms + max(dur_ms, 500)
    for idx, w in enumerate(merged):
        if idx + 1 < len(merged):
            w["d"] = max(20, merged[idx + 1]["t"] - w["t"])
        else:
            w["d"] = max(80, end_t - w["t"])
    return merged


def _dedupe_and_clamp_cues(lines: list[dict[str, Any]]) -> list[dict[str, Any]]:
    lines.sort(key=lambda item: item["t"])
    deduped: list[dict[str, Any]] = []
    for item in lines:
        if deduped and deduped[-1]["t"] == item["t"] and deduped[-1]["text"] == item["text"]:
            continue
        deduped.append(item)
    _clamp_overlapping_cues(deduped)
    return deduped


def _parse_youtube_json3(raw: str) -> list[dict[str, Any]]:
    try:
        payload = json.loads(raw)
    except json.JSONDecodeError:
        return []

    lines: list[dict[str, Any]] = []
    for ev in payload.get("events", []):
        segs = ev.get("segs")
        if not segs:
            continue
        start_ms = int(ev.get("tStartMs", 0))
        dur_ms = int(ev.get("dDurationMs", 0))
        words: list[dict[str, Any]] = []
        text_parts: list[str] = []
        last_offset = 0

        for seg in segs:
            utf8 = html.unescape(seg.get("utf8", ""))
            if not utf8 or utf8 == "\n":
                continue
            cleaned_seg = utf8.replace("\n", " ")
            text_parts.append(cleaned_seg)
            if "tOffsetMs" in seg:
                last_offset = max(last_offset, int(seg.get("tOffsetMs", 0)))
                words.append({"t": start_ms + last_offset, "d": 0, "text": cleaned_seg})
            elif len(segs) > 1:
                words.append({"t": start_ms + last_offset, "d": 0, "text": cleaned_seg})

        full_text = re.sub(r"\s{2,}", " ", "".join(text_parts)).strip()
        if not full_text:
            continue

        final_words = _finalize_cue_words(words, start_ms, dur_ms)
        lines.append(
            {
                "t": start_ms,
                "d": max(350, dur_ms) if dur_ms > 0 else 2500,
                "text": full_text,
                "translation": "",
                "words": final_words,
            }
        )

    return _dedupe_and_clamp_cues(lines)


def _parse_youtube_xml3(raw: str) -> list[dict[str, Any]]:
    try:
        root = ET.fromstring(raw)
    except ET.ParseError:
        return []

    lines: list[dict[str, Any]] = []
    for elem in root.iter():
        tag = elem.tag.split("}")[-1]
        if tag not in ("p", "text"):
            continue

        if tag == "p":
            start_ms = int(float(elem.attrib.get("t", "0")))
            dur_ms = int(float(elem.attrib.get("d", "0")))
        else:
            start_ms = int(float(elem.attrib.get("start", "0")) * 1000)
            dur_ms = int(float(elem.attrib.get("dur", "2.5")) * 1000)

        words: list[dict[str, Any]] = []
        s_children = [ch for ch in elem if ch.tag.split("}")[-1] == "s"]
        if s_children:
            text_parts: list[str] = []
            last_offset = 0
            if elem.text:
                lead = html.unescape(elem.text)
                text_parts.append(lead)
                if lead.strip():
                    words.append({"t": start_ms, "d": 0, "text": lead.replace("\n", " ")})
            for ch in s_children:
                seg_txt = html.unescape(ch.text or "").replace("\n", " ")
                if seg_txt.strip():
                    if "t" in ch.attrib:
                        last_offset = max(last_offset, int(float(ch.attrib.get("t", "0"))))
                    words.append({"t": start_ms + last_offset, "d": 0, "text": seg_txt})
                text_parts.append(seg_txt)
                if ch.tail:
                    text_parts.append(html.unescape(ch.tail))
            full_text = "".join(text_parts)
        else:
            full_text = html.unescape("".join(elem.itertext()))

        full_text = re.sub(r"\s+", " ", full_text).strip()
        if not full_text:
            continue

        final_words = _finalize_cue_words(words, start_ms, dur_ms)
        lines.append(
            {
                "t": start_ms,
                "d": max(350, dur_ms) if dur_ms > 0 else 2500,
                "text": full_text,
                "translation": "",
                "words": final_words,
            }
        )

    return _dedupe_and_clamp_cues(lines)


def _clamp_overlapping_cues(lines: list[dict[str, Any]]) -> None:
    """Fix YouTube ASR rolling windows where consecutive cues or trailing words overlap."""
    for idx in range(len(lines) - 1):
        curr = lines[idx]
        nxt = lines[idx + 1]
        if nxt["t"] > curr["t"]:
            gap = nxt["t"] - curr["t"]
            if curr["d"] > gap + 400:
                curr["d"] = max(350, gap)
            cue_end = min(curr["t"] + curr["d"], nxt["t"])
            words = curr.get("words") or []
            for w_idx, w in enumerate(words):
                if w_idx + 1 < len(words):
                    nxt_wt = words[w_idx + 1]["t"]
                    w["d"] = max(20, min(int(w["d"]), max(20, nxt_wt - int(w["t"]))))
                else:
                    avail = cue_end - int(w["t"])
                    if avail >= 40:
                        w["d"] = min(int(w["d"]), avail)
                    else:
                        w["d"] = min(int(w["d"]), 180)


def merge_translation_lines(
    primary: list[dict[str, Any]], secondary: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    """Attach translated cue text onto primary subtitle cues by closest timestamp."""
    if not primary or not secondary:
        return primary

    sec_idx = 0
    sec_len = len(secondary)
    out = []
    for item in primary:
        copy = dict(item)
        t = copy["t"]
        while sec_idx + 1 < sec_len and abs(secondary[sec_idx + 1]["t"] - t) <= abs(
            secondary[sec_idx]["t"] - t
        ):
            sec_idx += 1

        candidate = secondary[sec_idx]
        if abs(candidate["t"] - t) <= 2200 and candidate["text"] != copy["text"]:
            copy["translation"] = candidate["text"]
        out.append(copy)
    return out


def extract_youtube_video_id(url: str | None, art_url: str | None = None) -> str:
    """Extract 11-char YouTube video ID from xesam:url or thumbnail artUrl."""
    for candidate in (url or "", art_url or ""):
        if not candidate:
            continue
        parsed = urlparse(candidate)
        host = parsed.netloc.lower()
        path = parsed.path

        if "youtube.com" in host or "youtube-nocookie.com" in host:
            if path == "/watch":
                vid = parse_qs(parsed.query).get("v", [""])[0]
                if _valid_yt_id(vid):
                    return vid
            for prefix in ("/shorts/", "/embed/", "/live/", "/v/"):
                if path.startswith(prefix):
                    vid = path[len(prefix) :].split("/")[0]
                    if _valid_yt_id(vid):
                        return vid
        elif "youtu.be" in host:
            vid = path.lstrip("/").split("/")[0]
            if _valid_yt_id(vid):
                return vid
        elif "ytimg.com" in host or "img.youtube.com" in host:
            m = re.search(r"/vi(?:_webp)?/([A-Za-z0-9_-]{11})(?:/|$)", path)
            if m:
                return m.group(1)
    return ""


def _valid_yt_id(vid: str) -> bool:
    return bool(re.fullmatch(r"[A-Za-z0-9_-]{11}", vid or ""))


def clean_track_metadata(
    raw_title: str, raw_artist: str, raw_album: str = "", url: str = ""
) -> dict[str, Any]:
    """Normalize messy YouTube/VLC/browser titles into clean search query fields."""
    title = (raw_title or "").strip()
    artist = (raw_artist or "").strip()
    album = (raw_album or "").strip()

    # Strip trailing file extensions when local players show filename as title
    if url.startswith("file://") or re.search(
        r"\.(?:mp3|flac|ogg|opus|m4a|wav|aac|mp4|mkv|webm|avi)$", title, re.IGNORECASE
    ):
        title = re.sub(
            r"\.(?:mp3|flac|ogg|opus|m4a|wav|aac|mp4|mkv|webm|avi)$",
            "",
            title,
            flags=re.IGNORECASE,
        )
        title = re.sub(r"^\d{1,2}\s*[-._]\s*", "", title)

    # Clean YouTube "- Topic" and VEVO channel suffixes
    artist = re.sub(r"\s*-\s*Topic$", "", artist, flags=re.IGNORECASE).strip()
    if artist.lower().endswith("vevo") and len(artist) > 4:
        artist = artist[:-4].strip()

    # Remove browser suffix like "- YouTube"
    title = re.sub(r"\s*[-|]\s*YouTube(?:\s+Music)?\s*$", "", title, flags=re.IGNORECASE).strip()

    # Remove noise tags like (Official Music Video), [Lyrics], etc.
    cleaned_title = title
    for regex in _NOISE_RES:
        cleaned_title = regex.sub("", cleaned_title)
    cleaned_title = re.sub(r"\s{2,}", " ", cleaned_title).strip(" -|")

    # Split "Artist - Title" if artist is blank or looks like a generic/channel mismatch
    extracted_artist = artist
    extracted_title = cleaned_title or title
    if " - " in extracted_title:
        parts = [p.strip() for p in extracted_title.split(" - ", 1)]
        if len(parts) == 2 and parts[0] and parts[1]:
            if (
                not extracted_artist
                or extracted_artist.lower() in extracted_title.lower()
                or "records" in extracted_artist.lower()
                or "official" in extracted_artist.lower()
                or "channel" in extracted_artist.lower()
                or len(extracted_artist.split()) > 4
                or extracted_artist.lower() != parts[0].lower()
            ):
                # Prefer explicit "Artist - Track" split when artist looks like a YouTube uploader
                if not extracted_artist or (
                    url and ("youtube.com" in url or "youtu.be" in url)
                ) or extracted_artist.lower() in ("unknown", "unknown artist"):
                    extracted_artist = parts[0]
                    extracted_title = parts[1]

    # Clean trailing featuring info in artist list (e.g. "A, B" -> keep first as primary fallback too)
    primary_artist = re.split(r"\s*(?:,|&|feat\.?|ft\.?|x)\s*", extracted_artist, maxsplit=1, flags=re.IGNORECASE)[0].strip()

    return {
        "title": extracted_title.strip(),
        "artist": extracted_artist.strip(),
        "primary_artist": primary_artist or extracted_artist.strip(),
        "album": album,
        "raw_title": raw_title,
        "raw_artist": raw_artist,
    }


def classify_media_context(
    player_name: str,
    identity: str,
    desktop_entry: str,
    raw_title: str,
    raw_artist: str,
    url: str,
    art_url: str,
    duration_ms: int,
) -> dict[str, Any]:
    """Detect whether the current media is YouTube, music, or spoken video for Smart Mode."""
    combined_player = " ".join([player_name, identity, desktop_entry]).lower()
    url_lower = (url or "").lower()
    art_lower = (art_url or "").lower()
    title_lower = (raw_title or "").lower()
    artist_lower = (raw_artist or "").lower()

    yt_id = extract_youtube_video_id(url, art_url)
    is_yt_music = "music.youtube.com" in url_lower or "youtube music" in combined_player or "pear" in combined_player
    is_youtube = bool(
        yt_id
        or is_yt_music
        or "youtube.com" in url_lower
        or "youtu.be" in url_lower
        or "ytimg.com" in art_lower
        or "freetube" in combined_player
        or "vacuumtube" in combined_player
        or ("youtube" in title_lower and any(b in combined_player for b in _BROWSER_HINTS))
    )

    is_dedicated_music_player = any(h in combined_player for h in _MUSIC_PLAYER_HINTS)
    is_browser = any(b in combined_player for b in _BROWSER_HINTS)

    # Smart Mode music vs spoken-video score
    music_score = 0
    if is_dedicated_music_player or is_yt_music:
        music_score += 5
    if any(h in title_lower for h in _MUSIC_TITLE_HINTS):
        music_score += 3
    if artist_lower.endswith("- topic") or "vevo" in artist_lower:
        music_score += 4
    if " - " in (raw_title or "") and (duration_ms == 0 or duration_ms <= 540_000):
        music_score += 2
    if duration_ms > 660_000:  # > 11 min usually video/podcast/mix
        music_score -= 3
    if any(h in title_lower for h in _SPOKEN_TITLE_HINTS):
        music_score -= 4
    if is_youtube and not is_yt_music and not is_dedicated_music_player and " - " not in (raw_title or ""):
        music_score -= 1

    is_likely_music = (not is_youtube and not is_browser) or music_score >= 1

    return {
        "youtube_id": yt_id,
        "is_youtube": is_youtube,
        "is_youtube_music": is_yt_music,
        "is_browser": is_browser,
        "is_dedicated_music_player": is_dedicated_music_player,
        "is_likely_music": is_likely_music,
    }
