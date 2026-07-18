#!/usr/bin/env bash
set -euo pipefail

DURATION_SECONDS=7200
INTERVAL_SECONDS=30
OUTPUT_PATH=""
APP_BUNDLE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --duration-seconds)
      DURATION_SECONDS="${2:-}"
      shift 2
      ;;
    --interval-seconds)
      INTERVAL_SECONDS="${2:-}"
      shift 2
      ;;
    --output)
      OUTPUT_PATH="${2:-}"
      shift 2
      ;;
    --app)
      APP_BUNDLE="${2:-}"
      shift 2
      ;;
    *)
      echo "usage: $0 [--duration-seconds N] [--interval-seconds N] [--output PATH] [--app APP]" >&2
      exit 2
      ;;
  esac
done

if [[ ! "$DURATION_SECONDS" =~ ^[1-9][0-9]*$ ]]; then
  echo "--duration-seconds must be a positive integer" >&2
  exit 2
fi
if [[ ! "$INTERVAL_SECONDS" =~ ^[1-9][0-9]*$ ]]; then
  echo "--interval-seconds must be a positive integer" >&2
  exit 2
fi
if (( INTERVAL_SECONDS > DURATION_SECONDS )); then
  echo "--interval-seconds cannot exceed --duration-seconds" >&2
  exit 2
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -z "$APP_BUNDLE" ]]; then
  APP_BUNDLE="$ROOT_DIR/dist/Live Caption.app"
  "$ROOT_DIR/script/build_and_run.sh" --prepare >/dev/null
elif [[ "$APP_BUNDLE" != /* ]]; then
  APP_BUNDLE="$ROOT_DIR/$APP_BUNDLE"
fi

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "Live Caption app bundle not found: $APP_BUNDLE" >&2
  exit 1
fi
if [[ ! -x "$APP_BUNDLE/Contents/MacOS/LiveCaption" ]]; then
  echo "Live Caption executable is missing from: $APP_BUNDLE" >&2
  exit 1
fi
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_BUNDLE/Contents/Info.plist")" != "com.jc.LiveCaption" ]]; then
  echo "The selected app does not use the Live Caption bundle identifier" >&2
  exit 1
fi
codesign --verify --deep --strict "$APP_BUNDLE"

if [[ -z "$OUTPUT_PATH" ]]; then
  TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
  OUTPUT_PATH="$ROOT_DIR/artifacts/soak-tests/LiveCaption-soak-$TIMESTAMP.csv"
elif [[ "$OUTPUT_PATH" != /* ]]; then
  OUTPUT_PATH="$ROOT_DIR/$OUTPUT_PATH"
fi

mkdir -p "$(dirname "$OUTPUT_PATH")"
pkill -x LiveCaption >/dev/null 2>&1 || true

/usr/bin/open \
  -n \
  --env "LIVE_CAPTION_SOAK_OUTPUT=$OUTPUT_PATH" \
  --env "LIVE_CAPTION_SOAK_DURATION_SECONDS=$DURATION_SECONDS" \
  --env "LIVE_CAPTION_SOAK_INTERVAL_SECONDS=$INTERVAL_SECONDS" \
  "$APP_BUNDLE"

for _ in {1..20}; do
  if [[ -f "$OUTPUT_PATH" ]]; then
    break
  fi
  sleep 0.25
done

if [[ ! -f "$OUTPUT_PATH" ]]; then
  echo "Live Caption launched, but the soak metrics file was not created" >&2
  exit 1
fi

echo "Live Caption soak test started"
echo "Duration: $DURATION_SECONDS seconds"
echo "Sampling interval: $INTERVAL_SECONDS seconds"
echo "App: $APP_BUNDLE"
echo "Metrics: $OUTPUT_PATH"
echo "Use self-created subtitles and exercise scrolling, capture, translation, and the floating panel."
