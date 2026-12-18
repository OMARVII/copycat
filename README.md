<p align="center">
  <img src="docs/copycat-icon.png" alt="Copycat" width="108" height="108" />
</p>

<h1 align="center">Copycat</h1>

<p align="center">
  <strong>One calm, native macOS inbox for your coding agents, Microsoft Teams, and Outlook.</strong><br/>
  Pure ARM64 Swift 6.3 + SwiftUI + AppKit + SQLite WAL/FTS5 — zero Electron, zero WKWebView, ~4 MB app bundle, &lt;50 MB physical RAM.
</p>

<p align="center">
  <img src="docs/screenshots/01-inbox-light.png" alt="Copycat All Inbox" width="100%" />
</p>

---

## Why Copycat?

Switching between coding agent terminals, Microsoft Teams chats, and Outlook emails breaks flow. **Copycat** brings everything that actually needs your reply into one quiet, keyboard-first macOS app — with dedicated split-pane workspaces for **Teams**, **Outlook**, and **Orca Agents**, Gmail-speed smart labeling, and automatic CI/broadcast muting.

- **Structured Navigation — Unified or Dedicated (`⌘1` – `⌘4`)**
  - **All Inbox (`⌘1`):** Groups conversations cleanly **By Source** (`Teams · Outlook · Agents`) with collapsible sections — or toggle **Timeline** in one click.
  - **Teams (`⌘2`):** Native split-pane workspace splitting **Direct Messages** and **Group Chats**, keeping live chats side-by-side with instant reply.
  - **Outlook (`⌘3`):** Native split-pane email client with clean HTML-to-prose rendering (strips `<head>`/`<style>`/external warning banners), sender cards, and **Reply / Reply all**.
  - **Orca Coding Agents (`⌘4` / `⌘⇧O`):**
    - **By Project (default):** Mirrors your exact Orca project tree (`Project → Live Agent Tabs`), auto-streams cleaned terminal output while an agent is working, lets you reply or interrupt (`Stop ⌃C`), and jumps straight to the tab in Orca.
    - **Unified Flow:** Chronological stream across active agents with a target-locked reply composer so you never message the wrong terminal.
- **Gmail-Speed Labeling & Auto-Remember (`F` / `S`)**
  - Press `F` (or click the hover tag icon) on any row or open thread to filter/create labels on `Enter`, pick local **Suggested Labels**, and check **"Auto-label future messages from \<Sender / Chat / Project\>"** with instant backfill across existing conversations.
  - Drag-and-drop any Teams chat, Outlook email, or Orca agent onto a label in the sidebar, or press `S` to pin to **Starred**.
- **Standards-Based OAuth 2.1 MCP (Auto-Detected)**
  - Automatically discovers existing Streamable HTTP MCP servers configured in **Claude Code**, **Cursor**, **Codex**, or **Antigravity** — or paste any MCP URL exposing Microsoft Graph tools.
  - Uses automatic **RFC 9728 / RFC 8414** discovery, **PKCE S256**, dynamic `tools/list` routing, and an Anthropic-style Sign-In dialog with copyable sign-in URL + instant cancel.
  - **Smart signal-to-noise:** 1:1 DMs surface to **Needs reply**; closing acknowledgments (`"thanks"`, `"awesome!!"`) stay calmly in **Waiting**; large meeting chats (`7+` members) stay in **Muted** unless you are `@mentioned`; CI builds, dev bots, newsletters, and calendar RSVPs are automatically muted.
- **Strict Human-in-the-Loop Safety**
  - Nothing ever leaves your Mac automatically.
  - Every Teams or Outlook reply requires explicit `⌘↵` or button click and runs through a **5-second `Undo Z` outbox grace window**.
  - Failed deliveries never fake success — your unsent text is restored straight into the composer.
- **Opt-In Personal Isolation**
  - Personal **WhatsApp** and **Gmail** plug-in slots are **off by default** (`0 MB` RAM, zero sockets when off), isolated under `Personal` scope, and disconnectable in one click.

| Outlook split-pane reader | Teams split-pane workspace |
|---|---|
| ![Outlook Split View](docs/screenshots/02-outlook-split-light.png) | ![Teams Split View](docs/screenshots/02b-teams-split-light.png) |

