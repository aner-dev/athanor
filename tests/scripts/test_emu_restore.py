#!/usr/bin/env python3
"""Tests de la prueba de restore del `/config` sintético (T6, S1/S6).

Todo corre en un tempdir: la prueba de restore opera sobre una fixture sintética
que ella misma crea, nunca sobre la config real del operador ni sobre
`media/games`. El smoke se ejercita con `--skip-boot` para comprobar que el
nuevo proof no se cuenta como cuarto chequeo ni fabrica un verde de arranque.
"""

import hashlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
RESTORE = REPO / "scripts" / "emu-restore.sh"
SMOKE = REPO / "scripts" / "emu-smoke.sh"
APPLIER = REPO / "scripts" / "emu-apply.py"

# Rutas relativas al directorio de artifacts: la fixture es `config/`, el backup es
# `backup/config/` y los manifiests son hashes sha256 con esas mismas rutas.
FIXTURE_FILES = (
    "config/bios/openbios.bin",
    "config/memcards/shared.mcr",
    "config/savestates/SLUS-20911.sav",
)
BIOS_BYTES = b"\0" * 0x78 + b"OpenBIOS" + b"\0" * (524288 - 0x78 - len(b"OpenBIOS"))
SENTINEL = b"config real: no tocar\n"


def run(cmd):
    return subprocess.run(
        cmd, capture_output=True, text=True, encoding="utf-8", check=False
    )


class EmuRestoreTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="emu-restore-test-")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.artifacts = self.root / "artifacts"
        self.home = self.root / "home"
        self.real_config = self.home / ".config" / "duckstation"
        self.real_config.mkdir(parents=True)
        self.sentinel = self.real_config / "operator-sentinel.ini"
        self.sentinel.write_bytes(SENTINEL)

    def run_restore(self, *args):
        return run(["bash", str(RESTORE), "--artifacts", str(self.artifacts), *args])

    def hashes(self, name):
        manifest = self.artifacts / name
        self.assertTrue(manifest.is_file(), manifest)
        result = {}
        for line in manifest.read_text(encoding="utf-8").splitlines():
            digest, relative = line.split("  ", 1)
            result[relative] = digest
        return result

    # --- round-trip --------------------------------------------------------
    def test_round_trip_backs_up_mutates_restores_and_matches_bytes(self):
        result = self.run_restore()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertIn("[restore] PASS backup → mutación → restore", result.stdout)

        before = self.hashes("hashes-before.sha256")
        mutated = self.hashes("hashes-mutated.sha256")
        restored = self.hashes("hashes-restored.sha256")
        for manifest in (before, mutated, restored):
            self.assertEqual(sorted(manifest), sorted(FIXTURE_FILES))
        self.assertEqual(before, restored)

        for relative in FIXTURE_FILES:
            self.assertNotEqual(before[relative], mutated[relative], relative)
            restored_path = self.artifacts / relative
            backup_path = self.artifacts / "backup" / relative
            self.assertTrue(restored_path.is_file(), restored_path)
            self.assertTrue(backup_path.is_file(), backup_path)
            restored_bytes = restored_path.read_bytes()
            backup_bytes = backup_path.read_bytes()
            self.assertEqual(backup_bytes, restored_bytes, relative)
            self.assertEqual(
                hashlib.sha256(restored_bytes).hexdigest(), before[relative], relative
            )

        # La prueba es sintética: no escribe en la config del operador.
        self.assertEqual(self.sentinel.read_bytes(), SENTINEL)
        self.assertEqual(
            sorted(path.name for path in self.real_config.iterdir()),
            ["operator-sentinel.ini"],
        )

    def test_refuses_artifacts_under_media_games_without_writing(self):
        target = self.root / "media" / "games" / "proof"
        result = run(["bash", str(RESTORE), "--artifacts", str(target)])
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("media/games", result.stderr)
        self.assertFalse(target.exists())
        self.assertFalse((self.root / "media").exists())

    # --- contrato del smoke ------------------------------------------------
    def test_smoke_reports_restore_without_claiming_a_fourth_check(self):
        (self.real_config / "bios").mkdir()
        (self.real_config / "settings.ini").write_text(
            "[Audio]\nBackend = Cubeb\n", encoding="utf-8"
        )
        (self.real_config / "bios" / "openbios.bin").write_bytes(BIOS_BYTES)
        applied = run([
            sys.executable, str(APPLIER),
            "--home", str(self.home),
            "--config-dir", str(self.real_config),
        ])
        self.assertEqual(applied.returncode, 0, applied.stderr)

        result = run([
            "bash", str(SMOKE),
            "--home", str(self.home),
            "--config-dir", str(self.real_config),
            "--skip-boot",
        ])
        self.assertEqual(result.returncode, 4, result.stdout + result.stderr)
        self.assertIn("[restore] PASS backup → mutación → restore", result.stdout)
        self.assertIn("[firmware] PASS", result.stdout)
        self.assertIn("[config] PASS", result.stdout)
        self.assertIn("boot-skipped", result.stdout)
        self.assertIn("2/3 PASS", result.stdout)
        self.assertNotIn("3/3 PASS", result.stdout)

    def test_smoke_help_documents_restore_and_skipped_boot(self):
        result = run(["bash", str(SMOKE), "--help"])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("emu-restore.sh", result.stdout)
        self.assertIn("--skip-boot", result.stdout)


if __name__ == "__main__":
    unittest.main()
