# Grindstone — Architecture

## 1. General Concepts & Shared Architecture

### Platform & Distribution
- **Stack:** Native SwiftUI application for macOS (Swift 6, macOS 27.2 SDK / Xcode 27.2).
- **Framework Strategy:** Favor native Apple frameworks (`SwiftUI`, `SwiftData`, `AppKit`, `ServiceManagement`, `Carbon.HIToolbox`) to minimize binary size, memory footprint, CPU usage, and App Store review friction. Only introduce third-party libraries if a native solution is genuinely inadequate.
- **Distribution:** Built for **Mac App Store** distribution with **App Sandbox** (`com.apple.security.app-sandbox = true`) enabled from day one.
- **Deferred:** StoreKit 2 / post-trial monetization logic is deferred to a future milestone; keep boundaries clean so entitlement gating can be added later without refactoring core timer, planner, or storage code.

### Coding Principles
1. **No God Objects — Emphasize Modularity:** Every type owns a single, well-defined responsibility. Views stay declarative and thin; business rules live in focused domain services and stores.
2. **Minimized Memory & CPU Usage:**
   - **Zero idle CPU:** Cancel the timer tick task completely while paused; never run background polling loops.
   - **Drift-free wall-clock math:** Compute elapsed time from wall-clock `segmentStartedAt` + accumulated elapsed seconds rather than incrementing a counter per tick, ticking at 1 Hz only while `.running`.
   - **Scoped persistence fetches:** Query SwiftData by date range for reports, calendar months, and today's Planner timeline instead of loading all historical records into memory.
3. **Clean Code with Low Cyclomatic Complexity:**
   - Prefer small pure functions, explicit `enum` state machines (`TimerRunState`), pure timeline collision/layout algorithms (`PlannerTimelineBuilder`, `PlannerCollisionResolver`), and protocol-injected `DateProvider` so every transition and layout rule is straightforward to read and unit-test.

### Module & Directory Structure

