#!/usr/bin/env bash
# Builds Meow-ager the way it runs every day and installs it as the one copy on this Mac.
#
#   ./scripts/install.sh              build, sign, install in /Applications, open it
#   ./scripts/install.sh --package    build and sign only: writes dist/Meow-ager.zip,
#                                     to install on another Mac with no Xcode on it
#   ./scripts/install.sh --make-cert  make the signing certificate described below (once)
#
# Why not just run the Debug build: macOS gives its permissions (Accessibility, your
# browser, the microphone) to one app signed one way. An unsigned build looks like a new
# app after every build, so everything you allowed is asked again. This script signs
# every build the same way, in this order:
#
#   1. MEOWAGER_SIGN="Name of an identity"  if you set it
#   2. "Meow-ager Local"                    a certificate made by --make-cert. It is
#                                           self-signed, lives in a keychain file of its
#                                           own under Application Support/Meow-ager, and
#                                           never touches your login keychain.
#   3. "Apple Development: ..."             if Xcode has one for you
#   4. ad hoc                               works, but macOS forgets what you allowed
#                                           each time you install a new build
#
# To install on a second Mac and keep its permissions across updates, package on the
# Mac that has the certificate: the signature travels in the zip.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Meow-ager"
BUNDLE_ID="studio.sumin.micromanager"
PROJECT="$ROOT/notch-pet/NotchBuddy"
DERIVED="$ROOT/notch-pet/.build/Install"
BUILT="$DERIVED/Build/Products/Release/MicroManager.app"
DIST="$ROOT/dist"
SIGN_HOME="$HOME/Library/Application Support/Meow-ager"
KEYCHAIN="$SIGN_HOME/signing.keychain-db"
KEYCHAIN_PASS_FILE="$SIGN_HOME/signing.pass"
CERT_NAME="Meow-ager Local"

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

MODE="install"
case "${1:-}" in
  "") ;;
  --package) MODE="package" ;;
  --make-cert) MODE="cert" ;;
  -h|--help) sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) die "unknown option '$1' (try --help)" ;;
esac

# ── The signing certificate ──────────────────────────────────────────────────
make_cert() {
  if [ -f "$KEYCHAIN" ]; then
    say "There is already a certificate at $KEYCHAIN. Nothing to do."
    return
  fi
  mkdir -p "$SIGN_HOME"
  chmod 700 "$SIGN_HOME"
  local work pass
  work="$(mktemp -d)"
  pass="$(/usr/bin/openssl rand -hex 16)"
  cat > "$work/cert.cnf" <<EOF
[ req ]
distinguished_name = dn
x509_extensions = ext
prompt = no
[ dn ]
CN = $CERT_NAME
[ ext ]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -keyout "$work/key.pem" -out "$work/cert.pem" \
    -days 3650 -config "$work/cert.cnf" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -out "$work/id.p12" \
    -passout "pass:$pass" -name "$CERT_NAME" 2>/dev/null
  security create-keychain -p "$pass" "$KEYCHAIN"
  security set-keychain-settings "$KEYCHAIN"   # no auto-lock
  security unlock-keychain -p "$pass" "$KEYCHAIN"
  security import "$work/id.p12" -k "$KEYCHAIN" -P "$pass" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$pass" "$KEYCHAIN" >/dev/null 2>&1 || true
  ( umask 077; printf '%s' "$pass" > "$KEYCHAIN_PASS_FILE" )
  rm -rf "$work"
  say "Made \"$CERT_NAME\" in $KEYCHAIN."
  say "Every build from this Mac is now signed with it. Keep that folder: a new certificate"
  say "means allowing Meow-ager in System Settings once more."
}

# Prints the identity to sign with. Sets SIGN_KEYCHAIN when it lives in our own keychain.
SIGN_KEYCHAIN=""
pick_identity() {
  if [ -n "${MEOWAGER_SIGN:-}" ]; then printf '%s' "$MEOWAGER_SIGN"; return; fi
  if [ -f "$KEYCHAIN" ] && [ -f "$KEYCHAIN_PASS_FILE" ]; then
    security unlock-keychain -p "$(cat "$KEYCHAIN_PASS_FILE")" "$KEYCHAIN" 2>/dev/null || true
    SIGN_KEYCHAIN="$KEYCHAIN"
    printf '%s' "$CERT_NAME"
    return
  fi
  local dev
  dev="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development[^"]*\)".*/\1/p' | head -1)"
  if [ -n "$dev" ]; then printf '%s' "$dev"; return; fi
  printf '%s' "-"
}

