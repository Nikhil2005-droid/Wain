# Wain — Supabase Cloud Sync Setup

Wain runs **offline-first** by default with zero backend dependencies. When you are ready to enable multi-device cloud sync:

1. Create a Supabase project at <https://supabase.com>.
2. Apply both migrations in order: [0001_wain_initial_schema.sql](../supabase/migrations/0001_wain_initial_schema.sql) and [0002_wain_app_releases.sql](../supabase/migrations/0002_wain_app_releases.sql). On existing projects, check migration history first; initial policy creation must not be replayed blindly.
3. Create a local gitignored `.env.json` (or pass values via `--dart-define`) and run Wain:

```bash
flutter run --dart-define-from-file=.env.json
```

Or pass flags directly:

```bash
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_KEY
```

4. In Wain, open **Account & Settings → Cloud Sync (Supabase)** to sign up or sign in, automatically link your local offline records, and sync across Web, Android, and iOS. You can switch back to **Offline-Only** at any time without losing local data.
