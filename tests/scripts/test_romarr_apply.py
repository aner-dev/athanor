#!/usr/bin/env python3
"""Tests sintéticos de `scripts/romarr-apply.py` (T2, S6-S8).

Todo corre offline en un tempdir: el `romarr.json` de fixture es un JSON
sintético con claves gestionadas desactualizadas y claves ajenas que deben
sobrevivir. El perfil aplicado es el del repo, así que estos tests custodian
también su contrato (paths, secretos por nombre y límites de ADR-129).
"""

import contextlib
import importlib.util
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "romarr-apply.py"
PROFILE = REPO / "config" / "arr-stack" / "romarr" / "profile.json"

SECRET_ENV = "ROMARR_API_KEY"
SECRET_VALUE = "unit-secret-romarr-not-in-repo-9f3ac1"

FIXTURE = {
    "library_path": "/old/romarr-library",
    "downloads_path": "/old/downloads",
    "rom_hub": {
        "staging_dir": "/old/staging",
        "seccomp_required": False,
        "allow_unsandboxed_plugins": True,
    },
    "api_key": "stale-fixture-value",
    "ui": {"theme": "dark"},
    "unmanaged": {"keep": "yes", "nested": {"answer": 42}},
}


def flatten(data, prefix=""):
    """Aplana un objeto a paths `a.b`, independiente del applier."""
    result = {}
    for key, value in data.items():
        path = f"{prefix}.{key}" if prefix else key
        if isinstance(value, dict):
            result.update(flatten(value, path))
        else:
            result[path] = value
    return result


def get_path(data, path):
    node = data
    for part in path.split("."):
        node = node[part]
    return node


class RomarrApplyTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.config_dir = Path(tmp.name) / "config"
        self.config_dir.mkdir()
        self.target = self.config_dir / "romarr.json"
        self.target.write_text(json.dumps(FIXTURE, indent=2) + "\n", encoding="utf-8")
        self.original = self.target.read_bytes()

    # --- helpers -----------------------------------------------------------
    def run_applier(self, *args, drop_env=()):
        env = os.environ.copy()
        env[SECRET_ENV] = SECRET_VALUE
        for name in drop_env:
            env.pop(name, None)
        command = [
            sys.executable, str(SCRIPT),
            "--config-dir", str(self.config_dir),
            *args,
        ]
        return subprocess.run(
            command, capture_output=True, text=True, env=env, check=False
        )

    def profile(self):
        return json.loads(PROFILE.read_text(encoding="utf-8"))

    def expected(self):
        profile = self.profile()
        values = flatten(profile["managed"])
        for path, env_name in profile["secrets"].items():
            values[path] = os.environ.get(env_name, SECRET_VALUE)
        return values

    def backups(self):
        return sorted(self.config_dir.glob("romarr.json.bak-*"))

    def after_apply(self):
        result = self.run_applier()
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(self.target.read_text(encoding="utf-8"))

    # --- perfil ------------------------------------------------------------
    def test_profile_contract_version_target_managed_and_secret_names(self):
        profile = self.profile()
        self.assertEqual(profile["version"], 1)
        self.assertEqual(profile["target"], "romarr.json")
        managed = profile["managed"]
        self.assertEqual(managed["library_path"], "/roms")
        self.assertEqual(managed["downloads_path"], "/downloads")
        self.assertEqual(managed["rom_hub"]["staging_dir"], "/downloads/rom-hub")
        self.assertIs(managed["rom_hub"]["seccomp_required"], True)
        self.assertIs(managed["rom_hub"]["allow_unsandboxed_plugins"], False)
        self.assertEqual(profile["secrets"], {"api_key": SECRET_ENV})
        self.assertNotIn("/media/games", json.dumps(profile))

    # --- apply -------------------------------------------------------------
    def test_apply_sets_every_managed_path_and_secret(self):
        data = self.after_apply()
        for path, expected in self.expected().items():
            self.assertEqual(get_path(data, path), expected, path)

    def test_apply_preserves_unmanaged_keys(self):
        data = self.after_apply()
        self.assertEqual(data["ui"], FIXTURE["ui"])
        self.assertEqual(data["unmanaged"], FIXTURE["unmanaged"])

    def test_apply_is_idempotent_with_one_backup(self):
        first = self.run_applier()
        self.assertEqual(first.returncode, 0, first.stderr)
        after_first = self.target.read_bytes()
        self.assertEqual(len(self.backups()), 1, self.backups())
        self.assertEqual(self.backups()[0].read_bytes(), self.original)

        second = self.run_applier()
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertIn("no drift", second.stdout)
        self.assertEqual(self.target.read_bytes(), after_first)
        self.assertEqual(len(self.backups()), 1, self.backups())

    def test_second_apply_after_drift_keeps_the_single_backup(self):
        self.assertEqual(self.run_applier().returncode, 0)
        data = json.loads(self.target.read_text(encoding="utf-8"))
        data["rom_hub"]["staging_dir"] = "/drifted"
        self.target.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
        self.assertEqual(self.run_applier().returncode, 0)
        self.assertEqual(len(self.backups()), 1, self.backups())
        self.assertEqual(self.backups()[0].read_bytes(), self.original)

    def test_staging_seccomp_and_unsandboxed_fields_are_applied(self):
        data = self.after_apply()
        self.assertEqual(data["rom_hub"]["staging_dir"], "/downloads/rom-hub")
        self.assertIs(data["rom_hub"]["seccomp_required"], True)
        self.assertIs(data["rom_hub"]["allow_unsandboxed_plugins"], False)
        self.assertNotIn("media/games", data["library_path"])

    # --- check -------------------------------------------------------------
    def test_check_reports_drift_without_writing(self):
        result = self.run_applier("--check")
        self.assertEqual(result.returncode, 3, result.stdout + result.stderr)
        self.assertEqual(self.target.read_bytes(), self.original)
        self.assertEqual(self.backups(), [])
        self.assertIn("rom_hub.staging_dir", result.stdout)
        self.assertNotIn(SECRET_VALUE, result.stdout + result.stderr)

        self.assertEqual(self.run_applier().returncode, 0)
        applied = self.target.read_bytes()
        clean = self.run_applier("--check")
        self.assertEqual(clean.returncode, 0, clean.stderr)
        self.assertIn("no drift", clean.stdout)
        self.assertEqual(self.target.read_bytes(), applied)

    def test_check_detects_drift_after_apply_without_writing(self):
        self.assertEqual(self.run_applier().returncode, 0)
        data = json.loads(self.target.read_text(encoding="utf-8"))
        data["library_path"] = "/drifted/library"
        self.target.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
        drifted = self.target.read_bytes()
        result = self.run_applier("--check")
        self.assertEqual(result.returncode, 3, result.stdout + result.stderr)
        self.assertIn("library_path", result.stdout)
        self.assertEqual(self.target.read_bytes(), drifted)

    # --- secret boundary ---------------------------------------------------
    def test_secret_value_is_not_in_profile_or_applier_output(self):
        raw = PROFILE.read_text(encoding="utf-8")
        self.assertNotIn(SECRET_VALUE, raw)
        for env_name in self.profile()["secrets"].values():
            self.assertRegex(env_name, r"^[A-Z][A-Z0-9_]*$")
        applied = self.run_applier()
        checked = self.run_applier("--check")
        self.assertEqual(applied.returncode, 0, applied.stderr)
        self.assertEqual(checked.returncode, 0, checked.stderr)
        self.assertNotIn(SECRET_VALUE, applied.stdout + applied.stderr)
        self.assertNotIn(SECRET_VALUE, checked.stdout + checked.stderr)

    def test_missing_env_exits_2_without_writing(self):
        for args in ((), ("--check",)):
            result = self.run_applier(*args, drop_env=(SECRET_ENV,))
            self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
            self.assertIn(SECRET_ENV, result.stderr)
            self.assertEqual(self.target.read_bytes(), self.original)
            self.assertEqual(self.backups(), [])

    # --- refusals and readback ---------------------------------------------
    def test_missing_target_exits_4_without_creating_it(self):
        self.target.unlink()
        for args in ((), ("--check",)):
            result = self.run_applier(*args)
            self.assertEqual(result.returncode, 4, result.stdout + result.stderr)
            self.assertFalse(self.target.exists())
            self.assertEqual(self.backups(), [])

    def test_bad_profile_exits_2_without_writing(self):
        bad = self.config_dir / "bad-profile.json"
        bad.write_text(json.dumps({**self.profile(), "version": 2}), encoding="utf-8")
        result = self.run_applier("--profile", str(bad))
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertEqual(self.target.read_bytes(), self.original)

    def test_bad_secret_env_name_exits_2_without_writing(self):
        bad = self.config_dir / "bad-secret.json"
        profile = self.profile()
        profile["secrets"] = {"api_key": "not a valid name"}
        bad.write_text(json.dumps(profile), encoding="utf-8")
        result = self.run_applier("--profile", str(bad))
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertEqual(self.target.read_bytes(), self.original)

    def test_profile_target_and_config_dir_are_used(self):
        profile = self.profile()
        profile["target"] = "other.json"
        profile["managed"] = {"custom": {"value": "declared"}}
        profile["secrets"] = {}
        custom_profile = self.config_dir / "other-profile.json"
        custom_profile.write_text(json.dumps(profile), encoding="utf-8")
        other = self.config_dir / "other.json"
        other.write_text(json.dumps({"custom": {"value": "old"}, "keep": 1}),
                         encoding="utf-8")

        result = self.run_applier("--profile", str(custom_profile))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(json.loads(other.read_text(encoding="utf-8")),
                         {"custom": {"value": "declared"}, "keep": 1})
        self.assertEqual(self.target.read_bytes(), self.original)
        self.assertEqual(len(list(self.config_dir.glob("other.json.bak-*"))), 1)

    def test_readback_mismatch_exits_3(self):
        # Fault injection: simular una escritura que calla y no persiste. La
        # verificación debe fallar por efecto, no fiarse del write_atomic.
        spec = importlib.util.spec_from_file_location("romarr_apply", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        stdout, stderr = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, {SECRET_ENV: SECRET_VALUE}), \
                mock.patch.object(sys, "argv", ["romarr-apply.py",
                                                "--config-dir", str(self.config_dir)]), \
                mock.patch.object(module, "write_atomic", return_value=None), \
                contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            code = module.main()
        self.assertEqual(code, 3, stdout.getvalue() + stderr.getvalue())
        self.assertIn("readback", stderr.getvalue())
        self.assertNotIn(SECRET_VALUE, stdout.getvalue() + stderr.getvalue())
        self.assertEqual(self.target.read_bytes(), self.original)

    # --- uso ---------------------------------------------------------------
    def test_unknown_option_exits_2(self):
        result = self.run_applier("--not-an-option")
        self.assertEqual(result.returncode, 2)

    def test_help_documents_default_config_dir(self):
        result = subprocess.run(
            [sys.executable, str(SCRIPT), "--help"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        for flag in ("--config-dir", "--profile", "--check"):
            self.assertIn(flag, result.stdout)
        self.assertIn("/config", result.stdout)


if __name__ == "__main__":
    unittest.main()
