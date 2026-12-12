#!/usr/bin/env bash
# Makes the Meow-ager download for other people's Macs: dist/Meow-ager-<version>.dmg, a
# disk image with the app and a shortcut to Applications to drag it onto.
#
#   ./scripts/release.sh            build, sign, send to Apple's check, make the disk image
#   ./scripts/release.sh --draft    the same, then put it on a draft GitHub release, which
#                                   nobody sees until you press Publish on GitHub
#
# The version is CFBundleShortVersionString in notch-pet/NotchBuddy/project.yml.
#
# How it is signed decides what people see the first time they open it:
#
#   With a "Developer ID Application" certificate (Xcode > Settings > Accounts > Manage
#   Certificates, on a paid Apple Developer account) and notarization saved once as the
#   keychain profile "meowager-notary":
#       xcrun notarytool store-credentials meowager-notary --apple-id <you> --team-id <team>
#   the app and the disk image are signed, checked by Apple (notarized) and stapled. It
#   opens on any Mac with no warning.
#
#   Without them it is signed the way install.sh signs (the "Meow-ager Local" certificate,
#   or ad hoc). It runs, but the first time macOS says it cannot check it for malware, and
#   people click Open Anyway in System Settings > Privacy & Security, once.
#
# Either way the app runs with the hardened runtime and the entitlements in
# Resources/Coucou.entitlements (sending Apple Events to the browsers and Finder, and the
# microphone), as Apple's check requires, so a build tried here behaves as the real one.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Meow-ager"
BUNDLE_ID="studio.sumin.micromanager"
PROJECT="$ROOT/notch-pet/NotchBuddy"
ENTITLEMENTS="$PROJECT/Resources/Coucou.entitlements"
DERIVED="$ROOT/notch-pet/.build/Release"
BUILT="$DERIVED/Build/Products/Release/MicroManager.app"
DIST="$ROOT/dist"
NOTARY_PROFILE="meowager-notary"
REPO="Sumin-Studio/micro-manager"
LOCAL_KEYCHAIN="$HOME/Library/Application Support/Meow-ager/signing.keychain-db"
LOCAL_PASS="$HOME/Library/Application Support/Meow-ager/signing.pass"
LOCAL_CERT="Meow-ager Local"

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

DRAFT=""
case "${1:-}" in
  "") ;;
  --draft) DRAFT=1 ;;
  -h|--help) sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) die "unknown option '$1' (try --help)" ;;
esac

VERSION="$(sed -n 's/^ *CFBundleShortVersionString: *"\(.*\)"/\1/p' "$PROJECT/project.yml" | head -1)"
[ -n "$VERSION" ] || die "no CFBundleShortVersionString in $PROJECT/project.yml"
TAG="v$VERSION"
WORK="$DIST/release-$VERSION"
APP="$WORK/$APP_NAME.app"
DMG="$DIST/$APP_NAME-$VERSION.dmg"

if [ -n "$DRAFT" ]; then
  command -v gh >/dev/null || die "gh is not installed (brew install gh)"
  if ! git -C "$ROOT" diff --quiet || ! git -C "$ROOT" diff --cached --quiet; then
    die "commit your changes first: the release has to match a commit"
  fi
  git -C "$ROOT" ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null 2>&1 \
    && die "$TAG is already on GitHub: raise CFBundleShortVersionString in project.yml"
fi

