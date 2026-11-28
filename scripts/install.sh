#!/bin/sh
# Installs the Subtitle Hub extension for VLC 3 on macOS and Linux.
# Run in Terminal:
#   curl -fsSL https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.sh | sh
set -e
URL="https://raw.githubusercontent.com/obywans/subtitle-hub/main/extensions/vlc/subtitle-hub.lua"
if [ "$(uname -s)" = "Darwin" ]; then
  DIR="$HOME/Library/Application Support/org.videolan.vlc/lua/extensions"
  MENU="VLC > Extensions (menu bar, next to the VLC name)"
else
  DIR="$HOME/.local/share/vlc/lua/extensions"
  MENU="View > Subtitle Hub"
fi
mkdir -p "$DIR"
curl -fsSL "$URL" -o "$DIR/subtitle-hub.lua"
VERSION=$(grep -m1 'local VERSION' "$DIR/subtitle-hub.lua" | sed 's/.*"\(.*\)".*/\1/')
echo "Installed version $VERSION in: $DIR"
command -v curl >/dev/null || echo "curl: NOT FOUND. The extension needs it."
echo "Quit VLC completely (Cmd+Q), open it again, then use the menu: $MENU"
echo "The window shows 'Subtitle Hub v$VERSION' at the bottom."
