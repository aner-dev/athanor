#!/usr/bin/env python3
"""Tests sintéticos de `scripts/emu-apply.py` (Slice A, S2-S4).

Todo es offline y vive en un tempdir: el settings.ini de fixture reproduce el
schema real de DuckStation (secciones `[BIOS]`, `[Display]`, `[GPU]`,
`[MemoryCards]`, claves y formato `Clave = valor`), pero no se lee ni se escribe
el home real. El perfil declarativo que se aplica es el real del repo, así que
estos tests también custodian su contrato con el applier.
"""

import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "emu-apply.py"
SMOKE = REPO / "scripts" / "emu-smoke.sh"
PROFILE = REPO / "config" / "arr-stack" / "emu" / "duckstation.toml"
PROFILE_DIR = REPO / "config" / "arr-stack" / "emu"

# Los perfiles nuevos son andamiaje: misma forma `[meta]`/`target`/`managed_keys`,
# con el target tomado de la documentación del repo y sin medición en host (T2).
NEW_PROFILES = {
    "pcsx2": (
        ".config/PCSX2/inis",
        "PCSX2.ini",
        "~/.config/PCSX2/inis/PCSX2.ini",
    ),
    "dolphin": (
        ".config/dolphin-emu",
        "Dolphin.ini",
        "~/.config/dolphin-emu/Dolphin.ini",
    ),
}
INPUT_DEVICE_MAP = "upstream:planned/config/arr-stack/input/host-devices.toml"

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


