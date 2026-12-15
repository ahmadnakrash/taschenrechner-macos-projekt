#!/bin/bash
set -euo pipefail

projekt="$(cd "$(dirname "$0")" && pwd)"
ausgabe="${1:-$projekt/build/macos}"
mkdir -p "$ausgabe"
ausgabe="$(cd "$ausgabe" && pwd)"
zwischenordner="$(mktemp -d "$ausgabe/.taschenrechner.XXXXXX")"
trap 'rm -rf "$zwischenordner"' EXIT

app="$zwischenordner/Taschenrechner.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

xcrun clang++ -std=c++20 -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 \
    -Wall -Wextra -Wpedantic -O2 -fobjc-arc -framework Cocoa -I"$projekt/include" \
    "$projekt/macos/main.mm" "$projekt/src/calculator.cpp" "$projekt/src/history.cpp" \
    "$projekt/src/lexer.cpp" "$projekt/src/parser.cpp" -o "$app/Contents/MacOS/Taschenrechner"

xcrun clang++ -std=c++20 -fobjc-arc -framework Cocoa "$projekt/macos/icon.mm" -o "$zwischenordner/symbol"
"$zwischenordner/symbol" "$app/Contents/Resources/Taschenrechner.icns"

cp "$projekt/macos/Info.plist" "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

ziel="$ausgabe/Taschenrechner.app"
if [[ -e "$ziel" || -L "$ziel" ]]; then
    backup="$(mktemp -d "$ausgabe/.taschenrechner-sicherung.XXXXXX")"
    mv "$ziel" "$backup/Taschenrechner.app"
    if ! mv "$app" "$ziel"; then
        mv "$backup/Taschenrechner.app" "$ziel"
        rmdir "$backup"
        exit 1
    fi
    printf 'Vorherige Version: %s\n' "$backup/Taschenrechner.app"
else
    mv "$app" "$ziel"
fi

printf 'Fertige App: %s\n' "$ziel"
