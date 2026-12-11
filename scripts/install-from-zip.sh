#!/usr/bin/env bash
# Installs the Meow-ager.app that sits next to this file. It comes inside Meow-ager.zip
# (made by scripts/install.sh --package) and needs nothing else on the Mac: no Xcode.
#
#   cd ~/Downloads && unzip -oq Meow-ager.zip; bash Meow-ager/install.sh
#
# What it does: checks the app is Meow-ager, quits the copy in /Applications if one is
# running, puts this one in its place and opens it. The app was not checked by Apple
# (it is your own build), so the download mark macOS puts on it is taken off here.
# Otherwise macOS refuses to open it.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Meow-ager"
BUNDLE_ID="studio.sumin.micromanager"
FROM="$HERE/$APP_NAME.app"
# MEOWAGER_APPS and MEOWAGER_NO_OPEN are for trying this script out without touching
# /Applications or opening anything.
TARGET="${MEOWAGER_APPS:-/Applications}/$APP_NAME.app"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[ -d "$FROM" ] || die "there is no $APP_NAME.app next to this script"
found="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$FROM/Contents/Info.plist" 2>/dev/null || echo "")"
[ "$found" = "$BUNDLE_ID" ] || die "the app next to this script is not $APP_NAME ($found)"

if [ -e "$TARGET" ]; then
  existing="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$TARGET/Contents/Info.plist" 2>/dev/null || echo "")"
  [ "$existing" = "$BUNDLE_ID" ] || die "$TARGET is some other app ($existing). Move it away first."
fi

pids="$(pgrep -f "^$TARGET/Contents/MacOS/" || true)"
if [ -n "$pids" ]; then
  echo "Quitting the running $APP_NAME..."
  # shellcheck disable=SC2086
  kill $pids 2>/dev/null || true
  for _ in 1 2 3 4 5 6; do pgrep -f "^$TARGET/Contents/MacOS/" >/dev/null || break; sleep 0.5; done
fi

echo "Installing in $TARGET..."
# macOS can stop Terminal from replacing an app (Privacy & Security > App Management).
rm -rf "$TARGET" 2>/dev/null || die "macOS would not let Terminal replace $TARGET. Drag the old $APP_NAME from Applications to the Trash, then run this line again."
ditto "$FROM" "$TARGET"
xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
codesign --verify --strict "$TARGET" || die "the copy in $TARGET did not come through whole. Unzip again and retry."

if [ -n "${MEOWAGER_NO_OPEN:-}" ]; then
  echo "$APP_NAME is in $TARGET (not opened)."
else
  open "$TARGET"
  echo "$APP_NAME is running from $TARGET."
fi
echo "First time here: he rings. Pick your hours and your banned sites, and say Allow it when he asks to see your tabs."
signed="$(codesign -dv "$TARGET" 2>&1 || true)"
case "$signed" in
  *Signature=adhoc*) echo "This build is signed ad hoc, so macOS asks for those again after each update." ;;
esac
