#!/usr/bin/env bash

LIVE_CAPTION_ROOT_DIR="${LIVE_CAPTION_ROOT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
MODULE_CACHE="$LIVE_CAPTION_ROOT_DIR/.build/module-cache"
REAL_SWIFTC="$(xcrun --find swiftc)"
SDK_PATH="${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}"
SWIFT_INTERFACE="$(find "$SDK_PATH/usr/lib/swift/Swift.swiftmodule" -name '*-apple-macos.swiftinterface' -print -quit)"

if [[ -n "$SWIFT_INTERFACE" ]]; then
  SDK_COMPILER_VERSION="$(sed -n '2s/.*swiftlang-\([0-9][0-9.]*\).*/\1/p' "$SWIFT_INTERFACE")"
  INSTALLED_COMPILER_VERSION="$("$REAL_SWIFTC" --version 2>/dev/null | sed -n 's/.*swiftlang-\([0-9][0-9.]*\).*/\1/p' | head -n 1)"
  SDK_MAJOR_MINOR="$(printf '%s' "$SDK_COMPILER_VERSION" | cut -d. -f1,2)"
  INSTALLED_MAJOR_MINOR="$(printf '%s' "$INSTALLED_COMPILER_VERSION" | cut -d. -f1,2)"

  if [[ -n "$SDK_COMPILER_VERSION" \
      && "$SDK_COMPILER_VERSION" != "$INSTALLED_COMPILER_VERSION" \
      && "$SDK_MAJOR_MINOR" == "$INSTALLED_MAJOR_MINOR" ]]; then
    # This frontend flag is available in the local Command Line Tools compiler,
    # but not in every Xcode 15.4 Swift 5.10 toolchain (including GitHub's
    # macOS 14 runner). Only enable the SDK/compiler compatibility workaround
    # when the active compiler advertises support for it.
    if "$REAL_SWIFTC" -help-hidden 2>&1 \
        | grep -F -- '-interface-compiler-version' >/dev/null; then
      export LIVE_CAPTION_INTERFACE_COMPILER_VERSION="$SDK_COMPILER_VERSION"
    fi
  fi
fi

export SWIFT_EXEC="$LIVE_CAPTION_ROOT_DIR/script/swiftc_compat.sh"
export REAL_SWIFTC
export SDK_PATH
export CLANG_MODULE_CACHE_PATH="$MODULE_CACHE"
export SWIFTPM_MODULECACHE_OVERRIDE="$MODULE_CACHE"

mkdir -p "$MODULE_CACHE"
