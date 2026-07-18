#!/usr/bin/env bash
set -euo pipefail

REAL_SWIFTC="${REAL_SWIFTC:-$(xcrun --find swiftc)}"

if [[ -n "${LIVE_CAPTION_INTERFACE_COMPILER_VERSION:-}" ]]; then
  exec "$REAL_SWIFTC" \
    "$@" \
    -Xfrontend -interface-compiler-version \
    -Xfrontend "$LIVE_CAPTION_INTERFACE_COMPILER_VERSION"
fi

exec "$REAL_SWIFTC" "$@"
