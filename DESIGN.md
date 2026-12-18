# DESIGN.md — Dream Reverse-Engineered Design System

> **Source of truth:** Forensically extracted from `dreaminbox.ai` live production CSS (`jsx-runtime-DpYrqNiJ.css` / `renderer/src/styles.css`, `App-mOoNYwdW.css`) and interaction runtime (`App-Daa6CZLg.js`) on **December 18, 2026**.
> Every token, radius, grid track, glyph, animation curve, and shortcut below is verified directly against Dream's shipped app spec.

---

## 1. Aesthetic Direction & Emotional Target

- **Feeling:** Quiet, editorial, razor-sharp macOS-native calm — *air-traffic control disguised as warm paper and obsidian ink*.
- **Restraint rule:** 95% monochrome architecture (warm alabaster / cool pearl in Light Mode; deep graphite `#1A1C1F` in Dark Mode) so the **single vermilion accent (`#EE6018`)** carries immediate, unambiguous visual gravity for unread dots, active indicators, urgent priority, and selected actions.
- **Anti-slop mandate:** Zero generic blue Tailwind rings, zero heavy drop shadows on flat list rows, zero cluttered multi-color tag rainbows, zero layout shifts when rows collapse or drafts stream in.

---

## 2. Exact Design Tokens (Light + Dark Parity)

Both themes are first-class and toggleable cleanly via `data-theme="light" | "dark"`. **Default theme:** Light (Dream's signature calm paper aesthetic) with instant toggle to Dark (Dream's native `#1A1C1F` night window).

### 2.1 Color Tokens

