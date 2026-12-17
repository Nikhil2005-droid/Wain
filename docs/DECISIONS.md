# Wain — Decision Log

| ID | Date | Decision | Rationale | Affected Areas | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **D-001** | 2026-12-12 | Product name is **Wain** (replacing temporary "DayFlow") | Product owner decision | `pubspec.yaml`, manifests, UI, docs | Approved |
| **D-002** | 2026-12-12 | Personal-first target user with **one active account** per workspace on Web, Android, iOS | Keeps daily UX fast and focused while preserving clean multi-user boundaries | Onboarding, Auth, DB | Approved |
| **D-003** | 2026-12-12 | **Offline-first with local user account first**, then **Supabase cloud sync** alongside an offline-only mode | Guarantees offline reliability on day 1 and clean multi-device expansion | Persistence, Onboarding, Settings, Sync | Approved |
| **D-004** | 2026-12-12 | Deliver full feature set via incremental testable milestones (**M0–M10**) | Avoids big-bang regressions while fulfilling full product scope | Roadmap, Testing | Approved |
| **D-005** | 2026-12-12 | **Linked Workspace** relationship between Tasks, Planner Blocks, Habits, Focus Sessions, and Goals | Enables planned-vs-actual analytics without forcing rigid coupling | DB Schema, Repositories, UI | Approved |
| **D-006** | 2026-12-12 | Navigation order: **1. Today → 2. Analytics → 3. Planner → 4. Tasks → 5. Habits** (+ persistent Focus & Settings) | Balances immediate daily execution with high visibility on progress | Router, Web Sidebar, Mobile Nav | Approved |
| **D-007** | 2026-12-12 | Target backend for cloud sync is **Supabase** (Auth + PostgreSQL + RLS), paired locally with **Drift (SQLite)** | Relational SQL aligns with linked entities and analytics queries | Data layer, Sync, Backend | Approved |
| **D-008** | 2026-12-12 | System-following **Light & Dark** theme tokens, Linear/Notion-inspired minimal hierarchy | Consistent calm UX across desktop/web and mobile | Theme, Design System | Approved |
| **D-009** | 2026-12-12 | No opaque "productivity score" in Analytics; expose raw reconciled metrics only | Preserves user trust and actionable clarity | Analytics | Approved |