```text
Grindstone/
├── App/
│   ├── GrindstoneApp.swift                  # @main entry point, Window/Settings scenes (Main Timer + Planner + Reports), dependency wiring
│   └── AppCoordinator.swift              # Thin composition root connecting Timer, Planner collision prompts/pushes, lifecycle, and shortcuts
├── Domain/
│   ├── Models/                           # Shared models across Timer, Planner & Reports
│   │   ├── PomodoroTask.swift            # @Model (SwiftData): id, name, colorData (per-task RGBAColor), createdAt
│   │   ├── FocusSession.swift            # @Model (SwiftData): id, taskID, taskNameSnapshot, colorSnapshotData,
│   │   │                                 #   startedAt, endedAt, durationSeconds, notes, pauseIntervalsData, legacy phaseRawValue
│   │   ├── PauseInterval.swift           # Codable struct: startedAt, endedAt
│   │   ├── ManualTimeBlock.swift         # @Model (SwiftData): id, title, startedAt, endedAt, createdAt
│   │   ├── TimerSnapshot.swift           # Codable struct for persisting paused count-up timer state + pause intervals across quit/relaunch
│   │   ├── RGBAColor.swift               # Codable color helper + curated non-amber/non-gray task color palette & Pause amber default
│   │   └── HotKeyShortcut.swift          # Codable keyCode + Carbon modifiers + display string formatting
│   ├── Engine/                           # Timer domain
│   │   └── PomodoroTimerEngine.swift     # @Observable count-up stopwatch: start/pause/resume/stopAndLog (≥ 60s)/discard/switchTask + pause tracking
│   ├── Planner/                          # Planner domain (pure, unit-testable)
│   │   ├── PlannerTimelineBuilder.swift  # Builds tracked blocks (with dynamic task colors + inline pause bands) & live growing block up to `now`
│   │   ├── PlannerCollisionResolver.swift# Pure 5-min snapping, boundary clamping, gap-fit validation, upcoming collision check, cascade push & midnight split
│   │   └── PlannerTimelineItem.swift     # Immutable display models for tracked blocks & segments
│   └── Reports/                          # Shared read-only reporting & LLM export domain
│       ├── ReportAggregator.swift        # Pure chronological merging (tracked sessions + elapsed Manual Blocks), daily totals (Tracked, Manual, Paused)
│       └── MarkdownReportFormatter.swift # Pure LLM-ready GFM table + summary formatter (incl. Manual blocks & pause intervals)
├── Services/
│   ├── Persistence/
│   │   ├── TaskRepository.swift          # CRUD, per-task distinct default color selection, first-launch default task seeding
│   │   ├── SessionRepository.swift       # Log tracked sessions (with taskID & pauses), date-range queries, edit notes/task/range, delete
│   │   ├── ManualBlockRepository.swift   # CRUD + date-range queries + atomic batch push/midnight-split updates
│   │   └── TimerSnapshotStore.swift      # UserDefaults persistence for quit/relaunch state recovery
│   ├── Settings/
│   │   └── PreferencesStore.swift        # @Observable wrapper over UserDefaults (Pause color, default task color, alwaysOnTop, shortcuts)
│   └── System/
│       ├── LaunchAtLoginService.swift    # SMAppService.mainApp wrapper
│       ├── GlobalHotKeyService.swift     # Sandboxed Carbon RegisterEventHotKey manager
│       ├── SystemLifecycleMonitor.swift  # NSWorkspace sleep + NSApplication terminate observers
│       └── WindowControllerHelper.swift  # NSWindow floating level, Spaces behavior, top-right placement
├── UI/
│   ├── Main/                             # Timer UI
│   │   ├── MainTimerView.swift           # Compact sticky pane: pin, task dropdown, elapsed time card, notes, controls, footer, collision banner
│   │   ├── TimerControlsView.swift       # Discard, Start/Pause/Resume, Stop & Log buttons
│   │   └── ReportsFooterView.swift       # "Planner", "Today's Report", and "Past Reports" triggers
│   ├── Tasks/                            # Task management UI
│   │   ├── TaskDropdownView.swift        # HIG custom popover list with color dots, New Task… + inline Edit/Delete icons
│   │   └── TaskEditorWindowView.swift    # Dedicated window for editing Task name and per-task color
│   ├── Planner/                          # Planner UI
│   │   ├── PlannerWindowView.swift       # Full 24h (12am–12am) scrollable day view, auto-scroll to now, live clock line, collision prompt banner
│   │   ├── PlannerTimelineCanvasView.swift# Drag-to-create selection box, floating copy-snap overlay, keyboard shortcuts (⌘C/⌘V/Esc/Delete)
│   │   ├── PomodoroBlockView.swift       # Tracked task block in task's current color, pause bands, live growth, edge resize, edit/delete actions
│   │   ├── PomodoroSessionInspectorPopover.swift # Editable popover for tracked blocks: edit notes, reassign task, delete
│   │   └── ManualBlockView.swift         # Dashed less-vibrant block with resize handles, move drag, inline edit, copy/delete & context menu
│   ├── Reports/                          # Shared Read-Only Reports UI
│   │   ├── DayReportWindowView.swift     # Read-only standard window for Today's Report & any selected past date
│   │   ├── MarkdownExportSheet.swift     # Sheet displaying LLM-ready copyable raw Markdown report
│   │   ├── PastReportsCalendarView.swift # Lightweight month calendar highlighting days with tracked sessions or elapsed manual blocks
│   │   └── SessionRowView.swift          # Read-only row rendering for tracked sessions (with pauses & task color) & Manual blocks
│   └── Settings/                         # Shared Preferences UI (3 tabs)
│       ├── PreferencesView.swift         # Tabbed macOS Settings window (⌘,)
│       ├── GeneralSettingsTab.swift      # Always on top, Launch at login
│       ├── AppearanceSettingsTab.swift   # Pause color (default muted amber) & default new task color
│       └── ShortcutsSettingsTab.swift    # Interactive shortcut recorder rows
└── Resources/
    ├── Assets.xcassets
    ├── Grindstone.entitlements              # com.apple.security.app-sandbox = true
    └── Info.plist
```

### Shared Window Management & Persistence
- **Window Scenes (`GrindstoneApp` & `WindowControllerHelper`):**
  - **Unified Main Window:** Combines `MainTimerView` (Timer controls on top), `PlannerWindowView` (24-hour timeline in the middle), and `ReportsFooterView` (bottom bar) in a single `Window` scene. Uses an `NSViewRepresentable` bridge to configure `.floating` level (or `.normal` when unpinned), `[.canJoinAllSpaces, .fullScreenAuxiliary]`, `isMovableByWindowBackground = false` (so Planner drags never move the window), and initial top-right screen placement.
  - **Secondary Windows:** `TaskEditor`, `TodayReport`, `PastReports`, and `DayReport` use standard SwiftUI `Window` / `WindowGroup(id:for:)` scenes.
