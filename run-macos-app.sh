#!/bin/bash
set -euo pipefail

projekt="$(cd "$(dirname "$0")" && pwd)"
app="$projekt/build/macos/Taschenrechner.app"
programm="$app/Contents/MacOS/Taschenrechner"

if [[ -x "$programm" ]]; then
    geaendert="$(find "$projekt/src" "$projekt/include" "$projekt/macos" "$projekt/build-macos-app.sh" \
        -newer "$programm" -print -quit)"
    if [[ -z "$geaendert" ]]; then
        exec open "$app"
    fi
fi

"$projekt/build-macos-app.sh"
exec open -n "$app"
