"""Validate CI configuration and write build inputs without logging secrets."""
import base64
import json
import os
from pathlib import Path
import re
import sys
from urllib.parse import urlparse
import uuid


def required(name, trim=True):
    value = os.environ.get(name, "")
    if trim:
        value = value.strip()
    if not value:
        raise ValueError(f"Missing {name}")
    return value


def prepare():
    app_id = str(uuid.UUID(required("SHOREBIRD_APP_ID")))
    if uuid.UUID(app_id).int == 0:
        raise ValueError("Use the registered Shorebird app ID")
    required("SHOREBIRD_TOKEN")
    url = required("SUPABASE_URL")
    if urlparse(url).scheme != "https" or not urlparse(url).hostname:
        raise ValueError("Invalid Supabase URL")
    key = required("SUPABASE_ANON_KEY")
    if key.startswith("sb_secret_"):
        raise ValueError("Never embed a secret key in the app")
    if key.count(".") == 2:
        payload = key.split(".")[1]
        claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
        if claims.get("role") != "anon":
            raise ValueError("The Supabase JWT must have the anon role")
    elif not key.startswith("sb_publishable_"):
        raise ValueError("Use a public publishable key or anon JWT")
    match = re.search(r"^version:\s*(\d+\.\d+\.\d+\+\d+)\s*$", Path("pubspec.yaml").read_text(), re.M)
    if not match:
        raise ValueError("Invalid pubspec version")
    version = match.group(1)
    tag = os.environ.get("RELEASE_TAG", "")
    if tag and tag != "v" + version.split("+")[0]:
        raise ValueError("Release tag must match pubspec.yaml")
    patch = os.environ.get("PATCH_RELEASE_VERSION", "")
    if patch and patch != version:
        raise ValueError("Patch version must match pubspec.yaml exactly")
    secrets = {
        "storePassword": required("ANDROID_STORE_PASSWORD", trim=False),
        "keyAlias": required("ANDROID_KEY_ALIAS", trim=False),
        "keyPassword": required("ANDROID_KEY_PASSWORD", trim=False),
    }
    keystore_bytes = base64.b64decode(required("ANDROID_KEYSTORE_BASE64"), validate=True)
    keystore = Path(required("RUNNER_TEMP")) / "wain-release.jks"
    Path("shorebird.yaml").write_text(f"app_id: {app_id}\nauto_update: false\n")
    Path(".env.json").write_text(json.dumps({"SUPABASE_URL": url, "SUPABASE_ANON_KEY": key}))
    keystore.write_bytes(keystore_bytes)
    def prop(value):
        return value.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t").replace(" ", "\\ ")
    properties = {"storeFile": keystore.as_posix(), **secrets}
    Path("android/key.properties").write_text("\n".join(f"{k}={prop(v)}" for k, v in properties.items()) + "\n")
    print(f"Validated release configuration for {version}; credentials were not printed.")


if __name__ == "__main__":
    try:
        prepare()
    except (ValueError, OSError, KeyError):
        print("::error::Release configuration is missing or invalid. Check required variables, public Supabase key, exact version and Android signing secrets in docs/RELEASE_SETUP.md.", file=sys.stderr)
        sys.exit(1)
