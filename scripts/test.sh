#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
CLT_USR_LIB="/Library/Developer/CommandLineTools/Library/Developer/usr/lib"

if [ "$DEV_DIR" = "/Library/Developer/CommandLineTools" ] && [ -d "$CLT_FRAMEWORKS/Testing.framework" ]; then
  swift test \
    --package-path "$ROOT" \
    --disable-xctest \
    --enable-swift-testing \
    -Xswiftc -F -Xswiftc "$CLT_FRAMEWORKS" \
    -Xlinker -F -Xlinker "$CLT_FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$CLT_FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$CLT_USR_LIB" \
    "$@"
else
  swift test --package-path "$ROOT" "$@"
fi
