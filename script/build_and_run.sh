#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Live Caption"
EXECUTABLE_NAME="LiveCaption"
BUNDLE_ID="com.jc.LiveCaption"

case "$MODE" in
  run|--debug|debug|--logs|logs|--telemetry|telemetry|--verify|verify|--prepare|prepare)
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|--prepare]" >&2
    exit 2
    ;;
esac

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_BINARY="$APP_MACOS/$EXECUTABLE_NAME"
APP_RESOURCES="$APP_CONTENTS/Resources"
SIGNING_REQUIREMENTS="$ROOT_DIR/Resources/LiveCaptionRequirements.txt"
source "$ROOT_DIR/script/swift_environment.sh"

cd "$ROOT_DIR"
swift build --disable-sandbox
BUILD_DIR="$(swift build --disable-sandbox --show-bin-path)"
"$BUILD_DIR/LiveCaptionCoreChecks"
"$BUILD_DIR/LiveCaptionTranslationChecks"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_DIR/$EXECUTABLE_NAME" "$APP_BINARY"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_CONTENTS/Info.plist"
cp "$ROOT_DIR/Resources/LiveCaption.icns" "$APP_RESOURCES/LiveCaption.icns"
chmod +x "$APP_BINARY"

# File Provider can reattach an empty FinderInfo xattr to bundles stored in
# iCloud Drive. codesign rejects that metadata even though it is unrelated to
# the executable, so remove metadata immediately before each sensitive action
# and retry if File Provider wins the race between cleanup and codesign.
sanitize_bundle_metadata() {
  xattr -cr "$APP_BUNDLE" >/dev/null 2>&1 || true
}

sign_bundle() {
  local attempt
  for attempt in 1 2 3 4 5; do
    sanitize_bundle_metadata
    if codesign \
      --force \
      --sign - \
      --requirements "$SIGNING_REQUIREMENTS" \
      "$APP_BUNDLE" >/dev/null; then
      return 0
    fi
  done
  return 1
}

verify_bundle() {
  local attempt
  for attempt in 1 2 3 4 5; do
    sanitize_bundle_metadata
    if codesign --verify --deep --strict "$APP_BUNDLE"; then
      return 0
    fi
  done
  return 1
}

sign_bundle
verify_bundle
"$ROOT_DIR/script/check_screen_recording_identity.sh" "$APP_BUNDLE"
pkill -x "$EXECUTABLE_NAME" >/dev/null 2>&1 || true

open_app() {
  sanitize_bundle_metadata
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$EXECUTABLE_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 2
    pgrep -x "$EXECUTABLE_NAME" >/dev/null
    ;;
  --prepare|prepare)
    echo "$APP_BUNDLE"
    ;;
esac
