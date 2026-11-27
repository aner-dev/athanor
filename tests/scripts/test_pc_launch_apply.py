"""Regresiones del manifest de lanzamiento PC (T4, S2/S3/S4/S6).

Sin red, sin storefront, sin secretos y sin hardware: cada caso apunta el
aplicador a un directorio temporal y usa el manifest sintético del repo como
fixture. El contrato observado es el CLI: código de salida, stdout, stderr y
los descriptores materializados (o no materializados) en disco.
"""

from __future__ import annotations

import ast
import copy
import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "scripts" / "pc-launch-apply.py"
MANIFEST = REPO_ROOT / "config" / "arr-stack" / "launch" / "pc-titles.spec.json"
GUIDE = REPO_ROOT / "docs" / "guides" / "pc-launch-manifest.md"

EXIT_OK = 0
EXIT_INPUT = 1
EXIT_USAGE = 2
EXIT_DRIFT = 3

REQUIRED_FIELDS = {
    "igdb_id",
    "steam_appid",
    "launcher",
    "executable",
    "compatdata",
    "env",
    "save_profile",
}


class PcLaunchApplyTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="pc-launch-test-")
        self.root = pathlib.Path(self._tmp.name)
        self.state = self.root / "state"

    def tearDown(self) -> None:
        self._tmp.cleanup()

    @staticmethod
    def _load_repo_manifest() -> dict:
        return json.loads(MANIFEST.read_text(encoding="utf-8"))

    def _manifest(self, data: dict | None = None) -> pathlib.Path:
        path = self.root / "pc-titles.spec.json"
        path.write_text(
            json.dumps(self._load_repo_manifest() if data is None else data, indent=2, sort_keys=True) + "\n",
            encoding="utf-8",
        )
        return path

    def _run(self, *args: str, manifest: pathlib.Path | None = None) -> subprocess.CompletedProcess[str]:
        command = [
            sys.executable,
            str(SCRIPT),
            "--state-dir",
            str(self.state),
            "--manifest",
            str(manifest or MANIFEST),
            *args,
        ]
        return subprocess.run(command, text=True, capture_output=True, check=False)

    def test_01_dry_run_apply_readback_and_idempotence(self) -> None:
        # El dry run no toca disco aunque el directorio de estado no exista.
        dry = self._run("--dry-run")
        self.assertEqual(dry.returncode, EXIT_OK, dry.stderr)
        self.assertIn("DRY-RUN", dry.stdout)
        self.assertIn("steam-2000001.json", dry.stdout)
        self.assertFalse(self.state.exists(), "el dry run creó estado")

        applied = self._run()
        self.assertEqual(applied.returncode, EXIT_OK, applied.stderr)
        self.assertIn("readback", applied.stdout)
        names = sorted(path.name for path in self.state.glob("*.json"))
        self.assertEqual(
            names,
            ["steam-2000001.json", "steam-2000002.json", "steam-2000003.json"],
        )

        descriptor = json.loads((self.state / "steam-2000001.json").read_text(encoding="utf-8"))
        self.assertTrue(REQUIRED_FIELDS.issubset(descriptor), descriptor)
        self.assertEqual(descriptor["igdb_id"], 1000001)
        self.assertEqual(descriptor["steam_appid"], 2000001)
        self.assertEqual(descriptor["launcher"], "Steam")
        self.assertEqual(descriptor["executable"], "/synthetic/steamapps/ps3/Game.exe")
        self.assertEqual(descriptor["compatdata"], "/synthetic/steamapps/compatdata/2000001")
        self.assertEqual(descriptor["env"]["PROTON_ENABLE_WAYLAND"], "0")
        self.assertIn("SDL_GAMECONTROLLERCONFIG", descriptor["env"])
        self.assertEqual(descriptor["save_profile"], "synthetic-ps3-save")
        self.assertEqual(descriptor["evidence"], "synthetic")
        self.assertEqual(descriptor["source_manifest"], "pc-titles.spec.json")

        # Segundo apply: nada escrito, mismos inodos y mtimes.
        before = {
            name: (path.stat().st_ino, path.stat().st_mtime_ns)
            for name, path in ((p.name, p) for p in self.state.glob("*.json"))
        }
        again = self._run()
        self.assertEqual(again.returncode, EXIT_OK, again.stderr)
        self.assertIn("unchanged=3", again.stdout)
        self.assertIn("readback=3", again.stdout)
        after = {
            name: (path.stat().st_ino, path.stat().st_mtime_ns)
            for name, path in ((p.name, p) for p in self.state.glob("*.json"))
        }
        self.assertEqual(after, before, "el segundo apply reescribió archivos")
        self.assertEqual(list(self.state.glob(".*.tmp")), [], "quedó un temporal")

        checked = self._run("--check")
        self.assertEqual(checked.returncode, EXIT_OK, checked.stderr)
        self.assertIn("NO-DRIFT", checked.stdout)
        self.assertIn("titles=3", checked.stdout)

    def test_02_check_detects_drift_and_apply_repairs_it(self) -> None:
        self.assertEqual(self._run().returncode, EXIT_OK)

        missing = self.state / "steam-2000001.json"
        missing.unlink()
        changed = self.state / "steam-2000002.json"
        original = json.loads(changed.read_text(encoding="utf-8"))
        tampered = copy.deepcopy(original)
        tampered["env"]["PROTON_ENABLE_WAYLAND"] = "1"
        changed.write_text(json.dumps(tampered, indent=2, sort_keys=True) + "\n", encoding="utf-8")

        drift = self._run("--check")
        self.assertEqual(drift.returncode, EXIT_DRIFT, drift.stderr)
        self.assertIn("MISSING steam-2000001.json", drift.stdout)
        self.assertIn("DRIFT steam-2000002.json", drift.stdout)
        self.assertNotIn("NO-DRIFT", drift.stdout)
        self.assertFalse(missing.exists(), "--check escribió el archivo ausente")
        self.assertEqual(
            changed.read_text(encoding="utf-8"),
            json.dumps(tampered, indent=2, sort_keys=True) + "\n",
            "--check sobrescribió el archivo divergente",
        )

        repair = self._run()
        self.assertEqual(repair.returncode, EXIT_OK, repair.stderr)
        self.assertIn("applied=2", repair.stdout)
        self.assertEqual(
            changed.read_text(encoding="utf-8"),
            json.dumps(original, indent=2, sort_keys=True) + "\n",
        )
        self.assertEqual(self._run("--check").returncode, EXIT_OK)

    def test_03_invalid_inputs_fail_closed_without_state(self) -> None:
        def mutate(fn) -> dict:
            data = self._load_repo_manifest()
            fn(data)
            return data

        cases = [
            (
                mutate(lambda data: data["titles"][0].pop("save_profile")),
                "save_profile",
            ),
            (
                mutate(lambda data: data["titles"][0].update({"launcher": "RPCS3"})),
                "launcher",
            ),
            (
                mutate(lambda data: data["titles"][0]["env"].update({"STEAM_TOKEN": "x"})),
                "env",
            ),
            (
                mutate(lambda data: data["titles"][0]["env"].update({"PROTON_ENABLE_WAYLAND": "true"})),
                "PROTON_ENABLE_WAYLAND",
            ),
            (
                mutate(lambda data: data["titles"][1].update({"steam_appid": 2000001})),
                "duplicad",
            ),
            (
                mutate(lambda data: data["titles"][0].update({"executable": "../fuera/Game.exe"})),
                "executable",
            ),
            (
                mutate(lambda data: data["titles"][0].update({"igdb_id": "1000001"})),
                "igdb_id",
            ),
            (
                mutate(lambda data: data["provenance"].update({"measured": True})),
                "provenance",
            ),
        ]
        for index, (data, expected) in enumerate(cases):
            with self.subTest(expected=expected):
                manifest = self.root / f"invalid-{index}.json"
                manifest.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")
                result = self._run(manifest=manifest)
                self.assertEqual(result.returncode, EXIT_INPUT, result.stderr)
                self.assertIn(expected.lower(), result.stderr.lower(), result.stderr)
                self.assertFalse(self.state.exists(), "entrada inválida escribió estado")

        broken = self.root / "broken.json"
        broken.write_text("{no es json", encoding="utf-8")
        result = self._run(manifest=broken)
        self.assertEqual(result.returncode, EXIT_INPUT, result.stderr)
        self.assertIn("json", result.stderr.lower())
        self.assertFalse(self.state.exists())

        both = self._run("--dry-run", "--check")
        self.assertEqual(both.returncode, EXIT_USAGE, both.stderr)

    def test_04_synthetic_fixture_no_network_surface(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")
        modules: set[str] = set()
        for node in ast.walk(ast.parse(source)):
            if isinstance(node, ast.Import):
                modules.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom) and node.module:
                modules.add(node.module.split(".")[0])
        self.assertFalse(
            modules & {"socket", "urllib", "http", "requests", "subprocess", "ftplib"},
            f"el aplicador importa superficie de red: {sorted(modules)}",
        )

        data = self._load_repo_manifest()
        self.assertEqual(data["provenance"]["evidence"], "synthetic")
        self.assertIs(data["provenance"]["measured"], False)
        self.assertEqual(len(data["titles"]), 3)
        self.assertEqual(
            {title["launcher"] for title in data["titles"]},
            {"Steam", "Heroic", "umu"},
        )
        for title in data["titles"]:
            self.assertTrue(REQUIRED_FIELDS.issubset(title), title)
            self.assertEqual(set(title["env"]), {"PROTON_ENABLE_WAYLAND", "SDL_GAMECONTROLLERCONFIG"})

        def keys(value: object):
            if isinstance(value, dict):
                for key, item in value.items():
                    yield key
                    yield from keys(item)
            elif isinstance(value, list):
                for item in value:
                    yield from keys(item)

        forbidden = {"token", "password", "secret", "api_key", "apikey"}
        self.assertFalse(forbidden & {key.lower() for key in keys(data)})

        guide = GUIDE.read_text(encoding="utf-8")
        for phrase in ("DAT", "Pendiente", "steam_appid", "PROTON_ENABLE_WAYLAND"):
            self.assertIn(phrase, guide, f"la guía no documenta {phrase}")

    def test_05_help_and_documented_commands(self) -> None:
        help_result = subprocess.run(
            [sys.executable, str(SCRIPT), "--help"],
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertEqual(help_result.returncode, EXIT_OK, help_result.stderr)
        for flag in ("--manifest", "--state-dir", "--dry-run", "--check"):
            self.assertIn(flag, help_result.stdout, f"--help no documenta {flag}")

        guide = GUIDE.read_text(encoding="utf-8")
        for command in (
            "python3 scripts/pc-launch-apply.py --state-dir /tmp/pc-launch-state --dry-run",
            "python3 scripts/pc-launch-apply.py --state-dir /tmp/pc-launch-state",
            "python3 scripts/pc-launch-apply.py --state-dir /tmp/pc-launch-state --check",
            "bash scripts/check-doc-links.sh docs/guides/pc-launch-manifest.md",
        ):
            self.assertIn(command, guide, f"la guía no muestra {command}")


if __name__ == "__main__":
    unittest.main()
