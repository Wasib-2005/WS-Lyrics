# ws-lyrics Lock Screen (`Win+L`)

A native KDE Plasma 6 Lock Screen wallpaper plugin (`dev.wslyrics.lockscreen` for `kscreenlocker`, triggered via `Win+L` / `Super+L` — **does not modify SDDM login screen**) featuring four layered sections:

1. **Wallpaper**: Custom wallpaper image (or Plasma wallpaper directory), positioning, optional background blur, contrast dimming, and soft playing cover-art ambient blend.
2. **Clock**: Custom multi-line & token-sized clock (`hh[84]:mm[84] am/pm[24]\ndddd[22], MMMM dd[22]`) with adaptive coloring matching the wallpaper and optional crisp 1–4 px text outline.
3. **Lyrics Section**: Real-time synced lyrics in **4 layouts** (*Multi-Line Scroll*, *Spotlight*, *Single Line*, *Editorial Quote*) with configurable **effects** (*Karaoke Word Sweep*, *Smooth Crossfade*, *Top/Bottom Edge Fade*, *Zoom Focus*, *Inactive Line Depth Blur*, *Bass Beat Pulse*, *Neon Halo*, *Text Outline*). Automatically collapses completely when nothing is playing or when a track has no lyrics.
4. **Audio Visualizer**: Smooth 60 FPS PipeWire/PulseAudio spectrum visualizer (`cava`) with **6 selectable effects**: *Symmetrical Mirror*, *Harmonic Wave*, *Classic Spectrum*, *Rising Peaks*, *Silk Ribbon*, and *Sonic Halo Orb*, plus sensitivity, density, glow, mirror reflection, and wildcard app/audio ignore controls.

## ws-lyrics Studio (Control App)

Launch **ws-lyrics Studio** from your KDE Application Menu or terminal (`~/.local/bin/ws-lyrics-studio`) to customize every wallpaper, clock, lyric layout/effect, text outline, app filter, and visualizer style with a scaled live 1080p preview (including **Demo**, **Live Player**, and **No Lyrics / Idle** preview modes) plus one-click presets and safe `Win+L` previewing.

The source installer creates a private Python environment for Studio and installs PySide6 into it, so Studio does not rely on PySide6 being installed for your system Python. The first install needs an internet connection to download PySide6 from PyPI.

## Install

```bash
chmod +x install.sh
./install.sh
```

### KDE Store

The lock screen is a separate Plasma Wallpaper package (`dev.wslyrics.lockscreen`), not the widget. From the repository root, create its upload archive alongside the widget archive:

```bash
python3 make-kde-store-packages.py
```

Upload `dist/kde-store/ws-lyrics-lockscreen-1.0.1.zip` as its own Plasma wallpaper add-on product. This package currently includes an x86_64 Qt 6 bridge library; the Store archive is therefore not portable to other CPU architectures. The KDE Store package does not install ws-lyrics Studio; the source installer below does.

Lock immediately with **Win+L** (`Super+L`) or preview safely without locking:

```bash
/usr/libexec/kscreenlocker_greet --testing
```

Configure anytime in **ws-lyrics Studio** or **System Settings → Screen Locking → Configure Appearance**.

## Uninstall / Restore KDE Default

```bash
./install.sh --uninstall
```
