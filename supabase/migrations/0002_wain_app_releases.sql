-- Wain app release version metadata for in-app update prompts.
-- Safe to run multiple times (idempotent).

CREATE TABLE IF NOT EXISTS public.app_releases (
  platform TEXT PRIMARY KEY CHECK (platform IN ('android', 'ios', 'web', 'windows')),
  latest_version TEXT NOT NULL,
  min_supported_version TEXT NOT NULL,
  download_url TEXT NOT NULL,
  release_notes TEXT,
  updated_at BIGINT NOT NULL DEFAULT (EXTRACT(EPOCH FROM NOW()) * 1000)::BIGINT
);

ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read app releases" ON public.app_releases;
CREATE POLICY "Public read app releases" ON public.app_releases
  FOR SELECT USING (true);

-- Seed initial 1.0.0 entries (only service_role / SQL Editor can update rows).
INSERT INTO public.app_releases (platform, latest_version, min_supported_version, download_url, release_notes)
VALUES
  ('android', '1.0.0', '1.0.0', 'https://github.com/Nikhil2005-droid/Wain/releases/latest', 'Initial Wain release.'),
  ('web', '1.0.0', '1.0.0', 'https://github.com/Nikhil2005-droid/Wain/releases/latest', 'Initial Wain release.'),
  ('windows', '1.0.0', '1.0.0', 'https://github.com/Nikhil2005-droid/Wain/releases/latest', 'Initial Wain release.'),
  ('ios', '1.0.0', '1.0.0', 'https://github.com/Nikhil2005-droid/Wain/releases/latest', 'Initial Wain release.')
ON CONFLICT (platform) DO NOTHING;