```css
/* ==========================================================================
   LIGHT THEME (Dream Default — Warm Alabaster Chrome + Crisp White Panel)
   ========================================================================== */
:root[data-theme="light"] {
  color-scheme: light;

  /* Outer shell & editorial chrome */
  --color-paper: #F7F5F0;
  --color-paper-raised: #FFFFFF;
  --color-ink: #16171B;
  --color-ink-soft: #5A5C66;
  --color-ink-faint: #8A8C96;
  --color-hairline: #E4E1DA;

  /* App surfaces (inset white panel inside cool-pearl sidebar shell) */
  --app-bg: #FEFEFE;
  --app-surface: #F8F8FA;
  --app-raised: #FFFFFF;
  --app-selected: #EAEEF7;

  /* Hairlines & subtle washes (navy-tinted low-alpha — NEVER harsh grey) */
  --app-line: rgba(17, 25, 48, 0.08);
  --app-line-subtle: rgba(17, 25, 48, 0.045);
  --app-line-strong: rgba(17, 25, 48, 0.14);
  --app-wash: rgba(17, 25, 48, 0.04);
  --app-wash-strong: rgba(17, 25, 48, 0.08);
  --app-sidebar-active: rgba(22, 23, 27, 0.055);
  --app-row-hover: rgba(22, 23, 27, 0.035);
  --app-row-selected: rgba(22, 23, 27, 0.04);

  /* App text hierarchy */
  --app-text: #12182A;
  --app-dim: #4A5266;
  --app-faint: #6E7590;

  /* Semantic accents */
  --color-accent: #EE6018;
  --color-accent-soft: rgba(238, 96, 24, 0.10);
  --color-accent-text: #B8470F;
  --color-accent-underline: rgba(238, 96, 24, 0.60);
  --color-success: #2E8540;
  --color-success-soft: rgba(46, 133, 64, 0.10);
  --color-danger: #A63D2A;
  --color-danger-soft: rgba(200, 70, 50, 0.08);

  /* Brand marks (kept strictly to icon glyphs, never loud backgrounds) */
  --brand-claude: #D97757;
  --brand-teams: #5B5FC7;
  --brand-outlook: #0F6CBD;
  --brand-orca: #12182A;
  --brand-whatsapp: #25D366;
  --brand-gmail: #EA4335;

  /* Shadows */
  --shadow-window: 0 30px 70px -34px rgba(80, 40, 10, 0.40), 0 2px 6px -2px rgba(80, 40, 10, 0.08);
  --shadow-card: 0 10px 30px -18px rgba(16, 18, 27, 0.22);
  --shadow-palette: 0 30px 70px -20px rgba(40, 20, 10, 0.35);
  --shadow-toast: 0 10px 30px -10px rgba(0, 0, 0, 0.25);

  /* Avatar pastel grounds */
  --avatar-lavender: #D9D3F5;
  --avatar-sage: #CFE3DC;
  --avatar-peach: #F6D9C8;
  --avatar-stone: #F1ECE6;
}

/* ==========================================================================
   DARK THEME (Dream Native Night Window — Graphite + Vermilion)
   ========================================================================== */
:root[data-theme="dark"] {
  color-scheme: dark;

  --color-paper: #24262A;
  --color-paper-raised: #2C2F34;
  --color-ink: #EDEEF0;
  --color-ink-soft: #A8ACB3;
  --color-ink-faint: #7E838B;
  --color-hairline: #3A3D44;

  --app-bg: #1A1C1F;
  --app-surface: #222428;
  --app-raised: #2B2E33;
  --app-selected: #30333A;

  --app-line: rgba(255, 255, 255, 0.10);
  --app-line-subtle: rgba(255, 255, 255, 0.06);
  --app-line-strong: rgba(255, 255, 255, 0.19);
  --app-wash: rgba(255, 255, 255, 0.065);
  --app-wash-strong: rgba(255, 255, 255, 0.13);
  --app-sidebar-active: rgba(255, 255, 255, 0.08);
  --app-row-hover: rgba(255, 255, 255, 0.04);
  --app-row-selected: rgba(255, 255, 255, 0.065);

  --app-text: #EDEEF0;
  --app-dim: #B9BDC4;
  --app-faint: #8E939B;

  --color-accent: #EE6018;
  --color-accent-soft: rgba(238, 96, 24, 0.14);
  --color-accent-text: #F49260;
  --color-accent-underline: rgba(238, 96, 24, 0.60);
  --color-success: #7BC47F;
  --color-success-soft: rgba(123, 196, 127, 0.10);
  --color-danger: #F0705A;
  --color-danger-soft: rgba(238, 96, 24, 0.10);

  --brand-claude: #D97757;
  --brand-teams: #7B83EB;
  --brand-outlook: #4BA0E8;
  --brand-orca: #EDEEF0;
  --brand-whatsapp: #4ADE80;
  --brand-gmail: #F87171;

  --shadow-window: 0 40px 80px -30px rgba(0, 0, 0, 0.60), inset 0 2px 0 rgba(255, 255, 255, 0.04);
  --shadow-card: 0 12px 30px -16px rgba(0, 0, 0, 0.65);
  --shadow-palette: 0 30px 80px rgba(0, 0, 0, 0.55);
  --shadow-toast: 0 12px 30px rgba(0, 0, 0, 0.40);
}
```

### 2.2 Typography System

- **Primary UI Font:** `"Geist", -apple-system, BlinkMacSystemFont, sans-serif` (Variable `100–900`, antialiased)
- **Monospace Metadata / Keycaps / Status Font:** `"Geist Mono", ui-monospace, SFMono-Regular, monospace`
- **Numeric Discipline:** ALL counts, timestamps, step numbers, badge counters, and queue positions MUST use `font-variant-numeric: tabular-nums`.

