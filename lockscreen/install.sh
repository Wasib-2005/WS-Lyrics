#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PKG_DIR="$SCRIPT_DIR/package"
SRC_DIR="$SCRIPT_DIR/src"
BUILD_DIR="$SCRIPT_DIR/build"
BRIDGE_DIR="$PKG_DIR/contents/ui/bridge"
PLUGIN_ID="dev.wslyrics.lockscreen"
OLD_PLUGIN_ID="dev.lyricpulse.lockscreen"
LOCK_RC="${XDG_CONFIG_HOME:-$HOME/.config}/kscreenlockerrc"
BACKUP_RC="${LOCK_RC}.wslyrics.bak"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
STUDIO_SHARE="$DATA_DIR/ws-lyrics-studio"
STUDIO_VENV="$STUDIO_SHARE/venv"
STUDIO_PYTHON="$STUDIO_VENV/bin/python"
STUDIO_BIN="$HOME/.local/bin/ws-lyrics-studio"
STUDIO_DESKTOP="$DATA_DIR/applications/dev.wslyrics.studio.desktop"
ICON_ROOT="$DATA_DIR/icons/hicolor"

if [[ "${1:-}" == "--uninstall" ]]; then
    echo "Restoring KDE Lock Screen to org.kde.image..."
    kwriteconfig6 --file "$LOCK_RC" --group "Greeter" --key "WallpaperPlugin" "org.kde.image"
    kwriteconfig6 --file "$LOCK_RC" --group "Greeter" --group "LnF" --group "General" --key "alwaysShowClock" "true"
    for pid in "$PLUGIN_ID" "$OLD_PLUGIN_ID"; do
        if kpackagetool6 --type Plasma/Wallpaper --show "$pid" >/dev/null 2>&1; then
            kpackagetool6 --type Plasma/Wallpaper --remove "$pid"
            echo "Removed $pid."
        fi
    done
    rm -f "$STUDIO_BIN" "$STUDIO_DESKTOP"
    rm -rf "$STUDIO_SHARE"
    rm -f "$HOME/.local/bin/lyricpulse-lockstudio" "$DATA_DIR/applications/dev.lyricpulse.lockstudio.desktop" "$ICON_ROOT/scalable/apps/dev.lyricpulse.lockstudio.svg"
    rm -rf "$DATA_DIR/lyricpulse-lockstudio"
    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$DATA_DIR/applications" >/dev/null 2>&1 || true
    fi
    if command -v kbuildsycoca6 >/dev/null 2>&1; then
        kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
    fi
    echo "Lock screen restored to KDE default."
    exit 0
fi

echo "Building ws-lyrics Lock Screen C++ Qt6 bridge..."
MOC_BIN="$(command -v moc-qt6 || echo /usr/lib64/qt6/libexec/moc)"
if [[ ! -x "$MOC_BIN" ]]; then
    echo "ERROR: Qt6 moc not found (install qt6-qtbase-devel)." >&2
    exit 1
fi

echo "Preparing ws-lyrics Studio's private Python environment..."
if ! python3 -m venv "$STUDIO_VENV"; then
    echo "ERROR: Could not create Studio's Python environment. Install Python 3 with venv support." >&2
    exit 1
fi
if ! "$STUDIO_PYTHON" -m pip install --disable-pip-version-check 'PySide6>=6.6,<7'; then
    echo "ERROR: Could not install PySide6 for ws-lyrics Studio. Check your internet connection and retry." >&2
    exit 1
fi

mkdir -p "$BUILD_DIR" "$BRIDGE_DIR"
rm -f "$BRIDGE_DIR/liblyricpulselock.so"
"$MOC_BIN" "$SRC_DIR/lockbridge.h" -o "$BUILD_DIR/moc_lockbridge.cpp"
"$MOC_BIN" "$SRC_DIR/lockbridge.cpp" -o "$BUILD_DIR/lockbridge.moc"

QT_FLAGS="$(pkg-config --cflags --libs Qt6Core Qt6Gui Qt6Qml Qt6Network)"
g++ -std=c++17 -O2 -Wall -Wextra -shared -fPIC \
    "$SRC_DIR/lockbridge.cpp" \
    "$BUILD_DIR/moc_lockbridge.cpp" \
    -I"$SRC_DIR" \
    -I"$BUILD_DIR" \
    $QT_FLAGS \
    -o "$BRIDGE_DIR/libwslyricslock.so"

# Bundle lightweight backend scripts cleanly (removing any legacy daemon filename)
if [[ -d "$ROOT_DIR/widget/package/contents/backend" ]]; then
    mkdir -p "$PKG_DIR/contents/backend"
    rm -f "$PKG_DIR/contents/backend/lyricpulse_daemon.py"
    cp "$ROOT_DIR/widget/package/contents/backend/"*.py "$PKG_DIR/contents/backend/"
    chmod +x "$PKG_DIR/contents/backend/launch_daemon.py" "$PKG_DIR/contents/backend/ws_lyrics_daemon.py"
fi

# Remove legacy lockscreen plugin & studio launcher if present
if kpackagetool6 --type Plasma/Wallpaper --show "$OLD_PLUGIN_ID" >/dev/null 2>&1; then
    kpackagetool6 --type Plasma/Wallpaper --remove "$OLD_PLUGIN_ID" >/dev/null 2>&1 || true
fi
rm -f "$HOME/.local/bin/lyricpulse-lockstudio" "$DATA_DIR/applications/dev.lyricpulse.lockstudio.desktop" "$ICON_ROOT/scalable/apps/dev.lyricpulse.lockstudio.svg"
rm -rf "$DATA_DIR/lyricpulse-lockstudio"

