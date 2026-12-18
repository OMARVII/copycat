# Copycat — Project Constitution

> **One native, ultra-efficient macOS inbox for people and AI agents.**
> Reverse-engineered from Dream (`dreaminbox.ai`) UI/UX craft, built natively in **Swift 6.3 + SwiftUI + AppKit + SQLite WAL** (zero Electron, zero WKWebView, <50 MB idle RAM) for **Orca live agents**, **Microsoft Teams**, and **Microsoft Outlook** — with opt-in plug-in connectors for **personal WhatsApp** and **personal Gmail**.

## Single Source of Truth (Read Before Building)

| Document | Scope |
|---|---|
| [`PRODUCT.md`](./PRODUCT.md) | Product spec, triage workflows, Dual Orca Agent View (`Unified Flow` vs `Agent Chats`), connectors, safety gates |
| [`DESIGN.md`](./DESIGN.md) | Pixel-exact reverse-engineered Dream design system (Light + Dark tokens, Geist typography, layout geometry, motion curves, keyboard map) |
| [`ARCHITECTURE.md`](./ARCHITECTURE.md) | Pure native macOS 26 Swift 6.3 + SwiftUI + AppKit + SQLite WAL/FTS5 architecture, Orca live bridge, Teams/Outlook sync actor, plug-in connector contract |

Do **not** duplicate rules from those files here or inside skills. Keep this file focused on hard workspace invariants.

## Non-Negotiable Invariants

1. **Zero bloat, native macOS efficiency is P0.** Pure compiled ARM64 **Swift 6.3 + SwiftUI + AppKit + system `libsqlite3`**. Never introduce Electron, Chromium, WKWebView, or idle Node sidecars. Hard budget: `< 50 MB` idle physical RAM, `< 90 MB` active, `< 0.5%` idle CPU, `0` leaks.
2. **UI/UX craft is P0.** Every pixel must adhere to [`DESIGN.md`](./DESIGN.md) tokens, `Geist` + `Geist Mono` (`monospacedDigit()`), exact Light + Dark parity, restrained `#EE6018` accent, hairline borders, and 120Hz interruptible motion.
3. **Local-first speed (<5ms UI reads).** Never block navigation, search (`⌘K`), filtering, or thread opening on live MCP/Graph/CLI I/O. All UI reads come from local SQLite WAL/FTS5 + granular `@Observable` stores.
4. **Zero auto-send (strict human-in-the-loop).** Agents draft replies, rank priority, and propose actions, but **nothing leaves the machine** (Teams, Outlook, WhatsApp, Gmail, or Orca commands) until the user explicitly triggers it (`1`, `⌘↵`, or Send click) — with a 5-second `Undo Z` outbox grace window on external sends.
5. **Dual Orca Agent View is first-class.** Instant toggle (`⌘⇧O`) between:
   - **Unified Flow**: all Orca agents in one attributed stream (harness + workspace + live state + explicit reply destination pill).
   - **Agent Chats**: Orca-style dedicated per-session threads with live tool steps, status glyphs, and direct composer.
6. **Strict work / personal isolation.** Core workspace connects **Orca + Teams + Outlook**. Personal **WhatsApp** and **Gmail** are opt-in plug-ins disabled by default, zero RAM/sockets when off, isolated by `scope: "personal"`, credentials in macOS Keychain, disconnectable in 1 click.
7. **Keyboard-first everywhere.** Full AppKit-backed shortcut router (`⌘K`, `J`/`K`, `↵`, `R`, `1`/`2`, `E` Done, `L` Later, `Z` Undo, `⌘↵` Send, `⌘⇧O` Orca Mode, `⌘⇧D` Theme, `Esc`).
8. **Local-only telemetry & design audits.** Keep all `impeccable` and desktop verification artifacts strictly local on disk — never upload work screenshots or reports externally.

## Installed & Project Skills (`.agents/skills/`)

Load on demand — never dump unrelated skills into context:

- **Native Swift 6.3, SwiftUI & macOS AppKit:** `write-swift` (`emilkowalski/skills`), `swiftui-expert-skill` (`AvdLee/SwiftUI-Agent-Skill`), `macos-development` & `appkit-swiftui-bridge` (`rshankras/claude-code-apple-skills`), `macos-zero-bloat` (local)
- **Design craft, motion & edge-case polish:** `impeccable` (`pbakaus/impeccable`), `apple-design`, `emil-design-eng`, `animate`, `choreograph`, `review-animations`, `interrupt-ui`, `break-ui`, `learn-taste`, `ui-research` (`emilkowalski/skills`), `web-design-guidelines` (`vercel-labs/agent-skills`)
- **Visual & native desktop verification:** `agent-desktop-macos` (`vercel-labs/agent-desktop`), `agent-browser` (`vercel-labs/agent-browser`)
- **Orca runtime integration:** `orca-cli`, `orca-plugin-authoring` (`stablyai/orca`)
- **Project-specific playbooks:** `ui-reverse-engineering`, `unified-inbox-craft`, `macos-zero-bloat`

## Mandatory Verification Loop (Before Claiming Any Milestone Done)

1. `swift build -c release && swift test` passes with zero warnings/errors under Swift 6 strict concurrency.
2. Bundle into `Copycat.app`, launch, and verify live RAM (`ps` / `footprint`) meets the `< 50 MB` idle / `< 90 MB` active budget.
3. Verify rendered Light & Dark UI, keyboard triage, Dual Orca View toggle, and `⌘K` palette visually (native screenshot / `agent-desktop`).
4. Run `break-ui` worst-case data checks (long German names, 500+ counts, 10+ Orca agents, empty states).