| Role | Font | Size / Line-Height | Weight | Tracking | Notes |
|---|---|---|---|---|---|
| Thread H3 title | `Geist` | `21px / 1.25` | `500` | `-0.015em` | Calm, crisp — never `700` bold |
| Page H4 title (`Inbox`, `Agents`) | `Geist` | `16px / 1.2` | `400` | `-0.01em` | Quiet macOS header feel |
| Thread message body | `Geist` | `13.5px–14.5px / 21–22px` | `400` | `0` | High readability (`62–68ch` max measure) |
| Agent ask heading | `Geist` | `14.5px–16px / 1.4` | `600` | `-0.01em` | Bold only for the concrete question (`Merge the fix?`) |
| Inbox row title / sender | `Geist` | `13px / 1.3` | `400` (read) / `500` (unread) | `-0.006em` | Unread lifts `400 → 500` + `5px` orange dot |
| Inbox row preview snippet | `Geist` | `12.5px / 1.3` | `400` | `0` | `--app-faint`, single-line ellipsis |
| Sidebar nav item | `Geist` | `13px / 28px` | `400` / `500` (active) | `0` | Compact `28px` row height |
| Tabs (`Needs you`, `In progress`, `Closed`) | `Geist` | `13px / 40px` | `400`–`500` | `0` | Active bottom border `1.5px solid var(--app-text)` (or `--color-accent` in dark) |
| Monospace metadata / breadcrumbs / status | `Geist Mono` | `10.5px–11px / 16px` | `400` | `+0.08em` to `+0.10em` | `UPPERCASE` (`INBOX / THREAD TITLE`, `WORKING`, `RECOMMENDED`) |
| Keycaps (`⌘K`, `R`, `1`, `2`, `E`, `L`, `Z`) | `Geist Mono` | `10px–11px / 1` | `400`–`500` | `0` | `18–20px` min-width, `4–5px` radius, `1px solid var(--app-line-strong)` |

### 2.3 Radii & Surface Framing

