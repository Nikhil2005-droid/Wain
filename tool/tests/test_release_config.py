import base64
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[2] / ".github/scripts/prepare_release.py"
spec = importlib.util.spec_from_file_location("prepare_release", SCRIPT)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ReleaseConfigurationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        previous = Path.cwd()
        os.chdir(self.temp.name)
        self.addCleanup(os.chdir, previous)
        Path("android").mkdir()
        Path("pubspec.yaml").write_text("name: wain\nversion: 1.2.3+4\n")
        self.env = {
            "SHOREBIRD_APP_ID": "8d9b4f21-7a5a-4f1e-9a4b-6f8b3c2c0e11",
            "SHOREBIRD_TOKEN": "test-token",
            "SUPABASE_URL": "https://test.supabase.co",
            "SUPABASE_ANON_KEY": "sb_publishable_test",
            "ANDROID_KEYSTORE_BASE64": base64.b64encode(b"test-keystore").decode(),
            "ANDROID_STORE_PASSWORD": " password with spaces ",
            "ANDROID_KEY_ALIAS": "upload",
            "ANDROID_KEY_PASSWORD": "password\\with\\slashes",
            "RUNNER_TEMP": self.temp.name,
            "RELEASE_TAG": "v1.2.3",
        }

    def prepare(self):
        with patch.dict(os.environ, self.env, clear=True):
            module.prepare()

    def test_preserves_public_config_and_java_property_escaping(self):
        self.prepare()
        self.assertEqual(json.loads(Path(".env.json").read_text())["SUPABASE_URL"], self.env["SUPABASE_URL"])
        properties = Path("android/key.properties").read_text()
        self.assertIn(r"password\ with\ spaces", properties)
        self.assertIn("storePassword=" + r"\ password\ with\ spaces\ " + "\n", properties)
        self.assertIn(r"password\\with\\slashes", properties)
        self.assertIn("auto_update: false", Path("shorebird.yaml").read_text())

    def test_rejects_wrong_tag_and_wrong_patch_baseline(self):
        for name, value in (("RELEASE_TAG", "v9.9.9"), ("PATCH_RELEASE_VERSION", "1.2.3+5")):
            with self.subTest(name=name):
                with patch.dict(os.environ, {**self.env, name: value}, clear=True):
                    with self.assertRaises(ValueError):
                        module.prepare()

    def test_rejects_secret_supabase_keys_and_missing_signing(self):
        for name, value in (("SUPABASE_ANON_KEY", "sb_secret_private"), ("ANDROID_STORE_PASSWORD", "")):
            with self.subTest(name=name):
                with patch.dict(os.environ, {**self.env, name: value}, clear=True):
                    with self.assertRaises(ValueError):
                        module.prepare()
        claims = base64.urlsafe_b64encode(json.dumps({"role": "service_role"}).encode()).decode().rstrip("=")
        self.env["SUPABASE_ANON_KEY"] = f"header.{claims}.signature"
        with self.assertRaises(ValueError):
            self.prepare()


if __name__ == "__main__":
    unittest.main()
