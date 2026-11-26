"""Local sidecar lyrics (.lrc/.srt/.vtt) and embedded audio tag lyrics reader."""

from __future__ import annotations

import os
import re
import struct
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlparse

from parsers import parse_lrc, parse_srt_or_vtt

_MAX_TAG_READ_BYTES = 8 * 1024 * 1024


def _file_url_to_path(url: str) -> Path | None:
    if not url:
        return None
    if url.startswith("file://"):
        parsed = urlparse(url)
        return Path(unquote(parsed.path))
    if url.startswith("/"):
        return Path(url)
    return None


def _safe_filename(text: str) -> str:
    return re.sub(r'[\\/:*?"<>|]+', "_", (text or "").strip())


def find_local_sidecar_lyrics(
    url: str,
    title: str,
    artist: str,
    custom_dirs: list[str] | None = None,
    preferred_lang: str = "en",
) -> dict[str, Any] | None:
    """Search sidecar .lrc/.srt/.vtt next to the media file and in configured lyrics directories."""
    media_path = _file_url_to_path(url)
    candidates: list[Path] = []

    if media_path and media_path.exists():
        stem = media_path.with_suffix("")
        if preferred_lang:
            for ext in (".lrc", ".srt", ".vtt"):
                candidates.append(Path(f"{stem}.{preferred_lang}{ext}"))
        for ext in (".lrc", ".srt", ".vtt"):
            candidates.append(stem.with_suffix(ext))

    # Search configured custom directories (plus common Linux / Namida paths)
    search_dirs: list[Path] = []
    for raw_dir in custom_dirs or []:
        p = Path(os.path.expanduser(raw_dir.strip()))
        if p.is_dir():
            search_dirs.append(p)

    # Also check common Namida / local player directories if present
    for extra in (
        "~/.local/share/namida/lyrics",
        "~/.config/namida/lyrics",
        "~/Music",
    ):
        p = Path(os.path.expanduser(extra))
        if p.is_dir() and p not in search_dirs:
            search_dirs.append(p)

    clean_title = _safe_filename(title)
    clean_artist = _safe_filename(artist)
    name_variants: list[str] = []
    if clean_artist and clean_title:
        name_variants.extend(
            [
                f"{clean_artist} - {clean_title}",
                f"{clean_title} - {clean_artist}",
                f"{clean_artist}_{clean_title}",
            ]
        )
    if clean_title:
        name_variants.append(clean_title)
    if media_path:
        name_variants.append(media_path.stem)

    for folder in search_dirs:
        for base in name_variants:
            for ext in (".lrc", ".srt", ".vtt"):
                candidates.append(folder / f"{base}{ext}")

    seen: set[Path] = set()
    for path in candidates:
        if path in seen:
            continue
        seen.add(path)
        result = load_lyrics_file(path)
        if result:
            return result
    return None


def load_lyrics_file(path: Path) -> dict[str, Any] | None:
    """Read and parse a .lrc, .srt, or .vtt file from disk."""
    if not path.is_file():
        return None
    try:
        raw = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None

    ext = path.suffix.lower()
    if ext in (".srt", ".vtt"):
        lines = parse_srt_or_vtt(raw)
        if not lines:
            return None
        return {
            "lines": lines,
            "synced": True,
            "source": "local_subtitle",
            "source_label": f"Local {ext.upper().lstrip('.')} ({path.name})",
            "file_path": str(path),
        }

    lines, meta = parse_lrc(raw)
    if not lines:
        return None
    return {
        "lines": lines,
        "synced": bool(meta.get("synced")),
        "source": "local_lrc",
        "source_label": f"Local LRC ({path.name})",
        "file_path": str(path),
    }


