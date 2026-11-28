#!/bin/sh
# Installs or updates the SubtitleHub extension for VLC 3 on macOS and Linux.
# It closes VLC if it is open (VLC reads extensions only at start), installs, and opens VLC again.
# Run in Terminal:
#   curl -fsSL https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.sh | sh
# To install without closing and opening VLC: SUBTITLEHUB_NO_RESTART=1 sh install.sh
set -e
URL="https://raw.githubusercontent.com/obywans/subtitle-hub/main/extensions/vlc/subtitle-hub.lua"
if [ "$(uname -s)" = "Darwin" ]; then
  DIR="$HOME/Library/Application Support/org.videolan.vlc/lua/extensions"
  MENU="VLC > Extensions (menu bar, next to the VLC name)"
  is_running() { pgrep -x VLC >/dev/null 2>&1; }
  close_vlc() {
    osascript -e 'tell application "VLC" to quit' >/dev/null 2>&1 || true
    i=0; while is_running && [ $i -lt 10 ]; do sleep 1; i=$((i + 1)); done
    is_running && pkill -x VLC || true
  }
  open_vlc() { open -a VLC; }
else
  DIR="$HOME/.local/share/vlc/lua/extensions"
  MENU="View > SubtitleHub"
  is_running() { pgrep -x vlc >/dev/null 2>&1; }
  close_vlc() {
    pkill -x vlc >/dev/null 2>&1 || true
    i=0; while is_running && [ $i -lt 10 ]; do sleep 1; i=$((i + 1)); done
  }
  open_vlc() { nohup vlc >/dev/null 2>&1 & }
fi

WAS_RUNNING=""
if is_running; then
  WAS_RUNNING=1
  if [ -z "$SUBTITLEHUB_NO_RESTART" ]; then echo "Closing VLC..."; close_vlc
  else echo "VLC is open. Quit it and open it again to use the new version."; fi
fi

mkdir -p "$DIR"
curl -fsSL "$URL" -o "$DIR/subtitle-hub.lua"
VERSION=$(grep -m1 'local VERSION' "$DIR/subtitle-hub.lua" | sed 's/.*"\(.*\)".*/\1/')
echo "Installed version $VERSION in: $DIR"
command -v curl >/dev/null || echo "curl: NOT FOUND. OpenSubtitles.com needs it."

if [ -n "$WAS_RUNNING" ] && [ -z "$SUBTITLEHUB_NO_RESTART" ]; then
  open_vlc
  echo "VLC is open again. Use the menu: $MENU"
else
  echo "Open VLC and use the menu: $MENU"
fi
echo "The window shows 'SubtitleHub V$VERSION' at the bottom."
