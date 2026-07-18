#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE="$ROOT_DIR/Resources/Brand/AppIcon-1024.png"
OUTPUT="$ROOT_DIR/Resources/LiveCaption.icns"
WORK_DIR="$(mktemp -d /private/tmp/live-caption-icon.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

source "$ROOT_DIR/script/swift_environment.sh"

"$SWIFT_EXEC" \
  -sdk "$SDK_PATH" \
  -target arm64-apple-macosx14.0 \
  "$ROOT_DIR/script/render_app_icon.swift" \
  -o "$WORK_DIR/render-app-icon"

"$WORK_DIR/render-app-icon" "$SOURCE" "$OUTPUT"

echo "created $OUTPUT"
