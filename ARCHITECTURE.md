# ARCHITECTURE.md — Native macOS 26 Zero-Bloat Architecture

> **Goal:** A compiled ARM64 native macOS app (`Swift 6.3 + SwiftUI + AppKit + SQLite WAL/FTS5`) that looks and moves like Dream (`dreaminbox.ai`), responds in `<5ms`, idles under **50 MB RAM** with **<0.5% CPU**, and bridges **Orca + Microsoft Teams + Outlook (+ opt-in Personal WhatsApp & Gmail)** cleanly with zero Electron or WKWebView bloat.

---

## 1. Why Pure Native Swift 6.3 + SwiftUI + AppKit (Zero WebView)

| Architecture | Idle RAM (macOS) | Disk Size | Cold Launch | Verdict |
|---|---:|---:|---:|---|
| Electron (Chromium + Node) | 350–600 MB | ~180 MB | 1.2–2.5s | Rejected — heavy bloat |
| Tauri v2 (Rust + WKWebView) | 80–180 MB (3 WebKit procs) | ~12 MB | 400–700ms | Rejected — WKWebView multi-process overhead |
| **Pure Native Swift 6.3 + SwiftUI + AppKit** | **25–45 MB** | **~4–8 MB** | **<150 ms** | **Selected** — 120Hz ProMotion, zero helper processes, native Keychain/Notifications/Menu Bar, builds cleanly via SwiftPM with Apple Swift 6.3.3 already on this Mac |

---

## 2. Two-Plane Local-First Runtime (Solving `"MCP will be slow"`)

```
┌───────────────────────────────────────────────────────────────────────────┐
│  NATIVE macOS UI (SwiftUI + AppKit · @MainActor · 120Hz CoreAnimation)    │
│  • Custom frameless NSWindow (fullSizeContentView + aligned traffic lights)│
│  • Bundled Geist + Geist Mono variable fonts registered via CoreText      │
│  • Granular @Observable stores (InboxStore, ThreadStore, OrcaStore,       │
│    PaletteStore, ComposerStore) — zero cascading redraws                  │
│  • AppKit NSEvent local keyboard monitor (⌘K, J/K, R, 1/2, E, L, Z, ⌘↵)   │
│  • Native Menu Bar NSStatusItem ("• N" unread/blocked count)              │
└───────────────────────────────▲───────────────────────────────────────────┘
                                │ AsyncStream / typed Swift calls (<5ms)
┌───────────────────────────────▼───────────────────────────────────────────┐
│  LOCAL DATA & SYNC ENGINE (Swift 6 Actors · System libsqlite3 WAL + FTS5) │
│  • ~/Library/Application Support/SingleWorkspace/inbox.sqlite (WAL mode)  │
│  • PRAGMA cache_size = -8000 (hard 8 MB cache cap), FTS5 instant search   │
│  • Bounded NSCache (20 hydrated threads max; purged on window occlusion)  │
│  • Transactional Outbox (5-second Undo Z grace window before send)        │
│  • Style Learning ledger (~/.single-workspace/STYLE.md + SQLite diffs)    │
└───▲─────────────────▲─────────────────▲─────────────────▲─────────────────┘
    │                 │                 │                 │
┌───┴──────────┐ ┌────┴──────────┐ ┌────┴──────────┐ ┌────┴────────────────┐
│ OrcaBridge   │ │ M365SyncActor │ │ WhatsApp      │ │ Gmail               │
│ (Native CLI/ │ │ (OAuth 2.1 MCP│ │ Plugin        │ │ Plugin              │
│  IPC Actor)  │ │  Graph Delta) │ │ (Lazy · OFF)  │ │ (Lazy · OFF)        │
└──────────────┘ └───────────────┘ └───────────────┘ └─────────────────────┘
```

---

## 3. Module Layout (SwiftPM Executable + `.app` Bundler)

Zero Xcode project files needed — builds cleanly from terminal (`swift build -c release`, `swift test`, `./scripts/bundle-app.sh`):

