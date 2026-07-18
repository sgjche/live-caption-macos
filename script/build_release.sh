#!/usr/bin/env bash
set -euo pipefail

VERSION=""
BUILD_NUMBER=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      VERSION="${2:-}"
      shift 2
      ;;
    --build-number)
      BUILD_NUMBER="${2:-}"
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "--version must be a semantic version such as 0.1.0" >&2
  exit 2
fi
if [[ ! "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
  echo "--build-number must be a positive integer" >&2
  exit 2
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d /private/tmp/live-caption-release.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

APP_NAME="Live Caption"
EXECUTABLE_NAME="LiveCaption"
STAGED_APP="$WORK_DIR/stage/$APP_NAME.app"
STAGED_CONTENTS="$STAGED_APP/Contents"
STAGED_MACOS="$STAGED_CONTENTS/MacOS"
STAGED_RESOURCES="$STAGED_CONTENTS/Resources"
EXTRACT_DIR="$WORK_DIR/extracted"
ZIP_NAME="LiveCaption-v$VERSION-macos-arm64.zip"
SHA_NAME="$ZIP_NAME.sha256"
TEMP_ZIP="$WORK_DIR/$ZIP_NAME"
ARTIFACT_DIR="$ROOT_DIR/artifacts"

"$ROOT_DIR/script/run_checks.sh" release
source "$ROOT_DIR/script/swift_environment.sh"
cd "$ROOT_DIR"
BUILD_DIR="$(swift build --disable-sandbox --configuration release --show-bin-path)"

mkdir -p "$STAGED_MACOS" "$STAGED_RESOURCES" "$ARTIFACT_DIR" "$EXTRACT_DIR"
cp "$BUILD_DIR/$EXECUTABLE_NAME" "$STAGED_MACOS/$EXECUTABLE_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$STAGED_CONTENTS/Info.plist"
cp "$ROOT_DIR/Resources/LiveCaption.icns" "$STAGED_RESOURCES/LiveCaption.icns"
chmod +x "$STAGED_MACOS/$EXECUTABLE_NAME"

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$STAGED_CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$STAGED_CONTENTS/Info.plist"

xattr -cr "$STAGED_APP"
codesign \
  --force \
  --sign - \
  --requirements "$ROOT_DIR/Resources/LiveCaptionRequirements.txt" \
  "$STAGED_APP"

"$ROOT_DIR/script/verify_release_artifact.sh" \
  "$STAGED_APP" \
  --version "$VERSION" \
  --build-number "$BUILD_NUMBER"

ditto -c -k --keepParent "$STAGED_APP" "$TEMP_ZIP"
ditto -x -k "$TEMP_ZIP" "$EXTRACT_DIR"

EXTRACTED_APP="$EXTRACT_DIR/$APP_NAME.app"
"$ROOT_DIR/script/verify_release_artifact.sh" \
  "$EXTRACTED_APP" \
  --version "$VERSION" \
  --build-number "$BUILD_NUMBER"

ZIP_CONTENTS="$(zipinfo -1 "$TEMP_ZIP")"
if printf '%s\n' "$ZIP_CONTENTS" | grep -Eq '(^|/)(__MACOSX|\.DS_Store|\.build|\.swiftpm)(/|$)'; then
  echo "FAIL: forbidden archive content found" >&2
  exit 1
fi

cp -f "$TEMP_ZIP" "$ARTIFACT_DIR/$ZIP_NAME"
xattr -cr "$ARTIFACT_DIR/$ZIP_NAME" >/dev/null 2>&1 || true
(
  cd "$ARTIFACT_DIR"
  shasum -a 256 "$ZIP_NAME" > "$SHA_NAME"
)
xattr -cr "$ARTIFACT_DIR/$SHA_NAME" >/dev/null 2>&1 || true

echo "PASS: release archive survived clean extraction and verification"
echo "Created $ARTIFACT_DIR/$ZIP_NAME"
echo "Created $ARTIFACT_DIR/$SHA_NAME"
