"""Read-only Supabase smoke check. Never prints keys, tokens or user records."""
import argparse
import json
import os
from pathlib import Path
import sys
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

PRIVATE_TABLES = (
    "user_profiles", "user_preferences", "categories", "goals", "milestones",
    "projects", "tasks", "scheduled_activities", "habits", "habit_check_ins",
    "focus_sessions", "reminders",
)


def verify(config):
    base = config.get("SUPABASE_URL", "").rstrip("/")
    key = config.get("SUPABASE_ANON_KEY") or config.get("SUPABASE_PUBLISHABLE_KEY", "")
    if not base.startswith("https://") or not key:
        print("FAIL: Configure SUPABASE_URL and a public anon/publishable key.")
        return False
    def get(path):
        request = Request(base + path, headers={"apikey": key})
        with urlopen(request, timeout=20) as response:
            return json.load(response)
    checks = [("auth settings", "/auth/v1/settings")]
    checks += [(name, f"/rest/v1/{name}?select=id&limit=1") for name in PRIVATE_TABLES]
    checks += [("app_releases", "/rest/v1/app_releases?select=platform,latest_version,min_supported_version,download_url")]
    passed = True
    for name, path in checks:
        try:
            data = get(path)
            if name in PRIVATE_TABLES and data != []:
                print(f"FAIL: {name} returned data to an anonymous caller.")
                passed = False
            elif name == "auth settings" and not data.get("external", {}).get("email"):
                print("FAIL: Email authentication is disabled.")
                passed = False
            elif name == "app_releases":
                platforms = {row.get("platform") for row in data}
                missing = {"android", "ios", "web"} - platforms
                if missing:
                    print("FAIL: Missing app release metadata for " + ", ".join(sorted(missing)))
                    passed = False
                elif any(not str(row.get("download_url", "")).startswith("https://") for row in data):
                    print("FAIL: Release URLs must use HTTPS.")
                    passed = False
                else:
                    print("PASS: Public release metadata is available.")
            else:
                print(f"PASS: {name}" + (" has no anonymous rows." if name in PRIVATE_TABLES else "."))
        except HTTPError as error:
            print(f"FAIL: {name} returned HTTP {error.code}.")
            passed = False
        except (URLError, TimeoutError, ValueError, OSError):
            print(f"FAIL: {name} could not be checked.")
            passed = False
    print("These checks do not prove authenticated isolation or cross-device synchronization.")
    return passed


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", default=".env.json")
    args = parser.parse_args()
    try:
        config = json.loads(Path(args.config).read_text()) if Path(args.config).exists() else dict(os.environ)
        sys.exit(0 if verify(config) else 1)
    except (ValueError, OSError):
        print("FAIL: Could not read configuration; create .env.json from .env.json.example.")
        sys.exit(1)