def extract_embedded_lyrics(url: str) -> dict[str, Any] | None:
    """Extract embedded USLT/SYLT/Vorbis/MP4 lyrics from local audio files."""
    path = _file_url_to_path(url)
    if not path or not path.is_file():
        return None

    ext = path.suffix.lower()
    raw_text = ""
    sylt_lines: list[dict[str, Any]] = []

    try:
        if ext == ".mp3":
            raw_text, sylt_lines = _read_id3_lyrics(path)
        elif ext == ".flac":
            raw_text = _read_flac_lyrics(path)
        elif ext in (".ogg", ".opus"):
            raw_text = _read_ogg_lyrics(path)
        elif ext in (".m4a", ".mp4", ".aac"):
            raw_text = _read_mp4_lyrics(path)
    except OSError:
        return None

    if sylt_lines:
        return {
            "lines": sylt_lines,
            "synced": True,
            "source": "embedded",
            "source_label": "Embedded SYLT",
        }

    if raw_text and raw_text.strip():
        lines, meta = parse_lrc(raw_text)
        if lines:
            return {
                "lines": lines,
                "synced": bool(meta.get("synced")),
                "source": "embedded",
                "source_label": "Embedded Tag",
            }
    return None


def _syncsafe_to_int(b: bytes) -> int:
    return ((b[0] & 0x7F) << 21) | ((b[1] & 0x7F) << 14) | ((b[2] & 0x7F) << 7) | (b[3] & 0x7F)


def _decode_id3_text(encoding: int, data: bytes) -> str:
    if encoding == 0:
        return data.decode("latin1", errors="replace")
    if encoding == 1:
        return data.decode("utf-16", errors="replace")
    if encoding == 2:
        return data.decode("utf-16-be", errors="replace")
    return data.decode("utf-8", errors="replace")


def _split_id3_null(encoding: int, data: bytes) -> tuple[bytes, bytes]:
    if encoding in (1, 2):
        for i in range(0, len(data) - 1, 2):
            if data[i : i + 2] == b"\x00\x00":
                return data[:i], data[i + 2 :]
        return data, b""
    idx = data.find(b"\x00")
    if idx == -1:
        return data, b""
    return data[:idx], data[idx + 1 :]


def _read_id3_lyrics(path: Path) -> tuple[str, list[dict[str, Any]]]:
    with path.open("rb") as f:
        header = f.read(10)
        if len(header) < 10 or header[:3] != b"ID3":
            return "", []
        ver_major = header[3]
        flags = header[5]
        tag_size = min(_syncsafe_to_int(header[6:10]), _MAX_TAG_READ_BYTES)
        data = f.read(tag_size)

    pos = 0
    if flags & 0x40 and len(data) >= 4:
        ext_size = _syncsafe_to_int(data[:4]) if ver_major >= 4 else struct.unpack(">I", data[:4])[0]
        pos += max(4, ext_size)

    uslt_text = ""
    sylt_lines: list[dict[str, Any]] = []

    while pos + 10 <= len(data):
        frame_id = data[pos : pos + 4]
        if frame_id == b"\x00\x00\x00\x00":
            break
        raw_sz = data[pos + 4 : pos + 8]
        frame_size = _syncsafe_to_int(raw_sz) if ver_major >= 4 else struct.unpack(">I", raw_sz)[0]
        pos += 10
        if frame_size <= 0 or pos + frame_size > len(data):
            break
        payload = data[pos : pos + frame_size]
        pos += frame_size

        if frame_id == b"USLT" and len(payload) > 4:
            enc = payload[0]
            _, text_bytes = _split_id3_null(enc, payload[4:])
            candidate = _decode_id3_text(enc, text_bytes).strip("\x00 ")
            if candidate and not uslt_text:
                uslt_text = candidate
        elif frame_id == b"SYLT" and len(payload) > 6:
            enc = payload[0]
            ts_format = payload[4]  # 2 = ms
            if ts_format == 2:
                _, rest = _split_id3_null(enc, payload[6:])
                parsed_sylt = _parse_sylt_events(enc, rest)
                if parsed_sylt and not sylt_lines:
                    sylt_lines = parsed_sylt
        elif frame_id == b"TXXX" and len(payload) > 2:
            enc = payload[0]
            desc_b, val_b = _split_id3_null(enc, payload[1:])
            desc = _decode_id3_text(enc, desc_b).strip().lower()
            if desc in ("lyrics", "unsyncedlyrics", "syncedlyrics") and not uslt_text:
                uslt_text = _decode_id3_text(enc, val_b).strip("\x00 ")

    return uslt_text, sylt_lines


