# Wain — Product Requirements Document (PRD)

> **Status:** Approved (Gates 1–6)  
> **Product Name:** Wain  
> **Platforms:** Web, Android, iOS (Flutter + Dart)  
> **Target Audience:** Personal-first (single active account per device workspace), structured cleanly for future multi-user support  
> **Delivery Strategy:** Offline-first with local user account first (M0–M8), followed by Supabase multi-device cloud sync alongside an optional offline-only mode (M9–M10).

---

## 1. Product Vision & Promise
**Plan your day. Track your actions. Build consistency. Understand your progress.**

Wain connects daily scheduling, task management, habit tracking, focus sessions, goals/projects, and transparent productivity analytics into one calm, Linear/Notion-inspired workspace answering three core questions:
1. What did I plan to do?
2. What did I actually do?
3. How consistently am I improving?

---

## 2. Core Data Model Concept: Linked Workspace
* **Tasks** can live unscheduled (inbox, projects, goals) or be scheduled onto the **Daily Planner** as one or more time blocks.
* **Planner blocks** can wrap a linked Task or Habit, or exist as standalone events (meetings, breaks).
* **Habits** have dedicated check-ins, schedules, and streaks, with optional scheduled planner blocks.
* **Focus sessions** can run standalone or attach to a Task, Planner block, or Habit so actual focus time reconciles into Analytics.

---

## 3. Primary Navigation & Responsive Experience
Exact navigation order across Mobile bottom bar and Web persistent sidebar:
1. **Today** — Action-first daily hub (current/next block, top tasks, habit quick check-ins, compact progress strip, 1-tap Focus start).
2. **Analytics** — Transparent, raw reconciled metrics (planned vs. actual duration, task completion, habit consistency %, focus time by category/project, daily/weekly/monthly trends). No opaque single score.
3. **Planner** — Hour-by-hour timeline with overlap indicators, 1-tap rescheduling for missed blocks, collapsible unscheduled task drawer, and Daily/Weekly/Monthly Calendar switcher.
4. **Tasks** — Inbox, Today, Upcoming, Projects, Goals & Milestones, subtasks, priorities, tags, search & filters.
5. **Habits** — Binary & measurable target habits, custom weekly frequencies, streak-preserving Pause mode, completion calendar.

*Always accessible:* Persistent **Focus Mode** mini-timer/modal and **Account & Settings** (profile, optional PIN lock, theme/accent, clock/week-start, JSON export/import, Offline-Only vs. Supabase Cloud Sync).

---

## 4. Non-Functional Requirements
* **Offline resilience:** All core reads/writes hit local Drift/SQLite first and never block on network availability.
* **Cross-platform layout:** Responsive breakpoints for Mobile (`< 600px`), Tablet (`600px–899px`), and Web/Desktop (`>= 900px`).
* **Accessibility:** High-contrast Light & Dark tokens, semantic labels on interactive controls, keyboard navigation support on Web.
* **Data ownership:** Built-in JSON export/import from M2; soft-delete tombstones (`deletedAt`) for safe sync and recovery.
* **Transparency:** Every analytics metric traces directly to stored records (`Tasks`, `ScheduledActivities`, `HabitCheckIns`, `FocusSessions`).
