#!/bin/sh
# Compila fuori da Google Drive (la cartella di build non deve sincronizzarsi) e assembla l'app.
# Uso: ./build.sh [cartella di destinazione, predefinita ~/Applications]
set -eu
cd "$(dirname "$0")"

scratch="$HOME/Library/Caches/pdf-editor-build"
swift build -c release --scratch-path "$scratch"
bin="$(swift build -c release --scratch-path "$scratch" --show-bin-path)"

app="${1:-$HOME/Applications}/PDF Editor.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin/PDFEditor" "$app/Contents/MacOS/PDFEditor"
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "$app"
