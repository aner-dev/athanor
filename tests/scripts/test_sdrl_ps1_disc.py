#!/usr/bin/env python3
"""Adaptador PS1 por volcado propio — resolve, set multi-disco y verificación DAT.

Todo sintético y offline: los discos son bytes deterministas en un tempdir, el
DAT se arma con los CRC32/MD5 de esos mismos bytes y nada sale del tempdir.
Runner: `python3 -m unittest discover -s tests/scripts -v`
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
import sdrl_ps1_disc  # noqa: E402

SOURCE_ID = "ps1-own-media"
GRANTOR = "disco PS1 propio del operador"
DISC_ONE = b"synthetic disc one" * 64
DISC_TWO = b"synthetic disc two" * 64


def cue_text(bin_name: str) -> str:
    return f'FILE "{bin_name}" BINARY\n  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\n'


def write_disc(directory, stem: str, payload: bytes, *, bin_name=None):
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    bin_name = bin_name or f"{stem}.bin"
    (directory / bin_name).write_bytes(payload)
    cue = directory / f"{stem}.cue"
    cue.write_text(cue_text(bin_name), encoding="utf-8")
    return cue, directory / bin_name


def dat_entry(name: str, payload: bytes, *, md5=True) -> dict:
    entry = {"name": name, "size": len(payload), "crc": f"{zlib.crc32(payload):08x}"}
    if md5:
        entry["md5"] = hashlib.md5(payload).hexdigest()
    return entry


def dat_xml(*entries, game="Synthetic PS1 Game (USA)") -> str:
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


class Ps1Fixture(unittest.TestCase):
    """Tempdir + entorno aislado: el home real y ~/roms nunca se tocan."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-ps1-test-")
        self.tmp = Path(self._tmp.name)
        self.library = self.tmp / "roms"
        self.destination = self.tmp / "staging"
        self.discs = self.tmp / "discs"
        self.driver = sdrl_ps1_disc.PS1DiscDriver()
        self._env = mock.patch.dict(
            os.environ,
            {"SDRL_ROMS_ROOT": str(self.library)},
        )
        self._env.start()
        for name in ("SDRL_PS1_SOURCE_DIRS", "SDRL_PS1_DAT"):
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

    def write_dat(self, *entries, name="psx.dat") -> Path:
        path = self.tmp / name
        path.write_text(dat_xml(*entries), encoding="utf-8")
        return path

    def candidate(self, title="Synthetic PS1 Game", **payload):
        return sdrl.Candidate(
            source_id=SOURCE_ID,
            title=title,
            platform="psx",
            source_type="own_media",
            grantor=GRANTOR,
            payload=payload,
        )

    def names(self):
        return sorted(path.name for path in self.destination.iterdir())


