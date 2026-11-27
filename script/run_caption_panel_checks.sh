#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/script/swift_environment.sh"
cd "$ROOT_DIR"

# Build first with run_checks.sh, then optionally pass its SwiftPM bin path.
BUILD_DIR="${1:-$(swift build --disable-sandbox --show-bin-path)}"
CHECK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/live-caption-panel-checks.XXXXXX")"
trap 'rm -rf "$CHECK_DIR"' EXIT

"$SWIFT_EXEC" \
  -target "$(uname -m)-apple-macosx14.0" \
  -sdk "${SDKROOT:-$SDK_PATH}" \
  -parse-as-library \
  -module-cache-path "$CLANG_MODULE_CACHE_PATH" \
  -I "$BUILD_DIR/Modules" \
  Sources/LiveCaption/Services/CaptionPanelController.swift \
  Sources/LiveCaption/Views/CaptionPanelView.swift \
  Sources/LiveCaption/Support/LiveCaptionBrand.swift \
  Tests/CaptionPanelChecks/main.swift \
  "$BUILD_DIR"/LiveCaptionCore.build/*.swift.o \
  -o "$CHECK_DIR/CaptionPanelChecks"

"$CHECK_DIR/CaptionPanelChecks"
