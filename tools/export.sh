#!/bin/bash
# Export release builds. Needs Godot's official export templates (Editor > Manage Export Templates).
#   tools/export.sh web       # build/web/index.html  (serve it over HTTP, e.g. `python3 -m http.server -d build/web`)
#   tools/export.sh macos     # build/PixelXO-macos.zip
#   tools/export.sh windows   # build/windows/PixelXO.exe
#   tools/export.sh linux     # build/linux/PixelXO.x86_64
#   tools/export.sh all
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
[ -x "$GODOT" ] || GODOT="$(command -v godot)"
VERSION="$("$GODOT" --version | sed 's/\.official.*//')"
TPL="$HOME/Library/Application Support/Godot/export_templates/$VERSION"
if [ ! -d "$TPL" ] && [ ! -d "$HOME/.local/share/godot/export_templates/$VERSION" ]; then
  echo "Export templates for Godot $VERSION are not installed."
  echo "Install them from the editor: Editor > Manage Export Templates > Download and Install."
  exit 2
fi
mkdir -p build/web build/windows build/linux
run() { echo "== $1"; "$GODOT" --headless --path . --export-release "$1" "$2" 2>&1 | tail -5; }
case "$1" in
  web) run "Web" build/web/index.html ;;
  macos) run "macOS" build/PixelXO-macos.zip ;;
  windows) run "Windows Desktop" build/windows/PixelXO.exe ;;
  linux) run "Linux" build/linux/PixelXO.x86_64 ;;
  all) run "Web" build/web/index.html; run "macOS" build/PixelXO-macos.zip; run "Windows Desktop" build/windows/PixelXO.exe; run "Linux" build/linux/PixelXO.x86_64 ;;
  *) echo "usage: $0 web|macos|windows|linux|all"; exit 1 ;;
esac
