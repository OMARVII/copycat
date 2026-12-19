#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEVELOPER="$(xcode-select -p 2>/dev/null || true)"
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
CLT_USR_LIB="/Library/Developer/CommandLineTools/Library/Developer/usr/lib"

ARGS=(--package-path "$ROOT" --disable-xctest --enable-swift-testing)

# Command Line Tools ship Testing.framework outside the default search paths.
# Full Xcode finds its own copy; adding the CLT one there mixes two toolchains and fails to compile.
if [[ "$DEVELOPER" != *.app/Contents/Developer ]]; then
  ARGS+=(
    -Xswiftc -F -Xswiftc "$CLT_FRAMEWORKS"
    -Xlinker -F -Xlinker "$CLT_FRAMEWORKS"
    -Xlinker -rpath -Xlinker "$CLT_FRAMEWORKS"
    -Xlinker -rpath -Xlinker "$CLT_USR_LIB"
  )
fi

swift test "${ARGS[@]}" "$@"
