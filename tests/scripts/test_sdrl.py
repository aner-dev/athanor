#!/usr/bin/env python3
"""SDRL engine — registry, procedencia registrada, staging, promote/enrichment handoff.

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

    def test_no_enabled_source_declares_known_provenance(self):
        # Registro descriptivo: la clase declarada es del catálogo y el grantor
        # está nombrado. No es una compuerta: nada de esto rechaza un archivo.
        for entry in self.registry["sources"]:
            if not entry.get("enabled"):
                continue
            self.assertIn(entry["source_type"], ROM_ACQUIRE.ADMITTED, entry["id"])
            self.assertTrue((entry["grantor"] or "").strip(), entry["id"])

    def test_registry_file_is_valid_utf8_json(self):
        self.assertEqual(1, self.registry["version"])
        self.assertIsInstance(self.registry["sources"], list)


class ProvenanceTests(SdrlTestCase):
    """La procedencia se registra; nunca se rechaza por ausencia ni por clase."""

    def test_gate_reports_recorded_provenance_and_never_refuses(self):
        engine = self.engine(FakeGameDriver())
        ok, reason = engine.gate("own_media", "disco propio PS1")
        self.assertIs(True, ok)
        self.assertIn("own_media", reason)
        self.assertIn("disco propio PS1", reason)
        self.assertIn(ROM_ACQUIRE.ADMITTED["own_media"], reason)

        ok, reason = engine.gate("own_media", "   ")
        self.assertIs(True, ok)
        self.assertIn("sin grantor", reason)

        ok, reason = engine.gate("rom_site", "grantor")
        self.assertIs(True, ok)
        self.assertIn("rom_site", reason)

        ok, reason = engine.gate(None, None)
        self.assertIs(True, ok)
        self.assertIn(sdrl.DEFAULT_SOURCE_TYPE, reason)

    def test_check_gate_is_a_pass_through_that_returns_true(self):
        for source_type, grantor in (
            (None, None),
            ("", ""),
            ("rom_site", "x"),
            ("own_media", "disco propio PS1"),
        ):
            with self.subTest(source_type=source_type, grantor=grantor):
                ok, reason = sdrl.check_gate(source_type, grantor)
                self.assertIs(True, ok)
                self.assertTrue(reason.strip())

    # PRESERVE: el contrato de la CLI de rom-acquire sigue informando procedencia.
    def test_rom_acquire_cli_admit_reports_provenance_without_refusing(self):
        declared = subprocess.run(
            [sys.executable, str(SCRIPTS / "rom-acquire.py"), "admit",
             "--source-type", "rom_site", "--grantor", "x"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(0, declared.returncode, declared.stderr)
        self.assertIn("PROCEDENCIA", declared.stdout)
        self.assertIn("rom_site", declared.stdout)
        self.assertNotIn("RECHAZADO", declared.stdout + declared.stderr)

        bare = subprocess.run(
            [sys.executable, str(SCRIPTS / "rom-acquire.py"), "admit"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(0, bare.returncode, bare.stderr)
        self.assertIn(ROM_ACQUIRE.DEFAULT_SOURCE_TYPE, bare.stdout)

    def test_rom_acquire_add_records_default_provenance_when_undeclared(self):
        source = self.tmp / "synthetic game.bin"
        source.write_bytes(b"synthetic-bytes")
        library = self.tmp / "library-undeclared"
        done = subprocess.run(
            [sys.executable, str(SCRIPTS / "rom-acquire.py"), "add",
             "--file", str(source), "--platform", "psx", "--library", str(library)],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertTrue((library / "psx" / "synthetic game.bin").is_file())
        records = [
            json.loads(line)
            for line in (library / "manifest.jsonl").read_text(encoding="utf-8").splitlines()
            if line.strip()
        ]
        self.assertEqual(1, len(records))
        self.assertEqual(ROM_ACQUIRE.DEFAULT_SOURCE_TYPE, records[0]["source_type"])
        self.assertEqual("", records[0]["grantor"])

    def test_rom_acquire_add_still_records_declared_provenance(self):
        # PRESERVE: declarar la procedencia sigue grabándola tal cual.
        source = self.tmp / "synthetic game.bin"
        source.write_bytes(b"synthetic-bytes")
        library = self.tmp / "library-declared"
        done = subprocess.run(
            [sys.executable, str(SCRIPTS / "rom-acquire.py"), "add",
             "--file", str(source), "--platform", "psx",
             "--source-type", "own_media", "--grantor", "disco propio PS1",
             "--library", str(library)],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        record = json.loads(
            (library / "manifest.jsonl").read_text(encoding="utf-8").splitlines()[0]
        )
        self.assertEqual("own_media", record["source_type"])
        self.assertEqual("disco propio PS1", record["grantor"])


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

    def test_resolve_takes_provenance_from_registry(self):
        # El registry manda; la diferencia del adaptador se normaliza, no se rechaza.
        engine = self.engine(DriftingDriver())
        candidates = engine.resolve("fake-game")
        self.assertEqual(1, len(candidates))
        self.assertEqual("own_media", candidates[0].source_type)
        self.assertEqual("disco propio PS1", candidates[0].grantor)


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

    def test_acquire_records_undeclared_or_unknown_provenance_without_refusing(self):
        cases = (
            ({"grantor": ""}, "own_media", ""),
            ({"source_type": "rom_site"}, "rom_site", "disco propio PS1"),
            ({"source_type": None, "grantor": None}, sdrl.DEFAULT_SOURCE_TYPE, ""),
        )
        for index, (mutation, expected_type, expected_grantor) in enumerate(cases):
            with self.subTest(**{key: repr(value) for key, value in mutation.items()}):
                library = self.tmp / f"roms-{index}"
                self.write_registry([dict(BASE_ENTRY)])
                engine = sdrl.Engine(library=library, registry=self.registry,
                                     adapters={"fake-game": FakeGameDriver()})
                candidate = engine.resolve("fake-game")[0]
                for attribute, value in mutation.items():
                    setattr(candidate, attribute, value)
                artifact = engine.acquire(candidate)
                self.assertTrue(artifact.path.is_file())
                manifest = library / "incoming" / sdrl.MANIFEST_NAME
                records = [
                    json.loads(line)
                    for line in manifest.read_text(encoding="utf-8").splitlines()
                    if line.strip()
                ]
                self.assertEqual(1, len(records))
                self.assertEqual(expected_type, records[0]["source_type"])
                self.assertEqual(expected_grantor, records[0]["grantor"])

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

    def test_promote_records_empty_grantor_without_refusing(self):
        engine, artifact = self.acquire()
        artifact.grantor = ""
        destination = engine.promote(artifact)
        self.assertTrue(destination.is_file())
        lines = self.inbox_lines()
        self.assertEqual(1, len(lines))
        self.assertEqual("own_media", lines[0]["source_type"])
        self.assertEqual("", lines[0]["grantor"])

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

    def test_cli_promote_without_provenance_records_defaults(self):
        artifact = self.tmp / "synthetic game.bin"
        artifact.write_bytes(b"synthetic-bytes")
        done = self.run_cli(
            "promote", "--file", str(artifact), "--platform", "psx",
            "--title", "Synthetic Game", "--verification", sdrl.VERIFIED,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        promoted = self.library / "verified" / "psx" / "synthetic game.bin"
        self.assertTrue(promoted.is_file())
        inbox = (self.library / "enrichment" / "inbox.jsonl").read_text(encoding="utf-8").splitlines()
        self.assertEqual(1, len(inbox))
        entry = json.loads(inbox[0])
        self.assertEqual(str(promoted), entry["path"])
        self.assertEqual(sdrl.DEFAULT_SOURCE_TYPE, entry["source_type"])
        self.assertEqual("", entry["grantor"])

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