class PS1ResolveTests(Ps1Fixture):
    def test_resolve_returns_own_media_ps1_candidate(self):
        first = self.tmp / "disc-a"
        second = self.tmp / "disc-b"
        self.set_env(SDRL_PS1_SOURCE_DIRS=f"{first}:{second}")

        candidates = self.driver.resolve("Synthetic PS1 Game")

        self.assertEqual(1, len(candidates))
        candidate = candidates[0]
        self.assertEqual(SOURCE_ID, candidate.source_id)
        self.assertEqual("Synthetic PS1 Game", candidate.title)
        self.assertEqual("psx", candidate.platform)
        self.assertEqual("own_media", candidate.source_type)
        self.assertEqual(GRANTOR, candidate.grantor)
        self.assertEqual("game", candidate.kind)
        self.assertEqual([str(first), str(second)], candidate.payload["source_dirs"])

    def test_resolve_without_env_declares_no_source_dirs(self):
        candidate = self.driver.resolve("")[0]
        self.assertEqual("PS1 own media", candidate.title)
        self.assertEqual([], candidate.payload["source_dirs"])
        self.assertIsNone(candidate.payload["dat_path"])

    def test_resolve_reads_dat_path_from_env(self):
        dat = self.write_dat(dat_entry("game.bin", DISC_ONE))
        self.set_env(SDRL_PS1_DAT=dat)
        self.assertEqual(str(dat), self.driver.resolve("")[0].payload["dat_path"])

    def test_registry_enables_ps1_own_media_entry(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        enabled_ps1_games = [
            entry
            for entry in registry["sources"]
            if entry.get("enabled")
            and entry.get("kind") == "game"
            and entry.get("platform") == "psx"
        ]
        self.assertEqual([SOURCE_ID], [entry["id"] for entry in enabled_ps1_games])

        entry = enabled_ps1_games[0]
        self.assertEqual("psx", entry["platform"])
        self.assertEqual("own_media", entry["source_type"])
        self.assertEqual(GRANTOR, entry["grantor"])
        self.assertEqual("sdrl_ps1_disc", entry["driver"])
        self.assertEqual("PS1DiscDriver", entry["driver_class"])
        self.assertIn("dat_path", entry["params"])
        self.assertEqual(sdrl_ps1_disc.SOURCE_TYPE, entry["source_type"])
        self.assertEqual(sdrl_ps1_disc.GRANTOR, entry["grantor"])

        enabled_games = [
            entry
            for entry in registry["sources"]
            if entry.get("enabled") and entry.get("kind") == "game"
        ]
        # Unicidad por plataforma: PS1, N64, PS2, GC y PS3, un adaptador habilitado cada una.
        self.assertEqual(
            {
                "psx": ["ps1-own-media"],
                "n64": ["n64-own-cart"],
                "ps2": ["ps2-own-media"],
                "gc": ["gc-own-media"],
                "ps3": ["ps3-own-media"],
            },
            {
                platform: [entry["id"] for entry in enabled_games if entry["platform"] == platform]
                for platform in {entry["platform"] for entry in enabled_games}
            },
        )
        self.assertEqual(
            ["ps1-own-media", "ps2-own-media", "n64-own-cart", "gc-own-media", "ps3-own-media"],
            [entry["id"] for entry in enabled_games],
        )

    def test_registry_dat_path_reads_entry_params(self):
        registry = self.tmp / "sources.json"
        registry.write_text(
            json.dumps(
                {
                    "version": 1,
                    "sources": [
                        {"id": SOURCE_ID, "params": {"dat_path": "~/dat/psx.dat"}},
                        {"id": "other", "params": {"dat_path": "/nope.dat"}},
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.assertEqual(
            Path("~/dat/psx.dat").expanduser(), sdrl_ps1_disc.registry_dat_path(registry)
        )

    def test_registry_dat_path_is_none_without_registry_or_params(self):
        self.assertIsNone(sdrl_ps1_disc.registry_dat_path(self.tmp / "missing.json"))
        bare = self.tmp / "bare.json"
        bare.write_text(json.dumps({"version": 1, "sources": []}), encoding="utf-8")
        self.assertIsNone(sdrl_ps1_disc.registry_dat_path(bare))


class PS1FetchTests(Ps1Fixture):
    def setUp(self):
        super().setUp()
        self.cue, self.bin = write_disc(self.discs, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS1_SOURCE_DIRS=self.discs)

    def test_fetch_single_disc_copies_cue_and_bin_and_verifies(self):
        dat = self.write_dat(dat_entry(self.bin.name, DISC_ONE))
        self.set_env(SDRL_PS1_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        self.assertEqual(["Synthetic Game (Disc 1).bin", "Synthetic Game (Disc 1).cue"], self.names())
        self.assertEqual(self.destination / "Synthetic Game (Disc 1).cue", artifact.path)
        self.assertEqual(DISC_ONE, (self.destination / self.bin.name).read_bytes())
        self.assertEqual(self.cue.read_text(encoding="utf-8"), artifact.path.read_text(encoding="utf-8"))
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("psx", artifact.platform)
        self.assertEqual("game", artifact.kind)
        self.assertEqual("own_media", artifact.source_type)
        self.assertEqual(GRANTOR, artifact.grantor)
        self.assertEqual(sdrl.sha256_file(artifact.path), artifact.sha256)
        self.assertEqual(artifact.path.stat().st_size, artifact.size)
        self.assertEqual(
            ["Synthetic Game (Disc 1).cue", "Synthetic Game (Disc 1).bin"], artifact.extra["files"]
        )
        self.assertEqual([self.bin.name], artifact.extra["verified_bins"])
        self.assertEqual([], artifact.extra["unverified_bins"])
        self.assertEqual(str(dat), artifact.extra["dat"])
        self.assertIsNone(artifact.extra["dat_error"])
        self.assertIsNone(artifact.extra["m3u"])
        self.assertEqual([str(self.discs)], artifact.extra["source_dirs"])

    def test_fetch_without_dat_is_unverified(self):
        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIsNone(artifact.extra["dat"])
        self.assertIn("sin DAT", artifact.extra["dat_error"])
        self.assertEqual([], artifact.extra["verified_bins"])
        self.assertEqual([], artifact.extra["unverified_bins"])

    def test_fetch_with_missing_dat_file_is_unverified(self):
        missing = self.tmp / "nope.dat"
        self.set_env(SDRL_PS1_DAT=missing)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(str(missing), artifact.extra["dat"])
        self.assertIn(str(missing), artifact.extra["dat_error"])

    def test_fetch_with_crc_mismatch_is_unverified(self):
        dat = self.write_dat(dat_entry(self.bin.name, DISC_ONE))
        self.set_env(SDRL_PS1_DAT=dat)
        self.bin.write_bytes(DISC_ONE.replace(b"one", b"ONE"))

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([], artifact.extra["verified_bins"])
        self.assertEqual([self.bin.name], artifact.extra["unverified_bins"])

    def test_fetch_reads_dat_path_from_candidate_payload(self):
        dat = self.write_dat(dat_entry(self.bin.name, DISC_ONE))
        candidate = self.driver.resolve("Synthetic Game")[0]
        candidate.payload["dat_path"] = str(dat)

        artifact = self.driver.fetch(candidate, self.destination)

        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(str(dat), artifact.extra["dat"])

    def test_payload_source_dirs_override_environment(self):
        other = self.tmp / "other-discs"
        write_disc(other, "Payload Game", DISC_TWO)
        candidate = self.candidate(source_dirs=[str(other)])

        artifact = self.driver.fetch(candidate, self.destination)

        self.assertEqual(["Payload Game.bin", "Payload Game.cue"], self.names())
        self.assertEqual(self.destination / "Payload Game.cue", artifact.path)
        self.assertEqual([str(other)], artifact.extra["source_dirs"])

    def test_fetch_rejects_missing_source_dirs_without_writing(self):
        os.environ.pop("SDRL_PS1_SOURCE_DIRS", None)
        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)
        self.assertEqual(3, caught.exception.exit_code)
        self.assertIn("SDRL_PS1_SOURCE_DIRS", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_rejects_missing_source_dir(self):
        self.set_env(SDRL_PS1_SOURCE_DIRS=self.tmp / "nope")
        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)
        self.assertIn("no existe el directorio", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_rejects_dir_without_cue(self):
        empty = self.tmp / "empty"
        empty.mkdir()
        self.set_env(SDRL_PS1_SOURCE_DIRS=empty)
        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)
        self.assertIn("no hay ningún .cue", str(caught.exception))

    def test_fetch_rejects_cue_without_file_lines(self):
        cue = self.discs / "Broken.cue"
        cue.write_text("REM sin pistas\n", encoding="utf-8")
        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)
        self.assertIn("no referencia ningún archivo", str(caught.exception))

    def test_fetch_rejects_missing_referenced_track(self):
        cue = self.discs / "Ghost.cue"
        cue.write_text(cue_text("ghost.bin"), encoding="utf-8")
        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)
        self.assertIn("ghost.bin", str(caught.exception))

    def test_fetch_leaves_no_temporary_files(self):
        self.driver.fetch(self.candidate(), self.destination)
        leftovers = [name for name in self.names() if name.endswith(".sdrl-tmp")]
        self.assertEqual([], leftovers)


class PS1MultiDiscTests(Ps1Fixture):
    def test_multi_disc_writes_m3u_in_configured_dir_order(self):
        disc_one = self.tmp / "disc-1"
        disc_two = self.tmp / "disc-2"
        write_disc(disc_one, "Synthetic Game (Disc 1)", DISC_ONE)
        write_disc(disc_two, "Synthetic Game (Disc 2)", DISC_TWO)
        self.set_env(SDRL_PS1_SOURCE_DIRS=f"{disc_two}:{disc_one}")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        m3u_name = "Synthetic Game.m3u"
        self.assertEqual(
            [
                "Synthetic Game (Disc 1).bin",
                "Synthetic Game (Disc 1).cue",
                "Synthetic Game (Disc 2).bin",
                "Synthetic Game (Disc 2).cue",
                m3u_name,
            ],
            self.names(),
        )
        self.assertEqual(self.destination / m3u_name, artifact.path)
        self.assertEqual(
            "Synthetic Game (Disc 2).cue\nSynthetic Game (Disc 1).cue\n",
            artifact.path.read_text(encoding="utf-8"),
        )
        self.assertEqual(m3u_name, artifact.extra["m3u"])
        self.assertEqual(
            ["Synthetic Game (Disc 2).cue", "Synthetic Game (Disc 1).cue"],
            [disc["cue"] for disc in artifact.extra["discs"]],
        )
        self.assertEqual([1, 2], [disc["index"] for disc in artifact.extra["discs"]])

    def test_multi_disc_orders_cues_naturally_within_one_dir(self):
        for number in (10, 2, 1):
            write_disc(self.discs, f"Synthetic Game (Disc {number})", DISC_ONE + bytes([number]))
        self.set_env(SDRL_PS1_SOURCE_DIRS=self.discs)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        lines = artifact.path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(
            [
                "Synthetic Game (Disc 1).cue",
                "Synthetic Game (Disc 2).cue",
                "Synthetic Game (Disc 10).cue",
            ],
            lines,
        )

    def test_multi_disc_verifies_every_bin_against_the_dat(self):
        disc_one = self.tmp / "disc-1"
        disc_two = self.tmp / "disc-2"
        _, bin_one = write_disc(disc_one, "Synthetic Game (Disc 1)", DISC_ONE)
        _, bin_two = write_disc(disc_two, "Synthetic Game (Disc 2)", DISC_TWO)
        dat = self.write_dat(dat_entry(bin_one.name, DISC_ONE), dat_entry(bin_two.name, DISC_TWO))
        self.set_env(SDRL_PS1_SOURCE_DIRS=f"{disc_one}:{disc_two}", SDRL_PS1_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual([bin_one.name, bin_two.name], artifact.extra["verified_bins"])

        bin_two.write_bytes(DISC_TWO[:-1])  # un disco de dos ya no coincide
        second = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.tmp / "second")
        self.assertEqual(sdrl.UNVERIFIED, second.verification)
        self.assertEqual([bin_one.name], second.extra["verified_bins"])
        self.assertEqual([bin_two.name], second.extra["unverified_bins"])

    def test_name_collisions_are_prefixed_and_cue_is_rewritten(self):
        first = self.tmp / "copy-a"
        second = self.tmp / "copy-b"
        write_disc(first, "game", DISC_ONE)
        write_disc(second, "game", DISC_TWO)
        self.set_env(SDRL_PS1_SOURCE_DIRS=f"{first}:{second}")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Game")[0], self.destination)

        self.assertEqual(
            ["Synthetic Game.m3u", "d2-game.bin", "d2-game.cue", "game.bin", "game.cue"],
            self.names(),
        )
        self.assertEqual(DISC_ONE, (self.destination / "game.bin").read_bytes())
        self.assertEqual(DISC_TWO, (self.destination / "d2-game.bin").read_bytes())
        self.assertEqual(
            cue_text("game.bin"), (self.destination / "game.cue").read_text(encoding="utf-8")
        )
        self.assertEqual(
            cue_text("d2-game.bin"), (self.destination / "d2-game.cue").read_text(encoding="utf-8")
        )
        self.assertEqual(
            "game.cue\nd2-game.cue\n", artifact.path.read_text(encoding="utf-8")
        )
        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)

    def test_same_bin_basename_in_one_cue_keeps_distinct_references(self):
        disc = self.discs / "two-tracks"
        (disc / "left").mkdir(parents=True)
        (disc / "right").mkdir(parents=True)
        first = b"first track bytes" * 8
        second = b"second track bytes" * 8
        (disc / "left" / "track.bin").write_bytes(first)
        (disc / "right" / "track.bin").write_bytes(second)
        (disc / "two-tracks.cue").write_text(
            'FILE "left/track.bin" BINARY\n'
            "  TRACK 01 MODE2/2352\n"
            'FILE "right/track.bin" BINARY\n'
            "  TRACK 02 MODE2/2352\n",
            encoding="utf-8",
        )
        self.set_env(SDRL_PS1_SOURCE_DIRS=disc)

        artifact = self.driver.fetch(self.candidate("Two Tracks"), self.destination)

        bins = [name for name in artifact.extra["files"] if name.endswith(".bin")]
        self.assertEqual(2, len(set(bins)))
        cue_name = artifact.extra["discs"][0]["cue"]
        cue_lines = (self.destination / cue_name).read_text(encoding="utf-8").splitlines()
        refs = [line.split('"')[1] for line in cue_lines if line.startswith("FILE")]
        self.assertEqual(2, len(refs))
        self.assertEqual(set(bins), set(refs))
        self.assertEqual({first, second}, {(self.destination / ref).read_bytes() for ref in refs})
        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)


class PS1EngineTests(Ps1Fixture):
    def setUp(self):
        super().setUp()
        self.cue, self.bin = write_disc(self.discs, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS1_SOURCE_DIRS=self.discs)

    def engine(self):
        return sdrl.Engine(library=self.library, registry=REGISTRY)

    def inbox_lines(self):
        inbox = self.library / "enrichment" / "inbox.jsonl"
        if not inbox.is_file():
            return []
        return [json.loads(line) for line in inbox.read_text(encoding="utf-8").splitlines() if line]

    def test_engine_resolve_returns_registry_candidate(self):
        candidates = self.engine().resolve(SOURCE_ID, "Synthetic Game")
        self.assertEqual(1, len(candidates))
        self.assertEqual(SOURCE_ID, candidates[0].source_id)
        self.assertEqual(GRANTOR, candidates[0].grantor)
        self.assertEqual([str(self.discs)], candidates[0].payload["source_dirs"])

    def test_engine_acquire_stages_cue_into_incoming(self):
        engine = self.engine()
        candidate = engine.resolve(SOURCE_ID, "Synthetic Game")[0]

        artifact = engine.acquire(candidate)

        incoming = self.library / "incoming" / "psx" / "Synthetic Game (Disc 1).cue"
        self.assertEqual(incoming, artifact.path)
        self.assertTrue(incoming.is_file())
        self.assertEqual(sdrl.sha256_file(incoming), artifact.sha256)
        self.assertEqual(artifact.path.stat().st_size, artifact.size)
        records = [
            json.loads(line)
            for line in (self.library / "incoming" / "manifest.jsonl").read_text(encoding="utf-8").splitlines()
            if line
        ]
        self.assertEqual(1, len(records))
        self.assertEqual("psx", records[0]["platform"])
        self.assertEqual("own_media", records[0]["source_type"])
        self.assertEqual(GRANTOR, records[0]["grantor"])
        self.assertEqual(artifact.sha256, records[0]["sha256"])
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())

    def test_engine_promote_refuses_unverified_set(self):
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic Game")[0])
        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)

        with self.assertRaises(sdrl.VerificationFailed) as caught:
            engine.promote(artifact)

        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse((self.library / "verified").exists())
        self.assertEqual([], self.inbox_lines())

    def test_engine_promote_accepts_verified_set(self):
        dat = self.write_dat(dat_entry(self.bin.name, DISC_ONE))
        self.set_env(SDRL_PS1_DAT=dat)
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic Game")[0])
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

        promoted = engine.promote(artifact)

        self.assertEqual(
            self.library / "verified" / "psx" / "Synthetic Game (Disc 1).cue", promoted
        )
        self.assertEqual(artifact.sha256, sdrl.sha256_file(promoted))
        lines = self.inbox_lines()
        self.assertEqual(1, len(lines))
        self.assertEqual(sdrl.VERIFIED, lines[0]["verification"])
        self.assertEqual("own_media", lines[0]["source_type"])
        self.assertEqual(GRANTOR, lines[0]["grantor"])
        self.assertEqual(str(promoted), lines[0]["path"])


class PS1NetworkBoundaryTests(unittest.TestCase):
    def test_adapter_imports_no_download_or_network_module(self):
        tree = ast.parse((SCRIPTS / "sdrl_ps1_disc.py").read_text(encoding="utf-8"))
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
