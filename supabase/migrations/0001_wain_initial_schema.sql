-- Wain Supabase PostgreSQL Schema & Row-Level Security (M9)
-- Apply via Supabase SQL Editor or `supabase db push`.

CREATE TABLE IF NOT EXISTS public.user_profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT NOT NULL,
  email TEXT,
  avatar_key TEXT NOT NULL DEFAULT 'default',
  account_mode TEXT NOT NULL DEFAULT 'cloudLinked',
  pin_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.user_preferences (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  theme_mode TEXT NOT NULL DEFAULT 'system',
  accent_color_hex TEXT NOT NULL DEFAULT '#4F46E5',
  use_24h_clock BOOLEAN NOT NULL DEFAULT FALSE,
  week_start_day INTEGER NOT NULL DEFAULT 1,
  quiet_hours_start INTEGER,
  quiet_hours_end INTEGER,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.categories (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  color_hex TEXT NOT NULL DEFAULT '#4F46E5',
  icon_key TEXT NOT NULL DEFAULT 'folder',
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.goals (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT,
  target_date BIGINT,
  status TEXT NOT NULL DEFAULT 'active',
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.milestones (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  goal_id UUID NOT NULL REFERENCES public.goals(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  target_date BIGINT,
  is_completed BOOLEAN NOT NULL DEFAULT FALSE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.projects (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  goal_id UUID REFERENCES public.goals(id) ON DELETE SET NULL,
  category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  color_hex TEXT NOT NULL DEFAULT '#4F46E5',
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.tasks (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  project_id UUID REFERENCES public.projects(id) ON DELETE SET NULL,
  parent_task_id UUID REFERENCES public.tasks(id) ON DELETE CASCADE,
  category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  notes TEXT,
  priority INTEGER NOT NULL DEFAULT 2,
  due_at BIGINT,
  estimated_minutes INTEGER,
  status TEXT NOT NULL DEFAULT 'todo',
  completed_at BIGINT,
  tags TEXT NOT NULL DEFAULT '',
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.scheduled_activities (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  task_id UUID REFERENCES public.tasks(id) ON DELETE SET NULL,
  habit_id UUID,
  category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  notes TEXT,
  color_hex TEXT NOT NULL DEFAULT '#4F46E5',
  planned_start BIGINT NOT NULL,
  planned_end BIGINT NOT NULL,
  actual_start BIGINT,
  actual_end BIGINT,
  status TEXT NOT NULL DEFAULT 'planned',
  recurrence_rule TEXT,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.habits (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  notes TEXT,
  color_hex TEXT NOT NULL DEFAULT '#10B981',
  target_type TEXT NOT NULL DEFAULT 'binary',
  target_value INTEGER NOT NULL DEFAULT 1,
  target_unit TEXT NOT NULL DEFAULT '',
  frequency_type TEXT NOT NULL DEFAULT 'daily',
  frequency_days TEXT NOT NULL DEFAULT '1,2,3,4,5,6,7',
  times_per_week INTEGER NOT NULL DEFAULT 7,
  is_paused BOOLEAN NOT NULL DEFAULT FALSE,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.habit_check_ins (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  habit_id UUID NOT NULL REFERENCES public.habits(id) ON DELETE CASCADE,
  check_in_date TEXT NOT NULL,
  value INTEGER NOT NULL DEFAULT 1,
  status TEXT NOT NULL DEFAULT 'completed',
  note TEXT,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.focus_sessions (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  task_id UUID REFERENCES public.tasks(id) ON DELETE SET NULL,
  activity_id UUID REFERENCES public.scheduled_activities(id) ON DELETE SET NULL,
  habit_id UUID REFERENCES public.habits(id) ON DELETE SET NULL,
  title TEXT NOT NULL DEFAULT 'Focus Session',
  mode TEXT NOT NULL DEFAULT 'pomodoro',
  planned_seconds INTEGER,
  started_at BIGINT NOT NULL,
  paused_at BIGINT,
  ended_at BIGINT,
  paused_seconds INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'running',
  notes TEXT,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.reminders (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  target_type TEXT NOT NULL DEFAULT 'task',
  target_id TEXT,
  title TEXT NOT NULL,
  remind_at BIGINT NOT NULL,
  repeat_rule TEXT NOT NULL DEFAULT 'none',
  is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  deleted_at BIGINT,
  version INTEGER NOT NULL DEFAULT 1
);

-- Incremental sync indexes
CREATE INDEX IF NOT EXISTS idx_user_preferences_sync ON public.user_preferences(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_categories_sync ON public.categories(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_goals_sync ON public.goals(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_milestones_sync ON public.milestones(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_projects_sync ON public.projects(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_tasks_sync ON public.tasks(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_scheduled_activities_sync ON public.scheduled_activities(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_habits_sync ON public.habits(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_habit_check_ins_sync ON public.habit_check_ins(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_focus_sessions_sync ON public.focus_sessions(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_reminders_sync ON public.reminders(user_id, updated_at);

-- Row-Level Security
ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own profile" ON public.user_profiles
  FOR ALL USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'user_preferences',
    'categories',
    'goals',
    'milestones',
    'projects',
    'tasks',
    'scheduled_activities',
    'habits',
    'habit_check_ins',
    'focus_sessions',
    'reminders'
  ]
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY;', tbl);
    EXECUTE format(
      'CREATE POLICY "Users manage own %I" ON public.%I FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);',
      tbl, tbl
    );
  END LOOP;
END $$;
