#!/usr/bin/env python3
"""Adaptador PS2 DVD por volcado propio — ISO 2048 + set multi-disco verificado con DAT.

Todo sintético y offline: los discos son bytes deterministas alineados a sectores
de 2048 en un tempdir, el DAT se arma con los CRC32/MD5 de esos mismos bytes y
nada sale del tempdir. Runner: `python3 -m unittest discover -s tests/scripts -v`
"""

import ast
import hashlib
import json
import os
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
SCRIPTS = REPO / "scripts"
REGISTRY = REPO / "config" / "arr-stack" / "sdrl" / "sources.json"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

import sdrl  # noqa: E402
import sdrl_ps2_dvd  # noqa: E402

SOURCE_ID = "ps2-own-media"
GRANTOR = "DVD PS2 propio del operador"
SECTOR = 2048


def image(token: bytes, sectors: int = 8) -> bytes:
    """Bytes sintéticos alineados a sectores de 2048: la forma de un ISO DVD."""
    unit = token + b"-"
    size = SECTOR * sectors
    return (unit * (size // len(unit) + 1))[:size]


DISC_ONE = image(b"synthetic ps2 dvd disc one")
DISC_TWO = image(b"synthetic ps2 dvd disc two")
DISC_THREE = image(b"synthetic ps2 dvd disc three")


def write_iso(directory, stem: str, payload: bytes, *, suffix=".iso"):
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / f"{stem}{suffix}"
    path.write_bytes(payload)
    return path


def dat_entry(name: str, payload: bytes, *, md5=True, sha1=False) -> dict:
    entry = {"name": name, "size": len(payload), "crc": f"{zlib.crc32(payload):08x}"}
    if md5:
        entry["md5"] = hashlib.md5(payload).hexdigest()
    if sha1:
        entry["sha1"] = hashlib.sha1(payload).hexdigest()
    return entry


def dat_xml(*entries, game="Synthetic PS2 Game (USA)") -> str:
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        "<datafile>",
        f'  <game name="{game}">',
        f"    <description>{game}</description>",
    ]
    for entry in entries:
        attributes = " ".join(f'{key}="{value}"' for key, value in entry.items())
        lines.append(f"    <rom {attributes}/>")
    lines += ["  </game>", "</datafile>", ""]
    return "\n".join(lines)


class Ps2Fixture(unittest.TestCase):
    """Tempdir + entorno aislado: el home real y ~/roms nunca se tocan."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-ps2-test-")
        self.tmp = Path(self._tmp.name)
        self.library = self.tmp / "roms"
        self.destination = self.tmp / "staging"
        self.dumps = self.tmp / "dumps"
        self.driver = sdrl_ps2_dvd.PS2DvdDriver()
        self._env = mock.patch.dict(os.environ, {"SDRL_ROMS_ROOT": str(self.library)})
        self._env.start()
        for name in ("SDRL_PS2_SOURCE_DIRS", "SDRL_PS2_DAT"):
            os.environ.pop(name, None)

    def tearDown(self):
        self._env.stop()
        self._tmp.cleanup()

    def set_env(self, **values):
        for name, value in values.items():
            if value is None:
                os.environ.pop(name, None)
            else:
                os.environ[name] = str(value)

    def write_dat(self, *entries, name="ps2.dat") -> Path:
        path = self.tmp / name
        path.write_text(dat_xml(*entries), encoding="utf-8")
        return path

    def candidate(self, title="Synthetic PS2 Game", **payload):
        return sdrl.Candidate(
            source_id=SOURCE_ID,
            title=title,
            platform="ps2",
            source_type="own_media",
            grantor=GRANTOR,
            payload=payload,
        )

    def names(self):
        return sorted(path.name for path in self.destination.iterdir())


class PS2ResolveTests(Ps2Fixture):
    def test_resolve_returns_own_media_ps2_candidate(self):
        first = self.tmp / "dumps-a"
        second = self.tmp / "dumps-b"
        self.set_env(SDRL_PS2_SOURCE_DIRS=f"{first}:{second}")

        candidates = self.driver.resolve("Synthetic PS2 Game")

        self.assertEqual(1, len(candidates))
        candidate = candidates[0]
        self.assertEqual(SOURCE_ID, candidate.source_id)
        self.assertEqual("Synthetic PS2 Game", candidate.title)
        self.assertEqual("ps2", candidate.platform)
        self.assertEqual("own_media", candidate.source_type)
        self.assertEqual(GRANTOR, candidate.grantor)
        self.assertEqual("game", candidate.kind)
        self.assertEqual([str(first), str(second)], candidate.payload["source_dirs"])

    def test_resolve_without_env_declares_no_source_dirs(self):
        candidate = self.driver.resolve("")[0]

        self.assertEqual("PS2 own media", candidate.title)
        self.assertEqual([], candidate.payload["source_dirs"])
        self.assertIsNone(candidate.payload["dat_path"])

    def test_resolve_reads_dat_path_from_env(self):
        dat = self.write_dat(dat_entry("game.iso", DISC_ONE))
        self.set_env(SDRL_PS2_DAT=dat)

        self.assertEqual(str(dat), self.driver.resolve("")[0].payload["dat_path"])

    def test_registry_enables_ps2_own_media_and_scopes_uniqueness_by_platform(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        enabled_games = [
            entry
            for entry in registry["sources"]
            if entry.get("enabled") and entry.get("kind") == "game"
        ]

        by_platform = {}
        for entry in enabled_games:
            by_platform.setdefault(entry["platform"], []).append(entry["id"])
        # Un adaptador habilitado por plataforma: PS1, N64, PS2, GameCube y PS3.
        self.assertEqual(
            {
                "psx": ["ps1-own-media"],
                "n64": ["n64-own-cart"],
                "ps2": [SOURCE_ID],
                "gc": ["gc-own-media"],
                "ps3": ["ps3-own-media"],
            },
            by_platform,
        )

        entries = [entry for entry in enabled_games if entry["id"] == SOURCE_ID]
        self.assertEqual(1, len(entries))
        entry = entries[0]
        self.assertEqual("game", entry["kind"])
        self.assertEqual("ps2", entry["platform"])
        self.assertEqual("own_media", entry["source_type"])
        self.assertEqual(GRANTOR, entry["grantor"])
        self.assertEqual(sdrl_ps2_dvd.SOURCE_TYPE, entry["source_type"])
        self.assertEqual(sdrl_ps2_dvd.GRANTOR, entry["grantor"])
        self.assertEqual("sdrl_ps2_dvd", entry["driver"])
        self.assertEqual("PS2DvdDriver", entry["driver_class"])
        self.assertIn("dat_path", entry["params"])

    def test_registry_keeps_unimplemented_placeholders_disabled(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        placeholders = [
            entry
            for entry in registry["sources"]
            if entry.get("kind") == "game" and not entry.get("enabled")
        ]

        self.assertEqual(
            [
                "ps1-game-bytes",
                "ps2-game-bytes",
                "n64-game-bytes",
                "gc-game-bytes",
            ],
            [entry["id"] for entry in placeholders],
        )
        # PS3 ya no declara hueco: ps3-own-media lo llenó, así que ningún
        # placeholder de PS3 queda deshabilitado (S6).
        self.assertNotIn("ps3-game-bytes", [entry["id"] for entry in registry["sources"]])
        for entry in placeholders:
            self.assertIsNone(entry["source_type"], entry["id"])
            self.assertIsNone(entry["grantor"], entry["id"])
            self.assertTrue(entry["disabled_reason"].strip(), entry["id"])

    def test_registry_dat_path_reads_entry_params(self):
        registry = self.tmp / "sources.json"
        registry.write_text(
            json.dumps(
                {
                    "version": 1,
                    "sources": [
                        {"id": SOURCE_ID, "params": {"dat_path": "~/dat/ps2.dat"}},
                        {"id": "other", "params": {"dat_path": "/nope.dat"}},
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.assertEqual(Path("~/dat/ps2.dat").expanduser(), sdrl_ps2_dvd.registry_dat_path(registry))

    def test_registry_dat_path_is_none_without_registry_or_params(self):
        self.assertIsNone(sdrl_ps2_dvd.registry_dat_path(self.tmp / "missing.json"))
        bare = self.tmp / "bare.json"
        bare.write_text(json.dumps({"version": 1, "sources": []}), encoding="utf-8")
        self.assertIsNone(sdrl_ps2_dvd.registry_dat_path(bare))


class PS2FetchTests(Ps2Fixture):
    def test_fetch_single_iso_copies_bytes_and_verifies_against_dat(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry(source.name, DISC_ONE))
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps, SDRL_PS2_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(["Synthetic Game (Disc 1).iso"], self.names())
        self.assertEqual(self.destination / source.name, artifact.path)
        self.assertEqual(DISC_ONE, artifact.path.read_bytes())
        self.assertEqual(sdrl.sha256_file(artifact.path), artifact.sha256)
        self.assertEqual(len(DISC_ONE), artifact.size)
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("ps2", artifact.platform)
        self.assertEqual("game", artifact.kind)
        self.assertEqual("own_media", artifact.source_type)
        self.assertEqual(GRANTOR, artifact.grantor)
        self.assertEqual(["Synthetic Game (Disc 1).iso"], artifact.extra["files"])
        self.assertIsNone(artifact.extra["m3u"])
        self.assertEqual(SECTOR, artifact.extra["sector_size"])
        self.assertEqual([str(dat)], [artifact.extra["dat"]])
        self.assertIsNone(artifact.extra["dat_error"])
        self.assertEqual(["Synthetic Game (Disc 1).iso"], artifact.extra["verified_discs"])
        self.assertEqual([], artifact.extra["unverified_discs"])

    def test_fetch_without_dat_is_unverified(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps, SDRL_PS2_DAT=None)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIsNone(artifact.extra["dat"])
        self.assertIn("SDRL_PS2_DAT", artifact.extra["dat_error"])

    def test_fetch_dat_mismatch_is_unverified(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry(source.name, DISC_ONE + image(b"other")))
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps, SDRL_PS2_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(str(dat), artifact.extra["dat"])
        self.assertEqual([], artifact.extra["verified_discs"])
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_iso_missing_from_dat_is_unverified(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry("Unrelated Game (Disc 1).iso", DISC_ONE))
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps, SDRL_PS2_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_unreadable_dat_is_unverified(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(
            SDRL_PS2_SOURCE_DIRS=self.dumps, SDRL_PS2_DAT=self.tmp / "no-such.dat"
        )

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIn("no existe el DAT", artifact.extra["dat_error"])

    def test_fetch_dat_with_md5_and_sha1_is_enforced(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        entry = dat_entry(source.name, DISC_ONE, sha1=True)
        entry["sha1"] = "0" * 40
        dat = self.write_dat(entry)
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps, SDRL_PS2_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_rejects_bin_and_cue_2352_inputs_without_writing(self):
        for suffix in (".bin", ".cue", ".img", ".mdf", ".nrg"):
            with self.subTest(suffix=suffix):
                raw_dir = self.tmp / f"raw{suffix.replace('.', '-')}"
                rejected = write_iso(raw_dir, "Synthetic Game", b"\x00\xff" * 1176, suffix=suffix)
                self.set_env(SDRL_PS2_SOURCE_DIRS=raw_dir)
                with self.assertRaises(sdrl.SourceUnavailable) as caught:
                    self.driver.fetch(
                        self.driver.resolve("Synthetic PS2 Game")[0], self.destination
                    )
                self.assertEqual(3, caught.exception.exit_code)
                message = str(caught.exception)
                self.assertIn("2048", message)
                self.assertIn(str(rejected), message)
                self.assertFalse(self.destination.exists())

    def test_fetch_rejects_iso_that_is_not_sector_aligned(self):
        write_iso(self.dumps, "Resectored Game", b"\x00\xff" * 1176)  # 2352 bytes
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        message = str(caught.exception)
        self.assertIn("2352", message)
        self.assertIn("2048", message)
        self.assertEqual(3, caught.exception.exit_code)
        self.assertFalse(self.destination.exists())

    def test_fetch_without_source_dirs_refuses(self):
        candidate = self.candidate(title="Synthetic PS2 Game")

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(candidate, self.destination)

        self.assertIn("SDRL_PS2_SOURCE_DIRS", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_rejects_missing_declared_directory(self):
        candidate = self.candidate(title="Synthetic PS2 Game", source_dirs=[str(self.tmp / "nope")])

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(candidate, self.destination)

        self.assertIn("nope", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_multi_disc_writes_m3u_in_natural_disc_order(self):
        write_iso(self.dumps, "Synthetic Game (Disc 10)", DISC_TWO)
        write_iso(self.dumps, "Synthetic Game (Disc 2)", DISC_ONE)
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_THREE)
        dat = self.write_dat(
            dat_entry("Synthetic Game (Disc 1).iso", DISC_THREE),
            dat_entry("Synthetic Game (Disc 2).iso", DISC_ONE),
            dat_entry("Synthetic Game (Disc 10).iso", DISC_TWO),
        )
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps, SDRL_PS2_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        expected_order = [
            "Synthetic Game (Disc 1).iso",
            "Synthetic Game (Disc 2).iso",
            "Synthetic Game (Disc 10).iso",
        ]
        self.assertEqual(sorted(expected_order + ["Synthetic PS2 Game.m3u"]), self.names())
        self.assertEqual(expected_order + ["Synthetic PS2 Game.m3u"], artifact.extra["files"])
        self.assertEqual("Synthetic PS2 Game.m3u", artifact.extra["m3u"])
        self.assertEqual(self.destination / "Synthetic PS2 Game.m3u", artifact.path)
        self.assertEqual(
            "\n".join(expected_order) + "\n", artifact.path.read_text(encoding="utf-8")
        )
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(expected_order, artifact.extra["verified_discs"])
        self.assertEqual([], artifact.extra["unverified_discs"])

    def test_fetch_preserves_declared_directory_order(self):
        second = self.tmp / "discs-set-2"
        first = self.tmp / "discs-set-1"
        write_iso(second, "Synthetic Game (Disc 2)", DISC_TWO)
        write_iso(first, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS2_SOURCE_DIRS=f"{second}:{first}")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(
            ["Synthetic Game (Disc 2).iso", "Synthetic Game (Disc 1).iso"],
            [disc["name"] for disc in artifact.extra["discs"]],
        )
        self.assertEqual(
            "Synthetic Game (Disc 2).iso\nSynthetic Game (Disc 1).iso\n",
            artifact.path.read_text(encoding="utf-8"),
        )

    def test_fetch_multi_disc_without_dat_is_unverified(self):
        first = self.tmp / "discs-a"
        write_iso(first, "Synthetic Game (Disc 1)", DISC_ONE)
        write_iso(first, "Synthetic Game (Disc 2)", DISC_TWO)
        self.set_env(SDRL_PS2_SOURCE_DIRS=first)
        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(3, len(artifact.extra["files"]))

    def test_fetch_leaves_no_temporary_files(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps)

        self.driver.fetch(self.driver.resolve("Synthetic PS2 Game")[0], self.destination)

        self.assertEqual([], [name for name in self.names() if name.endswith(".sdrl-tmp")])


class PS2EngineTests(Ps2Fixture):
    def setUp(self):
        super().setUp()
        self.source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS2_SOURCE_DIRS=self.dumps)

    def engine(self):
        return sdrl.Engine(library=self.library, registry=REGISTRY)

    def inbox_lines(self):
        inbox = self.library / "enrichment" / "inbox.jsonl"
        if not inbox.is_file():
            return []
        return [json.loads(line) for line in inbox.read_text(encoding="utf-8").splitlines() if line]

    def test_engine_resolve_returns_registry_candidate(self):
        candidates = self.engine().resolve(SOURCE_ID, "Synthetic PS2 Game")

        self.assertEqual(1, len(candidates))
        self.assertEqual(SOURCE_ID, candidates[0].source_id)
        self.assertEqual("ps2", candidates[0].platform)
        self.assertEqual(GRANTOR, candidates[0].grantor)
        self.assertEqual([str(self.dumps)], candidates[0].payload["source_dirs"])

    def test_engine_acquire_stages_iso_into_incoming(self):
        dat = self.write_dat(dat_entry(self.source.name, DISC_ONE))
        self.set_env(SDRL_PS2_DAT=dat)
        engine = self.engine()
        candidate = engine.resolve(SOURCE_ID, "Synthetic PS2 Game")[0]

        artifact = engine.acquire(candidate)

        incoming = self.library / "incoming" / "ps2" / "Synthetic Game (Disc 1).iso"
        self.assertEqual(incoming, artifact.path)
        self.assertTrue(incoming.is_file())
        self.assertEqual(DISC_ONE, incoming.read_bytes())
        self.assertEqual(sdrl.sha256_file(incoming), artifact.sha256)
        self.assertEqual(artifact.path.stat().st_size, artifact.size)
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        records = [
            json.loads(line)
            for line in (self.library / "incoming" / "manifest.jsonl").read_text(encoding="utf-8").splitlines()
            if line
        ]
        self.assertEqual(1, len(records))
        self.assertEqual("ps2", records[0]["platform"])
        self.assertEqual("own_media", records[0]["source_type"])
        self.assertEqual(GRANTOR, records[0]["grantor"])
        self.assertEqual(artifact.sha256, records[0]["sha256"])
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())

    def test_engine_promote_refuses_unverified_iso(self):
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic PS2 Game")[0])
        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)

        with self.assertRaises(sdrl.VerificationFailed) as caught:
            engine.promote(artifact)

        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse((self.library / "verified").exists())
        self.assertEqual([], self.inbox_lines())

    def test_engine_promote_accepts_verified_iso(self):
        dat = self.write_dat(dat_entry(self.source.name, DISC_ONE))
        self.set_env(SDRL_PS2_DAT=dat)
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic PS2 Game")[0])
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

        promoted = engine.promote(artifact)

        self.assertEqual(self.library / "verified" / "ps2" / self.source.name, promoted)
        self.assertEqual(artifact.sha256, sdrl.sha256_file(promoted))
        lines = self.inbox_lines()
        self.assertEqual(1, len(lines))
        self.assertEqual(sdrl.VERIFIED, lines[0]["verification"])
        self.assertEqual("own_media", lines[0]["source_type"])
        self.assertEqual(GRANTOR, lines[0]["grantor"])
        self.assertEqual(str(promoted), lines[0]["path"])


class PS2NetworkBoundaryTests(unittest.TestCase):
    def test_adapter_imports_no_download_or_network_module(self):
        tree = ast.parse((SCRIPTS / "sdrl_ps2_dvd.py").read_text(encoding="utf-8"))
        imported = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imported.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom):
                imported.add((node.module or "").split(".")[0])
        forbidden = {"urllib", "requests", "socket", "http", "ftplib", "paramiko", "telnetlib"}
        self.assertEqual(set(), imported & forbidden)


if __name__ == "__main__":
    unittest.main()
