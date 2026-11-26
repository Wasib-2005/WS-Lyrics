#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$SCRIPT_DIR/package"
APP_ID="dev.wslyrics.plasma"
OLD_APP_ID="dev.lyricpulse.plasma"

echo "Installing ws-lyrics Plasma 6 widget ($APP_ID)..."

# Install multi-resolution transparent PNG icons into user icon theme
ICON_SRC="$PKG_DIR/contents/icons/ws-lyrics.png"
ICON_ROOT="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor"
rm -f "$ICON_ROOT/scalable/apps/lyricpulse.svg"
python3 - "$ICON_SRC" "$ICON_ROOT" <<'PYEOF'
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

# Remove legacy package ID if present
if kpackagetool6 --type Plasma/Applet --show "$OLD_APP_ID" >/dev/null 2>&1; then
    kpackagetool6 --type Plasma/Applet --remove "$OLD_APP_ID" >/dev/null 2>&1 || true
fi

if kpackagetool6 --type Plasma/Applet --show "$APP_ID" >/dev/null 2>&1; then
    kpackagetool6 --type Plasma/Applet --upgrade "$PKG_DIR"
    echo "Upgraded existing $APP_ID installation."
else
    kpackagetool6 --type Plasma/Applet --install "$PKG_DIR"
    echo "Installed $APP_ID cleanly."
fi

# Migrate any existing Plasma widget instances and track preferences to ws-lyrics
APPLETS_RC="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
if [[ -f "$APPLETS_RC" ]] && grep -q "plugin=$OLD_APP_ID" "$APPLETS_RC" 2>/dev/null; then
    cp "$APPLETS_RC" "${APPLETS_RC}.wslyrics.bak"
    sed -i "s/^plugin=$OLD_APP_ID$/plugin=$APP_ID/" "$APPLETS_RC"
    echo "Migrated existing desktop/panel widget instances from $OLD_APP_ID to $APP_ID."
fi

OLD_PREFS="${XDG_CONFIG_HOME:-$HOME/.config}/lyricpulse/track_prefs.json"
NEW_PREFS="${XDG_CONFIG_HOME:-$HOME/.config}/ws-lyrics/track_prefs.json"
if [[ -f "$OLD_PREFS" && ! -f "$NEW_PREFS" ]]; then
    mkdir -p "$(dirname "$NEW_PREFS")"
    cp "$OLD_PREFS" "$NEW_PREFS"
fi

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t "$ICON_ROOT" >/dev/null 2>&1 || true
fi
if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
fi
rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/plasmashell/qmlcache" 2>/dev/null || true

# Stop any running old backend daemon so widgets auto-spawn the upgraded daemon
for meta in "${XDG_CACHE_HOME:-$HOME/.cache}/lyricpulse/daemon.json" "${XDG_CACHE_HOME:-$HOME/.cache}/ws-lyrics/daemon.json"; do
    if [[ -f "$meta" ]]; then
        OLD_PID="$(python3 -c "import json; print(json.load(open('$meta')).get('pid', ''))" 2>/dev/null || true)"
        if [[ -n "$OLD_PID" ]] && kill -0 "$OLD_PID" 2>/dev/null; then
            kill "$OLD_PID" 2>/dev/null || true
        fi
    fi
done

echo "Done! Add 'ws-lyrics' to your Panel or Desktop via Edit Mode -> Add Widgets."
