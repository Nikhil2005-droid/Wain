# Wain — Development Roadmap

Every milestone ends with a bounded verification pass (`dart format`, `flutter analyze`, `flutter test`) and CodeRabbit diff review before moving to the next milestone.

| Milestone | Scope | Exit Evidence |
| :--- | :--- | :--- |
| **M0** | Docs & workflow initialization (`docs/`, `README.md`) | Planning docs committed and aligned with Gates 1–6 |
| **M1** | Design system (Light/Dark tokens), `go_router`, `flutter_riverpod`, responsive Web/Mobile shell (`Today → Analytics → Planner → Tasks → Habits`), Drift DB foundation | App compiles & runs; navigation order + responsive shell + Drift DB verified by `flutter analyze` and `flutter test` |
| **M2** | Offline local account onboarding, optional PIN lock, Settings & preferences, JSON export/import | Onboarding, preference persistence, and JSON round-trip tests pass |
| **M3** | Tasks, subtasks, priorities, search/filters, Projects, Goals & Milestones | Repository & widget tests pass for full CRUD and filters |
| **M4** | Daily Planner timeline, Task-to-block scheduling, overlap indicator, missed-block reschedule, Weekly/Monthly Calendar | Timeline layout, conflict detection, and reschedule tests pass |
| **M5** | Habit Tracker (binary + target), custom frequencies, Pause mode, streaks & completion calendar | Streak calculation edge-case unit tests & widget tests pass |
| **M6** | Focus Mode (Pomodoro, custom, stopwatch), timestamp-based elapsed math, persistent mini-bar, session log editing | Timer math & background-elapsed unit tests + widget tests pass |
| **M7** | Today Dashboard hub + Analytics charts (planned vs. actual, consistency %, category breakdown) | Analytics reconciliation tests confirm 100% match with source records |
| **M8** | Local Notifications & Reminders + quiet hours | Reminder scheduling logic & permission fallback tests pass |
| **M9** | Supabase Cloud Sync (Auth, Postgres + RLS, local-to-cloud linking, outbox sync, offline-only toggle) | Sync outbox, idempotency, and conflict-resolution tests pass |
| **M10** | Release readiness across Web, Android, iOS | Platform build checks, accessibility pass, CodeRabbit triage complete |
