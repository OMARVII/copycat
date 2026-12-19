# Contributing to Copycat

Thank you for helping make Copycat calmer, faster, and more reliable.

## Core Principles

1. **Zero bloat:** Pure native Swift 6.2+ + SwiftUI + AppKit + system `libsqlite3`. Do not introduce Electron, WKWebView, idle scripting sidecars, or unnecessary third-party packages. Keep idle physical RAM under `50 MB` (`footprint`).
2. **Strict human-in-the-loop safety:** Never auto-send external messages or fake delivery confirmations. Every outgoing reply must wait for explicit user intent (`⌘↵` or button click) and respect the 5-second `Undo Z` grace window.
3. **Calm UI craft:** Follow [`DESIGN.md`](./DESIGN.md) tokens, Light + Dark parity, hairline borders, and restrained accent usage.
4. **Zero private data in tests or docs:** Use fictional names (`Jordan Lee`, `Maya Chen`, `api-gateway`, `example.com`) in all fixtures, unit tests, and screenshots.

## Local Development

Requires **macOS 15+** (Apple Silicon or Intel) and **Swift 6.2+** (Command Line Tools for Xcode 26 or Xcode 26). No full Xcode IDE required.

```bash
# Run Swift Testing suite (strict Swift 6 concurrency)
./scripts/test.sh

# Build release Copycat.app (~6 MB)
./scripts/bundle-app.sh

# Render isolated Retina QA screenshots (fictional demo data)
./Copycat.app/Contents/MacOS/Copycat --verify-ui /tmp/copycat-qa --public-demo --break-ui
```

## Before Opening a Pull Request

- `./scripts/test.sh` passes with 0 warnings and 0 errors.
- `./scripts/bundle-app.sh` produces a clean release build.
- Visual changes verified in both Light and Dark mode, plus minimum window size (`900×580`).
- Memory footprint verified under budget (`footprint <PID>`).
