#!/usr/bin/env bash
set -euo pipefail

APP_PATH="${1:-}"
shift || true
EXPECTED_VERSION=""
EXPECTED_BUILD=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      EXPECTED_VERSION="${2:-}"
      shift 2
      ;;
    --build-number)
      EXPECTED_BUILD="${2:-}"
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$APP_PATH" || ! -d "$APP_PATH" ]]; then
  echo "FAIL: app bundle not found at $APP_PATH" >&2
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INFO_PLIST="$APP_PATH/Contents/Info.plist"
EXECUTABLE="$APP_PATH/Contents/MacOS/LiveCaption"
ICON="$APP_PATH/Contents/Resources/LiveCaption.icns"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

[[ -f "$INFO_PLIST" ]] || fail "missing Info.plist"
[[ -x "$EXECUTABLE" ]] || fail "missing executable"
[[ -f "$ICON" ]] || fail "missing app icon"

plutil -lint "$INFO_PLIST" >/dev/null
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO_PLIST")" == "com.jc.LiveCaption" ]] \
  || fail "unexpected bundle identifier"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$INFO_PLIST")" == "14.0" ]] \
  || fail "Info.plist must require macOS 14.0"

if [[ -n "$EXPECTED_VERSION" ]]; then
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST")" == "$EXPECTED_VERSION" ]] \
    || fail "version metadata does not match $EXPECTED_VERSION"
fi
if [[ -n "$EXPECTED_BUILD" ]]; then
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$INFO_PLIST")" == "$EXPECTED_BUILD" ]] \
    || fail "build metadata does not match $EXPECTED_BUILD"
fi

ARCHITECTURES="$(lipo -archs "$EXECUTABLE")"
[[ "$ARCHITECTURES" == "arm64" ]] || fail "expected arm64 only, found $ARCHITECTURES"

MINIMUM_OS="$(xcrun vtool -show-build "$EXECUTABLE" | awk '/minos/{print $2; exit}')"
[[ "$MINIMUM_OS" == "14.0" ]] || fail "Mach-O minimum is $MINIMUM_OS, expected 14.0"

FORBIDDEN_PATH="$(find "$APP_PATH" \
  \( -name '.DS_Store' -o -name '.build' -o -name '.swiftpm' -o -name '*.xcuserstate' -o -name '.env' \) \
  -print -quit)"
[[ -z "$FORBIDDEN_PATH" ]] || fail "forbidden release content: $FORBIDDEN_PATH"

EXTENDED_ATTRIBUTES="$(xattr -lr "$APP_PATH" 2>/dev/null || true)"
if printf '%s\n' "$EXTENDED_ATTRIBUTES" | grep -Eq 'com\.apple\.(FinderInfo|ResourceFork)'; then
  fail "Finder metadata or a resource fork is present"
fi

codesign --verify --deep --strict --verbose=2 "$APP_PATH"
"$ROOT_DIR/script/check_screen_recording_identity.sh" "$APP_PATH"

set +e
GATEKEEPER_OUTPUT="$(spctl --assess --type execute --verbose=2 "$APP_PATH" 2>&1)"
GATEKEEPER_STATUS=$?
set -e
if [[ $GATEKEEPER_STATUS -eq 0 ]]; then
  fail "Gatekeeper unexpectedly accepted this unnotarized distribution tier"
fi

echo "PASS: arm64 macOS 14 bundle metadata"
echo "PASS: strict ad-hoc signature and stable designated requirement"
echo "PASS: Gatekeeper rejection is expected for this unnotarized preview"
printf '%s\n' "$GATEKEEPER_OUTPUT"