| Agents grouped by project (Dark) | First-run onboarding |
|---|---|
| ![Agents By Project Dark](docs/screenshots/04-agents-by-project-dark.png) | ![Onboarding Guide](docs/screenshots/08-onboarding-light.png) |

---

## Native Efficiency vs Electron Stacks

| Metric | Copycat (Native Swift 6.3) | Typical Electron / Web Wrapper |
|---|---|---|
| App Bundle Size | **~4 MB** | 180 – 350 MB |
| Physical RAM (Live) | **< 50 MB** | 450 – 900 MB |
| Idle CPU | **0.0%** (occlusion-aware backoff) | 2 – 8% |
| Local Search (`⌘K`) | **< 5 ms** (SQLite FTS5) | 80 – 400 ms |
| Dependencies | **0** third-party Swift packages (system `libsqlite3`) | Hundreds of npm packages |

---

## Install & First-Run Onboarding

### Build From Source (No Xcode IDE Required)

Requires **macOS 15+** (Apple Silicon or Intel) and Apple Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Virtualriotc/copycat.git
cd copycat

# Run unit tests (Swift Testing)
./scripts/test.sh

# Build Copycat.app (~4 MB)
./scripts/bundle-app.sh

# Launch
open Copycat.app
```

To package a distributable drag-and-drop `.dmg` + `.zip` + `SHA256SUMS.txt` under `release/`:

```bash
./scripts/package-release.sh 0.4.0
```

### 60-Second Onboarding

When you launch **Copycat** for the first time, the skippable **Setup Guide** walks through:

1. **Local Orca Agents (Auto-Detected):** If [Orca](https://orca.sh) is running on your Mac, your projects and live agent tabs appear immediately.
2. **Microsoft Teams & Outlook (Optional):** Auto-detects existing Streamable HTTP MCP servers configured in **Claude Code**, **Cursor**, **Codex**, or **Antigravity** (or paste any MCP URL) and signs in via OAuth 2.1 PKCE with tokens stored strictly in macOS Keychain.
3. **Skip Anytime:** Use Copycat with Orca alone, Teams/Outlook alone, or everything together — manage connections anytime via `⌘5`.

---

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `⌘K` | Open Command Palette & instant FTS5 search |
| `⌘1` / `⌘2` / `⌘3` / `⌘4` / `⌘5` | Jump to All Inbox / Teams / Outlook / Agents / Connections |
| `⌘,` | Open Settings |
| `J` / `K` or `↑` / `↓` | Move across conversations or grouped Agent sessions |
| `↵` | Open conversation (or focus composer in split pane) |
| `F` | Quick label & auto-label future messages |
| `S` | Star / Unstar |
| `R` | Focus reply composer |
| `⌘↵` | Send reply (5-second `Undo Z` grace on Teams/Outlook) |
| `E` | Mark Done |
| `L` | Mute / Later |
| `⌘⇧N` | Create a new sidebar label |
| `Z` | Undo last triage or cancel pending send |
| `⌘⇧O` | Toggle Agents between **By Project** and **Unified Flow** |
| `⌘⇧D` | Toggle Light / Dark theme |
| `⌘⇧R` | Sync workspace now |
| `?` | Open Keyboard Shortcuts guide |
| `Esc` | Close overlay / cancel sign-in / back to list |

---

## Privacy & Architecture

- **100% Local-First:** Cached threads, FTS5 search indexes, labels, and rules live strictly on your Mac in SQLite WAL (hard 8 MB cache cap).
- **Zero Cloud Telemetry:** Copycat talks only to your local Orca CLI and the MCP server URL you explicitly configure.
- **Keychain-Backed Auth:** OAuth 2.1 tokens are stored in macOS Keychain (`0600` fallback if headless) and purged immediately on **Sign out**.

See [`PRODUCT.md`](./PRODUCT.md), [`DESIGN.md`](./DESIGN.md), and [`ARCHITECTURE.md`](./ARCHITECTURE.md) for the full design system and engineering architecture.

## License

MIT — see [`LICENSE`](./LICENSE).
