# Grindstone — Project Vision & Product Specification

## Overview
Grindstone is a focused, lightweight native macOS start/stop time tracker and daily time-blocking planner designed to stay quietly visible while you work, capture both live tracked sessions and manual blocks across the full day, and produce complete, read-only daily and historical reports (including LLM-ready Markdown exports).

---

## 1. General Concepts

### Platform & Distribution
- **Platform:** macOS only, targeting the latest macOS release (macOS 27.2 SDK / Xcode 27.2).
- **App Presence:** Standard Dock application (no Menu Bar item).
- **Distribution:** Built for Mac App Store distribution with **App Sandbox** enabled from the start.
- **Data Storage:** Local-only persistence (no cloud sync).
- **Monetization / Trial *(Deferred)*:** Planned as a free app with a trial period. Post-trial behavior and StoreKit integration are explicitly **deferred to a future milestone**.

### Visual Design, Per-Task Colors & Window Architecture
- **Style:** Modern Apple Human Interface Guidelines (HIG) with neutral tones and automatic Light/Dark mode support.
- **Color System:**
  - **Per-Task Colors:** Each Task has its own configurable color (picked in the Task Editor, with a distinct default color automatically chosen from a curated palette for each new task — avoiding gray and amber).
  - **Dynamic Reflection:** Recorded tracked sessions always reflect their associated Task's **current** color (falling back to a saved color snapshot only if the task was deleted).
  - **Pause Color:** Default **Muted Amber** (configurable in Preferences → Appearance; gray/amber tones are reserved for paused intervals on the Planner timeline).
  - **Manual Block Style:** Consistent, less vibrant neutral fill with a **dashed border** to stay clearly distinct from tracked Task blocks.
- **Window Architecture & App Launch:**
  - **Unified Main Window:** Single resizable window combining the **Timer panel on top**, the scrollable 24-hour **Planner panel** directly below it, and **Today's Report / Past Reports** triggers pinned at the bottom. Opens by default along the **top-right edge** of the screen. **Always on Top ("Sticky")** is enabled by default (`true`), floating above other applications and visible across macOS Spaces and full-screen apps (toggleable via both the quick **Pin button** and **Preferences**, kept in sync).
  - **Secondary Windows:** New Task / Edit Task windows, Today's Report, Past Reports (calendar), and Day Report windows open as **standard macOS windows** (non-floating).
  - **Preferences:** Opens via the standard macOS Settings window (`⌘,`).

