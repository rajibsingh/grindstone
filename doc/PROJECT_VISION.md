# Grindstone — Project Vision & Product Specification

## Overview
Grindstone is a focused, lightweight native macOS start/stop time tracker, daily time-blocking planner, and Area-organized task manager designed to stay quietly visible while you work, capture live tracked sessions, annotated manual blocks, and completed tasks across the full day, and produce complete, read-only daily and historical reports (including LLM-ready Markdown exports).

---

## 1. General Concepts

### Platform & Distribution
- **Platform:** macOS only, targeting the latest macOS release (macOS 27.2 SDK / Xcode 27.2).
- **App Presence:** Standard Dock application (no Menu Bar item).
- **Distribution:** Built for Mac App Store distribution with **App Sandbox** enabled from the start.
- **Data Storage:** Local-only persistence (no cloud sync).
- **Monetization / Trial *(Deferred)*:** Planned as a free app with a trial period. Post-trial behavior and StoreKit integration are explicitly **deferred to a future milestone**.

### Areas, Visual Design & Color System
- **Style:** Modern Apple Human Interface Guidelines (HIG) with neutral tones and automatic Light/Dark mode support.
- **Areas (Shared Category & Color System):**
  - **User-Defined Areas:** Each Area has a **name** and a **highlight color** (picked from a curated non-gray/non-amber palette or custom color picker) that color-codes all Activities, Tasks, and associated Manual Time Blocks assigned to it.
  - **Starter Areas & Undeletable Default:** First launch seeds a starter set of Areas — **`General`** (marked as the default fallback Area), **`Academic`**, **`Artistic`**, **`Family`**, **`Health`**, and **`Professional`** — each assigned a distinct color. The default Area's name and color can be edited freely, but it **cannot be deleted** (clearly indicated in the UI with a lock badge/note).
  - **Required Association & Deletion Fallback:** Every Activity and every Task must belong to an Area. Existing legacy Activities automatically migrate to the default Area. Deleting any non-default Area automatically reassigns its Activities, Tasks, and associated Manual Time Blocks to the default fallback Area.
  - **Area Dropdown UX (HIG-styled custom popover):** Mirrors the Activity dropdown — lists Areas alphabetically by name with color dots, pins **New Area…** at the top (opening a dedicated New/Edit Area window adjacent to the main window), and provides inline **Edit** and **Delete** icons (with a non-deletable lock indicator on the default Area). For optional associations (Manual Time Blocks), also offers a **None (Neutral)** option.
- **Dynamic Color Reflection:**
  - **Activities & Tracked Sessions:** Activities inherit their highlight color from their assigned Area (no separate per-activity color). Recorded tracked sessions always reflect their Activity's current Area color and Area name (falling back to saved snapshots only if the activity was deleted).
  - **Pause Color:** Default **Muted Amber** (configurable in Preferences → Appearance; gray/amber tones are reserved for paused intervals on the Planner timeline).
  - **Manual Block Style:** Rendered with a **dashed border** and a **softer translucent fill** so manual/unplanned blocks remain visually distinct from solid-bordered tracked Activity blocks — tinted with their associated Area's highlight color when an Area is assigned, or neutral gray when unassigned.

### Window Architecture & App Launch
- **Unified Main Window:** Single resizable window combining:
  - **Left Column:** **Timer panel** pinned on top, scrollable 24-hour **Planner panel** in the middle, and **View Report** footer pinned at the bottom.
  - **Right Column *(Collapsible)*:** **Tasks pane** synced to the Planner's currently viewed day, toggleable via the top-bar sidebar button or **View → Show/Hide Tasks Pane** (`⌘\`). Visibility persists across launches, and expanding/collapsing resizes the window while keeping its right edge anchored on screen.
  - Opens by default along the **top-right edge** of the screen. **Always on Top ("Sticky")** is enabled by default (`true`), floating above other applications and visible across macOS Spaces and full-screen apps (toggleable via both the quick **Pin button** and **Preferences**, kept in sync).