echo "Installing ws-lyrics Lock Screen plugin ($PLUGIN_ID)..."
if kpackagetool6 --type Plasma/Wallpaper --show "$PLUGIN_ID" >/dev/null 2>&1; then
    kpackagetool6 --type Plasma/Wallpaper --upgrade "$PKG_DIR"
    echo "Upgraded existing $PLUGIN_ID installation."
else
    kpackagetool6 --type Plasma/Wallpaper --install "$PKG_DIR"
    echo "Installed $PLUGIN_ID cleanly."
fi

# Backup original kscreenlockerrc before migrating/enabling lockscreen plugin
if [[ -f "$LOCK_RC" && ! -f "$BACKUP_RC" ]]; then
    cp "$LOCK_RC" "$BACKUP_RC"
    echo "Backed up existing kscreenlockerrc to $BACKUP_RC"
fi

# Migrate legacy [Greeter][Wallpaper][dev.lyricpulse.lockscreen][General] keys -> dev.wslyrics.lockscreen
python3 - "$LOCK_RC" "$OLD_PLUGIN_ID" "$PLUGIN_ID" <<'PYEOF'
import sys
from pathlib import Path

rc = Path(sys.argv[1])
old_id, new_id = sys.argv[2], sys.argv[3]
if not rc.is_file():
    raise SystemExit(0)
raw = rc.read_text(encoding="utf-8", errors="replace")
old_hdr = f"[Greeter][Wallpaper][{old_id}][General]"
new_hdr = f"[Greeter][Wallpaper][{new_id}][General]"
if old_hdr in raw and new_hdr not in raw:
    rc.write_text(raw.replace(old_hdr, new_hdr), encoding="utf-8")
PYEOF

# Pick user's current lockscreen or desktop wallpaper as initial Image if absent
INIT_WP="$(kreadconfig6 --file "$LOCK_RC" --group "Greeter" --group "Wallpaper" --group "$PLUGIN_ID" --group "General" --key "Image" 2>/dev/null || true)"
if [[ -z "$INIT_WP" ]]; then
    INIT_WP="$(kreadconfig6 --file "$LOCK_RC" --group "Greeter" --group "Wallpaper" --group "org.kde.image" --group "General" --key "Image" 2>/dev/null || true)"
fi
if [[ -z "$INIT_WP" ]]; then
    INIT_WP="$(python3 -c '
from pathlib import Path
rc = Path.home() / ".config/plasma-org.kde.plasma.desktop-appletsrc"
if rc.is_file():
    for line in rc.read_text(errors="replace").splitlines():
        if line.startswith("Image="):
            print(line.split("=", 1)[1].strip())
            break
' 2>/dev/null || true)"
fi
CHECK_WP="$(python3 -c '
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse
raw = sys.argv[1].strip()
p = Path(unquote(urlparse(raw).path)) if raw.startswith("file://") else Path(raw)
print(raw if (raw and p.exists()) else "/usr/share/wallpapers/Fedora/")
' "$INIT_WP")"

kwriteconfig6 --file "$LOCK_RC" --group "Greeter" --key "WallpaperPlugin" "$PLUGIN_ID"
kwriteconfig6 --file "$LOCK_RC" --group "Greeter" --group "Wallpaper" --group "$PLUGIN_ID" --group "General" --key "Image" "$CHECK_WP"
kwriteconfig6 --file "$LOCK_RC" --group "Greeter" --group "LnF" --group "General" --key "alwaysShowClock" "false"

echo "Installing ws-lyrics Studio desktop app..."
APP_SRC="$SCRIPT_DIR/app"
mkdir -p "$STUDIO_SHARE" "$(dirname "$STUDIO_BIN")" "$(dirname "$STUDIO_DESKTOP")"
cp "$APP_SRC/ws_lyrics_app.py" "$APP_SRC/StudioWindow.qml" "$APP_SRC/ws-lyrics.png" "$STUDIO_SHARE/"
chmod +x "$STUDIO_SHARE/ws_lyrics_app.py"

"$STUDIO_PYTHON" - "$PKG_DIR/contents/icons/ws-lyrics.png" "$ICON_ROOT" <<'PYEOF'
import sys
from pathlib import Path
from PySide6.QtCore import Qt
from PySide6.QtGui import QImage

src = QImage(sys.argv[1])
root = Path(sys.argv[2])
for sz in (64, 128, 256, 512):
    out_dir = root / f"{sz}x{sz}" / "apps"
    out_dir.mkdir(parents=True, exist_ok=True)
    src.scaled(sz, sz, Qt.IgnoreAspectRatio, Qt.SmoothTransformation).save(str(out_dir / "ws-lyrics.png"))
PYEOF

cat > "$STUDIO_BIN" <<EOF
#!/usr/bin/env bash
exec "$STUDIO_PYTHON" "$STUDIO_SHARE/ws_lyrics_app.py" "\$@"
EOF
chmod +x "$STUDIO_BIN"

sed "s|^Exec=.*|Exec=$STUDIO_BIN|" "$APP_SRC/dev.wslyrics.studio.desktop" > "$STUDIO_DESKTOP"

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$(dirname "$STUDIO_DESKTOP")" >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t "$ICON_ROOT" >/dev/null 2>&1 || true
fi
if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
fi
rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/kscreenlocker_greet/qmlcache" "${XDG_CACHE_HOME:-$HOME/.cache}/systemsettings/qmlcache" 2>/dev/null || true

echo "Done! Press Win+L (or Super+L) to lock your screen and see Wallpaper + Clock + Lyrics + Visualizer."
echo "Open 'ws-lyrics Studio' from your Application Menu (or run: $STUDIO_BIN) to customize styles, effects & preview live."
echo "Preview safely without locking via: /usr/libexec/kscreenlocker_greet --testing"
echo "Revert to stock KDE lock screen anytime with: $SCRIPT_DIR/install.sh --uninstall"
