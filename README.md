# Wain — Complete Product, Feature, Screen & Apple-Style UI/UX Redesign Specification

> **Plan your day. Track your actions. Build consistency. Understand your progress.**

Wain is a cross-platform personal productivity workspace built with **Flutter** and **Dart** targeting **Web, Android, iOS, and Windows**. It unifies daily time-blocking, tasks/projects/goals, habit tracking, timestamp-accurate focus sessions, local reminders with quiet hours, and transparent raw analytics—designed **offline-first** with a local user account and optional **Supabase** multi-device cloud sync.

This `README.md` serves two purposes:
1. **Complete Product & Screen Blueprint** for UI/UX design—documenting every screen, modal/dialog, navigation path, interactive control, field, state, edge case, and data rule currently implemented in Wain.
2. **Apple HIG Redesign Guide**—explaining exactly what can be redesigned from scratch using **Apple Human Interface Guidelines** (clarity, deference, depth, fluid motion, sheets, inset grouped lists, Live Activity-style Focus bar, collapsing Large Titles) without breaking the underlying data, sync, or business logic.

---

## Table of Contents

1. [Product Philosophy & Core Principles](#1-product-philosophy--core-principles)
2. [Navigation Architecture & Adaptive Shell](#2-navigation-architecture--adaptive-shell)
3. [Complete Screen-by-Screen & Dialog Specification](#3-complete-screen-by-screen--dialog-specification)
   - [3.1 Splash & Recovery (`/splash`)](#31-splash--recovery-splash)
   - [3.2 Onboarding Wizard (`/onboarding`)](#32-onboarding-wizard-onboarding)
   - [3.3 Local PIN Lock (`/lock`)](#33-local-pin-lock-lock)
   - [3.4 Today Hub (`/today`)](#34-today-hub-today)
   - [3.5 Analytics (`/analytics`)](#35-analytics-analytics)
   - [3.6 Planner (`/planner`)](#36-planner-planner)
   - [3.7 Tasks, Projects & Goals (`/tasks`)](#37-tasks-projects--goals-tasks)
   - [3.8 Habits (`/habits`)](#38-habits-habits)
   - [3.9 Global Focus Mode (Persistent Dialog)](#39-global-focus-mode-persistent-dialog)
   - [3.10 Reminders & Quiet Hours (`/reminders`)](#310-reminders--quiet-hours-reminders)
   - [3.11 Account, Settings & Cloud Sync (`/settings`)](#311-account-settings--cloud-sync-settings)
4. [Current Design System & Tokens](#4-current-design-system--tokens)
5. [Redesigning Wain From Scratch with Apple Design Principles](#5-redesigning-wain-from-scratch-with-apple-design-principles)
   - [5.1 Redesign Freedom vs. Protected Invariants](#51-redesign-freedom-vs-protected-invariants)
   - [5.2 Apple HIG Principles Mapped to Wain](#52-apple-hig-principles-mapped-to-wain)
   - [5.3 Visual System: Current vs. Apple-Inspired Direction](#53-visual-system-current-vs-apple-inspired-direction)
   - [5.4 Screen-by-Screen Apple Redesign Concepts](#54-screen-by-screen-apple-redesign-concepts)
   - [5.5 Designer Handoff Checklist](#55-designer-handoff-checklist)
6. [Data Model, Business Rules & Sync Architecture](#6-data-model-business-rules--sync-architecture)
7. [Tech Stack, Project Structure & Run Commands](#7-tech-stack-project-structure--run-commands)
8. [Planning & Architecture Docs](#8-planning--architecture-docs)

---

## 1. Product Philosophy & Core Principles

| Principle | Meaning in Wain |
| :--- | :--- |
| **Offline-First, Account Optional** | Users start instantly with a local SQLite workspace (`offlineOnly`). Connecting Supabase cloud sync (`cloudLinked`) is completely optional and migrates existing local data seamlessly. |
| **Single Active Workspace** | Designed for personal daily focus with one active account per device/workspace, while keeping `userId` boundaries clean for Row Level Security (RLS) on Supabase. |
| **Linked Workspace (Soft Coupling)** | Tasks, Planner Blocks, Habits, Focus Sessions, Projects, and Goals can link together (e.g., scheduling a task as a time block, starting focus on a task, completing a block to auto-complete its task)—without forcing rigid hierarchies. |
| **No Opaque Productivity Score** | Analytics shows **raw, reconciled metrics only** (completed tasks, adherence %, focus minutes, habit consistency %, planned vs. actual minutes)—never a black-box score. |
| **Privacy & Local Control** | Optional 4-digit PIN lock stored as a salted/hashed digest via `flutter_secure_storage`, plus full portable JSON backup export & restore. |
| **Calm Visual Hierarchy** | Designed to feel quiet, scannable, and trustworthy in both Light and Dark themes, respecting `12h`/`24h` clock and `Mon`/`Sun`/`Sat` week-start preferences everywhere. |

---

## 2. Navigation Architecture & Adaptive Shell

### Confirmed Primary Tab Order
Wain's 5 persistent stateful tabs follow this exact order (implemented with `StatefulShellRoute.indexedStack`, so scroll/filter state is preserved across tab switches):

1. **Today** (`/today`) — Daily execution hub
2. **Analytics** (`/analytics`) — Reconciled progress metrics & charts
3. **Planner** (`/planner`) — Time-blocking timeline (Day / Week / Month)
4. **Tasks** (`/tasks`) — Tasks, Projects, and Goals
5. **Habits** (`/habits`) — Daily/weekly routines, streaks, and 14-day history

### Complete Route & Gate Map

```mermaid
flowchart TD
    Launch["App Launch"] --> Splash["/splash (Loading / Error Retry)"]
    Splash -->|"No local account"| Onboarding["/onboarding (2-Step Setup + Restore JSON)"]
    Splash -->|"pinEnabled == true"| Lock["/lock (4-Digit Local PIN)"]
    Splash -->|"Account ready & unlocked"| Shell["WainShell (5 Stateful Tabs)"]
    Onboarding -->|"Create / Restore"| Shell
    Lock -->|"Valid PIN"| Shell

    subgraph Shell ["Persistent App Shell"]
        T1["1. Today (/today)"]
        T2["2. Analytics (/analytics)"]
        T3["3. Planner (/planner)"]
        T4["4. Tasks (/tasks)"]
        T5["5. Habits (/habits)"]
    end

    Shell -->|"Global trigger"| Focus["Focus Mode Dialog (Modal)"]
    Shell -->|"Push full-screen"| Reminders["/reminders (Reminders & Quiet Hours)"]
    Shell -->|"Push full-screen"| Settings["/settings (Account, Sync, Backup)"]
    Settings -->|"Row tap"| Reminders
```

### Current Responsive Shell Behavior (`WainShell`)

| Viewport Width | Navigation Chrome | Global Actions Location |
| :--- | :--- | :--- |
| **Desktop (`>= 900px`)** | Fixed `240px` left sidebar with brand mark (`W` + `Wain`), sync status pill badge, 5 nav items | Bottom of sidebar: **Focus Mode live card** (`Focusing`/`Paused`/`Ready` + tabular timer), **Reminders**, **Account & Settings** |
| **Tablet (`600–899px`)** | `NavigationRail` (`labelType: all`) + `1px` vertical divider | Leading: brand mark + Focus icon button. Trailing (bottom): Settings icon button *(Note: Reminders is reachable via Settings on tablet)* |
| **Mobile (`< 600px`)** | Top `AppBar` with current tab title + bottom `NavigationBar` (`64px` height, always-show labels) | Top `AppBar` actions: **Focus** (icon button or live timer `ActionChip` when active), **Reminders** bell icon, **Settings** gear icon |

---

## 3. Complete Screen-by-Screen & Dialog Specification

Every screen, state, field, action, and dialog below reflects the live codebase (`lib/features/`).

### 3.1 Splash & Recovery (`/splash`)
- **File:** [splash_screen.dart](lib/features/account/presentation/splash_screen.dart)
- **Purpose:** Startup gate while Drift/SQLite initializes and `accountControllerProvider` resolves the active local profile.
- **States:**
  - **Loading:** Centered `44×44` rounded accent badge (`W`) + `20×20` progress spinner.
  - **Initialization Error (no cached value):** Stays on `/splash` instead of wrongly routing to onboarding; displays `"Could not load local workspace."` + **Retry** primary button (`ref.invalidate(accountControllerProvider)`).
- **Routing Rule:** Auto-redirects to `/onboarding`, `/lock`, or `/today` as soon as the session resolves.

### 3.2 Onboarding Wizard (`/onboarding`)
- **File:** [onboarding_screen.dart](lib/features/account/presentation/onboarding_screen.dart)
- **Purpose:** First-launch local account setup (no internet required). Centered card (`maxWidth: 480`).
- **Header:** Brand mark (`W`), `"Welcome to Wain"`, badge (`Step 1 of 2` / `Step 2 of 2`), tagline explaining offline-first local storage.
- **Step 1 — Create Local Account:**
  - **Display name** (required, trimmed; error: `"Please enter your name to continue."`)
  - **Email** (optional, email keyboard; hint for future cloud sync linking)
  - **Switch:** `"Enable 4-digit local PIN lock"`
  - **4-digit PIN field** (conditionally shown; obscured numeric input, digits only, max length 4; error: `"PIN must be exactly 4 digits."`)
  - **Action:** **Continue** button
- **Step 2 — Routine Defaults:**
  - **Theme:** Segmented control — `System` / `Light` / `Dark`
  - **Clock format:** Segmented control — `12-hour` / `24-hour`
  - **Week starts on:** Segmented control — `Mon` / `Sun` / `Sat`
  - **Actions:** **Back** button, **Start Wain** primary button (shows spinner while submitting)
- **Footer Action:** `"Restore from JSON backup"` text button → opens **Restore from JSON Backup Dialog**:
  - Multiline JSON input (`hint: '{"app": "wain", ...}'`), inline error display for `BackupFormatException`, **Cancel**, **Restore**.
- **Error Handling:** Inline red validation/creation error below card.

### 3.3 Local PIN Lock (`/lock`)
- **File:** [pin_lock_screen.dart](lib/features/account/presentation/pin_lock_screen.dart)
- **Purpose:** Gates workspace entry when `profile.pinEnabled == true`. Centered card (`maxWidth: 380`).
- **Content:** Lock icon + `"Unlock Wain"`, subtitle (`"Signed in locally as <displayName>."`), obscured 4-digit numeric PIN input (auto-focused, submits on Enter).
- **Action:** **Unlock** button (disabled + spinner while checking).
- **Validation & Error States:**
  - Non-4-digit input: `"Enter your 4-digit PIN."`
  - Wrong PIN: clears input, shows `"Incorrect PIN. Please try again."`
  - Storage/verification exception: resets busy state safely, shows `"Unable to verify PIN right now. Please try again."`

### 3.4 Today Hub (`/today`)
- **File:** [today_screen.dart](lib/features/today/presentation/today_screen.dart)
- **Purpose:** Immediate daily command center tying together Planner, Tasks, Habits, Focus, and Analytics (`maxWidth: 1040`).
- **Header:**
  - Dynamic greeting: `"Good morning"` (`< 12h`), `"Good afternoon"` (`< 17h`), `"Good evening"` (`>= 17h`) + `, <displayName>`
  - Subtitle: `"Today · <Weekday>, <Mon> <Day>"`
  - **Quick Action Controls:**
    - **Task** (outlined) → opens Task Editor dialog
    - **Block** (outlined) → opens Schedule Block dialog for today
    - **Focus** (primary filled) → opens global Focus Mode dialog
- **Daily Summary Card** (tappable → navigates to `/analytics`):
  - **Tasks Done Today:** numeric count (accent color, tabular figures)
  - **Habits Today:** `<completed>/<scheduledActiveToday>` (success color)
  - **Planned vs. Focus:** `<plannedMinutes>m / <focusDurationSummary>`
- **Content Grid** (2-column top row + full-width bottom on `>= 760px`; stacked single column on narrow widths):
  1. **Today's Schedule Card**
     - Header + **Planner** text button (jumps to `/planner`)
     - Shows up to **5** non-cancelled blocks overlapping today, sorted by start time
     - Each row: checkbox (marks block `completed`/`planned` **and** auto-completes linked task!), block title (strikethrough when done), formatted time range (`12h`/`24h`)
     - Empty state: `"No blocks scheduled today. Add one to time-block your day."`
  2. **Priority Tasks Card**
     - Header + **All Tasks** text button (jumps to `/tasks`)
     - Shows up to **5** open top-level tasks sorted by priority (`Urgent → High → Medium → Low`) then `createdAt`
     - Each row: completion checkbox, single-line title, priority pill badge
     - Empty state: `"You're clear on open tasks."`
  3. **Today's Habits Card**
     - Header + **All Habits** text button (jumps to `/habits`)
     - Wrap of `FilterChip` pills for active (non-paused) habits scheduled for today
     - Tapping toggles today's completion (`removeCheckIn` / `upsertCheckIn` at full `targetValue`)
     - Empty state: `"No active habits scheduled for today."`

### 3.5 Analytics (`/analytics`)
- **File:** [analytics_screen.dart](lib/features/analytics/presentation/analytics_screen.dart) | **Logic:** [analytics_logic.dart](lib/features/analytics/domain/analytics_logic.dart)
- **Purpose:** Transparent, raw reconciled metrics across Tasks, Planner, Habits, and Focus (`maxWidth: 1040`). No black-box productivity score.
- **Header:** Title + subtitle + **Range Segmented Control:** `Daily` (1 day) / `Weekly` (7 days) / `Monthly` (30 days).
- **4 KPI Metric Tiles** (4 columns on `>= 760px`, 2×2 grid on narrower screens; tabular figures):
  1. **Tasks Completed:** count completed in range · detail: `"<N> open in backlog"`
  2. **Schedule Adherence:** `<round(blocksCompleted / blocksEvaluated * 100)>%` · detail: `"<done>/<evaluated> blocks done"` *(evaluated = completed, missed, or ended before now)*
  3. **Focus Time:** formatted duration summary (`Xh Ym` / `Xm`) · detail: `"<N> completed session(s)"`
  4. **Habit Consistency:** average `consistencyPercent` across active non-paused habits · detail: `"<N> check-ins in range"`
- **Planned vs. Actual Minutes Chart Card:**
  - Badges: `Planned: <X>m`, `Actual: <Y>m`
  - Paired bar chart (`fl_chart` `BarChart`, height `220px`): neutral bar = planned, accent bar = actual
  - Buckets: 1 bar pair (Daily), 7 daily pairs (Weekly), 6 × 5-day pairs (Monthly)
  - Avoids double-counting activities already backed by a completed `FocusSession`; separates planned overlap vs. actual-time overlap across midnight/bucket boundaries
- **Time Distribution by Project & Source Card:**
  - Color dot + label (project name or `"Planned Blocks"` / source label) + tabular duration summary
  - Empty state: `"Complete a Focus session or Planner block to see time distribution."`

### 3.6 Planner (`/planner`)
- **File:** [planner_screen.dart](lib/features/planner/presentation/planner_screen.dart) | **Dialog:** [schedule_block_dialog.dart](lib/features/planner/presentation/schedule_block_dialog.dart)
- **Purpose:** Time-blocking calendar linking tasks and habits onto concrete time slots (`maxWidth: 1120`).
- **Header:** `"Planner"`, formatted date subtitle (`Mon, Dec 21, 2026`), primary button **New Block**.
- **Toolbar:**
  - Date navigation: **Previous** (`<` steps `-1d` or `-7d` in Week), **Today**, **Next** (`>` steps `+1d` or `+7d`)
  - View mode segmented control: **Day** / **Week** / **Month**
- **View Modes:**
  1. **Day View:**
     - Scrollable hour timeline from **06:00 to 23:00** (`64px` per hour, `64px` time gutter respecting `12h`/`24h`)
     - **Overlap-Aware Lane Layout:** Connected overlapping clusters split track width side-by-side (`layoutOverlappingBlocks`), displaying `· Overlap`
     - **Missed Block Indicator:** Past incomplete blocks switch border & subtitle to warning color and append `· Missed`
     - Each block contains: completion checkbox (marks block `completed` + auto-completes linked task), title (strikethrough when done), time range + status tags, tap-to-edit dialog, and overflow menu (**Move +1 hour**, **Move to tomorrow**, **Delete block**)
     - **Desktop Unscheduled Tasks Panel** (`>= 900px`, `280px` right column): lists open top-level tasks that are **not yet scheduled** on the selected day, each with a `+` icon button to schedule directly onto that day
  2. **Week View:**
     - Vertical list of 7 days starting on user's `weekStartDay` (`Mon`/`Sun`/`Sat`)
     - Shows weekday/date + wrapped pill badges (`<time> <title>`) for each block, or `"No blocks scheduled"`
     - Tapping any day opens it in Day view
  3. **Month View:**
     - 42-cell (`6 × 7`) calendar grid with day numbers (muted outside current month, accent + bold for selected day) and block count badge
     - Bottom summary bar: `"<date> · <N> block(s)"` + **Open Day** button
- **Loading / Error States:** Centered spinner / error message card.
- **Schedule / Edit Time Block Dialog (`_ScheduleBlockDialog`):**
  - Dynamic title: `"New Planner Block"` / `"Edit Time Block"` / `"Schedule Task"` / `"Schedule Habit"`
  - Fields: **Title** (required), **Date Picker** button, **Start Time** & **End Time** pickers (auto-adjusts End +60m if Start passes End), quick duration chips (`30m`, `45m`, `60m`, `90m`), **Repeat** dropdown (`Once`, `Daily`, `Weekdays`, `Weekly`), **Color picker row** (`#4F46E5`, `#0EA5E9`, `#10B981`, `#F59E0B`, `#EC4899` — accessible padded swatches), **Notes** (multiline).
  - Validation: `"Title is required."`, `"End time must be after start time."`
  - Pre-fills title, notes, estimated duration, and color when opened from a Task or Habit.

### 3.7 Tasks, Projects & Goals (`/tasks`)
- **File:** [tasks_screen.dart](lib/features/tasks/presentation/tasks_screen.dart) | **Dialog:** [task_editor_dialog.dart](lib/features/tasks/presentation/task_editor_dialog.dart) | **Filter:** [task_filter.dart](lib/features/tasks/domain/task_filter.dart)
- **Purpose:** Unified task backlog, project grouping, and milestone-driven goals (`maxWidth: 960`).
- **Header:** `"Tasks, Projects & Goals"` + context-sensitive primary button (**New Task** / **New Project** / **New Goal**).
- **Section Switcher (`SegmentedButton`):** **Tasks** / **Projects** / **Goals**.

#### A. Tasks Sub-View
- **Quick Add Bar:** Single-line input (`"Quick add a task (Enter to save)..."`) + upward arrow submit button; inherits active `projectId` filter if one is set.
- **Scope Chips:** `All Open` (excludes done), `Today` (due before end of today, excludes done), `Upcoming` (due tomorrow or later, excludes done), `Inbox` (no project, excludes done), `Completed` (done only).
- **Active Project Filter Chip:** Appears when filtered by a project (`"Project: <name>"`) with dismiss (`×`) button to clear.
- **Search & Priority Bar:**
  - Search field (`"Search tasks, notes, or tags..."`) with clear `×` button — matches task **title, notes, tags, AND subtask titles**
  - Priority dropdown: `All` / `Urgent` / `High` / `Medium` / `Low`
- **Sort Order:** Default `priority` (Urgent→Low, then due date); supports `dueDate` and `recent` in domain logic.
- **Task Item Card** (`_TaskItemCard`):
  - Collapsed row: completion checkbox, clickable title (toggles expand/collapse, strikethrough when done), badge wrap (priority badge color-coded, project badge, `X/Y sub` subtask progress badge, `<N>m` estimate badge), trailing icon buttons (**Schedule on Planner**, **Edit task**, **Delete task** — cascades soft-delete to subtasks).
  - Expanded section: notes text, inline list of **one-level subtasks** (checkbox, title, delete `×` button), inline `"Add a subtask..."` input + **Add** button. *(3-level subtask nesting is rejected at repository level.)*
- **Empty State:** `"No tasks match this view"` + contextual **Clear filters** button when any filter/search/scope is active.

#### B. Projects Sub-View
- Each project card displays: color dot, project name, `"<open> open · <done> done"` (+ `" · Goal: <title>"` if linked), optional `Archived` badge, **Archive/Unarchive** button, **Delete project** button (clears `projectId` on linked tasks inside a transaction).
- Tapping a project card switches to the Tasks sub-view filtered to that project.
- **Create Project Dialog:** **Project name** (required), **Linked Goal** dropdown (`None` or existing goals), **Cancel** / **Create**.
- **Empty State:** `"No projects yet"`.

#### C. Goals Sub-View
- Each goal card displays: title, optional description, status/progress badge (`active` or `"<done>/<total> milestones"`), **Delete goal** button (cascades soft-delete to linked milestones), `LinearProgressIndicator` (when milestones > 0), inline milestone list with checkboxes, inline `"Add milestone..."` input + **Add** button.
- **Create Goal Dialog:** **Goal title** (required), **Description** (optional, 2 lines), **Cancel** / **Create**.
- **Empty State:** `"No goals yet"`.

#### D. Task Editor Dialog (`_TaskEditorDialog`)
- Title: `"New Task"` / `"Edit Task"`
- Fields: **Title** (required, autofocus), **Notes** (3 lines), **Priority** (`Urgent`, `High`, `Medium`, `Low`), **Project** dropdown (`Inbox (No project)` or existing projects; guards against stale deleted projects), **Set due date** picker + clear `×` button, **Estimate (min)** numeric input, **Tags** comma-separated text input (`hint: "deep-work, study"`).
- Actions: **Cancel** / **Save**.

### 3.8 Habits (`/habits`)
- **File:** [habits_screen.dart](lib/features/habits/presentation/habits_screen.dart) | **Dialog:** [habit_editor_dialog.dart](lib/features/habits/presentation/habit_editor_dialog.dart) | **Logic:** [habit_logic.dart](lib/features/habits/domain/habit_logic.dart)
- **Purpose:** Daily, weekday, and times-per-week habit tracking with DST-safe streak math (`maxWidth: 960`).
- **Header:** `"Habits"` + primary button **New Habit**.
- **Habit Card** (`_HabitCard`):
  - Top row: color dot, title (muted when paused), subtitle (frequency + `<value>/<target> <unit> today` for measurable habits), streak badge (`<N>d streak` or `<N>wk streak`), consistency badge (`<round(%)>%` over last 30 days or 4 weeks), optional `Paused` warning badge, overflow menu (**Schedule on Planner**, **Pause / Resume habit**, **Edit**, **Delete** — cascades soft-delete to check-ins).
  - **14-Day Mini Calendar Strip:** 14 equal blocks (oldest → today) with date tooltips, color-coded for completed (accent), skipped (soft warning), scheduled empty (subtle), and unscheduled (background).
  - **Action Row:**
    - If `binary`: **Check In** / **Done Today** toggle button.
    - If `count` or `duration`: **`+1`** (atomic transactional increment, never lowers existing valid high values) + **`Complete (<target>)`**.
    - Secondary: **Skip Today** / **Unskip** button (preserves streaks without penalizing!).
    - Trailing text: `"Best: <bestStreak><unit>"`.
- **Habit Editor Dialog (`_HabitEditorDialog`):**
  - Title: `"New Habit"` / `"Edit Habit"`
  - Fields: **Habit title** (required), **Tracking type** (`Check-in (Done / Not done)`, `Measurable Count`, `Measurable Duration`), **Daily target** & **Unit** (when measurable), **Schedule** (`Every day`, `Specific days of week` with `M/T/W/T/F/S/S` `FilterChip`s, `Times per week` dropdown `1..7`), **Color picker row** (`#10B981`, `#4F46E5`, `#0EA5E9`, `#F59E0B`, `#EC4899`), **Notes** (optional).
  - Validation: title required, target >= 1, at least 1 weekday selected for `weekdays`.
- **Empty State:** `"No habits yet"`.

### 3.9 Global Focus Mode (Persistent Dialog)
- **File:** [focus_modal.dart](lib/features/focus/presentation/focus_modal.dart) | **Logic:** [focus_logic.dart](lib/features/focus/domain/focus_logic.dart)
- **Purpose:** Timestamp-accurate focus timer accessible from anywhere in `WainShell` (Desktop sidebar live card, Tablet rail icon, Mobile AppBar icon/chip) and Today's **Focus** CTA.
- **Accuracy:** Elapsed/remaining seconds are computed from UTC timestamps (`startedAt`, `pausedAt`, `endedAt`, `pausedSeconds`), so backgrounding/restarting the app never drifts the clock.
- **Active Session View** (`active != null`):
  - Status pill (`Running · <mode>` / `Paused · <mode>`)
  - Large `40px` tabular clock (`MM:SS` or `H:MM:SS`)
  - Session title
  - Actions: **Pause** / **Resume**, **Complete** (auto-updates linked `ScheduledActivity.actualStart` & `actualEnd`), **Discard**
- **New Session Setup View** (`active == null`):
  - Mode segmented control: **Pomodoro** (`25m` / `50m` chips) / **Custom** (minutes input, clamped `1–360`) / **Stopwatch** (count-up)
  - **Session label** input
  - **Link to Task (optional)** dropdown (`None (Standalone)` or open non-done tasks; reconciles cleanly if a task finishes while dialog is open)
  - Actions: **Start Focus** (primary) and **Log Past** (outlined → opens manual session dialog)
- **Recent Sessions Log** (always visible below timer/setup):
  - Shows up to **5** completed sessions with title, duration summary, **Edit session** icon button, **Delete session** icon button
  - Empty state: `"No completed focus sessions yet."`
- **Log / Edit Focus Session Dialog (`_ManualSessionDialog`):**
  - Fields: **Session label**, **Duration (min)** (`>= 1`), inline error, **Cancel** / **Save**.

### 3.10 Reminders & Quiet Hours (`/reminders`)
- **File:** [reminders_screen.dart](lib/features/notifications/presentation/reminders_screen.dart) | **Logic:** [reminder_logic.dart](lib/features/notifications/domain/reminder_logic.dart)
- **Purpose:** Local OS notifications (`flutter_local_notifications` + `flutter_timezone` using user's `tz.local` so DST shifts keep local times accurate) with quiet-hours shifting (`maxWidth: 760`).
- **Header:** Back button in AppBar, `"Reminders & Quiet Hours"`, primary **New Reminder** button.
- **Quiet Hours Card:**
  - Shows active range (`"Active 10:00 PM – 7:00 AM. Reminders inside this window shift to end time."`) or `"Off · Notifications fire at their exact scheduled time."`
  - **Disable** button (when active) + **Enable / Change** button (opens two sequential time pickers: start → end). Supports overnight ranges like `22:00 → 07:00`.
  - Changing or disabling quiet hours **immediately reschedules all enabled future/daily reminders** (serialized safely against toggles/deletes).
- **Reminder List Cards:**
  - Each row: adaptive enable/disable `Switch`, title, subtitle (`<time> · <Daily/Once> · <category>`), **Delete reminder** icon button.
  - Re-enabling a reminder during quiet hours persists its quiet-hours-adjusted time.
- **New Reminder Dialog (`_ReminderEditorDialog`):**
  - Fields: **Reminder title** (required), **Category** (`Daily Planning`, `Daily Review`, `Task`, `Habit`, `Planner`), **Time picker** button (schedules next occurrence if time already passed today), **Repeat** (`Daily` / `Once`).
  - Actions: **Cancel** / **Save**.
- **Empty State:** `"No reminders scheduled"`.

### 3.11 Account, Settings & Cloud Sync (`/settings`)
- **File:** [settings_screen.dart](lib/features/settings/presentation/settings_screen.dart) | **Sync Card:** [cloud_sync_card.dart](lib/features/sync/presentation/cloud_sync_card.dart)
- **Purpose:** Profile, appearance/routine preferences, security, reminders shortcut, cloud sync, storage health, and JSON backup (`maxWidth: 720`).
- **Sections (Cards):**
  1. **Local Profile Card:** Display name, status badge (`Cloud Linked` / `Offline-Only`), email (or offline notice), **Edit** button → **Edit Local Profile Dialog** (`Display name` required, `Email` optional).
  2. **Appearance & Routine Card:** Segmented controls for **Theme** (`System` / `Light` / `Dark`), **Clock format** (`12-hour` / `24-hour`), **Week starts on** (`Mon` / `Sun` / `Sat`). Writes are queued sequentially so rapid taps never clobber each other.
  3. **Local PIN Lock Card:** Status description + **Set PIN** (when off) or **Change** + **Disable** (when on). **Set 4-Digit PIN Dialog** validates exactly 4 digits.
  4. **Reminders & Quiet Hours Row:** Tappable navigation row with chevron → pushes `/reminders`.
  5. **Cloud Sync (Supabase) Card (`CloudSyncCard`):**
     - Status badge: `Offline` / `Syncing` / `Sync Error` / `Pending (N)` / `Synced`
     - Subtitle, optional `Last synced` local timestamp, optional inline error text, optional env tip when Supabase env vars are absent
     - When Offline: **Connect Cloud Sync** button (disabled if unconfigured or syncing) → **Cloud Auth Dialog** (toggleable `Sign In to Supabase` / `Create Cloud Account`, email prefilled if present, password 6+ chars, links existing local data & migrates PIN digest safely)
     - When Linked: **Sync Now** button (pull-before-push) + **Use Offline-Only** button (signs out cleanly without losing local data)
  6. **Local Workspace & JSON Backup Card:**
     - Live SQLite health badge (`SQLite Ready` / `Checking...` / `Unavailable` / `DB Error`)
     - **Export JSON** → **Workspace JSON Backup Dialog** (selectable monospace JSON + **Copy JSON** with snackbar confirmation)
     - **Import JSON** → **Import Workspace Backup Dialog** (explicit warning that restoring replaces ALL local workspace data, clears stale sync outbox/cursors, validates schema & JSON format)

---

## 4. Current Design System & Tokens

Current styling lives in [wain_tokens.dart](lib/app/theme/wain_tokens.dart), [wain_theme.dart](lib/app/theme/wain_theme.dart), and [wain_surface.dart](lib/core/widgets/wain_surface.dart).

- **Style:** Calm, bordered, flat Linear/Notion-inspired Material 3 surfaces (zero drop shadows, `1px` crisp borders).
- **Breakpoints:** Tablet `600px` · Desktop `900px` · Today/Analytics 2-col/4-col `760px` · Header wrap `< 560px`.
- **Spacing Scale (4px base):** `4` (`xxs`), `8` (`xs`), `12` (`sm`), `16` (`md`), `20` (`lg`), `24` (`xl`), `32` (`xxl`).
- **Radii:** `6` (`sm`), `10` (`md`), `14` (`lg`), `999` (`full`).
- **Color Palette (Current):**

| Token | Light | Dark |
| :--- | :--- | :--- |
| `background` | `#FAFAFA` | `#0F1115` |
| `sidebar` | `#F4F4F5` | `#13161C` |
| `surface` | `#FFFFFF` | `#171A21` |
| `surfaceSubtle` | `#F4F4F6` | `#1E222B` |
| `border` | `#E4E4E7` | `#262B36` |
| `borderStrong` | `#D4D4D8` | `#353B48` |
| `textPrimary` | `#18181B` | `#F4F4F5` |
| `textSecondary` | `#52525B` | `#A1A1AA` |
| `textMuted` | `#71717A` | `#71717A` |
| `accent` | `#4F46E5` | `#818CF8` |
| `accentSoft` | `#EEF2FF` | `#1E223D` |
| `success` | `#16A34A` | `#22C55E` |
| `warning` | `#D97706` | `#F59E0B` |
| `danger` | `#DC2626` | `#EF4444` |

- **Current Shared Primitives:** `WainCard`, `WainBadge`, `WainPageHeader`, `WainColorPickerRow` (accessible padded swatches).
- **Accessibility Verified:** Passes Flutter's `labeledTapTargetGuideline` and `textContrastGuideline` in both Light and Dark themes (automated in `test/widget_test.dart`). Dark-mode `onPrimary` uses dark background ink for WCAG AA contrast on `#818CF8`.
- **Entity Color Options:** Planner blocks (`#4F46E5`, `#0EA5E9`, `#10B981`, `#F59E0B`, `#EC4899`) and Habits (`#10B981`, `#4F46E5`, `#0EA5E9`, `#F59E0B`, `#EC4899`).

---

## 5. Redesigning Wain From Scratch with Apple Design Principles

Yes—**100% of Wain's visual layer, layouts, navigation chrome, gestures, dialogs/sheets, animations, and typography can be redesigned from scratch** without touching the database, sync engine, or business logic.

### 5.1 Redesign Freedom vs. Protected Invariants

| Layer | Can Change Completely? | Files |
| :--- | :--- | :--- |
| **Theme, Colors, Typography, Shapes** | **Yes (100%)** | `lib/app/theme/wain_tokens.dart`, `lib/app/theme/wain_theme.dart` |
| **Shared Components (Cards, Pills, Bars, Sheets)** | **Yes (100%)** | `lib/core/widgets/wain_surface.dart`, `lib/core/widgets/wain_shell.dart` |
| **All Screen Layouts, Modals & Motion** | **Yes (100%)** | `lib/features/*/presentation/*_screen.dart`, `*_dialog.dart`, `focus_modal.dart` |
| **Icons (Material → Cupertino / SF-style)** | **Yes (100%)** | `cupertino_icons` is already in `pubspec.yaml`; custom icon sets or SVGs work too |
| **State Controllers & Riverpod Providers** | **Keep interfaces** | `lib/features/*/presentation/*_controller.dart` |
| **Domain Math (Streaks, Adherence, Quiet Hours, Filters)** | **Keep intact** | `lib/features/*/domain/*.dart` |
| **Repositories, Drift SQLite & Supabase Sync** | **Keep intact** | `lib/data/**`, `lib/features/*/data/*.dart`, `supabase/` |
| **Test Keys** | **Preserve or update tests** | Existing widget tests reference keys like `quick_add_task_field`, `focus_start_button`, `connect_cloud_sync_button` |

**Core Behavioral Invariants to Preserve in Any Redesign:**
1. Exact 5 primary tabs order (`Today → Analytics → Planner → Tasks → Habits`) unless you intentionally approve changing navigation order (`D-006`).
2. One-level subtask nesting max (`Root → Child`).
3. Raw, transparent analytics metrics (no opaque productivity score, `D-009`).
4. Respect user's `themeMode`, `use24hClock`, `weekStartDay`, and `quietHours`.
5. Keep PIN lock, offline-only mode, JSON export/import warning, and Supabase linking accessible.
6. Minimum **44×44pt** touch targets and **WCAG AA** contrast in both Light and Dark modes.

### 5.2 Apple HIG Principles Mapped to Wain

| Apple HIG Principle | How to Apply It to Wain |
| :--- | :--- |
| **Clarity** | Replace bordered boxes around everything with whitespace, crisp typographic hierarchy (Large Title → Headline → Subheadline → Footnote), high-contrast labels, and focused single-task screens. |
| **Deference** | Let user content (schedule blocks, tasks, habit streaks, timer) dominate. Chrome (tab bars, headers, toolbars) uses subtle translucent blur (`BackdropFilter`) and hairline dividers instead of heavy opaque slabs. |
| **Depth** | Communicate hierarchy using layered materials (grouped background → elevated card/sheet → floating Focus pill → modal sheet with dimmed backdrop) instead of flat `1px` gray strokes around every card. |
| **Direct Manipulation** | Drag tasks onto the Planner timeline, drag to resize/move time blocks, swipe left/right on tasks/habits/reminders for Done/Schedule/Delete, pull-to-refresh on Sync. |
| **Fluid Motion & Springs** | Use gentle spring curves, smooth collapsing Large Titles on scroll, interactive bottom sheet detents (half/full), and matched transitions between Today cards and their full tabs. |
| **Feedback & Haptics** | Subtle haptic ticks (`HapticFeedback.lightImpact` / `selectionClick`) on habit check-ins, task completion, timer start/pause, and snapping planner blocks. |

### 5.3 Visual System: Current vs. Apple-Inspired Direction

| Element | Current (Linear/Notion-inspired) | Apple HIG-Inspired Direction |
| :--- | :--- | :--- |
| **Light Canvas / Cards** | `#FAFAFA` + `#FFFFFF` with `1px` `#E4E4E7` border | Grouped `#F2F2F7` canvas + borderless `#FFFFFF` cards (optional ultra-soft shadow or hairline separators *inside* grouped lists) |
| **Dark Canvas / Cards** | `#0F1115` + `#171A21` with `1px` `#262B36` border | True OLED `#000000` canvas + elevated `#1C1C1E` primary cards + `#2C2C2E` secondary surfaces |
| **Borders** | Outlined boxes around every card & badge | Borderless tonal fills; `0.5px` inset hairlines only between list rows |
| **Corner Radii** | `6` / `10` / `14` | Continuous squircle curves (`ContinuousRectangleBorder`): `12–16pt` rows/cards, `20–24pt` sheets, `999pt` pills |
| **Typography** | Standard Material `22/15/14/12` | Apple-style scale: **Large Title** (`32–34pt Bold`, `-0.6` tracking, collapses to `17pt Semibold` centered nav title on scroll), **Title 3** (`20pt Semibold`), **Body** (`17pt` mobile / `14–15pt` desktop), **Caption** (`12–13pt`), tabular figures for all times/counts |
| **Bars & Overlays** | Solid opaque `AppBar` & `NavigationBar` | Frosted translucent glass (`ImageFilter.blur` + ~75–85% surface opacity) floating over scrolling content |
| **Focus Mode Entry** | AppBar chip (mobile) / sidebar card (desktop) | **Live Activity / Mini-Player Pill** floating cleanly above the tab bar (like Apple Music / Clock) showing ring progress + live timer + quick Pause/Resume button without opening the sheet |
| **Editors & Forms** | Centered `AlertDialog` boxes | **Bottom Sheets with grab handle & detents** on mobile (Apple Reminders/Calendar feel), compact popover/sheet on desktop/iPad |
| **Segmented Controls** | Material `SegmentedButton` with border | Native-style **CupertinoSlidingSegmentedControl** (pill track + sliding white/elevated thumb) |
| **Switches & Pickers** | Mixed Material controls | `CupertinoSwitch`, wheel/compact inline date & time pickers, native-feeling contextual pull-down menus |
| **Empty States** | Small icon + plain text card | Calm SF-symbol-style icon, concise headline, 1-line explanation, and single inline primary pill button |
| **Icons** | `Icons.*` (Material outlined/rounded) | `CupertinoIcons.*` (or custom SF-style thin/medium stroke icons) consistently across all tabs & actions |

### 5.4 Screen-by-Screen Apple Redesign Concepts

| Screen / Flow | Apple-Inspired Redesign Concept |
| :--- | :--- |
| **Splash (`/splash`)** | Minimal pure black/white canvas with subtle app icon mark and calm loading indicator; clean centered retry card on DB error. |
| **Onboarding (`/onboarding`)** | Full-bleed Apple Welcome style: step 1 calm hero mark + minimal grouped name/email/PIN fields; step 2 visual theme preview cards (System/Light/Dark thumbnails) + sliding clock/week controls; smooth horizontal slide transition. |
| **PIN Lock (`/lock`)** | iOS Passcode-style screen: 4 circular dot indicators + clean circular numeric keypad (`0–9`, backspace) with subtle shake animation & haptics on incorrect PIN. |
| **Today (`/today`)** | Apple Fitness/Health meets Reminders: collapsing Large Title (`"Today"` + date), **3 subtle Activity-style summary rings/metrics** (Tasks, Habits, Focus), horizontal quick-action pills, inset grouped Today's Schedule (with current-time accent line), Priority Tasks (swipe to complete), and tappable circular Habit check-in pills. |
| **Analytics (`/analytics`)** | Apple Health style: sliding segmented control (`Day`/`Week`/`Month`), airy Hero KPI cards with subtle tint fills, rounded capsule bars in Planned vs. Actual chart with interactive press tooltips, horizontal proportion bars in Time Distribution. |
| **Planner (`/planner`)** | Apple Calendar style: sticky week strip header on mobile/week view, crisp red/accent **current-time indicator line**, borderless tinted time blocks (accent tint background + `3pt` rounded left accent bar), drag-to-reschedule/resize gestures, compact floating `+` button. |
| **Tasks / Projects / Goals (`/tasks`)** | Apple Reminders style: clean sliding switcher (`Tasks`/`Projects`/`Goals`), pinned spotlight Quick Add pill, horizontal smart-list tiles/pills (`All`, `Today`, `Upcoming`, `Inbox`, `Completed`), inset grouped task rows with circular checkboxes, swipe actions (Complete / Schedule / Delete), bottom sheet editor with inline pickers. |
| **Habits (`/habits`)** | Calm habit journal cards: crisp ring/circle check-in button on each row, smooth animated fill on tap, sleek rounded dot/square 14-day heatmap, subtle flame/streak pill, contextual long-press menu (`Schedule`, `Pause`, `Edit`, `Delete`). |
| **Focus Mode (Global)** | **Dual form:** (1) Persistent frosted **Live Activity Mini-Bar** above tab bar while running/paused, expanding via spring animation into (2) a **full-height distraction-free Focus Sheet** featuring a large animated circular countdown ring, tabular clock, centered task pill, tactile Pause/Complete controls, and clean session history list below. |
| **Reminders (`/reminders`)** | Apple Sleep / Focus Mode style: prominent **Quiet Hours** inset card showing overnight range visually (24h arc or clean capsule bar) with inline pickers, grouped list of reminders with `CupertinoSwitch` toggles. |
| **Settings (`/settings`)** | Classic **Apple Settings grouped inset list**: profile hero header card (avatar initials circle + name + sync pill), icon-badged grouped rows (`Appearance`, `Clock & Week`, `PIN Lock`, `Reminders`, `Cloud Sync`, `SQLite & Backup`), trailing chevrons and crisp footer captions. |

### 5.5 Designer Handoff Checklist

When designing the new Apple-style UI in Figma / Sketch / Penpot, prepare:
1. **Color & Surface Tokens** — Light + OLED Dark palettes (grouped canvas, card, elevated sheet, translucent bar tint, accent, semantic green/orange/red, hairline divider).
2. **Typography Scale** — Large Title, Nav Title, Section Header, Card Title, Body, Subheadline, Footnote, Tabular Numerals (Timer & KPIs).
3. **Core Component Library** — Floating tab bar (5 tabs), desktop frosted sidebar, Live Activity Focus mini-bar, inset grouped card/row, circular checkbox, sliding segmented control, pill badge, bottom sheet with grab handle, empty state.
4. **Key Mobile (`390×844`) & Desktop/Web (`1280×800`) Frames** — Onboarding (2 steps), PIN Lock, Today, Analytics (Daily/Weekly), Planner (Day + Week + Month), Tasks (Tasks/Projects/Goals + expanded subtask card), Habits (binary + measurable + paused), Focus Sheet (Active + Setup + History), Reminders & Quiet Hours, Settings & Cloud Sync.
5. **Interactive States** — Loading, empty, error/retry, active sync/offline, overlap & missed planner blocks, active/paused focus timer, dark mode parity.

---

## 6. Data Model, Business Rules & Sync Architecture

### Local Database (`AppDatabase`, Drift/SQLite `schemaVersion = 5`)
All user-owned entities share standard sync metadata (`id`, `userId`, `createdAt` UTC ms, `updatedAt` UTC ms, `deletedAt` tombstone nullable, `version`, `syncState`: `localOnly` / `pendingUpsert` / `pendingDelete` / `synced`).

| Table | Purpose / Key Fields |
| :--- | :--- |
| `UserProfiles` | `displayName`, `email`, `avatarKey`, `accountMode` (`offlineOnly` / `cloudLinked`), `pinEnabled` |
| `UserPreferences` | `themeMode` (`system`/`light`/`dark`), `accentColorHex`, `use24hClock`, `weekStartDay`, `quietHoursStart`, `quietHoursEnd` |
| `Categories` | Shared labels (`name`, `colorHex`, `iconKey`) across tasks/projects/planner |
| `Goals` | Long-term outcomes (`title`, `description`, `targetDate`, `status`) |
| `Milestones` | Checkpoints linked to `Goals` (`goalId`, `title`, `isCompleted`, `sortOrder`) |
| `Projects` | Task groupings optionally linked to `Goals` (`goalId`, `name`, `colorHex`, `isArchived`) |
| `Tasks` | Action items (`projectId`, `parentTaskId` max 1 level, `title`, `notes`, `priority` `0..3`, `dueAt`, `estimatedMinutes`, `status`, `completedAt`, `tags`) |
| `ScheduledActivities` | Time blocks (`taskId`, `habitId`, `title`, `plannedStart`, `plannedEnd`, `actualStart`, `actualEnd`, `status`, `recurrenceRule`) |
| `Habits` | Routines (`title`, `colorHex`, `targetType` `binary`/`count`/`duration`, `targetValue`, `targetUnit`, `frequencyType`, `frequencyDays`, `timesPerWeek`, `isPaused`) |
| `HabitCheckIns` | Daily logs (`habitId`, `checkInDate` `YYYY-MM-DD`, `value`, `status` `completed`/`skipped`, `note`) |
| `FocusSessions` | Timer records (`taskId`, `activityId`, `habitId`, `title`, `mode`, `plannedSeconds`, `startedAt`, `pausedAt`, `endedAt`, `pausedSeconds`, `status`) |
| `Reminders` | Scheduled alerts (`targetType`, `targetId`, `title`, `remindAt`, `repeatRule`, `isEnabled`) |
| `SyncOperations` | Outbox queue for failed/pending cloud pushes and retry tracking |
| `SyncMetadata` | Per-table pull cursors (`last_pulled_at_<user>_<table>`) and last sync timestamps |

### Priority Enum (`TaskPriority`)
`0` = **Urgent** (danger) · `1` = **High** (warning) · `2` = **Medium** (accent, default) · `3` = **Low** (neutral)

### Cloud Sync & Conflict Resolution (Supabase)
- **Direction:** Pull-before-push so stale local edits never overwrite newer cloud revisions.
- **Pagination:** Keyset cursor pagination on `(updated_at, id)` keeping the newest revision across pages (handles >1,000 rows safely).
- **Conflict Resolution Rules (`resolveSyncConflict`):**
  1. Newer UTC `updatedAt` wins (tombstones preserved so deleted items don't resurrect).
  2. On identical `updatedAt`, higher `version` wins.
  3. On identical `updatedAt` and `version`, soft-delete tombstone (`deletedAt != null`) wins over active.
- **Account Linking:** Migrates local UUID ownership to Supabase auth UID atomically and stages any PIN digest before switching UIDs.

---

## 7. Tech Stack, Project Structure & Run Commands

### Key Dependencies (`pubspec.yaml`)
- **Framework:** Flutter `3.38.5` / Dart `^3.10.4`
- **State & Routing:** `flutter_riverpod ^3.3.2`, `go_router ^17.5.0`
- **Local DB:** `drift >=2.30.0 <2.32.0`, `drift_flutter >=0.2.0 <0.3.0` (`web/sqlite3.wasm` + `web/drift_worker.js` included)
- **Cloud Sync:** `supabase_flutter ^2.18.5`, `connectivity_plus ^7.3.2`
- **Charts & Icons:** `fl_chart ^1.3.2`, `cupertino_icons ^1.0.8`
- **Security & IDs:** `flutter_secure_storage ^11.2.0`, `crypto ^3.0.8`, `uuid ^4.7.0`
- **Notifications:** `flutter_local_notifications ^22.3.3`, `timezone ^0.11.2`, `flutter_timezone ^5.1.1`

### Folder Structure
```text
lib/
├── main.dart
├── app/
│   ├── app.dart                  # MaterialApp.router, theme wiring
│   ├── router/                   # GoRouter routes, gates & WainDestination enum
│   └── theme/                    # WainColors, WainSpacing, WainRadii, WainTheme
├── core/
│   ├── services/                 # WorkspaceBackupService (JSON export/import)
│   └── widgets/                  # WainShell (adaptive nav), WainCard, WainBadge, etc.
├── data/
│   ├── local/                    # Drift AppDatabase (14 tables, v5), SyncFields
│   └── remote/                   # SupabaseConfig, CloudSyncRemote
└── features/
    ├── account/                  # Onboarding, PIN Lock, Splash, AccountController
    ├── analytics/                # AnalyticsScreen, raw metric calculations
    ├── focus/                    # Persistent Focus Mode modal, timer math
    ├── habits/                   # HabitsScreen, HabitEditorDialog, DST-safe streaks
    ├── notifications/            # RemindersScreen, quiet hours, local adapter
    ├── planner/                  # Day/Week/Month Planner, ScheduleBlockDialog
    ├── settings/                 # SettingsScreen, backup & PIN dialogs
    ├── sync/                     # CloudSyncCard, SyncEngine, conflict resolver
    ├── tasks/                    # Tasks/Projects/Goals, TaskEditorDialog, filters
    └── today/                    # TodayScreen hub
supabase/migrations/              # PostgreSQL + RLS migration (0001_wain_initial_schema.sql)
web/                              # sqlite3.wasm, drift_worker.js, icons, manifest
test/                             # 34 unit, DB, sync, widget & accessibility tests
```

### Configuration & Commands
Copy `.env.json.example` to `.env.json` (gitignored) with your public Supabase project values if using cloud sync:
```json
{
  "SUPABASE_URL": "https://your-project-ref.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_your_key_here"
}
```

```powershell
# Run locally with live Supabase sync
flutter run -d chrome --dart-define-from-file=.env.json
flutter run -d windows --dart-define-from-file=.env.json

# Run offline-only (no Supabase flags)
flutter run -d chrome

# Production builds
flutter build web --dart-define-from-file=.env.json
flutter build apk --dart-define-from-file=.env.json

# Verification suite
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

> **Android Build Note:** Gradle `8.13` / AGP `8.11.1` requires JDK 17 (if Android Studio bundles JDK 25, point Flutter to JDK 17 via `flutter config --jdk-dir="<path-to-jdk-17>"`). Core library desugaring is enabled in `android/app/build.gradle.kts` for `flutter_local_notifications`.

---

## 8. Planning & Architecture Docs

- [Product Requirements Document](docs/PRD.md)
- [Decision Log](docs/DECISIONS.md)
- [Technical Architecture](docs/ARCHITECTURE.md)
- [Database & Sync Schema](docs/DATABASE_SCHEMA.md)
- [Development Roadmap](docs/DEVELOPMENT_ROADMAP.md)
- [Supabase Setup Guide](docs/SUPABASE_SETUP.md)