# ── Who signs ────────────────────────────────────────────────────────────────
DEVELOPER_ID="$(security find-identity -v -p codesigning 2>/dev/null \
  | sed -n 's/.*"\(Developer ID Application[^"]*\)".*/\1/p' | head -1 || true)"
NOTARIZE=""
if [ -n "$DEVELOPER_ID" ]; then
  if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    NOTARIZE=1
  else
    say "Found $DEVELOPER_ID, but no notarization profile \"$NOTARY_PROFILE\"."
    say "Without it the download is signed but not checked by Apple, and macOS still warns."
  fi
fi

sign() {
  local target="$1"; shift
  if [ -n "$DEVELOPER_ID" ]; then
    codesign --force --timestamp --sign "$DEVELOPER_ID" "$@" "$target"
  elif [ -f "$LOCAL_KEYCHAIN" ] && [ -f "$LOCAL_PASS" ]; then
    security unlock-keychain -p "$(cat "$LOCAL_PASS")" "$LOCAL_KEYCHAIN"
    codesign --force --timestamp=none --sign "$LOCAL_CERT" --keychain "$LOCAL_KEYCHAIN" "$@" "$target"
  else
    codesign --force --timestamp=none --sign - "$@" "$target"
  fi
}

notarize() {
  say "Sending $(basename "$1") to Apple's check. This usually takes a few minutes..."
  xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait \
    || die "Apple did not accept it: xcrun notarytool log <id> --keychain-profile $NOTARY_PROFILE"
}

# ── Build ────────────────────────────────────────────────────────────────────
command -v xcodebuild >/dev/null || die "Xcode is not installed"
command -v xcodegen >/dev/null || die "XcodeGen is not installed: brew install xcodegen"
say "Building $APP_NAME $VERSION for Apple silicon and Intel..."
( cd "$PROJECT" && xcodegen --quiet )
xcodebuild -project "$PROJECT/NotchBuddy.xcodeproj" -scheme NotchBuddy -configuration Release \
  -derivedDataPath "$DERIVED" -quiet ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= DEVELOPMENT_TEAM= \
  build
[ -d "$BUILT" ] || die "the build did not leave an app at $BUILT"
archs="$(lipo -archs "$BUILT/Contents/MacOS/MicroManager")"
case "$archs" in *arm64*x86_64*|*x86_64*arm64*) ;; *) die "the app is only for $archs" ;; esac

rm -rf "$WORK" && mkdir -p "$WORK"
ditto --norsrc "$BUILT" "$APP"

# ── Sign the app ─────────────────────────────────────────────────────────────
sign "$APP" --options runtime --entitlements "$ENTITLEMENTS" --identifier "$BUNDLE_ID"
codesign --verify --deep --strict "$APP" || die "the app's signature does not check out"
say "Signed with: ${DEVELOPER_ID:-$( [ -f "$LOCAL_KEYCHAIN" ] && echo "$LOCAL_CERT" || echo "ad hoc")}"

if [ -n "$NOTARIZE" ]; then
  ditto -c -k --norsrc --keepParent "$APP" "$WORK/$APP_NAME.zip"
  notarize "$WORK/$APP_NAME.zip"
  xcrun stapler staple "$APP"
  rm -f "$WORK/$APP_NAME.zip"
fi

# ── The disk image ───────────────────────────────────────────────────────────
STAGE="$WORK/stage"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
if [ -n "$DEVELOPER_ID" ]; then
  sign "$DMG"
fi
if [ -n "$NOTARIZE" ]; then
  notarize "$DMG"
  xcrun stapler staple "$DMG"
  spctl -a -vv -t open --context context:primary-signature "$DMG" || die "macOS would still warn about the disk image"
  spctl -a -vv "$APP" || die "macOS would still warn about the app"
fi
rm -rf "$STAGE"
say "Wrote $DMG"

if [ -n "$NOTARIZE" ]; then
  CHECKED="Signed and checked by Apple: it opens with no warning."
  OPEN_STEP="3. Open Meow-ager from Applications."
else
  CHECKED="It is not checked by Apple, so macOS stops it the first time."
  OPEN_STEP="3. Open Meow-ager from Applications. macOS says it cannot check it: click Done. Then open System Settings > Privacy & Security, scroll down to the line about Meow-ager, click Open Anyway and confirm. You only do this once."
fi

# ── Draft release ────────────────────────────────────────────────────────────
if [ -n "$DRAFT" ]; then
  NOTES="$WORK/notes.md"
  cat > "$NOTES" <<EOF
A cat in a suit who lives on your desk and keeps you off the sites you banned, for the hours you said you are working.

For macOS 15 or later, Apple silicon and Intel. $CHECKED

## Install

1. Download $APP_NAME-$VERSION.dmg below and open it.
2. Drag $APP_NAME onto Applications.
$OPEN_STEP

He rings the first time: pick your hours and your banned sites. To close tabs he has to see your browser, so say Allow it when he asks, and allow him in the macOS prompts that follow (your browser, and Accessibility).

Tidying the Desktop uses your own Claude Code (claude.com/code), signed in with your own account. Everything else works without it.
EOF
  gh release create "$TAG" "$DMG" --repo "$REPO" --draft --target "$(git -C "$ROOT" rev-parse HEAD)" \
    --title "$APP_NAME $VERSION" --notes-file "$NOTES"
  say "Made a draft release $TAG. Nobody sees it until you press Publish on GitHub."
fi
