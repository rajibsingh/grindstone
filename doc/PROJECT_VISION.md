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

### Visual Design, Per-Activity Colors & Window Architecture
- **Style:** Modern Apple Human Interface Guidelines (HIG) with neutral tones and automatic Light/Dark mode support.
- **Color System:**
  - **Per-Activity Colors:** Each Activity has its own configurable color (picked in the Activity Editor, with a distinct default color automatically chosen from a curated palette for each new activity — avoiding gray and amber).
  - **Dynamic Reflection:** Recorded tracked sessions always reflect their associated Activity's **current** color (falling back to a saved color snapshot only if the activity was deleted).
  - **Pause Color:** Default **Muted Amber** (configurable in Preferences → Appearance; gray/amber tones are reserved for paused intervals on the Planner timeline).
  - **Manual Block Style:** Consistent, less vibrant neutral fill with a **dashed border** to stay clearly distinct from tracked Activity blocks.
- **Window Architecture & App Launch:**
  - **Unified Main Window:** Single resizable window combining the **Timer panel on top**, the scrollable 24-hour **Planner panel** directly below it, and a **View Report** trigger pinned at the bottom. Opens by default along the **top-right edge** of the screen. **Always on Top ("Sticky")** is enabled by default (`true`), floating above other applications and visible across macOS Spaces and full-screen apps (toggleable via both the quick **Pin button** and **Preferences**, kept in sync).
  - **Secondary Windows:** New Activity / Edit Activity windows, the single reusable Daily Report window, Past Reports (accessible via the **Reports** menu bar menu), and Preferences open as **standard macOS windows** (non-floating), positioned **adjacent to the main window** — to its **left** by default, flipping to its **right** if there isn't enough room on the left.
  - **Preferences:** Opens via the standard macOS Settings window (`⌘,`).

