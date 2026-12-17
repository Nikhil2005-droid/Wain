# Wain

**Plan your day. Track your actions. Build consistency. Understand your progress.**

Wain is a cross-platform personal productivity workspace built with **Flutter** and **Dart** targeting **Web, Android, and iOS**. It unifies daily time-blocking, tasks, habits, focus sessions, goals, and transparent progress analytics—designed offline-first with a local user account and sync-ready architecture for Supabase cloud sync.

## Planning & Architecture Docs
* [Product Requirements Document](docs/PRD.md)
* [Decision Log](docs/DECISIONS.md)
* [Technical Architecture](docs/ARCHITECTURE.md)
* [Database & Sync Schema](docs/DATABASE_SCHEMA.md)
* [Development Roadmap](docs/DEVELOPMENT_ROADMAP.md)

## Workflow Tools
* **Planning:** Structured milestone & decision tracking in `docs/` (GSD-style workflow).
* **Implementation:** Scoped single-milestone execution.
* **Verification:** Bounded verification loop (`dart format`, `flutter analyze`, `flutter test`).
* **Code Review:** CodeRabbit review integration (MCP connected; local CLI optional).

## Verification Commands
```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```
