#!/usr/bin/env python3
"""Tests sintéticos de `scripts/emu-apply.py` (Slice A, S2-S4).

Todo es offline y vive en un tempdir: el settings.ini de fixture reproduce el
schema real de DuckStation (secciones `[BIOS]`, `[Display]`, `[GPU]`,
`[MemoryCards]`, claves y formato `Clave = valor`), pero no se lee ni se escribe
el home real. El perfil declarativo que se aplica es el real del repo, así que
estos tests también custodian su contrato con el applier.
"""

import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "emu-apply.py"
PROFILE = REPO / "config" / "arr-stack" / "emu" / "duckstation.toml"

# Fixture: subconjunto fiel del settings.ini real de DuckStation. Incluye
# claves gestionadas con valores viejos/vacíos (para forzar el merge), claves
# no gestionadas con espaciado irregular y líneas que un round-trip por
# configparser reformatearía.
FIXTURE = b"""\
[Audio]
Backend = Cubeb
BufferMS = 50
OutputVolume = 100

[BIOS]
FastForwardBoot = false
PatchFastBoot = false
PathNTSCJ =
PathNTSCU =
PathPAL =

[Display]
Alignment = TopLeft
AspectRatio = 4:3
OSDScale = 100
VSync = false

[GPU]
Adapter =
Renderer = Software
Multisamples = 1
ResolutionScale = 1

[Main]
EmulationSpeed   =   1
StartFullscreen = false

[MemoryCards]
Card1Type = PerGameTitle
Directory =
FastForwardAccess = false
"""

# Claves gestionadas por el perfil, con el valor que declara (ver S4 para BIOS).
# `Directory` se resuelve contra el home que recibe el applier.
EXPECTED = {
    ("BIOS", "PathNTSCJ"): "openbios.bin",
    ("BIOS", "PathNTSCU"): "openbios.bin",
    ("BIOS", "PathPAL"): "openbios.bin",
    ("Display", "Alignment"): "Center",
    ("Display", "AspectRatio"): "Auto (Game Native)",
    ("GPU", "Renderer"): "Automatic",
    ("GPU", "ResolutionScale"): "2",
    ("MemoryCards", "Card1Type"): "Shared",
}


def read_ini(path):
    """Lector INI independiente del que usa el applier."""
    values = {}
    section = None
    for line in path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith(("#", ";")):
            continue
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1]
            continue
        if section is not None and "=" in stripped:
            key, value = stripped.split("=", 1)
            values[(section, key.strip())] = value.strip()
    return values


class EmuApplyTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name) / "home"
        self.home.mkdir()
        self.confdir = self.home / ".config" / "duckstation"
        self.confdir.mkdir(parents=True)
        self.settings = self.confdir / "settings.ini"
        self.settings.write_bytes(FIXTURE)

    # --- helpers -----------------------------------------------------------
    def run_applier(self, *args, home=None):
        cmd = [sys.executable, str(SCRIPT), "--home", str(home or self.home)]
        cmd.extend(args)
        return subprocess.run(cmd, capture_output=True, text=True, check=False)

    def backups(self):
        return sorted(self.confdir.glob("settings.ini.bak-*"))

    def expected_values(self, home=None):
        expected = dict(EXPECTED)
        expected[("MemoryCards", "Directory")] = str(
            (home or self.home) / ".config" / "duckstation" / "memcards"
        )
        return expected

    def managed_keys(self):
        with PROFILE.open("rb") as handle:
            profile = tomllib.load(handle)
        return [tuple(entry.split("/", 1)) for entry in profile["meta"]["managed_keys"]]

    def unmanaged_lines(self, data):
        managed = {(s.lower(), k.lower()) for s, k in self.managed_keys()}
        kept = []
        section = None
        for line in data.decode("utf-8").splitlines(keepends=True):
            stripped = line.strip()
            if stripped.startswith("[") and stripped.endswith("]"):
                section = stripped[1:-1]
                kept.append(line)
                continue
            if section is not None and "=" in stripped:
                key = stripped.split("=", 1)[0].strip()
                if (section.lower(), key.lower()) in managed:
                    continue
            kept.append(line)
        return kept

    # --- perfil ------------------------------------------------------------
    def test_profile_declares_exactly_the_managed_keys(self):
        self.assertEqual(
            sorted(self.managed_keys()),
            sorted(EXPECTED.keys()) + [("MemoryCards", "Directory")],
        )

    def test_bios_paths_all_point_to_openbios(self):
        with PROFILE.open("rb") as handle:
            profile = tomllib.load(handle)
        for key in ("PathNTSCJ", "PathNTSCU", "PathPAL"):
            self.assertEqual(profile["BIOS"][key], "openbios.bin")

    # --- apply -------------------------------------------------------------
    def test_apply_writes_managed_values_and_exits_0(self):
        result = self.run_applier()
        self.assertEqual(result.returncode, 0, result.stderr)
        values = read_ini(self.settings)
        for (section, key), expected in self.expected_values().items():
            self.assertEqual(values[(section, key)], expected)

    def test_apply_preserves_unmanaged_lines_byte_for_byte(self):
        self.assertEqual(self.run_applier().returncode, 0)
        before = self.unmanaged_lines(FIXTURE)
        after = self.unmanaged_lines(self.settings.read_bytes())
        self.assertEqual(before, after)

    def test_apply_is_idempotent_and_creates_one_backup(self):
        first = self.run_applier()
        self.assertEqual(first.returncode, 0, first.stderr)
        after_first = self.settings.read_bytes()
        second = self.run_applier()
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertEqual(self.settings.read_bytes(), after_first)
        self.assertEqual(len(self.backups()), 1, self.backups())
        self.assertIn("no drift", second.stdout)

    def test_backup_holds_original_bytes(self):
        self.assertEqual(self.run_applier().returncode, 0)
        backups = self.backups()
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_bytes(), FIXTURE)

    def test_apply_does_not_write_bios_files(self):
        bios = self.confdir / "bios"
        bios.mkdir()
        self.assertEqual(self.run_applier().returncode, 0)
        self.assertEqual(list(bios.iterdir()), [])
        # Sólo settings.ini y su backup: nada más aparece en el config dir.
        self.assertEqual(
            sorted(p.name for p in self.confdir.iterdir()),
            ["bios", "settings.ini", self.backups()[0].name],
        )

    def test_missing_managed_section_is_appended(self):
        data = b"[Audio]\nBackend = Cubeb\n\n[GPU]\nRenderer = Software\n"
        self.settings.write_bytes(data)
        result = self.run_applier()
        self.assertEqual(result.returncode, 0, result.stderr)
        values = read_ini(self.settings)
        for key in ("PathNTSCJ", "PathNTSCU", "PathPAL"):
            self.assertEqual(values[("BIOS", key)], "openbios.bin")
        self.assertEqual(values[("MemoryCards", "Directory")],
                         self.expected_values()[("MemoryCards", "Directory")])
        self.assertEqual(values[("Audio", "Backend")], "Cubeb")

    # --- check -------------------------------------------------------------
    def test_check_reports_drift_without_writing(self):
        result = self.run_applier("--check")
        self.assertEqual(result.returncode, 3, result.stdout + result.stderr)
        self.assertEqual(self.settings.read_bytes(), FIXTURE)
        self.assertEqual(self.backups(), [])
        self.assertIn("BIOS/PathNTSCJ", result.stdout)

    def test_check_matches_after_apply(self):
        self.assertEqual(self.run_applier().returncode, 0)
        result = self.run_applier("--check")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_check_detects_drift_after_apply(self):
        self.assertEqual(self.run_applier().returncode, 0)
        applied = self.settings.read_bytes()
        self.settings.write_bytes(
            applied.replace(b"ResolutionScale = 2", b"ResolutionScale = 5")
        )
        drifted = self.settings.read_bytes()
        result = self.run_applier("--check")
        self.assertEqual(result.returncode, 3)
        self.assertIn("GPU/ResolutionScale", result.stdout)
        self.assertEqual(self.settings.read_bytes(), drifted)

    # --- overrides y refusals ----------------------------------------------
    def test_missing_config_dir_is_refused_and_not_created(self):
        other = Path(self.home.parent) / "absent"
        result = self.run_applier(home=self.home, *("--config-dir", str(other)))
        self.assertEqual(result.returncode, 4, result.stderr)
        self.assertFalse(other.exists())
        self.assertIn("refusing to create", result.stderr)

    def test_missing_settings_ini_is_refused(self):
        self.settings.unlink()
        result = self.run_applier()
        self.assertEqual(result.returncode, 4, result.stderr)
        self.assertFalse(self.settings.exists())

    def test_config_dir_override_is_used(self):
        custom = Path(self.home.parent) / "custom-conf"
        custom.mkdir()
        (custom / "settings.ini").write_bytes(FIXTURE)
        result = self.run_applier("--config-dir", str(custom))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(list(custom.glob("settings.ini.bak-*"))), 1)
        values = read_ini(custom / "settings.ini")
        self.assertEqual(values[("GPU", "Renderer")], "Automatic")

    def test_home_override_controls_memcard_path(self):
        # `--home` decide la expansión de `~`; el config dir puede ser otro.
        other_home = Path(self.home.parent) / "other-home"
        other_home.mkdir()
        result = self.run_applier("--config-dir", str(self.confdir), home=other_home)
        self.assertEqual(result.returncode, 0, result.stderr)
        values = read_ini(self.settings)
        self.assertEqual(
            values[("MemoryCards", "Directory")],
            str(other_home / ".config" / "duckstation" / "memcards"),
        )

    # --- uso ---------------------------------------------------------------
    def test_unknown_option_exits_2(self):
        result = self.run_applier("--not-an-option")
        self.assertEqual(result.returncode, 2)

    # --- molde repetible (S6) ----------------------------------------------
    def test_profile_target_selects_the_config_file(self):
        profile = Path(self.home.parent) / "other-emulator.toml"
        profile.write_text(
            "[meta]\n"
            'target = "Alt.ini"\n'
            'managed_keys = ["Audio/Backend"]\n\n'
            "[Audio]\n"
            'Backend = "Cubeb"\n',
            encoding="utf-8",
        )
        alt = self.confdir / "Alt.ini"
        alt.write_bytes(b"[Audio]\nBackend = Qt\nDebug = false\n")
        result = self.run_applier("--profile", str(profile))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(read_ini(alt)[("Audio", "Backend")], "Cubeb")
        self.assertIn(b"Debug = false", alt.read_bytes())
        # El target del perfil manda: el settings.ini de DuckStation no se toca.
        self.assertEqual(self.settings.read_bytes(), FIXTURE)


if __name__ == "__main__":
    unittest.main()
