#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

Scripts/build.sh
codesign --verify --strict build/MacTool.app

DEST=/Applications/MacTool.app
STAGED=/Applications/.MacTool.app.new
rm -rf "$STAGED"
ditto build/MacTool.app "$STAGED"

pkill -x MacTool || true
for _ in {1..50}; do
    pgrep -x MacTool >/dev/null || break
    sleep 0.1
done

rm -rf "$DEST"
mv "$STAGED" "$DEST"
rm -rf build/MacTool.app
open "$DEST"
echo "Installed $DEST"
