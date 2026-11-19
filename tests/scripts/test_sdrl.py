#!/usr/bin/env python3
"""SDRL engine — registry, gate reuse, staging, promote/enrichment handoff.

Sintético de punta a punta: ningún byte con copyright, ninguna red, y todo el
estado vive en un tempdir (jamás en el home real). Runner:
`python3 -m unittest discover -s tests/scripts -v`
"""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPTS = REPO / "scripts"
REGISTRY = REPO / "config" / "arr-stack" / "sdrl" / "sources.json"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

import sdrl  # noqa: E402


def load_rom_acquire():
    """Carga `scripts/rom-acquire.py` (nombre con guion) para leer ADMITTED real."""
    spec = importlib.util.spec_from_file_location("rom_acquire", SCRIPTS / "rom-acquire.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ROM_ACQUIRE = load_rom_acquire()


class FakeGameDriver(sdrl.SourceDriver):
    """Adaptador de bytes de juego, sintético: escribe ceros, no baja nada."""

    source_id = "fake-game"
    kind = "game"

    def __init__(self, payload=b"synthetic-bytes", verification=sdrl.VERIFIED,
                 source_type="own_media", grantor="disco propio PS1", filename="synthetic game.bin"):
        self.payload = payload
        self.verification = verification
        self.source_type = source_type
        self.grantor = grantor
        self.filename = filename

    def resolve(self, query):
        return [sdrl.Candidate(
            source_id=self.source_id,
            title=query or "Synthetic Game",
            platform="psx",
            source_type=self.source_type,
            grantor=self.grantor,
            kind="game",
        )]

    def fetch(self, candidate, destination):
        path = Path(destination) / self.filename
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(self.payload)
        return sdrl.Artifact(
            source_id=candidate.source_id,
            title=candidate.title,
            platform=candidate.platform,
            path=path,
            sha256=sdrl.sha256_file(path),
            size=path.stat().st_size,
            verification=self.verification,
            source_type=candidate.source_type,
            grantor=candidate.grantor,
            kind="game",
        )


class DriftingDriver(FakeGameDriver):
    """Devuelve una clase de origen distinta a la declarada en el registry."""

    def resolve(self, query):
        candidate = super().resolve(query)[0]
        candidate.source_type = "purchase"
        return [candidate]


BASE_ENTRY = {
    "id": "fake-game",
    "enabled": True,
    "kind": "game",
    "platform": "psx",
    "title": "Synthetic Game",
    "source_type": "own_media",
    "grantor": "disco propio PS1",
    "driver": None,
    "driver_class": None,
}


class SdrlTestCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-test-")
        self.tmp = Path(self._tmp.name)
        self.library = self.tmp / "roms"
        self.registry = self.tmp / "sources.json"

    def tearDown(self):
        self._tmp.cleanup()

    # -- helpers ----------------------------------------------------------
    def write_registry(self, entries):
        self.registry.write_text(
            json.dumps({"version": 1, "sources": entries}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        return self.registry

    def engine(self, adapter=None, entry=None):
        entry = dict(BASE_ENTRY if entry is None else entry)
        self.write_registry([entry])
        adapters = {entry["id"]: adapter} if adapter is not None else None
        return sdrl.Engine(library=self.library, registry=self.registry, adapters=adapters)


class RegistryTests(unittest.TestCase):
    def setUp(self):
        self.registry = json.loads(REGISTRY.read_text(encoding="utf-8"))

    def entries(self, kind=None):
        if kind is None:
            return self.registry["sources"]
        return [e for e in self.registry["sources"] if e.get("kind") == kind]

    def test_registry_has_exactly_one_enabled_openbios_firmware_entry(self):
        enabled = [e for e in self.entries(kind="firmware") if e.get("enabled")]
        self.assertEqual(["openbios-mit"], [e["id"] for e in enabled])
        entry = enabled[0]
        self.assertEqual("firmware", entry["kind"])
        self.assertEqual("author_license", entry["source_type"])
        self.assertEqual("PCSX-Redux contributors (MIT)", entry["grantor"])
        self.assertEqual("psx", entry["platform"])
        self.assertEqual("sdrl_openbios", entry["driver"])
        self.assertEqual("OpenBiosDriver", entry["driver_class"])
        self.assertEqual("~/.config/duckstation/bios/openbios.bin", entry["destination"])

    def test_game_byte_sources_are_explicit_disabled_placeholders(self):
        games = self.entries(kind="game")
        own_media = {
            "ps1-own-media",
            "ps2-own-media",
            "n64-own-cart",
            "gc-own-media",
            "ps3-own-media",
        }
        placeholders = [e for e in games if e["id"] not in own_media]
        self.assertEqual(["psx", "ps2", "n64", "gc"], [e["platform"] for e in placeholders])
        for entry in placeholders:
            self.assertFalse(entry["enabled"], entry["id"])
            self.assertIsNone(entry["source_type"], entry["id"])
            self.assertIsNone(entry["grantor"], entry["id"])
            self.assertTrue(entry["disabled_reason"].strip(), entry["id"])
        enabled_games = [e for e in games if e["id"] in own_media]
        self.assertEqual(
            ["ps1-own-media", "ps2-own-media", "n64-own-cart", "gc-own-media", "ps3-own-media"],
            [e["id"] for e in enabled_games],
        )
        for entry in enabled_games:
            self.assertTrue(entry["enabled"], entry["id"])
            self.assertEqual("own_media", entry["source_type"], entry["id"])
            self.assertTrue(entry["grantor"].strip(), entry["id"])
        # Unicidad por plataforma: cada plataforma habilitada tiene un solo adaptador.
        self.assertEqual(
            {
                "psx": "ps1-own-media",
                "ps2": "ps2-own-media",
                "n64": "n64-own-cart",
                "gc": "gc-own-media",
                "ps3": "ps3-own-media",
            },
            {entry["platform"]: entry["id"] for entry in enabled_games},
        )
        ps1, ps2, n64, gc, ps3 = enabled_games
        self.assertEqual("sdrl_ps1_disc", ps1["driver"])
        self.assertEqual("sdrl_ps2_dvd", ps2["driver"])
        self.assertEqual("PS2DvdDriver", ps2["driver_class"])
        self.assertEqual("ps2", ps2["platform"])
        self.assertEqual("sdrl_n64_cart", n64["driver"])
        self.assertEqual("N64CartDriver", n64["driver_class"])
        self.assertEqual("n64", n64["platform"])
        self.assertEqual("sdrl_gc_disc", gc["driver"])
        self.assertEqual("GameCubeDiscDriver", gc["driver_class"])
        self.assertEqual("gc", gc["platform"])
        self.assertEqual("sdrl_ps3_disc", ps3["driver"])
        self.assertEqual("PS3DiscDriver", ps3["driver_class"])
        self.assertEqual("ps3", ps3["platform"])

    def test_no_enabled_source_is_unadmitted(self):
        for entry in self.registry["sources"]:
            if not entry.get("enabled"):
                continue
            self.assertIn(entry["source_type"], ROM_ACQUIRE.ADMITTED, entry["id"])
            self.assertTrue((entry["grantor"] or "").strip(), entry["id"])

    def test_registry_file_is_valid_utf8_json(self):
        self.assertEqual(1, self.registry["version"])
        self.assertIsInstance(self.registry["sources"], list)


class GateReuseTests(SdrlTestCase):
    def test_gate_delegates_to_rom_acquire_admission(self):
        engine = self.engine(FakeGameDriver())
        self.assertEqual(
            (True, ROM_ACQUIRE.ADMITTED["own_media"]), engine.gate("own_media", "disco propio PS1")
        )
        ok, reason = engine.gate("own_media", "   ")
        self.assertFalse(ok)
        self.assertIn("grantor", reason)
        ok, reason = engine.gate("rom_site", "grantor")
        self.assertFalse(ok)
        self.assertIn("no es una clase de origen admitida", reason)

    def test_rom_acquire_cli_still_refuses_unadmitted_source(self):
        # PRESERVE: la compuerta que el engine reutiliza conserva su contrato.
        refused = subprocess.run(
            [sys.executable, str(SCRIPTS / "rom-acquire.py"), "admit",
             "--source-type", "rom_site", "--grantor", "x"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(7, refused.returncode)
        self.assertIn("RECHAZADO", refused.stdout)
        admitted = subprocess.run(
            [sys.executable, str(SCRIPTS / "rom-acquire.py"), "admit",
             "--source-type", "author_license", "--grantor", "titular"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(0, admitted.returncode)
        self.assertIn("ADMITIDO", admitted.stdout)


class ResolveTests(SdrlTestCase):
    def test_resolve_returns_candidates(self):
        engine = self.engine(FakeGameDriver())
        candidates = engine.resolve("fake-game", "Synthetic Game")
        self.assertEqual(1, len(candidates))
        candidate = candidates[0]
        self.assertEqual("fake-game", candidate.source_id)
        self.assertEqual("psx", candidate.platform)
        self.assertEqual("own_media", candidate.source_type)
        self.assertEqual("disco propio PS1", candidate.grantor)
        self.assertEqual("game", candidate.kind)

    def test_resolve_refuses_disabled_placeholder(self):
        entry = dict(BASE_ENTRY, id="ps1-game-bytes", enabled=False, source_type=None, grantor=None)
        self.write_registry([entry])
        engine = sdrl.Engine(library=self.library, registry=self.registry)
        with self.assertRaises(sdrl.SourceDisabled) as caught:
            engine.resolve("ps1-game-bytes")
        self.assertEqual(7, caught.exception.exit_code)

    def test_resolve_refuses_unknown_source(self):
        engine = self.engine(FakeGameDriver())
        with self.assertRaises(sdrl.UnknownSource) as caught:
            engine.resolve("nope")
        self.assertEqual(2, caught.exception.exit_code)

    def test_resolve_refuses_source_class_drift_from_registry(self):
        engine = self.engine(DriftingDriver())
        with self.assertRaises(sdrl.GateRefused) as caught:
            engine.resolve("fake-game")
        self.assertEqual(7, caught.exception.exit_code)
        self.assertIn("registry", str(caught.exception))


class AcquireTests(SdrlTestCase):
    def test_acquire_stages_through_rom_acquire_into_incoming(self):
        engine = self.engine(FakeGameDriver())
        artifact = engine.acquire(engine.resolve("fake-game")[0])

        expected = self.library / "incoming" / "psx" / "synthetic game.bin"
        self.assertEqual(expected, artifact.path)
        self.assertTrue(expected.is_file())
        self.assertEqual(sdrl.sha256_file(expected), artifact.sha256)
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

        manifest = self.library / "incoming" / "manifest.jsonl"
        self.assertTrue(manifest.is_file())
        records = [
            json.loads(line) for line in manifest.read_text(encoding="utf-8").splitlines() if line.strip()
        ]
        self.assertEqual(1, len(records))
        record = records[0]
        self.assertEqual("own_media", record["source_type"])
        self.assertEqual("disco propio PS1", record["grantor"])
        self.assertEqual(artifact.sha256, record["sha256"])
        self.assertEqual("psx", record["platform"])
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())

    def test_acquire_refuses_unauthorized_source_without_writing(self):
        for mutation in ({"grantor": ""}, {"source_type": "rom_site"}):
            with self.subTest(**mutation):
                engine = self.engine(FakeGameDriver())
                candidate = engine.resolve("fake-game")[0]
                for attribute, value in mutation.items():
                    setattr(candidate, attribute, value)
                with self.assertRaises(sdrl.GateRefused) as caught:
                    engine.acquire(candidate)
                self.assertEqual(7, caught.exception.exit_code)
                self.assertFalse(self.library.exists())

    def test_acquire_refuses_firmware_candidate(self):
        engine = self.engine(FakeGameDriver())
        candidate = sdrl.Candidate(
            source_id="fake-game", title="Synthetic Game", platform="psx",
            source_type="own_media", grantor="disco propio PS1", kind="firmware",
        )
        with self.assertRaises(sdrl.NotPromotable) as caught:
            engine.acquire(candidate)
        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse(self.library.exists())


class PromoteTests(SdrlTestCase):
    def acquire(self, driver=None, title="Synthetic Game"):
        engine = self.engine(driver or FakeGameDriver())
        return engine, engine.acquire(engine.resolve("fake-game", title)[0])

    def inbox_lines(self):
        inbox = self.library / "enrichment" / "inbox.jsonl"
        if not inbox.is_file():
            return []
        return [json.loads(line) for line in inbox.read_text(encoding="utf-8").splitlines() if line.strip()]

    def test_promote_copies_verified_artifact_and_appends_inbox(self):
        engine, artifact = self.acquire()
        verified_path = engine.promote(artifact)

        self.assertEqual(self.library / "verified" / "psx" / "synthetic game.bin", verified_path)
        self.assertTrue(verified_path.is_file())
        self.assertEqual(sdrl.sha256_file(verified_path), artifact.sha256)

        lines = self.inbox_lines()
        self.assertEqual(1, len(lines))
        entry = lines[0]
        self.assertEqual(
            {"ts", "sha256", "platform", "title", "source_type", "grantor", "verification", "path"},
            set(entry),
        )
        self.assertEqual(artifact.sha256, entry["sha256"])
        self.assertEqual("psx", entry["platform"])
        self.assertEqual("Synthetic Game", entry["title"])
        self.assertEqual("own_media", entry["source_type"])
        self.assertEqual("disco propio PS1", entry["grantor"])
        self.assertEqual(sdrl.VERIFIED, entry["verification"])
        self.assertEqual(str(verified_path), entry["path"])
        self.assertRegex(entry["ts"], r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")

    def test_promote_refuses_unverified_artifact(self):
        engine, artifact = self.acquire(FakeGameDriver(verification=sdrl.UNVERIFIED))
        with self.assertRaises(sdrl.VerificationFailed) as caught:
            engine.promote(artifact)
        self.assertEqual(9, caught.exception.exit_code)
        self.assertIn("UNVERIFIED", str(caught.exception))
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())
        self.assertEqual([], self.inbox_lines())

    def test_promote_refuses_firmware_artifact(self):
        engine, artifact = self.acquire()
        artifact.kind = "firmware"
        with self.assertRaises(sdrl.NotPromotable) as caught:
            engine.promote(artifact)
        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse((self.library / "verified").exists())
        self.assertEqual([], self.inbox_lines())

    def test_promote_refuses_unadmitted_artifact(self):
        engine, artifact = self.acquire()
        artifact.grantor = ""
        with self.assertRaises(sdrl.GateRefused) as caught:
            engine.promote(artifact)
        self.assertEqual(7, caught.exception.exit_code)
        self.assertFalse((self.library / "verified").exists())
        self.assertEqual([], self.inbox_lines())

    def test_promote_is_idempotent(self):
        engine, artifact = self.acquire()
        first = engine.promote(artifact)
        second = engine.promote(artifact)
        self.assertEqual(first, second)
        self.assertEqual(1, len(self.inbox_lines()))
        self.assertEqual(artifact.sha256, sdrl.sha256_file(second))


class CommandLineTests(SdrlTestCase):
    def run_cli(self, *args, env=None):
        full_env = dict(os.environ)
        full_env.pop("SDRL_OPENBIOS_LOCAL", None)
        full_env["SDRL_ROMS_ROOT"] = str(self.library)
        full_env.update(env or {})
        return subprocess.run(
            [sys.executable, str(SCRIPTS / "sdrl.py"), *args],
            capture_output=True, text=True, check=False, env=full_env,
        )

    def test_sources_lists_registry_entries(self):
        done = self.run_cli("sources", "--json")
        self.assertEqual(0, done.returncode, done.stderr)
        entries = json.loads(done.stdout)["sources"]
        enabled = [e["id"] for e in entries if e["enabled"]]
        self.assertEqual(
            [
                "openbios-mit",
                "ps1-own-media",
                "ps2-own-media",
                "n64-own-cart",
                "gc-own-media",
                "ps3-own-media",
            ],
            enabled,
        )
        self.assertIn("ps1-game-bytes", [e["id"] for e in entries])
        self.assertIn("ps2-game-bytes", [e["id"] for e in entries])
        self.assertIn("n64-game-bytes", [e["id"] for e in entries])
        self.assertNotIn("ps3-game-bytes", [e["id"] for e in entries])

    def test_cli_promote_verified_file_appends_inbox(self):
        artifact = self.tmp / "synthetic game.bin"
        artifact.write_bytes(b"synthetic-bytes")
        done = self.run_cli(
            "promote", "--file", str(artifact), "--platform", "psx",
            "--title", "Synthetic Game", "--source-type", "own_media",
            "--grantor", "disco propio PS1", "--verification", sdrl.VERIFIED,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        promoted = self.library / "verified" / "psx" / "synthetic game.bin"
        self.assertTrue(promoted.is_file())
        inbox = (self.library / "enrichment" / "inbox.jsonl").read_text(encoding="utf-8").splitlines()
        self.assertEqual(1, len(inbox))
        self.assertEqual(str(promoted), json.loads(inbox[0])["path"])

    def test_cli_promote_refuses_unverified_file(self):
        artifact = self.tmp / "synthetic game.bin"
        artifact.write_bytes(b"synthetic-bytes")
        done = self.run_cli(
            "promote", "--file", str(artifact), "--platform", "psx",
            "--title", "Synthetic Game", "--source-type", "own_media",
            "--grantor", "disco propio PS1", "--verification", sdrl.UNVERIFIED,
        )
        self.assertEqual(9, done.returncode)
        self.assertIn("VERIFIED", done.stderr)
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())

    def test_cli_promote_refuses_missing_file(self):
        done = self.run_cli(
            "promote", "--file", str(self.tmp / "nope.bin"), "--platform", "psx",
            "--title", "Synthetic Game", "--source-type", "own_media",
            "--grantor", "disco propio PS1", "--verification", sdrl.VERIFIED,
        )
        self.assertEqual(3, done.returncode)
        self.assertFalse(self.library.exists())


if __name__ == "__main__":
    unittest.main()
