# Wain — Technical Architecture

## 1. Layering & Directory Structure
Wain uses a feature-first Flutter architecture backed by `flutter_riverpod` for state/DI, `go_router` for URL- and deep-link-safe navigation, and `drift` (SQLite) for local-first persistence across Web, Android, and iOS.

```text
lib/
├── app/
│   ├── app.dart
│   ├── router/          # GoRouter configuration & stateful shell navigation
│   └── theme/           # Design tokens (Light & Dark), typography, radii, spacing
├── core/
│   ├── constants/
│   ├── errors/
│   ├── services/        # Clock, UUID, JSON backup, notifications
│   ├── utils/
│   └── widgets/         # Shared surfaces, responsive helpers, empty/error states
├── data/
│   ├── local/           # Drift database, tables, DAOs, platform connection
│   ├── remote/          # Supabase adapter (M9)
│   └── repositories/    # Repository interfaces & local-first implementations
├── features/
│   ├── account/         # Local onboarding, optional PIN lock, profile, sync link
│   ├── today/           # Dashboard hub
│   ├── analytics/       # Reconciled metrics & charts
│   ├── planner/         # Daily timeline + calendar views
│   ├── tasks/           # Tasks, subtasks, projects, goals, milestones
│   ├── habits/          # Habits, check-ins, streaks
│   ├── focus/           # Timestamp-accurate focus timer & session history
│   ├── notifications/   # Reminders & quiet hours
│   └── settings/        # Preferences, theme, backup
└── main.dart
```

## 2. Responsive Layout Contract
* **Mobile (`< 600px`):** `NavigationBar` bottom navigation (5 destinations in `Today → Analytics → Planner → Tasks → Habits` order) + compact header with Focus quick trigger & Settings/Profile action.
* **Tablet (`600px–899px`):** `NavigationRail` + adaptive multi-column content.
* **Web / Desktop (`>= 900px`):** Persistent `240px` left sidebar with quick-add button, 5 ordered destinations, active Focus mini-widget, and footer Account/Sync status card.

## 3. Sync-Ready Boundary (Local-First → Supabase)
* UI and domain controllers talk **only** to repository abstractions, never directly to Supabase.
* Local Drift tables are the single source of truth for UI reads/writes.
* Sync (M9) runs asynchronously via an explicit `SyncOperation` outbox against Supabase PostgreSQL protected by Row-Level Security (`user_id = auth.uid()`).

## 4. Development Workflow & Tools
* **Planning (GSD-style):** Maintained in `docs/` (`PRD.md`, `DECISIONS.md`, `DEVELOPMENT_ROADMAP.md`).
* **Implementation:** One scoped milestone/task at a time (`Roo Code` / Antigravity scoped workflow).
* **Verification (Ralph-style bounded loop):** `dart format --output=none --set-exit-if-changed .` → `flutter analyze` → `flutter test`.
* **Review:** CodeRabbit MCP / plugin diff review at milestone checkpoints. *(Note: Local `.coderabbit.yaml` generation requires the CodeRabbit CLI per plugin policy and is deferred until the CLI is installed.)*