- **Inset Panel Pattern (Dream's signature chrome):**
  - Outer shell uses `--app-surface` (`#F8F8FA` light / `#222428` dark) with `padding: 10px 10px 10px 0`.
  - Main content panel sits **inset inside** with `background: var(--app-bg)`, `border: 1px solid var(--app-line)`, `border-radius: 12px`, `overflow: hidden`.
- **Component Radii:**
  - App window bezel: `16px`
  - Inset main pane: `12px`
  - Message cards / reply cards / composer / command palette: `10px–11px`
  - Sidebar items / buttons / chips / row hover highlight: `7px`
  - Source logo tiles (`22×22px`): `6px`
  - Filter pills (`.ha-chip`): `12px` (full capsule)
  - Inline keycaps (`kbd`): `4px–5px`
  - Circular header icon actions (Done, Later): `50%` (`27×27px`)

---

## 3. Exact Layout & Component Anatomy

### 3.1 App Shell (`196px` Expanded / `58px` Collapsed Rail)

- **Expanded Sidebar (`196px`, default desktop):**
  - Top bar (`30px`, margin-bottom `6px`): `16px` brand mark + `13.5px` semibold name + Compose icon (`14px`) + Sidebar collapse toggle (`14px`).
  - Search trigger (`28px` height, `7px` radius, `1px solid var(--app-line-strong)`): magnifying glass `13px`, `"Search"`, right-aligned `<kbd>⌘K</kbd>`.
  - Primary nav item (`28px` height, `7px` radius, `9px` icon gap): `Inbox` + right-aligned `tabular-nums` count (`9`). Active background `var(--app-sidebar-active)`, weight `500`.
  - Section divider label (`margin: 12px 0 3px 8px`, `12px`, `--app-faint`): `Workspace`
    - `Agents` (with live running count badge when agents are active)
    - `Chats`
    - `Connections`
  - `flex: 1` spacer
  - Bottom: `Settings` (+ subtle theme toggle & sync status pulse)
- **Collapsed Icon Rail (`58px`):**
  - Centered `34×34px` rounded `8px` icon slots, `19px` icons, `6px` orange unread dot pinned `top: 6px; right: 6px` on `Inbox` / `Agents`.

### 3.2 Inbox List View

- **Header (`54px` height, `padding: 0 18px 0 20px`):**
  - Back/Forward history chevrons (`14px`, second chevron `opacity: 0.55` when disabled)
  - `<h4>Inbox</h4>` (`16px`, weight `400`, margin-left `14px`)
  - Right actions: optional Scope switcher (`All | Work | Personal`, shown ONLY when personal plug-in connected) + View density / sync indicator.
- **Tab & Filter Bar (`40px` height, `margin: 0 18px`, `border-bottom: 1px solid var(--app-line)`):**
  - Left tabs (`gap: 22px`): `Needs you` (`b` count) | `In progress` (`b` count) | `Closed` | `Hidden` (subtle, shows count + "why hidden" badges inside).
  - Right source filter chips (`margin-left: auto`, `gap: 5px`, `height: 23px`, `padding: 0 9px`, `border-radius: 12px`):
    - `All` | `[Orca/Agent icon] N` | `[Teams icon] N` | `[Outlook icon] N` | *(if enabled: `[WhatsApp] N`, `[Gmail] N`)*
    - Active chip: `border-color: rgba(17,25,48,0.22); background: rgba(22,23,27,0.035); color: var(--app-text)`.
- **Inbox Row (`height: 40px`, `padding: 0 10px 0 16px`, `border-radius: 7px`):**
  - **5-column CSS Grid:** `grid-template-columns: 22px 148px minmax(0, 1fr) 24px 52px; column-gap: 12px;`
    1. **Unread dot** (`.unread::before`, `left: 5px`, `5×5px` circle, `--color-accent`) + **Source Tile** (`22×22px`, `6px` radius, `1px solid var(--app-line)`, `12px` crisp glyph).
    2. **Sender + Context** (`13px`, nowrap): `<b>Sender / Agent</b>` + `<em>#channel or workspace</em>` in `--app-faint`.
    3. **Subject + Preview** (`gap: 9px`, single-line): `<b>Subject</b>` (underlined on keyboard-selected row!) + `<em>One-line body or agent question</em>` in `12.5px --app-faint`.
    4. **Priority 4-Bar Meter** (`.ha-bars`, `gap: 1.5px`, `height: 11px`, `width: 2.5px` bars at heights `3px / 5px / 8px / 11px`): active bars `#4F5159` (light) / `#EDEEF0` (dark); `level 4 (Urgent)` lights ALL 4 bars in `#EE6018`!
    5. **Relative Age** (`12px`, `--app-dim`, right-aligned, `tabular-nums`, e.g., `2 min`, `1 hr`).
  - **Row dismissal animation:** `height: 40px → 0; opacity: 1 → 0;` over `450ms cubic-bezier(.2, .8, .2, 1)`.

### 3.3 Thread View (Two Specialized Variants Inside One Unified Shell)

- **Top Breadcrumb & Action Bar (`height: 54px`, `border-bottom: 1px solid var(--app-line)`):**
  - Left: sidebar toggle + back/forward chevrons + uppercase mono breadcrumb `INBOX / THREAD TITLE` (`10.5px Geist Mono`, tracking `0.10em`).
  - Right (`gap: 8px`):
    - Queue position (`1 OF 9` mono) + Up/Down thread chevrons
    - Circular **Done** button (`27×27px`, double-check icon, hover dark pill tooltip `"Done"` sliding from left)
    - Circular **Later / Snooze** button (`27×27px`, clock icon)
    - Priority pill (`28px` height, `7px` radius, 4-bar meter + label e.g. `High`)
    - More menu (`28×28px`, `...` dots)
- **Centered Editorial Reading Column:** `padding: 22px 13% 96px` (scales down cleanly on narrower panes to `max-width: 720px; margin: 0 auto`).

#### Variant A: Human Thread (Teams / Outlook / WhatsApp / Gmail)
1. **Title (`21px`, weight `500`)** + **Meta row (`12px`, `--app-dim`)**: source icon + location (`#engineering on Teams` / `Email on Outlook`) + pill badge (`Asks you` or `Mentions you` with `11px` radius & `1px solid var(--app-line-strong)`).
2. **Incoming Message Card** (`1px solid var(--app-line)`, `11px` radius, `padding: 12px 14px 14px`): `22px` circular avatar + bold name + faint timestamp (`10:52am`) + `13.5px / 21px` body text.
3. **Proactive AI Reply Draft Card** (`margin-top: 16px`, `11px` radius, `box-shadow: var(--shadow-card)`):
   - Header: your `22px` avatar + `<b>Reply</b>` + `to Maya Chen` / `in #engineering`.
   - Loading state: shimmer text `"Drafting a reply in your words"` (`linear-gradient` animated across text at `1.8s linear infinite`).
   - Ready state: editable draft textarea + subtle footer (`42px` height, `border-top: 1px solid var(--app-line)`, `background: rgba(22,23,27,0.025)`):
     - `Aa` formatting toggle · `[Agent mark] Drafted locally` · `Discard` · `Send ⌘↵` button (`28px`, `7px` radius, `1px solid var(--app-line-strong)`).
4. **Bottom Floating Agent Instruction Bar** (`position: absolute; left: 13%; right: 13%; bottom: 14px; height: 38px; border-radius: 10px; background: var(--app-surface)`):
   - `"What should the agent do next?"` + right-aligned `<kbd>R</kbd>`.

#### Variant B: Orca Agent Thread (and Unified Agent Flow Cards)
1. **Title (`21px`)** + **Left-bordered Status Callout** (`padding-left: 12px; border-left: 2px solid var(--app-line-strong); font-size: 12.5px; color: var(--app-dim)`) — e.g., `Fixed the crash Leo reported. All 48 tests pass.`
2. **Agent Question & Context** (`14.5px` semibold heading `Merge the fix?` + `14px/22px` explanation) OR **Numbered Decision Options Box** (`.tdo`, `10px` radius, `1px solid var(--app-line)`):
   - Header (`10.5px` uppercase mono `--app-faint`): `SEND IT TO ALEX?`
   - Option rows (`.or`): `<kbd>1</kbd> Looks good, send it  recommended` · `<kbd>2</kbd> Make it shorter`. Selecting `1` tints the row `rgba(238,96,24,0.12)` and fills keycap `#EE6018` with white text.
3. **Live Tool-Step Checklist** (`.ha-steps`, indented `28px` under agent avatar):
   - Each step (`26px` height, `gap: 9px`, `13px`): `16px` icon slot transitions smoothly from spinning ring (`0.9s linear infinite`) to crisp `#2E8540` checkmark (`ha-tick`), swapping present-tense (`Running the tests`) → past-tense muted (`Ran the tests`).
   - Final completion summary paragraph (`margin-top: 10px`).
4. **Collapsible → Expandable Agent Composer** (`left: 13%; right: 13%; bottom: 14px`):
   - **Resting (`38px`):** `Reply…` + right-aligned `Model name` + `<kbd>R</kbd>`.
   - **Focused/Expanded (`11px` radius, `--shadow-card`):** `min-height: 66px` text area + bottom control bar (`gap: 6px`):
     - `[bars] Medium` (effort chip, `26px`, `7px` radius)
     - `[shield] Auto` (permission mode chip)
     - `[agent icon] Opus / Gemini` (model/session chip — in **Unified Flow**, shows `→ Claude · billing-api` target selector!)
     - Paperclip attach (`26×26px`)
     - Solid dark primary split button (`#16171B` light / `#EDEEF0` dark, `height: 28px`, `border-radius: 7px`): `Send ⌘↵ | ▾`.

### 3.4 Status Glyphs (`.gl` — `12×12px` Universal Language)

| State | Visual Recipe | Meaning |
|---|---|---|
| `waiting` / `needs_you` | Solid filled `#EE6018` circle | Human decision or reply needed now |
| `working` / `in_progress` | `1.5px solid #EE6018` circle with right-half filled `#EE6018` + `k-breathe 1.6s` | Agent actively executing tools |
| `blocked` / `paused` | Hollow `1.5px solid #EE6018` ring | Agent hit permission gate or error |
| `later` / `snoozed` | `1.5px dashed var(--app-faint)` circle | Snoozed until scheduled time |
| `queued` | Hollow `1.5px solid var(--app-faint)` ring | Pending in background queue |
| `done` / `closed` | Solid filled `var(--app-faint)` circle | Completed / archived |

### 3.5 Command Palette (`⌘K`)

- Centered modal overlay (`width: min(520px, calc(100% - 32px))`, `top: 60px`, `background: var(--app-raised)`, `border: 1px solid var(--app-line-strong)`, `border-radius: 10px`, `box-shadow: var(--shadow-palette)`).
- Open/close transition: `opacity 180ms ease, transform 180ms cubic-bezier(.2,.8,.2,1)` (`translateY(-8px) scale(0.98) → none`).
- Search input bar (`height: 56px`, `17px` text, `"Search threads or type a command…"`, right `<kbd>ESC</kbd>`).
- Command rows (`height: 38px`, `padding: 0 18px`): `›` chevron (turns `#EE6018` when selected) + label + right-aligned mono keycap. Active row gets `var(--app-wash)` + optional `2px` `#EE6018` left bar.
- Footer (`10px` uppercase mono `--app-faint`): `↑ ↓ move   ↵ select`.

---

## 4. Motion Choreography & Keyboard Feedback

### 4.1 Canonical Easing Curves (Extracted from Dream)
- **Primary UI entrance / slide / collapse:** `cubic-bezier(0.2, 0.8, 0.2, 1)` (`350ms–450ms`)
- **Snappy card / pop reveal:** `cubic-bezier(0.16, 1, 0.3, 1)` (`350ms–550ms`)
- **List reorder / FLIP layout morph:** `cubic-bezier(0.6, 0, 0.2, 1)` (`620ms`)
- **Micro-hover / background tint:** `150ms–250ms ease`
- **All motion MUST respect `@media (prefers-reduced-motion: reduce)`** and remain 100% interruptible mid-flight (verify with `interrupt-ui`).

### 4.2 Keyboard Shortcuts Contract

| Key | Action | Feedback |
|---|---|---|
| `⌘K` | Open Command Palette (search threads + commands) | Palette pops in `180ms` |
| `J` / `↓`, `K` / `↑` | Move selection in Inbox or Thread list | Row wash + title underline |
| `↵` | Open selected thread | List fades out, thread rises `6px → 0` |
| `Esc` / `[` | Return to Inbox list / close overlay | Smooth back transition |
| `R` | Focus Reply / Agent Composer | Mini bar expands into full composer |
| `1` / `2` | Trigger primary/secondary drafted option | Accent highlight + toast |
| `⌘↵` | Send reply / dispatch to Orca agent | Toast (`Sent to …`) + optional 5s `Undo Z` |
| `E` | Mark Done & advance to next item | Row collapses `40px → 0`, count decrements |
| `L` | Snooze / Later (until tomorrow / custom) | Row collapses + toast |
| `Z` | Undo last triage or queued send | Restores row/cancels outbox dispatch |
| `⌘⇧O` | Toggle Orca Mode (`Unified Flow` ↔ `Agent Chats`) | Instant segmented transition, zero scroll loss |
| `⌘⇧D` | Toggle Light / Dark theme | Instant CSS custom property swap |

### 4.3 Tactile HUD & Toast
- **Keypress HUD (optional power-user mode / subtle confirmation):** Bottom-right pill `rgba(22,23,27,0.88)` with `30×30px` white keycap + label.
- **Toast:** Bottom-center floating card (`--app-raised`, `10px` radius, `7px` green dot `#2E8540` + message + `<kbd>Z</kbd> Undo`).
