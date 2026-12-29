#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/MacTool"

if [[ ! -f Resources/AppIcon.icns ]]; then
    mkdir -p build/icon
    swiftc -O Scripts/icon/main.swift Sources/MacTool/Glyph.swift -o build/icon/make-icon
    build/icon/make-icon build/icon/AppIcon.iconset
    iconutil -c icns build/icon/AppIcon.iconset -o Resources/AppIcon.icns
fi

APP=build/MacTool.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MacTool"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning \
    | grep -v REVOKED | awk '$1 ~ /^[0-9]+\)$/ { print $2; exit }' || true)}"
if [[ -z "$IDENTITY" ]]; then
    echo "warning: no signing identity, using ad hoc; Accessibility must be re-granted after each rebuild" >&2
    IDENTITY="-"
fi
codesign --force --sign "$IDENTITY" "$APP"
echo "Built $APP"