### Shared Time Model & Session Integrity
- **Historical Integrity:** Recorded tracked sessions store both a reference to their `taskID` (so they dynamically reflect the task's current color) and a `taskNameSnapshot` / color fallback so deleting a task never corrupts historical reports or Planner blocks.
- **Minimum Tracked Duration:** Accidental timer starts under **1 minute** (`< 60s` active elapsed time) are automatically ignored and not logged when stopping or switching tasks.
- **Pause Interval Tracking:** Pausing a running timer keeps the session open, stretches its wall-clock span on the Planner with muted-amber Pause bands, and records each pause interval (start–end) of **1 minute or longer** for complete reporting. Any pause under 1 minute is automatically dropped.
- **Strict Non-Overlap:** No two blocks may overlap on the daily timeline. Manual edits and tracked-block resizes clamp against neighboring blocks, and collisions between a running timer and a scheduled manual block are resolved interactively via a user prompt.
- **Midnight Continuity:** If a pushed manual block crosses midnight (`12:00 AM`), it splits cleanly so the overflow becomes its own block starting at `12:00 AM` on the next day.

### Reports & LLM-Ready Markdown Export *(Read-Only)*
Shared across the Timer and Planner, designed to capture a complete, accurate record of the user's day suitable for downstream LLM analysis. Reports are **read-only** — all editing and deleting of both tracked sessions and manual blocks happens in the **Planner View**.
- **Today's Report:**
  - Standard read-only window displaying today's tracked sessions (≥ 1 min) and elapsed Manual Blocks (`endedAt <= now`) inline in chronological order, clearly distinguishing Manual Blocks from tracked Task sessions.
  - **Daily Summary:**
    - **Tracked Work:** Total tracked duration and session count.
    - **Other Work (Manual):** Separate total duration and block count for elapsed manual blocks.
    - **Paused:** Total paused duration when mid-session pauses occurred.
  - **Row Details (Read-Only):**
    - **Tracked Session Rows:** Task's current color dot, task name, start–end timestamps, active duration, recorded pause periods/totals (when paused), and Session Notes.
    - **Manual Block Rows:** Distinct dashed manual indicator and `"Manual"` badge, activity description, start–end timestamps, and duration.
  - **Markdown Export:** An **Export Markdown** button opens a sheet displaying the day's heading, daily totals (Tracked Work, Other Work, and Paused), and a GitHub Flavored Markdown table (`Time`, `Task`, `Type`, `Duration`, `Notes`) structured for clean LLM ingestion and ready to copy in one click via **Copy All**.
- **Past Reports:**
  - Standard window displaying a monthly calendar widget.
  - Days containing one or more recorded tracked sessions or elapsed manual blocks are visually highlighted.
  - Clicking a highlighted day opens a read-only Day Report window for that date using the same layout, summary, and Markdown export as Today's Report (gracefully displaying any legacy historical entries if present).

### Preferences (`⌘,`)
Organized into three clean macOS Settings tabs:
- **General:** Always on top (synced with main window pin button), Launch at login.
- **Appearance:** Custom Pause color (default Muted Amber; gray/amber reserved for pauses) and Default new task color.
- **Shortcuts:** Configurable global keyboard shortcuts with sensible `⌃⌥` defaults:
  - Start / Pause: `⌃⌥P`
  - Stop & Log: `⌃⌥F`
  - Discard: `⌃⌥R`
  - Show / Hide Window: `⌃⌥G`
  - Toggle Always-on-Top Pin: `⌃⌥T`

---

## 2. Timer

### 1. Tasks & Task Dropdown
- Located at the top of the main pane.
- **Task Model:**
  - Task name
  - Per-task color (distinct default color automatically assigned for each new task, editable via color picker)
- **First-Launch Default:** Pre-populates a default task (e.g., `Focus`, default Blue).
- **Dropdown UX (HIG-styled custom popover):**
  - Pinned top action: **New Task…** — opens a dedicated window with an inline editable title field (`New Task` placeholder, auto-focused) and a color picker with preset swatches + custom color selector.
  - Lists all saved tasks with their color dot; each row displays inline **Edit** and **Delete** icon buttons.
  - **Edit:** Opens the same task editor window to edit the task's name and color (color updates immediately across the Timer, Planner, and Reports).
  - **Delete:** Removes the task from the list. If the deleted task was active, automatically selects another task (or shows an empty prompt to create a new task if none remain).
- **Switching Tasks Mid-Session:**
  - If a session is active with elapsed time **≥ 1 minute**, stops and logs the current session with its actual elapsed duration and recorded pause intervals. (Sessions under 1 minute are discarded without logging.)
  - Loads the newly selected task at `00:00` and waits **paused** (does **not** auto-start).

### 2. Elapsed Timer Card & Session Notes
- Below the task dropdown:
  - **Active Task Card:** Styled with the selected Task's color.
    - Displays the **active Task Name** prominently.
    - Displays a subtle **status badge** (`Ready`, `Tracking`, or `Paused`).
    - **Elapsed Time Display:** Large, crisp monospaced count-up readout (`MM:SS`, automatically expanding to `H:MM:SS` at 1 hour and above).
  - **Session Notes:** A compact, subtle note field below the timer card allows jotting down what you're working on during an active session; notes are saved onto the session when stopped and can be edited later in the Planner View.

### 3. Timer Controls & Footer
Three buttons with appropriate icons underneath the timer:
1. **Discard:** Resets the current timer to `00:00`, discards any elapsed time and pause history (does **not** log a session), and preserves any draft session note.
2. **Start / Pause / Resume:** Displays **Start** at `00:00`, **Pause** while tracking, and **Resume** when paused partway through. Pausing keeps the session open and records the pause interval (`pausedAt`–`resumedAt`).
3. **Stop & Log:** Immediately ends the current session, writes the tracked block (with active duration, pause intervals, and notes) to the Planner and Reports if active elapsed time is **≥ 1 minute** (ignoring accidental starts `< 1 minute`), clears the note, and resets to `00:00`.
- **Footer Actions:** Pinned at the bottom of the main window, quick triggers for **Today's Report** and **Past Reports**.

### 4. Lifecycle
- **System Sleep:** Automatically pauses a running timer when the Mac goes to sleep.
- **App Quit & Relaunch:** Persists the in-progress count-up timer state (selected task, elapsed seconds, `startedAt`, active pause timestamp, recorded pause history, and session notes) as paused on quit and restores it exactly where the user left off upon relaunch.

---

## 3. Planner

### 1. Timeline Layout & Scope
- **Full 24-Hour Day View:** Appointment-style vertical time-blocking timeline spanning **12:00 AM – 12:00 AM** for **Today** (single-day view for now).
- **Initial Scroll & Current Time Indicator:** Automatically scrolls to the current time when first opened and displays a live horizontal **current time indicator** line.
- **Dual Purpose (Back-fill & Short-Term Planning):** Users can log work in **earlier/past** gaps of the day (ensuring complete daily reports for LLM analysis) as well as schedule **future** manual blocks for short-term planning.

### 2. Tracked Timer Blocks on the Timeline
- **Per-Task Styling & Live Growth:**
  - Completed tracked sessions render in their Task's current color with a solid border and vibrant left accent bar.
  - A **currently active** session (running or paused) starts at `startedAt` and **grows live downward to `now`** (no future projection tail).
- **Mid-Session Pause Bands:**
  - Pausing mid-session stretches the block across wall-clock time and renders each pause interval inline as a distinct band in the user's configured **Pause color** (default Muted Amber).
- **Editing & Management in the Planner:**
  - Because Reports are read-only, tracked blocks are editable directly in the Planner View:
    - **Click (Inspector / Edit Popover):** Edit **Session Notes**, **reassign Task** (updates task name & color), or **Delete** the session.
    - **Resize:** Drag the top or bottom edge in 5-minute increments (clamped cleanly against neighboring blocks, ≥ 1 minute minimum) to trim/adjust start or end times (e.g., if you forgot to hit Stop on time).
    - **Context Menu & Hover Actions:** Quick Edit and Delete actions directly on completed tracked blocks.

### 3. Manual Time Blocks
- **Visual Style:** Distinct from tracked Task blocks — rendered with a **dashed border** and a **less vibrant** neutral fill so tracked work stands out immediately from manual entries.
- **Drag-to-Create:**
  - Users drag a selection box over any empty past or future span of the timeline to enclose the desired time period.
  - Snaps to **5-minute increments**, enforces a **5-minute minimum duration**, and clamps cleanly against neighboring blocks so overlaps cannot occur.
  - Immediately presents a text field for describing the work done/planned in that block. Leaving the field blank saves the block as **`"Untitled"`**, editable at any time.
- **Editing & Management:**
  - **Edit:** Click/double-click to edit the block's description text.
  - **Resize:** Drag the top or bottom edge in 5-minute increments (clamped against neighboring blocks, ≥ 5 minutes).
  - **Move:** Drag the block to another open slot in 5-minute increments (preventing overlap).
  - **Delete:** Delete via context menu, inline action, or `Delete` / `Backspace`.
- **Copy & Floating Snap Placement:**
  - Triggered via **right-click context menu**, **inline copy icon**, **keyboard shortcuts (`⌘C` / `⌘V`)**, or **`⌥`-drag**.
  - The newly copied block **floats over the timeline**, following the mouse cursor, and snaps only into open gaps **large enough to fit its duration** (5-minute increments). **Click** drops it into a valid gap; **`Esc`** cancels placement.

### 4. Interactive Collision Handling (Running Timer vs. Scheduled Manual Block)
- **No Overlapping Blocks:** The timeline enforces strict non-overlap across all tracked and manual blocks.
- **1-Minute Advance Prompt:**
  - When a running timer reaches **1 minute before** an upcoming scheduled manual block's start time (`now >= block.startedAt - 60s`), Grindstone prompts the user for how to handle the upcoming block while **keeping the timer running** so no tracked time is lost:
    1. **Stop & Log Timer:** Ends and logs the current tracked session cleanly right before the scheduled block (capped at the manual block's start time if the user responds slightly after it began).
    2. **Keep Tracking & Push Block Forward:** Approves pushing that scheduled manual block forward incrementally as `now` advances past it, **cascading** any subsequent colliding manual blocks forward and **splitting across midnight (`12:00 AM`)** into the next day if needed.
    3. **Keep Tracking & Delete Scheduled Block:** Deletes the skipped scheduled manual block and continues tracking uninterrupted.

---

## Deferred Items
- **Trial & Monetization:** Free app with trial period; post-trial behavior, paywall UX, and StoreKit 2 purchase flow are deferred until after core functionality is complete.
