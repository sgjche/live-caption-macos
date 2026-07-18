#!/usr/bin/env bash
set -euo pipefail

CONFIGURATION="${1:-debug}"
case "$CONFIGURATION" in
  debug|release)
    ;;
  *)
    echo "usage: $0 [debug|release]" >&2
    exit 2
    ;;
esac

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/script/swift_environment.sh"

cd "$ROOT_DIR"
swift build --disable-sandbox --configuration "$CONFIGURATION"
BUILD_DIR="$(swift build --disable-sandbox --configuration "$CONFIGURATION" --show-bin-path)"

"$BUILD_DIR/LiveCaptionCoreChecks"
"$BUILD_DIR/LiveCaptionTranslationChecks"

echo "PASS: SwiftPM $CONFIGURATION build and deterministic checks"