```
SingleWorkspace/
├── Package.swift                        # Swift 6.3, macOS 26 (min macOS 15), 0 bloated deps
├── scripts/
│   └── bundle-app.sh                    # Builds release ARM64 binary -> SingleWorkspace.app + ad-hoc sign
├── Resources/
│   ├── Fonts/                           # Geist[wght].ttf + GeistMono[wght].ttf (OFL, CoreText loaded)
│   └── Info.plist                       # Bundle ID, LSMinimumSystemVersion, high-DPI, App Icon
├── Sources/
│   ├── SingleWorkspaceCore/             # Pure Foundation/SQLite library (100% unit-testable via Swift Testing!)
│   │   ├── Models/
│   │   │   ├── ThreadModels.swift       # InboxRowSummary, ThreadDetail, MessageItem, AgentStep, DraftOption
│   │   │   ├── OrcaModels.swift         # OrcaWorkspace, OrcaAgentSession, OrcaViewMode (.unifiedFlow / .agentChats)
│   │   │   └── ConnectorModels.swift    # ConnectorID, ConnectorScope (.work / .personal), ConnectorHealth
│   │   ├── Storage/
│   │   │   ├── LocalDatabase.swift      # Actor wrapping system libsqlite3 (WAL + FTS5 + 8MB cache cap)
│   │   │   ├── Migrations.swift         # Schema: threads, messages, agent_steps, outbox, triage_rules, style_diffs
│   │   │   └── KeychainStore.swift      # Native macOS Security.framework Keychain wrapper
│   │   ├── Connectors/
│   │   │   ├── ConnectorProtocol.swift  # Strict scope-isolated ConnectorAdapter protocol
│   │   │   ├── OrcaBridge.swift         # Live Orca CLI/local discovery + terminal read/send + adaptive backoff
│   │   │   ├── M365MCPClient.swift      # Generic OAuth 2.1 PKCE + Streamable HTTP MCP client for Teams & Outlook
│   │   │   └── PersonalConnectors.swift # Lazy opt-in WhatsApp & Gmail plugin stubs (0 RAM when disabled)
│   │   └── Engine/
│   │       ├── OutboxEngine.swift       # 5-second undo-safe transactional dispatch queue
│   │       └── TriageEngine.swift       # Deterministic rules + local edit-diff style learning
│   └── SingleWorkspaceApp/              # Pure SwiftUI + AppKit native macOS executable
│       ├── SingleWorkspaceApp.swift     # @main entry, AppDelegate, frameless NSWindow, NSStatusItem menu bar
│       ├── Theme/
│       │   ├── DreamTokens.swift        # Exact Light + Dark Color/Typography/Spacing/Curve tokens from DESIGN.md
│       │   └── FontLoader.swift         # CoreText CTFontManager registration of bundled Geist + Geist Mono
│       ├── State/
│       │   ├── AppStores.swift          # Granular @Observable stores (Inbox, Thread, Orca, Palette, Composer)
│       │   └── KeyboardRouter.swift     # AppKit NSEvent local monitor (first-responder aware)
│       └── Views/
│           ├── RootShellView.swift      # 196px / 58px sidebar + inset 12px main panel + Toast + Keycap HUD
│           ├── InboxListView.swift      # Tabs, Source/Scope filter chips, 40px 5-column rows, 4-bar priority meter
│           ├── ThreadDetailView.swift   # Human thread (shimmer draft card) + Agent thread (live steps + composer)
│           ├── OrcaAgentsView.swift     # Signature Dual Orca View (Unified Flow <-> Agent Chats toggle)
│           ├── CommandPaletteView.swift # Floating ⌘K search + command runner
│           ├── ConnectionsView.swift    # Work (Orca, Teams, Outlook) + Opt-In Personal (WhatsApp, Gmail)
│           └── SettingsView.swift       # Theme, AI plan, Triage rules, Style memory, Memory telemetry
└── Tests/
    └── SingleWorkspaceCoreTests/        # Swift Testing suite: SQLite FTS5, outbox undo, triage, scope isolation
```

---

## 4. Zero-Bloat Memory & Power Rules

1. **System `libsqlite3` only (zero third-party Swift package sprawl):** Eliminates compile bloat, binary bloat, and hidden background threads.
2. **Value-type row summaries (`~300 bytes/row`):** Inbox lists never load full message bodies or attachments into memory.
3. **Occlusion-aware polling & cache trimming:** When the macOS window is minimized or occluded (`NSWindow.occlusionState`), background poll cadence drops `3s → 30s` and hydrated thread caches purge cleanly.
4. **Lazy personal connectors:** WhatsApp & Gmail adapters instantiate **zero objects, zero tasks, and zero sockets** unless explicitly toggled ON in **Connections**, and disconnecting purges Keychain secrets + optional local cache in 1 click.
5. **Honest Microsoft Teams send parity:** Every Teams reply sent via OAuth 2.1 MCP validates recipients and requires an explicit keypress (`⌘↵`) plus a 5-second `Undo Z` grace window — failed sends restore the unsent draft automatically.