sign() {
  local app="$1" identity
  identity="$(pick_identity)"
  # pick_identity ran in a subshell: work out again whether it is our own keychain.
  local keychain_args=()
  if [ -z "${MEOWAGER_SIGN:-}" ] && [ "$identity" = "$CERT_NAME" ] && [ -f "$KEYCHAIN" ]; then
    security unlock-keychain -p "$(cat "$KEYCHAIN_PASS_FILE")" "$KEYCHAIN"
    keychain_args=(--keychain "$KEYCHAIN")
  fi
  # The hardened runtime and the entitlements (Apple Events for the browsers and Finder,
  # the microphone) as scripts/release.sh signs the download, so this copy runs the way
  # other people's does.
  codesign --force --sign "$identity" ${keychain_args[@]+"${keychain_args[@]}"} \
    --identifier "$BUNDLE_ID" --timestamp=none \
    --options runtime --entitlements "$PROJECT/Resources/Coucou.entitlements" "$app"
  codesign --verify --strict "$app" || die "the signature on $app does not check out"
  if [ "$identity" = "-" ]; then
    say "Signed ad hoc. It runs, but macOS will ask for Accessibility and your browser again"
    say "after each new build. Run ./scripts/install.sh --make-cert once to stop that."
  else
    say "Signed with: $identity"
  fi
}

# ── Build ────────────────────────────────────────────────────────────────────
build() {
  command -v xcodebuild >/dev/null || die "Xcode is not installed. Install it, or use a Meow-ager.zip made on another Mac."
  command -v xcodegen >/dev/null || die "XcodeGen is not installed: brew install xcodegen"
  say "Building (this takes a few minutes the first time)..."
  ( cd "$PROJECT" && xcodegen --quiet )
  # Signing is done by hand below, so the build itself needs no certificate or team.
  xcodebuild -project "$PROJECT/NotchBuddy.xcodeproj" -scheme NotchBuddy -configuration Release \
    -derivedDataPath "$DERIVED" -quiet \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= DEVELOPMENT_TEAM= \
    build
  [ -d "$BUILT" ] || die "the build did not leave an app at $BUILT"
}

# ── Install ──────────────────────────────────────────────────────────────────
install_app() {
  local from="$1" target="/Applications/$APP_NAME.app"
  if [ -e "$target" ]; then
    local existing
    existing="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$target/Contents/Info.plist" 2>/dev/null || echo "")"
    [ "$existing" = "$BUNDLE_ID" ] || die "$target is some other app ($existing). Move it away first."
  fi
  # Quit only the installed copy, never a build someone is running from a project folder.
  local pids
  pids="$(pgrep -f "^$target/Contents/MacOS/" || true)"
  if [ -n "$pids" ]; then
    say "Quitting the running $APP_NAME..."
    # shellcheck disable=SC2086
    kill $pids 2>/dev/null || true
    for _ in 1 2 3 4 5 6; do pgrep -f "^$target/Contents/MacOS/" >/dev/null || break; sleep 0.5; done
  fi
  say "Installing in $target..."
  # macOS can stop Terminal from replacing an app (Privacy & Security > App Management).
  rm -rf "$target" 2>/dev/null || die "macOS would not let Terminal replace $target. Drag the old $APP_NAME from Applications to the Trash, then run this again."
  ditto "$from" "$target"
  xattr -dr com.apple.quarantine "$target" 2>/dev/null || true
  open "$target"
  say "$APP_NAME is running from $target."
  say "First time here: he rings. Pick your hours and your banned sites, and say Allow it when he asks to see your tabs."
}

# A build left on disk is still an app to macOS: it can answer the app's links
# and show up in Spotlight next to the installed one. Take it off that list.
forget() {
  local lsr=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  [ -x "$lsr" ] && "$lsr" -u "$1" >/dev/null 2>&1 || true
}

case "$MODE" in
  cert)
    make_cert
    ;;
  install)
    build
    sign "$BUILT"
    install_app "$BUILT"
    forget "$BUILT"
    ;;
  package)
    build
    sign "$BUILT"
    rm -rf "$DIST/$APP_NAME"
    mkdir -p "$DIST/$APP_NAME"
    ditto "$BUILT" "$DIST/$APP_NAME/$APP_NAME.app"
    cp "$ROOT/scripts/install-from-zip.sh" "$DIST/$APP_NAME/install.sh"
    chmod +x "$DIST/$APP_NAME/install.sh"
    # --norsrc: without it every file gets a "._" twin in the zip (macOS marks built files
    # with an extended attribute). Plain unzip writes those twins out as real files inside
    # the app, and the app's signature no longer checks until something tidies them away.
    ( cd "$DIST" && rm -f "$APP_NAME.zip" && ditto -c -k --norsrc --keepParent "$APP_NAME" "$APP_NAME.zip" )
    forget "$DIST/$APP_NAME/$APP_NAME.app"
    rm -rf "$DIST/$APP_NAME"
    forget "$BUILT"
    say "Wrote $DIST/$APP_NAME.zip"
    say "On the other Mac, in Terminal:"
    say "  cd ~/Downloads && unzip -oq $APP_NAME.zip; bash $APP_NAME/install.sh"
    ;;
esac