- **Secondary Windows:** New/Edit Activity windows, New/Edit Area windows, the single reusable Daily Report window, Past Reports (accessible via the **Reports** menu bar menu), and Preferences open as **standard macOS windows** (non-floating), positioned **adjacent to the main window** — to its **left** by default, flipping to its **right** if there isn't enough room on the left.
- **New Task Popup Window (`⌘N`):** Opens as a **floating popup window centered directly on top of the main window** (elevated above the main window even when Always on Top is enabled), triggered via **File → New Task…** (`⌘N`) or the **`+` icon button** at the top of the Tasks pane.
- **Preferences:** Opens via the standard macOS Settings window (`⌘,`).

### Shared Time Model & Session Integrity
- **Historical Integrity:** Recorded tracked sessions store both `activityID` (to reflect the Activity's current Area color and name dynamically) and `activityNameSnapshot`, `areaNameSnapshot`, and color fallback snapshots so deleting an activity never corrupts historical reports or Planner blocks. Similarly, completed task records snapshot task name, description, and fallback Area info so editing or deleting recurring tasks preserves past history.
- **Minimum Tracked Duration:** Accidental timer starts under **1 minute** (`< 60s` active elapsed time) are automatically ignored and not logged when stopping or switching activities.
- **Pause Interval Tracking:** Pausing a running timer keeps the session open, stretches its wall-clock span on the Planner with muted-amber Pause bands, and records each pause interval (start–end) of **1 minute or longer** for complete reporting. Any pause under 1 minute is automatically dropped.
- **Strict Non-Overlap:** No two blocks may overlap on the daily timeline. Manual edits and tracked-block resizes clamp against neighboring blocks, and collisions between a running timer and a scheduled manual block are resolved interactively via a user prompt.
- **Midnight Continuity:** If a pushed manual block crosses midnight (`12:00 AM`), it splits cleanly so the overflow becomes its own block starting at `12:00 AM` on the next day, preserving its Area and Notes.

### Reports & LLM-Ready Markdown Export *(Read-Only)*
Shared across the Timer, Planner, and Tasks modules, designed to capture a complete, accurate record of the user's day suitable for downstream LLM analysis. Reports are **read-only** — editing and deleting happen in the **Planner View** and **Tasks Pane**.
- **View Report (Single Reusable Day Report Window):**
  - Pinned at the bottom of the Planner view (and accessible via **Reports → View Report** in the menu bar, `⌘⇧R`). Opens a single reusable read-only Day Report window for whichever day is currently shown in the Planner pager (replacing the displayed day when triggered for another date).
  - **Today & Past Days:** Displays that day's tracked sessions (≥ 1 min) and elapsed Manual Blocks (`endedAt <= now`) inline in chronological order, followed by a **Completed Tasks** section for tasks completed on that day, with daily totals for **Tracked Work**, **Sessions**, **Other Work (Manual)**, **Paused** time, and **Tasks Done**.
  - **Future Days:** Remains enabled and displays **Scheduled Work** (scheduled manual blocks planned for that future day) only.
  - **Row Details (Read-Only):**
    - **Tracked Session Rows:** Area highlight color dot, activity name, Area badge, start–end timestamps, active duration, recorded pause periods/totals (when paused), inline completed tasks owned by that session (when present), and Session Notes.
    - **Manual / Scheduled Block Rows:** Dashed indicator (tinted with Area color if assigned), block title, Area badge (when assigned), `"Manual"` (or `"Scheduled"` on future days) badge, start–end timestamps, inline completed tasks owned by that block (when present), Notes (when present), and duration.
    - **Completed Task Rows (Standalone):** Area-colored checkmark, task name, Area badge, recurring indicator (when recurring), and task description (when present). Lists **only standalone completed tasks** — tasks completed as part of a Tracked Session or Manual Block appear under their owning block instead of being duplicated at the bottom.
  - **Markdown Export:** An **Export Markdown** button opens a sheet displaying the day's heading, daily summary metrics (including total completed task count across Tracked Sessions, Manual Blocks, and standalone tasks), a GitHub Flavored Markdown work log table (`Time`, `Area`, `Activity`, `Type`, `Duration`, `Tasks`, `Notes`) with a dedicated `Tasks` column for tasks owned by Tracked Sessions and Manual Blocks, and a `## Completed Tasks` table (`Task`, `Area`, `Notes`) listing standalone completed tasks, ready to copy in one click via **Copy All**.
- **Past Reports *(Menu Bar — Reports → Past Reports…, `⌥⌘R`)*:**
  - Standard window displaying a monthly calendar widget highlighting days with recorded tracked sessions or elapsed manual blocks (days with only completed tasks are not highlighted).
  - Clicking a highlighted day opens that date in the single Day Report window.

### Preferences (`⌘,`)
Organized into three clean macOS Settings tabs:
- **General:** Always on top (synced with main window pin button), Launch at login.
- **Appearance:** Custom Pause color (default Muted Amber; gray/amber reserved for pauses) and **Default new area color**.
- **Shortcuts:** Configurable global keyboard shortcuts with sensible `⌃⌥` defaults:
  - Start / Pause: `⌃⌥P`
  - Stop & Log: `⌃⌥F`
  - Discard: `⌃⌥R`
  - Show / Hide Window: `⌃⌥G`
  - Toggle Always-on-Top Pin: `⌃⌥T`

---

## 2. Timer

### 1. Activities & Activity Dropdown
- Located at the top of the main left column (beside the Tasks pane toggle and Always-on-Top pin button).
- **Activity Model:**
  - Activity name
  - Required **Area** association (determines the Activity's highlight color dynamically)
- **First-Launch Default:** Pre-populates a default activity (`Focus`) assigned to the default `General` Area.
- **Dropdown UX (HIG-styled custom popover):**
  - Pinned top action: **New Activity…** — opens a dedicated window (adjacent to the main window) with an inline editable title field (`New Activity` placeholder, auto-focused) and an **Area dropdown** (including **New Area…** at the top).
  - Lists all saved activities **grouped by Area, sorted alphabetically by Area name**, with each activity displaying its Area's color dot plus inline **Edit** and **Delete** icon buttons.
  - **Edit:** Opens the same activity editor window to edit the activity's name and Area (color and Area updates propagate immediately across the Timer, Planner, and Reports).
  - **Delete:** Removes the activity from the list. If the deleted activity was active, automatically selects another activity (or shows an empty prompt to create a new activity if none remain).
- **Switching Activities Mid-Session:**
  - If a session is active with elapsed time **≥ 1 minute**, stops and logs the current session with its actual elapsed duration and recorded pause intervals. (Sessions under 1 minute are discarded without logging.)
  - Loads the newly selected activity at `00:00` and waits **paused** (does **not** auto-start).

### 2. Elapsed Timer Card & Session Notes
- Below the activity dropdown:
  - **Active Activity Card:** Styled with the selected Activity's Area color.
    - Displays the **active Activity Name** prominently.
    - Displays a subtle **status badge** (`Ready`, `Tracking`, or `Paused`).
    - **Elapsed Time Display:** Large, crisp monospaced count-up readout (`MM:SS`, automatically expanding to `H:MM:SS` at 1 hour and above).
  - **Session Notes:** A compact, subtle note field below the timer card allows jotting down what you're working on during an active session; notes are saved onto the session when stopped and can be edited later in the Planner View.

### 3. Timer Controls & Footer
Three buttons with appropriate icons underneath the timer:
1. **Discard:** Resets the current timer to `00:00`, discards any elapsed time and pause history (does **not** log a session), and preserves any draft session note.
2. **Start / Pause / Resume:** Displays **Start** at `00:00`, **Pause** while tracking, and **Resume** when paused partway through. Pausing keeps the session open and records the pause interval (`pausedAt`–`resumedAt`). Starting/resuming while viewing another day in the Planner snaps the Planner back to Today so the live growing block is visible.
3. **Stop & Log:** Immediately ends the current session, writes the tracked block (with active duration, pause intervals, Area snapshot, and notes) to the Planner and Reports if active elapsed time is **≥ 1 minute** (ignoring accidental starts `< 1 minute`), clears the note, and resets to `00:00`.
- **Footer Action:** Pinned at the bottom of the left column, a **View Report** button opens the Day Report for whichever day is currently shown in the Planner.

### 4. Lifecycle
- **System Sleep:** Automatically pauses a running timer when the Mac goes to sleep.
- **App Quit & Relaunch:** Persists the in-progress count-up timer state (selected activity, elapsed seconds, `startedAt`, active pause timestamp, recorded pause history, and session notes) as paused on quit and restores it exactly where the user left off upon relaunch.

---

## 3. Planner

### 1. Timeline Layout, Day Pager & Scope
- **Full 24-Hour Day View with Back/Forth Day Pager:** Appointment-style vertical time-blocking timeline spanning **12:00 AM – 12:00 AM**, with `<` and `>` pager buttons in the header to step backward and forward across previous and future days (updating the header eyebrow between `TODAY`, `YESTERDAY`, `TOMORROW`, and weekday names). Changing days updates both the Planner timeline and the right-hand Tasks pane in lockstep.
- **Initial Scroll, Preserved Scroll & Quick Return:** Automatically scrolls to the current time when first opened and displays a live horizontal **current time indicator** line on Today. Paging between days preserves the current vertical scroll position; the `Now` button switches to `Today` on other days to jump back to Today and scroll to `now`. Starting the timer or crossing midnight automatically snaps back to Today so the active growing block stays visible.
- **Full Editing Across Days:** Users can log and edit work on past, current, and future days (creating/editing/moving/resizing/deleting manual blocks and editing/resizing/deleting tracked sessions). Copy/paste state clears when changing days (no cross-day copy/paste).

### 2. Tracked Timer Blocks on the Timeline
- **Area-Colored Styling & Live Growth:**
  - Completed tracked sessions render in their Activity's current Area color with a solid border and vibrant left accent bar.
  - A **currently active** session (running or paused) starts at `startedAt` and **grows live downward to `now`** (no future projection tail).
- **Mid-Session Pause Bands:**
  - Pausing mid-session stretches the block across wall-clock time and renders each pause interval inline as a distinct band in the user's configured **Pause color** (default Muted Amber).
- **Creating, Editing & Deleting Timed Entries in the Planner:**
  - Because Reports are read-only, completed tracked blocks are fully manageable directly in the Planner View (while actively running/paused live blocks remain controlled by the Timer pane):
    - **Create:** Click **Add Timed** in the Planner toolbar or right-click empty timeline space (**Add Timed Session Here…**) to log a new timed Activity session with an Area-grouped Activity picker, exact Start/End time pickers (validated against overlaps and ≥ 1 min), and optional Session Notes.
    - **Select & Edit:** Click to select, or double-click / click the Edit icon / right-click **Edit Session…** to open the inspector popover and edit **Activity**, exact **Start / End times** (validated against overlaps; pause intervals remain read-only), or **Session Notes**.
    - **Drag-to-Move:** Drag a completed timed block vertically to any open gap (snaps in 5-minute increments, clamps against neighbors, and shifts pause intervals along with the block).
    - **Resize:** Drag the top or bottom edge in 5-minute increments (clamped cleanly against neighboring blocks, ≥ 1 minute minimum) to trim/adjust start or end times.
    - **Delete (with Confirmation):** Delete via hover trash icon (including a floating action pill on very short blocks), inspector popover, context menu, or `Delete` / `Backspace` key while selected — always presenting a confirmation prompt before deleting.

### 3. Manual / Unplanned Time Blocks
- **Visual Style:** Distinct from tracked Activity blocks — rendered with a **dashed border** and a **softer translucent fill**, tinted in the assigned **Area's highlight color** (with Area indicator/badge) when associated with an Area, or neutral gray when unassigned. Displays a note indicator or preview when notes are attached.
- **Drag-to-Create & Context Menu Creation:**
  - Users drag a selection box over any empty past or future span of the timeline (or right-click **Add Manual Block Here**) to enclose the desired time period.
  - Snaps to **5-minute increments**, enforces a **5-minute minimum duration**, and clamps cleanly against neighboring blocks so overlaps cannot occur.
  - Immediately opens the **Manual Block Inspector Popover** (Title auto-focused; leaving it blank saves as **`"Untitled"`**) so the user can name the block, associate an Area, adjust exact Start/End times, and add Notes right away.
- **Editing & Management:**
  - **Full Inspector Edit:** Double-click, click the Edit pencil icon (including via a floating action pill on short blocks), or right-click **Edit Block…** to open the inspector popover and edit **Title**, **Area** (any Area, `New Area…`, or `None (Neutral)`), exact **Start / End times** (validated against overlaps and ≥ 5 minutes), **Notes**, manage/unlink **Owned Tasks**, or **Delete**.
  - **Owned Tasks Display:** Manual Blocks that own tasks show a compact checklist count badge on short blocks and list owned task titles inline (with completion checkmarks or open circles) on taller blocks.
  - **Resize:** Drag the top or bottom edge in 5-minute increments (clamped against neighboring blocks, ≥ 5 minutes).
  - **Move:** Drag the block to another open slot in 5-minute increments (preventing overlap).
  - **Delete:** Delete via context menu, inline action, inspector popover, or `Delete` / `Backspace`. Deleting a Manual Block that owns completed tasks detaches them so they **stay completed** as standalone completed tasks.
- **Copy & Floating Snap Placement:**
  - Triggered via **right-click context menu**, **inline copy icon**, **keyboard shortcuts (`⌘C` / `⌘V`)**, or **`⌥`-drag**.
  - Preserves the copied block's **Title**, **Area**, and **Notes**.
  - The newly copied block **floats over the timeline**, following the mouse cursor (tinted in its Area color if assigned), and snaps only into open gaps **large enough to fit its duration** (5-minute increments). **Click** drops it into a valid gap; **`Esc`** cancels placement.

### 4. Interactive Collision Handling (Running Timer vs. Scheduled Manual Block)
- **No Overlapping Blocks:** The timeline enforces strict non-overlap across all tracked and manual blocks.
- **1-Minute Advance Prompt:**
  - When a running timer reaches **1 minute before** an upcoming scheduled manual block's start time (`now >= block.startedAt - 60s`), Grindstone prompts the user for how to handle the upcoming block while **keeping the timer running** so no tracked time is lost:
    1. **Stop & Log Timer:** Ends and logs the current tracked session cleanly right before the scheduled block (capped at the manual block's start time if the user responds slightly after it began).
    2. **Keep Tracking & Push Block Forward:** Approves pushing that scheduled manual block forward incrementally as `now` advances past it, **cascading** any subsequent colliding manual blocks forward and **splitting across midnight (`12:00 AM`)** into the next day if needed (preserving Area and Notes).
    3. **Keep Tracking & Delete Scheduled Block:** Deletes the skipped scheduled manual block and continues tracking uninterrupted.

---

## 4. Tasks

### 1. Pane Layout & Calendar Synchronization
- Lives inside the main window to the **right** of the Timer and Planner column, collapsible via the toolbar toggle button or `⌘\`.
- Synchronized directly to the Planner's day pager (`plannerDisplayedDay`), updating its header, active tasks list, default due date, and completed tasks list whenever the user pages across past, current, or future days.
- Organized vertically into:
  1. **Header with New Task Launcher (`+` icon / `⌘N`)**
  2. **Active Tasks for the Viewed Day (Middle)**
  3. **Completed Tasks for That Day (Bottom)**

### 2. Task Creation Popup (`⌘N` / `+` Button) & Fields
- **Floating New Task Popup Window:** Clicking the **`+` icon** in the Tasks pane header or pressing **`⌘N`** opens a dedicated floating popup window centered on top of the main window with an auto-focused inline title field (`New Task`) and all task fields immediately accessible (`Esc` cancels, `Return` creates and closes):
  - **Name** (required)
  - **Description** (optional)
  - **Area** (required; selected via the Area dropdown with **New Area…**, Edit, and Delete)
  - **Duration** (default **30 minutes**, adjustable in **5-minute increments** from 5m up to 8h; shown subtly on task rows)
  - **Recurring Toggle (`true`/`false`):**
    - When **off (one-off task):** displays a **Due Date** picker defaulting to the currently viewed day.
    - When **on (recurring task):** hides/disables the Due Date field and displays a **Recurrence Schedule** selector with **Daily** or **Weekly** (with individual toggle buttons for each day of the week, requiring at least one selected weekday).

### 3. Active Tasks List, Ordering & Editing
- **Flat List, Initially Sorted by Area with Manual Reordering:**
  - Each row shows an Area-colored left accent bar, completion checkbox, task title, optional 1-line description preview, Area pill, recurrence cadence badge (if recurring), and status indicator (`Overdue`, `Incomplete`, or `Upcoming`).
  - Active tasks initially appear sorted alphabetically by **Area name**, and can be **freely dragged to reorder** across Areas to prioritize the day (persisted automatically, with newly created tasks grouping naturally alongside their Area).
- **Editing & Deleting:**
  - Double-clicking an editable task or clicking its hover Edit button opens an inspector popover to edit **Name**, **Description**, **Area**, **Due Date**, or **Recurrence Schedule**, or **Delete** the task (with confirmation).

### 4. Overdue Rollover, Recurrence & Day-State Rules
- **One-Off (Non-Recurring) Tasks:**
  - **Today:** Shows tasks due today plus any uncompleted past-due tasks rolled over with an **Overdue** badge (displaying the original due date).
  - **Past Days:** An uncompleted task still displays on its original due date marked as **Incomplete** and can be checked off retroactively (without duplicating across intermediate past days).
  - **Future Days:** One-off tasks scheduled for a future date display on that day and remain fully editable and deletable.
- **Recurring Tasks (Daily & Weekly):**
  - **Rollover Rule:** If a recurring task is missed on a scheduled day, it rolls over onto subsequent days as **Overdue** *until* the next scheduled recurrence arrives; on that next recurrence day, the previous missed occurrence stops rolling over and remains on its past day marked as **Incomplete**, while the new day shows the fresh occurrence. (Missed daily tasks therefore remain **Incomplete** on the missed day and reset cleanly each day.)
  - **Past Days:** Missed past occurrences display marked as **Incomplete** and can be checked off retroactively.
  - **Future Days:** Projected recurring occurrences display as **Upcoming** read-only previews (not editable or completable early).
  - **Editing & Deleting Series:** Changes to a recurring task's schedule (or deleting a recurring task) take effect from **today forward**, while preserving all past completed records intact.

### 5. Completed Tasks Section & Editable Completion Date
- Displayed at the bottom of the Tasks pane for the currently viewed day.
- Completed tasks render **grayed out with a strikethrough**, along with their muted Area dot/label and recurring icon (when applicable).
- **Completion Date:** Completing a task places it in the Completed section of the day it was completed (defaulting to Today when checked off on Today, or to the viewed past day when checked off retroactively).
- **Un-completing & Backdating:** Clicking a completed task's checkbox un-completes it, automatically unlinking it from any owning Manual Block and restoring it to the active list. Clicking its edit/calendar action (or double-clicking) opens an inspector popover allowing the user to **edit the Completion Date to any earlier date (`≤ today`)**, cleanly moving the record to that earlier day's Completed list and Daily Report.

### 6. Task ↔ Planner Integration (Drag-and-Drop to Planner Blocks)
- **Block Ownership:** Both **Tracked Timer Sessions** (completed or actively running/paused live sessions) and **Manual Time Blocks** can own one or more tasks.
- **Dragging Tasks to the Planner:**
  - Both active editable tasks and already-completed tasks (to link retroactively) can be dragged from the Tasks pane onto the Planner timeline. Future read-only recurring previews are non-draggable.
  - **Drop onto an Existing Tracked Session or Manual Block:** Attaches the task to that block without changing the block's Area or duration. Owned tasks display inline on the block and in the block's Inspector Popover (with one-click detach/unlink).
  - **Drop onto Empty Timeline Space:** Requires an open gap **≥ the task's duration** (if the gap is too small, refuses the drop and alerts the user). When it fits, creates a new Manual Block named **`<<Task Area>> - <<Task Name>> Activity`** with the task's Area, highlight color, and duration (without adding a new Timer Activity).
- **Past vs. In-Progress / Future Completion Rules:**
  - **Past Blocks (Completed Tracked Sessions & Elapsed Manual Blocks where `endedAt ≤ now`):** Dropping an active task immediately marks it **completed** as part of that block.
  - **In-Progress or Future Blocks (Live Timer Sessions & Manual Blocks where `endedAt > now`):** Dropping an active task leaves it **open** and linked to that block until the user checks it off; checking it off preserves its ownership under that block in Reports rather than listing it as a standalone completed task.
- **Unlinking & Block Deletion:** Tasks can be detached from a block in the block's Inspector Popover; unchecking a completed task unlinks it automatically; deleting an owning Tracked Session or Manual Block (or discarding a live session) detaches its owned tasks while keeping completed tasks **completed** as standalone entries.

---

## Deferred Items
- **Trial & Monetization:** Free app with trial period; post-trial behavior, paywall UX, and StoreKit 2 purchase flow are deferred until after core functionality is complete.