### Shared Time Model & Session Integrity
- **Historical Integrity:** Recorded tracked sessions store both a reference to their `activityID` (so they dynamically reflect the activity's current color) and an `activityNameSnapshot` / color fallback so deleting an activity never corrupts historical reports or Planner blocks.
- **Minimum Tracked Duration:** Accidental timer starts under **1 minute** (`< 60s` active elapsed time) are automatically ignored and not logged when stopping or switching activities.
- **Pause Interval Tracking:** Pausing a running timer keeps the session open, stretches its wall-clock span on the Planner with muted-amber Pause bands, and records each pause interval (start–end) of **1 minute or longer** for complete reporting. Any pause under 1 minute is automatically dropped.
- **Strict Non-Overlap:** No two blocks may overlap on the daily timeline. Manual edits and tracked-block resizes clamp against neighboring blocks, and collisions between a running timer and a scheduled manual block are resolved interactively via a user prompt.
- **Midnight Continuity:** If a pushed manual block crosses midnight (`12:00 AM`), it splits cleanly so the overflow becomes its own block starting at `12:00 AM` on the next day.

### Reports & LLM-Ready Markdown Export *(Read-Only)*
Shared across the Timer and Planner, designed to capture a complete, accurate record of the user's day suitable for downstream LLM analysis. Reports are **read-only** — all editing and deleting of both tracked sessions and manual blocks happens in the **Planner View**.
- **View Report (Single Reusable Day Report Window):**
  - Pinned at the bottom of the Planner view (and accessible via **Reports → View Report** in the menu bar, `⌘⇧R`). Opens a single reusable read-only Day Report window for whichever day is currently shown in the Planner pager (replacing the displayed day when triggered for another date).
  - **Today & Past Days:** Displays that day's tracked sessions (≥ 1 min) and elapsed Manual Blocks (`endedAt <= now`) inline in chronological order, with daily totals for **Tracked Work**, **Other Work (Manual)**, and **Paused** time.
  - **Future Days:** Remains enabled and displays **Scheduled Work** (scheduled manual blocks planned for that future day) only.
  - **Row Details (Read-Only):**
    - **Tracked Session Rows:** Activity's current color dot, activity name, start–end timestamps, active duration, recorded pause periods/totals (when paused), and Session Notes.
    - **Manual / Scheduled Block Rows:** Distinct dashed indicator and `"Manual"` (or `"Scheduled"` on future days) badge, description, start–end timestamps, and duration.
  - **Markdown Export:** An **Export Markdown** button opens a sheet displaying the day's heading, daily totals, and a GitHub Flavored Markdown table (`Time`, `Activity`, `Type`, `Duration`, `Notes`) structured for clean LLM ingestion and ready to copy in one click via **Copy All**.
- **Past Reports *(Menu Bar — Reports → Past Reports…, `⌥⌘R`)*:**
  - Standard window displaying a monthly calendar widget highlighting days with recorded tracked sessions or elapsed manual blocks.
  - Clicking a highlighted day opens that date in the single Day Report window.

### Preferences (`⌘,`)
Organized into three clean macOS Settings tabs:
- **General:** Always on top (synced with main window pin button), Launch at login.
- **Appearance:** Custom Pause color (default Muted Amber; gray/amber reserved for pauses) and Default new activity color.
- **Shortcuts:** Configurable global keyboard shortcuts with sensible `⌃⌥` defaults:
  - Start / Pause: `⌃⌥P`
  - Stop & Log: `⌃⌥F`
  - Discard: `⌃⌥R`
  - Show / Hide Window: `⌃⌥G`
  - Toggle Always-on-Top Pin: `⌃⌥T`

---

## 2. Timer

### 1. Activities & Activity Dropdown
- Located at the top of the main pane.
- **Activity Model:**
  - Activity name
  - Per-activity color (distinct default color automatically assigned for each new activity, editable via color picker)
- **First-Launch Default:** Pre-populates a default activity (`Focus`, default Blue).
- **Dropdown UX (HIG-styled custom popover):**
  - Pinned top action: **New Activity…** — opens a dedicated window (adjacent to the main window) with an inline editable title field (`New Activity` placeholder, auto-focused) and a color picker with preset swatches + custom color selector.
  - Lists all saved activities with their color dot; each row displays inline **Edit** and **Delete** icon buttons.
  - **Edit:** Opens the same activity editor window to edit the activity's name and color (color updates immediately across the Timer, Planner, and Reports).
  - **Delete:** Removes the activity from the list. If the deleted activity was active, automatically selects another activity (or shows an empty prompt to create a new activity if none remain).
- **Switching Activities Mid-Session:**
  - If a session is active with elapsed time **≥ 1 minute**, stops and logs the current session with its actual elapsed duration and recorded pause intervals. (Sessions under 1 minute are discarded without logging.)
  - Loads the newly selected activity at `00:00` and waits **paused** (does **not** auto-start).

### 2. Elapsed Timer Card & Session Notes
- Below the activity dropdown:
  - **Active Activity Card:** Styled with the selected Activity's color.
    - Displays the **active Activity Name** prominently.
    - Displays a subtle **status badge** (`Ready`, `Tracking`, or `Paused`).
    - **Elapsed Time Display:** Large, crisp monospaced count-up readout (`MM:SS`, automatically expanding to `H:MM:SS` at 1 hour and above).
  - **Session Notes:** A compact, subtle note field below the timer card allows jotting down what you're working on during an active session; notes are saved onto the session when stopped and can be edited later in the Planner View.

### 3. Timer Controls & Footer
Three buttons with appropriate icons underneath the timer:
1. **Discard:** Resets the current timer to `00:00`, discards any elapsed time and pause history (does **not** log a session), and preserves any draft session note.
2. **Start / Pause / Resume:** Displays **Start** at `00:00`, **Pause** while tracking, and **Resume** when paused partway through. Pausing keeps the session open and records the pause interval (`pausedAt`–`resumedAt`). Starting/resuming while viewing another day in the Planner snaps the Planner back to Today so the live growing block is visible.
3. **Stop & Log:** Immediately ends the current session, writes the tracked block (with active duration, pause intervals, and notes) to the Planner and Reports if active elapsed time is **≥ 1 minute** (ignoring accidental starts `< 1 minute`), clears the note, and resets to `00:00`.
- **Footer Action:** Pinned at the bottom of the main window, a **View Report** button opens the Day Report for whichever day is currently shown in the Planner.

### 4. Lifecycle
- **System Sleep:** Automatically pauses a running timer when the Mac goes to sleep.
- **App Quit & Relaunch:** Persists the in-progress count-up timer state (selected activity, elapsed seconds, `startedAt`, active pause timestamp, recorded pause history, and session notes) as paused on quit and restores it exactly where the user left off upon relaunch.

---

## 3. Planner

### 1. Timeline Layout, Day Pager & Scope
- **Full 24-Hour Day View with Back/Forth Day Pager:** Appointment-style vertical time-blocking timeline spanning **12:00 AM – 12:00 AM**, with `<` and `>` pager buttons in the header to step backward and forward across previous and future days (updating the header eyebrow between `TODAY`, `YESTERDAY`, `TOMORROW`, and weekday names).
- **Initial Scroll, Preserved Scroll & Quick Return:** Automatically scrolls to the current time when first opened and displays a live horizontal **current time indicator** line on Today. Paging between days preserves the current vertical scroll position; the `Now` button switches to `Today` on other days to jump back to Today and scroll to `now`. Starting the timer or crossing midnight automatically snaps back to Today so the active growing block stays visible.
- **Full Editing Across Days:** Users can log and edit work on past, current, and future days (creating/editing/moving/resizing/deleting manual blocks and editing/resizing/deleting tracked sessions). Copy/paste state clears when changing days (no cross-day copy/paste).

### 2. Tracked Timer Blocks on the Timeline
- **Per-Activity Styling & Live Growth:**
  - Completed tracked sessions render in their Activity's current color with a solid border and vibrant left accent bar.
  - A **currently active** session (running or paused) starts at `startedAt` and **grows live downward to `now`** (no future projection tail).
- **Mid-Session Pause Bands:**
  - Pausing mid-session stretches the block across wall-clock time and renders each pause interval inline as a distinct band in the user's configured **Pause color** (default Muted Amber).
- **Creating, Editing & Deleting Timed Entries in the Planner:**
  - Because Reports are read-only, completed tracked blocks are fully manageable directly in the Planner View (while actively running/paused live blocks remain controlled by the Timer pane):
    - **Create:** Click **Add Timed** in the Planner toolbar or right-click empty timeline space (**Add Timed Session Here…**) to log a new timed Activity session with Activity picker, exact Start/End time pickers (validated against overlaps and ≥ 1 min), and optional Session Notes.
    - **Select & Edit:** Click to select, or double-click / click the Edit icon / right-click **Edit Session…** to open the inspector popover and edit **Activity**, exact **Start / End times** (validated against overlaps; pause intervals remain read-only), or **Session Notes**.
    - **Drag-to-Move:** Drag a completed timed block vertically to any open gap (snaps in 5-minute increments, clamps against neighbors, and shifts pause intervals along with the block).
    - **Resize:** Drag the top or bottom edge in 5-minute increments (clamped cleanly against neighboring blocks, ≥ 1 minute minimum) to trim/adjust start or end times.
    - **Delete (with Confirmation):** Delete via hover trash icon (including a floating action pill on very short blocks), inspector popover, context menu, or `Delete` / `Backspace` key while selected — always presenting a confirmation prompt before deleting.

### 3. Manual Time Blocks
- **Visual Style:** Distinct from tracked Activity blocks — rendered with a **dashed border** and a **less vibrant** neutral fill so tracked work stands out immediately from manual entries.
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


# Feature Wishlist
1. We are going to add a task management module inside of the app which links to the calendar. The task portion of the app is in the main window, to the right of the timer and the calendar panels. The top of the panel will be a the task creation. The second will be a view of the tasks for that day. The bottom of the panel will have a list of completed tasks for that day. The day is tied to the pager for the calendar view.
2. In the creation section, tasks will have the following fields: name, description, due date, a dropdown indicating area, a true/false indicator if it is a recurring task.
3. Area is a new concept. It is defined by the user but for my use case will be things like professional, health, family, artistic, academic. Area will be associated with both tasks and with activities. Area will have a name and a color and that color color-code both activities and tasks going forward. Area is selected via a drop down with the mechanics similar to how an activity is selected in the timer. At the top of the drop down will be an option for a New Area which will open a New Area creation window from which the Area name and the highlight color is set. Highlight color of activity will be removed and use the highlight color of the activity's area. Each task of activity must have an Area.
4. Tasks will have an option to be created as recurring. Recurring tasks will have a recurrence schedule that can be associated with them. Options should be daily or weekly, and for weekly should have an option for each day of the week.
5. The bottom of the tasks pane will show a list of the completed tasks that day, each task shown as grayed out with a strike through it.

## Follow-up Questions

### 1. Calendar Linkage & Day Behavior
1. **How tightly should Tasks link to the Planner timeline?** Beyond sharing the day pager, should users also be able to drag a task onto the 24-hour timeline to schedule a time block (or start the timer from a task), or is syncing to the selected day enough for now?
   - **Answer:** yes it will be tightly linked but I'm holding that for a second phase, this is the MVP for tasks.
2. **Overdue one-off tasks:** If a non-recurring task isn't completed on its due date, should it stay only on its original due date, or also roll over / surface on **Today** (e.g., with an overdue indicator) until completed?
   - **Answer:** it should roll over to the new day with an overdue indication.
3. **Completed-on date vs. due date:** If a task due yesterday is checked off today, should it appear in the bottom Completed list for **today** (completion date) or **yesterday** (due date)?
   - **Answer:** it should on the day it was completed. Completion day should be an editable field that defaults to the day it was completed but can be changed by the user to an earlier date.

### 2. Recurring Tasks
4. **`due date` + recurrence:** When a task is marked recurring (daily or specific weekdays), how should the `due date` field behave—act as the **start date** (defaulting to the viewed day), hide/disable it, or treat it as an optional end date?
   - **Answer:** hide/disable it for now
5. **Editing & deleting recurring tasks:** Should editing or deleting a recurring task update/stop the series going forward while keeping past completed records intact, or do you want per-occurrence overrides ("this day only" vs. "all future")?
   - **Answer:** past records should be maintained, changes to the recurrence should take effect on that day and the future going forwrd.
6. **Future days:** On future dates in the pager, should recurring tasks show up as upcoming items (and should checking them off early be allowed or disabled until that day)?
   - **Answer:** they should be displayed as upcoming items and should not be editable

### 3. Areas & Activity Migration
7. **Default Areas & existing data:** On first launch (and when migrating existing local data), should Grindstone seed a single default Area (e.g., `General`) and assign existing activities to it, or seed a starter set of Areas?
   - **Answer:** seed the starter set of Areas that I mentioned, including a default called General.
8. **Deleting an Area in use:** Since every Activity and Task must belong to an Area, what should happen if you delete an Area that still has Activities or Tasks—prompt to reassign them to another Area, block deletion while in use, or fall back to a default Area (and prevent deleting the last remaining Area)?
   - **Answer:** fall back to the General area which cannot be deleted.
9. **Activity display & Preferences:** In the Timer's Activity dropdown, should activities stay a flat list using their Area's color dot (optionally showing the Area name), or be grouped by Area? Also, in **Preferences → Appearance**, should *Default new activity color* become *Default new area color*?
   - **Answer:** group them by Area, display alphabetically by Area name. Yes for the default new area color.

### 4. Main Window Layout & Task Pane UX
10. **Pane width & collapsibility:** Since the main window is currently a compact sticky sidebar pinned top-right, should the Tasks pane on the right be **collapsible** (toggle button + optional shortcut) so you can still shrink back to just Timer + Planner, or always visible?
    - **Answer:** yes make it collapsible.
11. **Creation section density & task editing:** Should the top **Task Creation** area always show all fields (name, description, due date, Area, recurring + weekday picker), or be compact by default (e.g., quick-add name + Area, expanding for details/recurrence) to leave more room for the day's tasks? And should tasks support editing/deleting after creation, unchecking completed tasks to restore them, and any specific ordering (e.g., creation order, grouped by Area, or manual reorder)?
    - **Answer:** make it compact and yes to the ability to edit them. Display them initially grouped by area but allow manual reordering.

### 5. Reports & Markdown Export
12. **Include in Day Report & Markdown Export?** Should the read-only **Day Report** and LLM-ready **Markdown Export** include a **Completed Tasks** section (and include each item's **Area**)? Should **Past Reports** also highlight days that only have completed tasks?
    - **Answer:** yes display completed tasks along with area. Past Reports will not need highlight of completed tasks.

## Round 2 Follow-up Questions

1. **Grouped by Area + Manual Reordering:** Which layout do you prefer for the active tasks list?
   - **Option A — Flat list, initially sorted by Area:** Each task shows its Area color indicator/label, starts grouped by Area, and can be freely dragged to any position in the day's list (mixing Areas to prioritize your day).
   - **Option B — Explicit Area section headers:** Tasks appear under Area headers, and manual reordering moves tasks *within* each Area (optionally dragging across headers to change a task's Area).
   - **Answer:** option A

2. **Recurring Tasks on Past & Future Days:**
   - If you miss a **recurring** task on a given day, it should *not* roll over as overdue to the next day (unlike one-off tasks)—correct?
   - If you forgot to check off yesterday's recurring task, should you be able to page back to **yesterday** and check it off there (or check it off today and backdate its completion date—or both)?
   - On **future days**, are **non-recurring** tasks due on that future date still editable/deletable, with only **recurring** future occurrences shown as read-only upcoming previews?
   - **Answer:** 
- it should roll over to the next day unless there is a recurrence of that task on that day, in which case the previous day's task should be marked as incomplete
- yes
- yes

3. **Rolled-Over Overdue Tasks on Past Days:** If a one-off task was due Monday and is still incomplete on Wednesday, it surfaces on **Today (Wednesday)** with an overdue indicator. If you page back to **Monday**, should it still appear on Monday as well, or only show on **Today** once rolled over?
   - **Answer:** yes it should display on Monday but indicated as incomplete.

4. **Starter Areas & `General`:** Confirming the initial seeded Areas: `General` (undeletable default, also used when migrating existing Activities), plus `Academic`, `Artistic`, `Family`, `Health`, and `Professional`. Should `General`'s color still be editable (just not deletable/renameable)?
   - **Answer:**  Genereal's color should be editable and can be renamed but it should be noted in the user interface that it can't be deleted.

5. **Area on Tracked Sessions in Reports:** In addition to adding a **Completed Tasks** section (with Area) to the Day Report and Markdown Export, should **Tracked Sessions** also show their Activity's **Area** (e.g., an `Area` column in the Markdown table)?
   - **Answer:** yes

