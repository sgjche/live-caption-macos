#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d /private/tmp/live-caption-product-images.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

source "$ROOT_DIR/script/swift_environment.sh"
"$SWIFT_EXEC" \
  -sdk "$SDK_PATH" \
  -target arm64-apple-macosx14.0 \
  "$ROOT_DIR/script/build_product_images.swift" \
  -o "$WORK_DIR/build-product-images"

"$WORK_DIR/build-product-images" "$ROOT_DIR"
"$ROOT_DIR/script/audit_product_captions.sh"
echo "created README and social-preview images in $ROOT_DIR/docs/assets"
