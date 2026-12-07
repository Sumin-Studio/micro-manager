#!/bin/bash
# Builds Octopus.app next to this script.
# Run it:   ./build-app.sh
# Open it:  open Octopus.app
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Octopus"

APP="Octopus.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/Octopus"
cp Info.plist "$APP/Contents/Info.plist"

# Sign it so macOS can remember permissions for it later.
# "-" is a local signature. Set CODESIGN_IDENTITY to use a real one.
codesign --force --sign "${CODESIGN_IDENTITY:--}" "$APP"

echo "Built $(pwd)/$APP"