- **Sandboxed Global Shortcuts (`GlobalHotKeyService`):** Uses `Carbon.HIToolbox`'s `RegisterEventHotKey` / `UnregisterEventHotKey` with zero polling CPU and no Accessibility permission required.
- **Local SwiftData Persistence:**
  - Three lightweight `@Model` types: `PomodoroTask` (retaining entity name for automatic SwiftData migration; now stores name + per-task `RGBAColor`), `FocusSession` (with `taskID`, `taskNameSnapshot`, `colorSnapshotData`, `pauseIntervalsData`, and legacy `phaseRawValue` default for seamless migration), and `ManualTimeBlock`.
  - Queries filter by date intervals on `startedAt` so Planner rendering, daily reports, and calendar highlighting only load relevant records.
- **Unified Read-Only Reporting & LLM Export (`ReportAggregator` & `MarkdownReportFormatter`):**
  - Merges tracked `FocusSession` rows and elapsed `ManualTimeBlock` rows (`endedAt <= now`) chronologically.
  - Computes distinct daily totals for **Tracked Work**, **Other Work (Manual)**, and **Paused** time, emitting clean GFM Markdown tables with pause interval annotations tailored for downstream LLM analysis.

---

## 2. Timer Architecture

### Count-Up Stopwatch State Machine (`PomodoroTimerEngine`)
- **State:** `selectedTask`, `runState` (`.paused` | `.running(segmentStartedAt: Date)`), `accumulatedElapsedSeconds: TimeInterval`, `activePeriodStartedAt: Date?`, `activePauseStartedAt: Date?`, `recordedPauseIntervals: [PauseInterval]`, `sessionNotes: String`.
- **Minimum Logged Duration:** `minimumLoggableSeconds = 60` (1 minute). Stopping or switching tasks with active elapsed time `< 60s` discards the accidental start without creating a session.
- **Pause Interval Tracking:**
  - Entering `.paused` during an active session records `activePauseStartedAt = now`; resuming closes the interval into `recordedPauseIntervals`.
  - Stopping or switching tasks closes any open pause interval at `now` and persists all intervals on the recorded session; **Discard** resets to `00:00` without logging while preserving draft notes.
- **Live Growing Block Snapshot (`LiveTimerBlock`):**
  - Exposes `liveBlock(at now: Date)` returning `taskID`, `taskName`, `startedAt`, `currentEnd: now`, `pauseIntervals` (including any in-progress pause up to `now`), `isPaused`, and `notes`.
- **Dependency Injection:** Injects `DateProvider` (`() -> Date`) and side-effect callbacks (`onRecordSession`, `onTick`) so every transition is deterministically unit-testable.

---

## 3. Planner Architecture

### Pure Timeline Assembly (`PlannerTimelineBuilder`)
- Builds today's 24-hour (`00:00` – `24:00`) immutable block list from:
  1. Persisted tracked `FocusSession` records for today — resolving each session's color dynamically from the current `TaskDescriptor` list (falling back to the session's color snapshot if the task was deleted) and carving out inline `.pause` bands.
  2. Live growing block from `PomodoroTimerEngine` — spanning `[startedAt, now]` with live Pause bands (no future projection tail).
  3. Persisted `ManualTimeBlock` records for today.

### Pure Collision, Snapping & Interactive Push Engine (`PlannerCollisionResolver`)
- **5-Minute Grid & Non-Overlap Invariants:**
  - Manual block creation, moving, and resizing snap to 5-minute intervals (≥ 5 min) and clamp strictly against neighboring occupied ranges.
  - Tracked session top/bottom edge resizing snaps to 5-minute intervals (≥ 1 min), clamps strictly against neighboring blocks, and recomputes active `durationSeconds` net of pause intervals within the trimmed range.
  - **Floating Copy Snap:** Given a copied block's duration and cursor timestamp, locates valid open gaps of length ≥ duration and snaps the preview only into fitting slots (`click` commits, `Esc` cancels).
- **1-Minute Advance Collision Detection & Incremental Push-Forward:**
  - `upcomingCollisionBlock(liveStart:now:manualBlocks:leadTimeSeconds:60)` detects when a running timer is within 60 seconds of an upcoming scheduled manual block and surfaces a `ScheduledBlockCollisionPrompt` on `AppCoordinator` (visible in both the Main Timer pane and Planner window while the timer continues running).
  - User choices:
    1. **Stop & Log Timer:** Stops and logs the running session (capped at the manual block's `startedAt` if `now` passed it, so no overlap ever occurs).
    2. **Keep Tracking & Push Block Forward:** Marks that manual block ID as approved for incremental push; as `now` advances past `block.startedAt`, `resolvePomodoroPush` pushes the block forward incrementally, cascades subsequent manual blocks, and splits any block crossing `12:00 AM` into the next day.
    3. **Keep Tracking & Delete Scheduled Block:** Deletes the manual block immediately and keeps tracking.