def _parse_sylt_events(enc: int, data: bytes) -> list[dict[str, Any]]:
    lines: list[dict[str, Any]] = []
    pos = 0
    while pos < len(data):
        text_b, tail = _split_id3_null(enc, data[pos:])
        if len(tail) < 4:
            break
        ts_ms = struct.unpack(">I", tail[:4])[0]
        txt = _decode_id3_text(enc, text_b).replace("\r", " ").strip()
        consumed = len(data[pos:]) - len(tail) + 4
        pos += consumed
        if txt:
            lines.append({"t": ts_ms, "d": 3000, "text": txt, "translation": "", "words": []})

    for i in range(len(lines) - 1):
        lines[i]["d"] = max(400, min(lines[i + 1]["t"] - lines[i]["t"], 15_000))
    return lines


def _parse_vorbis_comment_blob(blob: bytes) -> str:
    if len(blob) < 8:
        return ""
    pos = 0
    vendor_len = struct.unpack("<I", blob[pos : pos + 4])[0]
    pos += 4 + vendor_len
    if pos + 4 > len(blob):
        return ""
    count = struct.unpack("<I", blob[pos : pos + 4])[0]
    pos += 4

    fallback = ""
    for _ in range(min(count, 512)):
        if pos + 4 > len(blob):
            break
        item_len = struct.unpack("<I", blob[pos : pos + 4])[0]
        pos += 4
        if item_len <= 0 or pos + item_len > len(blob):
            break
        item = blob[pos : pos + item_len].decode("utf-8", errors="replace")
        pos += item_len
        if "=" in item:
            key, val = item.split("=", 1)
            k_up = key.strip().upper()
            if k_up in ("LYRICS", "SYNCEDLYRICS"):
                return val
            if k_up == "UNSYNCEDLYRICS" and not fallback:
                fallback = val
    return fallback


def _read_flac_lyrics(path: Path) -> str:
    with path.open("rb") as f:
        if f.read(4) != b"fLaC":
            return ""
        total = 4
        while total < _MAX_TAG_READ_BYTES:
            hdr = f.read(4)
            if len(hdr) < 4:
                break
            is_last = bool(hdr[0] & 0x80)
            block_type = hdr[0] & 0x7F
            length = int.from_bytes(hdr[1:4], "big")
            total += 4 + length
            if length > _MAX_TAG_READ_BYTES:
                break
            if block_type == 4:  # VORBIS_COMMENT
                return _parse_vorbis_comment_blob(f.read(length))
            f.seek(length, os.SEEK_CUR)
            if is_last:
                break
    return ""


def _read_ogg_lyrics(path: Path) -> str:
    with path.open("rb") as f:
        chunk = f.read(min(512 * 1024, _MAX_TAG_READ_BYTES))
    for marker in (b"\x03vorbis", b"OpusTags"):
        idx = chunk.find(marker)
        if idx != -1:
            return _parse_vorbis_comment_blob(chunk[idx + len(marker) :])
    return ""


def _read_mp4_lyrics(path: Path) -> str:
    with path.open("rb") as f:
        data = f.read(min(2 * 1024 * 1024, _MAX_TAG_READ_BYTES))
    idx = data.find(b"\xa9lyr")
    if idx == -1 or idx < 4:
        return ""
    box_size = struct.unpack(">I", data[idx - 4 : idx])[0]
    if box_size < 16 or idx - 4 + box_size > len(data):
        return ""
    box = data[idx + 4 : idx - 4 + box_size]
    data_idx = box.find(b"data")
    if data_idx == -1 or data_idx + 12 > len(box):
        return ""
    return box[data_idx + 12 :].decode("utf-8", errors="replace").strip("\x00 ")
