# ws-lyrics for KDE Plasma 6

A modern KDE Plasma 6 widget (`dev.wslyrics.plasma`) that displays real-time synced song lyrics and YouTube subtitles/CC across your Linux media players and web browsers — on both your **Plasma Panel** and **Desktop**.

## Features

- **Universal Linux Player Support (MPRIS2)**
  - **Spotify** (native, Flatpak, web, Spotube, ncspot)
  - **YouTube & YouTube Music** in **Firefox, Brave, Chrome, Chromium, Zen, Edge, Vivaldi**, plus desktop wrappers (**FreeTube, VacuumTube, Pear Desktop / YouTube Music Desktop**)
  - **Namida Music Player**, **VLC**, **Elisa**, **Amberol**, **Strawberry**, **Rhythmbox**, **Audacious**, **MPV (`mpv-mpris`)**, **Cider**, **Harmonoid**, and other MPRIS2 players
- **Smart Mode (Lyrics + YouTube Subtitles/CC)**
  - Automatically shows **synced song lyrics** (LRCLIB, local `.lrc`, or embedded tags) for music & music videos, and **YouTube closed captions/subtitles** for talks, tutorials, podcasts, and non-music videos
  - **1-click toggle** between `Song Lyrics` and `YouTube CC` plus subtitle track language picker and optional **second-line auto-translation**
- **6 Built-in Visual Themes**
  - *Adaptive Plasma Glass*, *Apple / Spotify Stage*, *Ultra-Minimal Floating*, *Dynamic Island Pill*, *Neon Synthwave*, and *Warm Vinyl Retro*
- **Customizable Effects (Toggle Any Combination)**
  - Karaoke Left-to-Right Sweep (word-synced for Enhanced LRC & YouTube captions)
  - Smooth Focus Scale & Depth Blur
  - Frosted Blurred Album / Thumbnail Backdrop
  - Adaptive Ambient Color Glow (from cover art via `Kirigami.ImageColors`)
  - Reactive Beat Pulse & Optional Live CAVA/PipeWire Audio Reactivity
  - Floating Particles, Neon Text Halo, Mini Spectrum Equalizer, and Panel Marquee Scroll
- **Essential Controls**
  - **Single-line**, **Dual-line**, and **Multi-line** display modes
  - **Per-track & Global Timing Offset** (`-0.5s`, `-0.1s`, `+0.1s`, `+0.5s`, reset)
  - **Click any line to seek**, player switcher pill, and manual `.lrc` / `.srt` / `.vtt` file loading

## Installation

```bash
chmod +x install.sh
./install.sh
```

Then right-click your **Desktop** or **Panel** → **Enter Edit Mode** → **Add Widgets** → search **ws-lyrics**.

### KDE Store

This is a separate Plasma Applet product (`dev.wslyrics.plasma`) and can be installed from **Get New Widgets**. To make its upload archive from the repository root, run:

```bash
python3 make-kde-store-packages.py
```

Upload `dist/kde-store/ws-lyrics-widget-1.0.0.plasmoid` as the widget's Store package. The lock-screen wallpaper plugin is a separate product.

> **Browser tip:** Firefox, Brave, and Chrome already work out of the box via YouTube thumbnail IDs and title search fallback. For instant exact URL detection on any YouTube tab or webpage, install the **Plasma Browser Integration** browser extension (the host `plasma-browser-integration-host` is standard on KDE Plasma).
