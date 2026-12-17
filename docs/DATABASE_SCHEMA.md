# Wain — Database & Sync Schema Specification

## 1. Sync-Ready Column Contract
Every user-owned entity includes these columns from Milestone 1 onward so offline data upgrades cleanly to Supabase Cloud Sync in Milestone 9:

| Column | Type (SQLite / Postgres) | Purpose |
| :--- | :--- | :--- |
| `id` | `TEXT` / `UUID` (PK) | Client-generated UUID; prevents ID collisions across offline devices |
| `user_id` | `TEXT` / `UUID` | Local profile ID initially; mapped to `auth.uid()` when Supabase sync is linked |
| `created_at` | `INTEGER` (UTC epoch ms) / `TIMESTAMPTZ` | Creation timestamp |
| `updated_at` | `INTEGER` (UTC epoch ms) / `TIMESTAMPTZ` | Last modification timestamp for deterministic sync resolution |
| `deleted_at` | `INTEGER?` / `TIMESTAMPTZ?` | Soft-delete tombstone so deletions propagate safely during sync |
| `version` | `INTEGER` | Monotonic per-record revision counter |
| `sync_state` | `TEXT` (`localOnly \| pendingUpsert \| pendingDelete \| synced`) | Local sync tracking (not stored in remote Postgres) |

---

## 2. Core Tables (Planned Incremental Rollout)

* **M1–M2 (Foundation & Account):**
  * `user_profiles`: `id`, `display_name`, `email`, `avatar_key`, `account_mode` (`offlineOnly | cloudLinked`), `pin_enabled`, `created_at`, `updated_at`
  * `user_preferences`: `id`, `user_id`, `theme_mode`, `accent_color_hex`, `use_24h_clock`, `week_start_day`, `quiet_hours_start`, `quiet_hours_end`, `updated_at`
* **M3 (Tasks, Projects & Goals):**
  * `categories`: `id`, `user_id`, `name`, `color_hex`, `icon_key`
  * `goals`: `id`, `user_id`, `title`, `description`, `target_date`, `status`
  * `milestones`: `id`, `user_id`, `goal_id`, `title`, `target_date`, `is_completed`
  * `projects`: `id`, `user_id`, `goal_id`, `category_id`, `name`, `color_hex`, `is_archived`
  * `tasks`: `id`, `user_id`, `project_id`, `parent_task_id`, `category_id`, `title`, `notes`, `priority`, `due_at`, `estimated_minutes`, `status`, `completed_at`
* **M4 (Daily Planner & Calendar):**
  * `scheduled_activities`: `id`, `user_id`, `task_id?`, `habit_id?`, `category_id?`, `title`, `notes`, `planned_start`, `planned_end`, `actual_start?`, `actual_end?`, `status` (`planned | inProgress | completed | missed | cancelled`), `recurrence_rule?`
* **M5 (Habits):**
  * `habits`: `id`, `user_id`, `category_id?`, `title`, `target_type` (`binary | count | duration`), `target_value`, `target_unit`, `frequency_rule`, `is_paused`
  * `habit_check_ins`: `id`, `user_id`, `habit_id`, `check_in_date` (`YYYY-MM-DD`), `value`, `status` (`completed | skipped`), `note`
* **M6 (Focus Mode):**
  * `focus_sessions`: `id`, `user_id`, `task_id?`, `activity_id?`, `habit_id?`, `mode` (`pomodoro | custom | stopwatch`), `planned_seconds?`, `started_at`, `ended_at?`, `paused_seconds`, `status` (`running | paused | completed | discarded`)
* **M8 (Notifications):**
  * `reminders`: `id`, `user_id`, `target_type`, `target_id`, `remind_at`, `is_enabled`
* **M9 (Cloud Sync Outbox):**
  * `sync_operations`: `id`, `entity_type`, `entity_id`, `operation` (`upsert | delete`), `payload_json`, `attempts`, `last_error`, `created_at`