class EmuProfileScaffoldTest(unittest.TestCase):
    """T2: perfiles PCSX2/Dolphin y hueco explícito de controlador."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="emu-scaffold-test-")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.home = self.root / "home"
        self.home.mkdir()

    def load(self, name):
        path = PROFILE_DIR / f"{name}.toml"
        self.assertTrue(path.is_file(), path)
        with path.open("rb") as handle:
            return path, tomllib.load(handle)

    def run_applier(self, *args, home=None):
        cmd = [sys.executable, str(SCRIPT), "--home", str(home or self.home), *args]
        return subprocess.run(cmd, capture_output=True, text=True, check=False)

    def test_new_profiles_declare_meta_target_and_managed_keys(self):
        for name, (_, target, documented) in NEW_PROFILES.items():
            with self.subTest(engine=name):
                _, profile = self.load(name)
                meta = profile["meta"]
                self.assertEqual(meta["name"], name)
                self.assertEqual(meta["target"], target)
                self.assertEqual(meta["home_config_dir"].replace("\\", "/"), 
                                 NEW_PROFILES[name][0])
                self.assertEqual(meta["documented_target"], documented)
                self.assertEqual(meta["target_provenance"], "doc-derived")
                self.assertEqual(meta["target_verification"], "unmeasured")
                self.assertTrue(meta["managed_keys"])
                for entry in meta["managed_keys"]:
                    section, key = entry.split("/", 1)
                    self.assertIn(key, profile[section])

    def test_input_placeholders_reference_the_future_device_map(self):
        for name in ("duckstation", *NEW_PROFILES):
            with self.subTest(engine=name):
                _, profile = self.load(name)
                input_table = profile["input"]
                self.assertEqual(input_table["status"], "unmeasured")
                self.assertEqual(input_table["device_map"], INPUT_DEVICE_MAP)
                slots = [v for v in input_table.values() if isinstance(v, dict)]
                self.assertTrue(slots, name)
                for slot in slots:
                    self.assertEqual(slot["status"], "unmeasured")
                    self.assertEqual(slot["device_map"], INPUT_DEVICE_MAP)
                    for key, value in slot.items():
                        if key not in ("status", "device_map"):
                            self.assertEqual(value, "unmeasured", (name, key))
                for entry in profile["meta"]["managed_keys"]:
                    section, key = entry.split("/", 1)
                    self.assertNotEqual(section.lower(), "input")
                    self.assertNotEqual(profile[section][key], "unmeasured")

    def test_profile_home_config_dir_selects_the_target_without_override(self):
        for name, (relative, target, _) in NEW_PROFILES.items():
            with self.subTest(engine=name):
                path, _ = self.load(name)
                confdir = self.home / relative
                confdir.mkdir(parents=True)
                settings = confdir / target
                settings.write_text("[Scaffold]\nEngine = old\nTargetProvenance = old\n",
                                    encoding="utf-8")
                result = self.run_applier("--profile", str(path))
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                values = read_ini(settings)
                self.assertEqual(values[("Scaffold", "Engine")], name)
                self.assertEqual(values[("Scaffold", "TargetProvenance")],
                                 "doc-derived")
                self.assertNotIn("unmeasured", settings.read_text(encoding="utf-8"))
                check = self.run_applier("--profile", str(path), "--check")
                self.assertEqual(check.returncode, 0, check.stdout + check.stderr)

    def test_new_profile_apply_is_idempotent_with_backup(self):
        path, profile = self.load("pcsx2")
        confdir = self.home / profile["meta"]["home_config_dir"]
        confdir.mkdir(parents=True)
        settings = confdir / profile["meta"]["target"]
        original = b"; fixture sint\xf1nea\n[Scaffold]\nEngine = old\n"
        settings.write_bytes(original)
        first = self.run_applier("--profile", str(path))
        self.assertEqual(first.returncode, 0, first.stderr)
        written = settings.read_bytes()
        backups = sorted(confdir.glob("PCSX2.ini.bak-*"))
        self.assertEqual(len(backups), 1, backups)
        self.assertEqual(backups[0].read_bytes(), original)
        second = self.run_applier("--profile", str(path))
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertEqual(settings.read_bytes(), written)
        self.assertIn("no drift", second.stdout)

    def test_applier_refuses_unmeasured_placeholder_in_managed_keys(self):
        rogue = self.root / "rogue.toml"
        rogue.write_text(
            "[meta]\n"
            'managed_keys = ["Input/Controller1"]\n\n'
            "[Input]\n"
            'Controller1 = "unmeasured"\n',
            encoding="utf-8",
        )
        before = self.settings_bytes()
        result = self.run_applier("--profile", str(rogue))
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("unmeasured", result.stderr)
        self.assertEqual(self.settings_bytes(), before)

    def test_applier_refuses_unmeasured_token_variants_with_zero_writes(self):
        variants = (
            "UnMeAsUrEd",
            "  unmeasured  ",
            "controller unmeasured",
            "unmeasured device",
            "controller/unmeasured",
        )
        for index, raw in enumerate(variants):
            with self.subTest(value=raw):
                home = self.root / f"guard-home-{index}"
                confdir = home / ".config" / "duckstation"
                confdir.mkdir(parents=True)
                settings = confdir / "settings.ini"
                settings.write_bytes(FIXTURE)
                rogue = self.root / f"guard-{index}.toml"
                rogue.write_text(
                    "[meta]\n"
                    'managed_keys = ["Scaffold/Engine"]\n\n'
                    "[Scaffold]\n"
                    f"Engine = {raw!r}\n",
                    encoding="utf-8",
                )
                result = self.run_applier("--profile", str(rogue), home=home)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertIn("unmeasured", result.stderr.lower())
                self.assertEqual(settings.read_bytes(), FIXTURE)
                self.assertEqual(list(confdir.glob("settings.ini.bak-*")), [])

    def test_applier_refuses_unsafe_home_config_dir_matrix(self):
        unsafe = (
            "/tmp/absolute",
            "~/escape",
            "../escape",
            "a/../../escape",
            "a\\b",
            "C:\\tmp",
            "",
            "   ",
        )
        for index, raw in enumerate(unsafe):
            with self.subTest(value=raw):
                rogue = self.root / f"unsafe-{index}.toml"
                rogue.write_text(
                    "[meta]\n"
                    f"home_config_dir = {raw!r}\n"
                    'managed_keys = ["Scaffold/Engine"]\n\n'
                    "[Scaffold]\n"
                    'Engine = "pcsx2"\n',
                    encoding="utf-8",
                )
                result = self.run_applier("--profile", str(rogue))
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertIn("home_config_dir", result.stderr)
                self.assertFalse((self.home / "escape").exists())

    def test_applier_refuses_unsafe_home_config_dir(self):
        rogue = self.root / "rogue.toml"
        rogue.write_text(
            "[meta]\n"
            'home_config_dir = "../../etc"\n'
            'managed_keys = ["Scaffold/Engine"]\n\n'
            "[Scaffold]\n"
            'Engine = "pcsx2"\n',
            encoding="utf-8",
        )
        result = self.run_applier("--profile", str(rogue))
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("home_config_dir", result.stderr)

    def settings_bytes(self):
        settings = self.home / ".config" / "duckstation" / "settings.ini"
        settings.parent.mkdir(parents=True, exist_ok=True)
        if not settings.exists():
            settings.write_bytes(FIXTURE)
        return settings.read_bytes()

    def test_smoke_scaffolding_declares_controller_gap_for_each_engine(self):
        for engine in ("duckstation", *NEW_PROFILES):
            with self.subTest(engine=engine):
                home = self.root / f"smoke-{engine}"
                home.mkdir()
                result = subprocess.run(
                    ["bash", str(SMOKE), "--engine", engine, "--home", str(home)],
                    capture_output=True, text=True, check=False,
                )
                output = result.stdout + result.stderr
                self.assertEqual(result.returncode, 4, output)
                self.assertIn(f"emu-smoke: engine {engine}", output)
                self.assertIn("controller-unmeasured", output)
                self.assertIn(INPUT_DEVICE_MAP, output)
                self.assertNotIn("[controller] PASS", output)
                self.assertNotIn("3/3 PASS", output)

    def test_smoke_never_reports_controller_pass_with_tampered_measured_profile(self):
        sandbox = self.root / "tampered-tree"
        scripts = sandbox / "scripts"
        profiles = sandbox / "config" / "arr-stack" / "emu"
        scripts.mkdir(parents=True)
        profiles.mkdir(parents=True)
        for name in ("emu-smoke.sh", "emu-apply.py", "emu-restore.sh", "sdrl.py"):
            shutil.copy2(REPO / "scripts" / name, scripts / name)
        for name in ("duckstation.toml", "pcsx2.toml", "dolphin.toml"):
            shutil.copy2(PROFILE_DIR / name, profiles / name)

        tampered = profiles / "pcsx2.toml"
        text = tampered.read_text(encoding="utf-8")
        text = text.replace('status = "unmeasured"', 'status = "measured"')
        text = text.replace(INPUT_DEVICE_MAP, "tampered-device-map")
        self.assertIn('status = "measured"', text)
        tampered.write_text(text, encoding="utf-8")

        home = self.root / "tampered-home"
        home.mkdir()
        result = subprocess.run(
            ["bash", str(scripts / "emu-smoke.sh"), "--engine", "pcsx2",
             "--home", str(home)],
            capture_output=True, text=True, check=False,
        )
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 4, output)
        self.assertIn("controller-device-missing", output)
        self.assertNotIn("[controller] PASS", output)

    def test_guide_lists_three_current_profiles_without_rpcs3_profile(self):
        guide = (REPO / "docs" / "guides" / "emu-config-as-code.md").read_text(
            encoding="utf-8"
        )
        self.assertNotIn("el único que existe hoy", guide)
        self.assertNotIn("config/arr-stack/emu/rpcs3.toml", guide)
        for name in ("duckstation.toml", "pcsx2.toml", "dolphin.toml"):
            self.assertIn(f"config/arr-stack/emu/{name}", guide)
        self.assertIn("RPCS3", guide)


if __name__ == "__main__":
    unittest.main()
