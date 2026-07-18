#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PATH="${1:-$ROOT_DIR/dist/Live Caption.app}"
EXPECTED_REQUIREMENT='designated => identifier "com.jc.LiveCaption"'

if [[ ! -d "$APP_PATH" ]]; then
  echo "FAIL: app bundle not found at $APP_PATH" >&2
  exit 1
fi

ACTUAL_REQUIREMENT="$(/usr/bin/codesign -d -r- "$APP_PATH" 2>&1)"

case "$ACTUAL_REQUIREMENT" in
  *"$EXPECTED_REQUIREMENT"*)
    echo "PASS: stable Screen Recording code identity"
    ;;
  *)
    echo "FAIL: Screen Recording identity changes whenever the app binary changes." >&2
    echo "Expected: $EXPECTED_REQUIREMENT" >&2
    echo "Actual: $ACTUAL_REQUIREMENT" >&2
    exit 1
    ;;
esac
