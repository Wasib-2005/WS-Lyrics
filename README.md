# ws-lyrics for KDE Plasma 6

ws-lyrics is maintained in one repository and published as separate KDE Store products:

| Product | KDE package type | Store destination |
| --- | --- | --- |
| [Desktop & Panel Widget](widget/) | Plasma Applet (`dev.wslyrics.plasma`) | Plasma Add-ons → Widgets; installable from **Get New Widgets** |
| [Lock Screen](lockscreen/) | Plasma Wallpaper (`dev.wslyrics.lockscreen`) | A separate Plasma wallpaper add-on |

The products have separate package metadata and upload archives. Installing or updating one does not install or update the other. The widget shows synced lyrics and YouTube captions on the desktop or panel. The lock-screen wallpaper plugin adds lyrics, a clock, and an audio visualizer to the Plasma lock screen.

## Build KDE Store upload archives

From the repository root, run:

```bash
python3 make-kde-store-packages.py
```

The script creates:

- `dist/kde-store/ws-lyrics-widget-1.0.0.plasmoid`
- `dist/kde-store/ws-lyrics-lockscreen-1.0.1.zip`

Upload each archive to its own KDE Store product page. Keep both products in this repository, but create and maintain two separate Store entries. The widget package is a Plasma 6 applet. The lock-screen package includes a compiled Qt 6 bridge library for x86_64 Linux, so its upload is currently architecture-specific.

## Install from source

```bash
cd widget && ./install.sh
cd ../lockscreen && ./install.sh
```

The lock-screen install script also installs **ws-lyrics Studio**. Studio is not a standalone KDE Store Software package; it is currently distributed with the lock-screen source installer.

See the [changelog](CHANGELOG.md) for release notes.

## License

ws-lyrics is licensed under the GNU General Public License, version 3 or (at your option) any later version. See [LICENSE](LICENSE).
