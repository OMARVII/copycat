# PRODUCT.md — Copycat

> **Dream's "One inbox for people and AI agents" — rebuilt locally for Orca, Microsoft Teams, and Outlook, with plug-in slots for personal WhatsApp and Gmail.**

## 1. Why This Exists

Dream (`dreaminbox.ai`) nails the interaction paradigm for the AI era: one calm, keyboard-first inbox where people and coding agents sit side-by-side, noise is sorted away with explanations, and agents pre-draft replies and work waiting for a single keypress.

**What Dream is missing for local-first Microsoft 365 & Orca teams:**
1. **No Microsoft Teams or Outlook** (enterprise Microsoft 365 is where work communication actually happens).
2. **No Orca integration** (all active coding agents — Antigravity, Claude Code, Codex, OpenCode — run inside `stablyai/orca` workspaces, not Dream's closed cloud).
3. **No local-first ownership / personal plug-ins** (ability to optionally bring in personal WhatsApp and personal Gmail under strict work/personal isolation).

## 2. Connected Sources & Scope Isolation

### Core Work Sources (v1 First-Class)
| Source | Scope | Capabilities |
|---|---|---|
| **Orca Agents** | `work` | Live discovery of all active Orca workspaces, terminals, and agent sessions (`working` / `waiting` / `blocked` / `done`), streaming tool steps, terminal summaries, direct reply routing (`terminal.sendText`), focus/jump to Orca pane, launch/resume sessions. |
| **Microsoft Teams** | `work` | 1:1 chats, group chats (e.g. `#engineering`), channels, @mentions, thread replies, unread/read state, smart group/meeting noise filtering, explicit-confirm send. |
| **Microsoft Outlook** | `work` | Inbox mail threads, priority ranking, attachment indicators, automated CI/newsletter muting, archive/snooze/flag, explicit-confirm send. |

### Opt-In Personal Plug-In Connectors (Modular in `Connections`)
| Connector | Scope | Activation |
|---|---|---|
| **Personal WhatsApp** | `personal` | Disabled by default. Toggle on in **Connections** via local bridge adapter. Distinct `Personal` scope filter pill; never mixes into work auto-context unless explicitly bridged. 1-click disconnect + local token purge. |
| **Personal Gmail** | `personal` | Disabled by default. Toggle on in **Connections** via OAuth/History API adapter. Same `Personal` scope isolation and 1-click disconnect. |

## 3. Signature Feature: Dual Orca Agent View

Active Orca sessions are surfaced in two switchable, first-class modes (toggled via top segmented control or shortcut, preserving scroll & unsent drafts):

### Mode A — Unified Flow ("One Agent Stream")
- A single calm chronological/priority feed across **all active Orca agents**.
- Every incoming agent message, decision gate, or completed milestone renders as an attributed card/comment carrying:
  - **Agent harness icon** (Antigravity, Claude, Codex, OpenCode, etc.)
  - **Agent + Workspace pill** (e.g., `Antigravity · Single-workspace`, `Claude · billing-api (feat/pr-412)`)
  - **Live status glyph** (`waiting` orange dot, `working` breathing half-circle, `blocked` orange ring, `done` grey dot)
  - **1-key decision options** (`1 Approve / Merge`, `2 Reply / Steer`) when the agent is waiting on input.
- Replying inline (`R`) automatically routes to that exact message's Orca `terminalId` / `sessionId`, OR typing in the top/bottom Unified Omni-Composer lets you `@workspace` target a specific agent or delegate to a Chief-of-Staff coordinator agent.
- **Anti-confusion guardrail:** Before `⌘↵` sends a reply in Unified Flow, the composer displays an unmistakable target pill (`→ Claude · billing-api`) so you can never accidentally reply to the wrong agent.

### Mode B — Agent Chats ("Per-Agent Sessions", Orca-Style)
- Dedicated per-session chat list (matching Orca's mental model inside Dream's serene UI).
- Grouped or filterable by **Needs input**, **Working**, **Done**, or by **Project / Repo**.
- Selecting an agent opens a full Dream-style Agent Thread:
  - Headline + workspace/branch breadcrumb (`INBOX / FIX CRASH ON LAUNCH` or `AGENTS / BILLING-API`)
  - Left-bordered status summary strip
  - Structured live step checklist (spinning icon → green check, present tense → past tense)
  - Collapsible artifact/diff/terminal drawer
  - Collapsible reply bar (`Reply… [Model] [R]`) that expands into the full composer (`Effort | Permission Mode | Model | Attach | Send ⌘↵`)
  - 1-click **"Open in Orca"** deep-focus button (`workspace.open` / `terminal.focus`).

## 4. Core Dream Workflows (Preserved 1:1)

### 4.1 Tri-State Inbox Triage
- **Needs reply `(N)`** — Items requiring your judgment, reply, or approval (both humans and blocked/waiting agents). Default view.
- **In progress `(N)`** — Active Orca agents currently working + human threads delegated/awaiting reply.
- **Closed** — Completed, archived, or dismissed items.
- **Sorted for later / Hidden** — Low-signal noise (receipts, CI passed, FYI announcements) collapsed out of sight, **each tagged with a 1-line reason why it was hidden** (e.g., `Automated digest`, `No question asked`). Moving any item into `Needs you` teaches the local ranker immediately.

### 4.2 Source & Scope Filter Chips
Right-aligned on the Inbox tab bar (exact Dream placement):
- `All` | `Agents (N)` | `Teams (N)` | `Outlook (N)` | *(when enabled: `WhatsApp (N)`, `Gmail (N)`)*
- Optional scope quick-filter (`All` | `Work` | `Personal`) shown ONLY when at least one personal plug-in is connected (zero clutter otherwise).

### 4.3 Proactive Drafting & Zero Auto-Send
- When opening a Teams or Outlook thread that asks you a question:
  1. Shows subtle shimmer status: `Drafting a reply in your words`
  2. Streams/reveals a concise draft calibrated to your tone (matching chat history style).
  3. Bottom bar: `Aa` | `Drafted locally` | `Discard` | `Send ⌘↵`.
- When an agent proposes options (or a draft):
  - Displays crisp numbered option rows: `[1] Looks good, send it  recommended`, `[2] Edit / Make it shorter`.
- **Hard Rule:** Nothing is ever sent or mutated externally without explicit user trigger (`1`, `⌘↵`, or click). Every send pops a subtle toast (`Sent to Maya`) with `Undo Z` where reversible (5-second undo window before outbox dispatch for Teams/Outlook/Email!).

### 4.4 Learning From Your Edits & Triage Notes
- **Style Learning:** Compares every AI draft against what you actually sent (edit distance / phrasing diffs) and refines per-channel/per-person style rules locally (Day 1 rewrite → Day 3 tweak → Day 5 sent as drafted).
- **Triage Notes:** Users can add plain-English rules (`"Messages from Alex or Maya always need me"`, `"Automated CI build emails go to Muted"`). Applied deterministically + via local classifier, editable anytime in Settings.

### 4.5 Navigation Structure (Dream's 4-Item Restraint)
Sidebar (`196px` expanded, collapsible to `58px` icon rail):
- Header: App mark + title + Compose icon + Sidebar toggle
- `Search  ⌘K` pill
- **Inbox `(N)`** (unified human + agent triage)
- *Section label: `Workspace`*
  - **Agents** (toggles seamlessly between `Unified Flow` and `Agent Chats`)
  - **Chats** (direct browsing of Teams chats, Outlook threads, optional WhatsApp/Gmail)
  - **Connections** (Orca live status, Teams, Outlook, + opt-in WhatsApp & Gmail plug-in toggles)
- *Spacer*
- **Settings** (Theme Light/Dark, AI model/plan, triage rules, keyboard shortcuts, privacy & data)

## 5. Design Principles (Non-Negotiable)

1. **Calm density, zero clutter.** Whitespace, hairline `1px` dividers (`rgba(17,25,48,0.08)` light / `rgba(255,255,255,0.1)` dark), and restrained monochrome chrome so the single `#EE6018` accent carries instant visual authority.
2. **No spinners on navigation.** Every view switch, filter chip, search query, and thread open responds in `<16ms` from local SQLite state.
3. **One key per action.** Power users clear 20 items in 60 seconds using `J`/`K`, `↵`, `1`, `R`, `E`, `L`, `Z`, `⌘K`.
4. **Honest states.** Always distinguish live/synced vs. stale/offline vs. queued-in-outbox with subtle indicators — never fake freshness.
