#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d /private/tmp/live-caption-product-audit.XXXXXX)"
trap 'rm -rf "$WORK_DIR"' EXIT

source "$ROOT_DIR/script/swift_environment.sh"
"$SWIFT_EXEC" \
  -sdk "$SDK_PATH" \
  -target arm64-apple-macosx14.0 \
  "$ROOT_DIR/script/audit_product_captions.swift" \
  -o "$WORK_DIR/audit-product-captions"

"$WORK_DIR/audit-product-captions" "$ROOT_DIR"
