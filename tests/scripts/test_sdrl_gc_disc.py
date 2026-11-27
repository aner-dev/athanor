#!/usr/bin/env python3
"""Adaptador GameCube por volcado propio — ISO 1:1 de CleanRip + `.bca` opcional, DAT antes de RVZ.

Todo sintético y offline: los discos son bytes deterministas en un tempdir, el
DAT se arma con los CRC32/MD5 de esos mismos bytes y nada sale del tempdir. El
`.bca` (burst cutting area) se conserva al lado del ISO pero no participa de la
identidad: el DAT declara el ISO, nunca el `.bca` ni un RVZ.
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
ADAPTER = SCRIPTS / "sdrl_gc_disc.py"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

import sdrl  # noqa: E402
import sdrl_gc_disc  # noqa: E402

SOURCE_ID = "gc-own-media"
GRANTOR = "disco GameCube propio del operador"
SECTOR = 2048


def image(token: bytes, sectors: int = 8) -> bytes:
    """Bytes sintéticos con la forma de un ISO de GameCube de CleanRip."""
    unit = token + b"-"
    size = SECTOR * sectors
    return (unit * (size // len(unit) + 1))[:size]


DISC_ONE = image(b"synthetic gamecube disc one")
DISC_TWO = image(b"synthetic gamecube disc two")
DISC_THREE = image(b"synthetic gamecube disc three")
BCA_BYTES = b"BCA-" + b"\x00\x11\x22\x33" * 16


def write_dump(directory, stem: str, payload: bytes, *, suffix=".iso"):
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / f"{stem}{suffix}"
    path.write_bytes(payload)
    return path


def write_bca(iso: Path, payload: bytes = BCA_BYTES) -> Path:
    path = iso.with_suffix(".bca")
    path.write_bytes(payload)
    return path


def dat_entry(name: str, payload: bytes, *, md5=True, sha1=False) -> dict:
    entry = {"name": name, "size": len(payload), "crc": f"{zlib.crc32(payload):08x}"}
    if md5:
        entry["md5"] = hashlib.md5(payload).hexdigest()
    if sha1:
        entry["sha1"] = hashlib.sha1(payload).hexdigest()
    return entry


def dat_xml(*entries, game="Synthetic GameCube Game (USA)") -> str:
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


class GcFixture(unittest.TestCase):
    """Tempdir + entorno aislado: el home real y ~/roms nunca se tocan."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-gc-test-")
        self.tmp = Path(self._tmp.name)
        self.library = self.tmp / "roms"
        self.destination = self.tmp / "staging"
        self.dumps = self.tmp / "dumps"
        self.driver = sdrl_gc_disc.GameCubeDiscDriver()
        self._env = mock.patch.dict(os.environ, {"SDRL_ROMS_ROOT": str(self.library)})
        self._env.start()
        for name in ("SDRL_GC_SOURCE_DIRS", "SDRL_GC_DAT"):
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

    def write_dat(self, *entries, name="gc.dat") -> Path:
        path = self.tmp / name
        path.write_text(dat_xml(*entries), encoding="utf-8")
        return path

    def candidate(self, title="Synthetic GameCube Game", **payload):
        return sdrl.Candidate(
            source_id=SOURCE_ID,
            title=title,
            platform="gc",
            source_type="own_media",
            grantor=GRANTOR,
            payload=payload,
        )

    def names(self):
        return sorted(path.name for path in self.destination.iterdir())


class GCResolveTests(GcFixture):
    def test_resolve_returns_own_media_gc_candidate(self):
        first = self.tmp / "dumps-a"
        second = self.tmp / "dumps-b"
        self.set_env(SDRL_GC_SOURCE_DIRS=f"{first}:{second}")

        candidates = self.driver.resolve("Synthetic GameCube Game")

        self.assertEqual(1, len(candidates))
        candidate = candidates[0]
        self.assertEqual(SOURCE_ID, candidate.source_id)
        self.assertEqual("Synthetic GameCube Game", candidate.title)
        self.assertEqual("gc", candidate.platform)
        self.assertEqual("own_media", candidate.source_type)
        self.assertEqual(GRANTOR, candidate.grantor)
        self.assertEqual("game", candidate.kind)
        self.assertEqual([str(first), str(second)], candidate.payload["source_dirs"])

    def test_resolve_without_env_declares_no_source_dirs(self):
        candidate = self.driver.resolve("")[0]

        self.assertEqual("GameCube own media", candidate.title)
        self.assertEqual([], candidate.payload["source_dirs"])
        self.assertIsNone(candidate.payload["dat_path"])

    def test_resolve_reads_dat_path_from_env(self):
        dat = self.write_dat(dat_entry("game.iso", DISC_ONE))
        self.set_env(SDRL_GC_DAT=dat)

        self.assertEqual(str(dat), self.driver.resolve("")[0].payload["dat_path"])

    def test_registry_enables_gc_own_media_and_scopes_uniqueness_by_platform(self):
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
                "ps2": ["ps2-own-media"],
                "gc": [SOURCE_ID],
                "ps3": ["ps3-own-media"],
            },
            by_platform,
        )

        entries = [entry for entry in enabled_games if entry["id"] == SOURCE_ID]
        self.assertEqual(1, len(entries))
        entry = entries[0]
        self.assertEqual("game", entry["kind"])
        self.assertEqual("gc", entry["platform"])
        self.assertEqual("own_media", entry["source_type"])
        self.assertEqual(GRANTOR, entry["grantor"])
        self.assertEqual(sdrl_gc_disc.SOURCE_TYPE, entry["source_type"])
        self.assertEqual(sdrl_gc_disc.GRANTOR, entry["grantor"])
        self.assertEqual("sdrl_gc_disc", entry["driver"])
        self.assertEqual("GameCubeDiscDriver", entry["driver_class"])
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
                        {"id": SOURCE_ID, "params": {"dat_path": "~/dat/gc.dat"}},
                        {"id": "other", "params": {"dat_path": "/nope.dat"}},
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.assertEqual(Path("~/dat/gc.dat").expanduser(), sdrl_gc_disc.registry_dat_path(registry))

    def test_registry_dat_path_is_none_without_registry_or_params(self):
        self.assertIsNone(sdrl_gc_disc.registry_dat_path(self.tmp / "missing.json"))
        bare = self.tmp / "bare.json"
        bare.write_text(json.dumps({"version": 1, "sources": []}), encoding="utf-8")
        self.assertIsNone(sdrl_gc_disc.registry_dat_path(bare))


class GCFetchTests(GcFixture):
    def test_fetch_single_iso_copies_bytes_and_verifies_against_dat(self):
        source = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry(source.name, DISC_ONE))
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(["Synthetic Game (Disc 1).iso"], self.names())
        self.assertEqual(self.destination / source.name, artifact.path)
        self.assertEqual(DISC_ONE, artifact.path.read_bytes())
        self.assertEqual(sdrl.sha256_file(artifact.path), artifact.sha256)
        self.assertEqual(len(DISC_ONE), artifact.size)
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("gc", artifact.platform)
        self.assertEqual("game", artifact.kind)
        self.assertEqual("own_media", artifact.source_type)
        self.assertEqual(GRANTOR, artifact.grantor)
        self.assertEqual(["Synthetic Game (Disc 1).iso"], artifact.extra["files"])
        self.assertIsNone(artifact.extra["m3u"])
        self.assertEqual([], artifact.extra["bca_sidecars"])
        self.assertEqual(str(dat), artifact.extra["dat"])
        self.assertIsNone(artifact.extra["dat_error"])
        self.assertEqual(["Synthetic Game (Disc 1).iso"], artifact.extra["verified_discs"])
        self.assertEqual([], artifact.extra["unverified_discs"])

    def test_fetch_preserves_bca_sidecar_without_altering_dat_identity(self):
        source = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        bca = write_bca(source)
        dat = self.write_dat(dat_entry(source.name, DISC_ONE))
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(["Synthetic Game (Disc 1).bca", "Synthetic Game (Disc 1).iso"], self.names())
        self.assertEqual(BCA_BYTES, (self.destination / bca.name).read_bytes())
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(
            ["Synthetic Game (Disc 1).iso", "Synthetic Game (Disc 1).bca"], artifact.extra["files"]
        )
        self.assertEqual(["Synthetic Game (Disc 1).bca"], artifact.extra["bca_sidecars"])
        # La identidad del artefacto es el ISO: el .bca no entra al sha256 primario ni al DAT.
        self.assertEqual(sdrl.sha256_file(self.destination / source.name), artifact.sha256)
        self.assertEqual([source.name], artifact.extra["verified_discs"])
        self.assertEqual(
            [source.name], [disc["name"] for disc in artifact.extra["discs"]]
        )

    def test_fetch_without_bca_leaves_no_sidecar(self):
        source = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry(source.name, DISC_ONE))
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual([], [name for name in self.names() if name.endswith(".bca")])
        self.assertEqual([], artifact.extra["bca_sidecars"])

    def test_fetch_without_dat_is_unverified(self):
        write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=None)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIsNone(artifact.extra["dat"])
        self.assertIn("SDRL_GC_DAT", artifact.extra["dat_error"])

    def test_fetch_dat_mismatch_is_unverified(self):
        source = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry(source.name, DISC_ONE + image(b"other")))
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(str(dat), artifact.extra["dat"])
        self.assertEqual([], artifact.extra["verified_discs"])
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_iso_missing_from_dat_is_unverified(self):
        source = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry("Unrelated Game (Disc 1).iso", DISC_ONE))
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_unreadable_dat_is_unverified(self):
        write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=self.tmp / "no-such.dat")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIn("no existe el DAT", artifact.extra["dat_error"])

    def test_fetch_dat_with_md5_and_sha1_is_enforced(self):
        source = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        entry = dat_entry(source.name, DISC_ONE, sha1=True)
        entry["sha1"] = "0" * 40
        dat = self.write_dat(entry)
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_multi_disc_writes_m3u_in_natural_disc_order(self):
        write_dump(self.dumps, "Synthetic Game (Disc 10)", DISC_TWO)
        write_dump(self.dumps, "Synthetic Game (Disc 2)", DISC_ONE)
        write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_THREE)
        dat = self.write_dat(
            dat_entry("Synthetic Game (Disc 1).iso", DISC_THREE),
            dat_entry("Synthetic Game (Disc 2).iso", DISC_ONE),
            dat_entry("Synthetic Game (Disc 10).iso", DISC_TWO),
        )
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        expected_order = [
            "Synthetic Game (Disc 1).iso",
            "Synthetic Game (Disc 2).iso",
            "Synthetic Game (Disc 10).iso",
        ]
        self.assertEqual(sorted(expected_order + ["Synthetic GameCube Game.m3u"]), self.names())
        self.assertEqual(expected_order + ["Synthetic GameCube Game.m3u"], artifact.extra["files"])
        self.assertEqual("Synthetic GameCube Game.m3u", artifact.extra["m3u"])
        self.assertEqual(self.destination / "Synthetic GameCube Game.m3u", artifact.path)
        self.assertEqual("\n".join(expected_order) + "\n", artifact.path.read_text(encoding="utf-8"))
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(expected_order, artifact.extra["verified_discs"])
        self.assertEqual([], artifact.extra["unverified_discs"])

    def test_fetch_multi_disc_m3u_lists_discs_only_and_keeps_sidecars_in_file_set(self):
        first = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        second = write_dump(self.dumps, "Synthetic Game (Disc 2)", DISC_TWO)
        write_bca(second)
        dat = self.write_dat(
            dat_entry(first.name, DISC_ONE),
            dat_entry(second.name, DISC_TWO),
        )
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps, SDRL_GC_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        m3u = artifact.path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(["Synthetic Game (Disc 1).iso", "Synthetic Game (Disc 2).iso"], m3u)
        self.assertEqual(
            [
                "Synthetic Game (Disc 1).iso",
                "Synthetic Game (Disc 2).iso",
                "Synthetic Game (Disc 2).bca",
                "Synthetic GameCube Game.m3u",
            ],
            artifact.extra["files"],
        )
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

    def test_fetch_preserves_declared_directory_order(self):
        second = self.tmp / "discs-set-2"
        first = self.tmp / "discs-set-1"
        write_dump(second, "Synthetic Game (Disc 2)", DISC_TWO)
        write_dump(first, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_GC_SOURCE_DIRS=f"{second}:{first}")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(
            ["Synthetic Game (Disc 2).iso", "Synthetic Game (Disc 1).iso"],
            [disc["name"] for disc in artifact.extra["discs"]],
        )
        self.assertEqual(
            "Synthetic Game (Disc 2).iso\nSynthetic Game (Disc 1).iso\n",
            artifact.path.read_text(encoding="utf-8"),
        )

    def test_fetch_multi_disc_without_dat_is_unverified(self):
        write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        write_dump(self.dumps, "Synthetic Game (Disc 2)", DISC_TWO)
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(3, len(artifact.extra["files"]))

    def test_fetch_rejects_rvz_and_converted_formats_without_writing(self):
        for suffix in (".rvz", ".gcz", ".wia", ".ciso"):
            with self.subTest(suffix=suffix):
                converted_dir = self.tmp / f"converted{suffix.replace('.', '-')}"
                rejected = write_dump(converted_dir, "Synthetic Game", b"\x00\xff" * 2048, suffix=suffix)
                self.set_env(SDRL_GC_SOURCE_DIRS=converted_dir)
                with self.assertRaises(sdrl.SourceUnavailable) as caught:
                    self.driver.fetch(
                        self.driver.resolve("Synthetic GameCube Game")[0], self.destination
                    )
                self.assertEqual(3, caught.exception.exit_code)
                message = str(caught.exception)
                self.assertIn(".iso", message)
                self.assertIn(str(rejected), message)
                self.assertFalse(self.destination.exists())

    def test_fetch_without_source_dirs_refuses(self):
        candidate = self.candidate(title="Synthetic GameCube Game")

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(candidate, self.destination)

        self.assertIn("SDRL_GC_SOURCE_DIRS", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_rejects_missing_declared_directory(self):
        candidate = self.candidate(
            title="Synthetic GameCube Game", source_dirs=[str(self.tmp / "nope")]
        )

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(candidate, self.destination)

        self.assertIn("nope", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_refuses_directory_without_any_iso(self):
        self.dumps.mkdir(parents=True)
        write_bca(self.dumps / "Synthetic Game (Disc 1).iso")
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertIn("SDRL_GC_SOURCE_DIRS", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_leaves_no_temporary_files(self):
        write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps)

        self.driver.fetch(self.driver.resolve("Synthetic GameCube Game")[0], self.destination)

        self.assertEqual([], [name for name in self.names() if name.endswith(".sdrl-tmp")])


class GCEngineTests(GcFixture):
    def setUp(self):
        super().setUp()
        self.source = write_dump(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_GC_SOURCE_DIRS=self.dumps)

    def engine(self):
        return sdrl.Engine(library=self.library, registry=REGISTRY)

    def inbox_lines(self):
        inbox = self.library / "enrichment" / "inbox.jsonl"
        if not inbox.is_file():
            return []
        return [json.loads(line) for line in inbox.read_text(encoding="utf-8").splitlines() if line]

    def test_engine_resolve_returns_registry_candidate(self):
        candidates = self.engine().resolve(SOURCE_ID, "Synthetic GameCube Game")

        self.assertEqual(1, len(candidates))
        self.assertEqual(SOURCE_ID, candidates[0].source_id)
        self.assertEqual("gc", candidates[0].platform)
        self.assertEqual(GRANTOR, candidates[0].grantor)
        self.assertEqual([str(self.dumps)], candidates[0].payload["source_dirs"])

    def test_engine_acquire_stages_iso_into_incoming(self):
        dat = self.write_dat(dat_entry(self.source.name, DISC_ONE))
        self.set_env(SDRL_GC_DAT=dat)
        engine = self.engine()
        candidate = engine.resolve(SOURCE_ID, "Synthetic GameCube Game")[0]

        artifact = engine.acquire(candidate)

        incoming = self.library / "incoming" / "gc" / "Synthetic Game (Disc 1).iso"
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
        self.assertEqual("gc", records[0]["platform"])
        self.assertEqual("own_media", records[0]["source_type"])
        self.assertEqual(GRANTOR, records[0]["grantor"])
        self.assertEqual(artifact.sha256, records[0]["sha256"])
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())

    def test_engine_promote_refuses_unverified_iso(self):
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic GameCube Game")[0])
        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)

        with self.assertRaises(sdrl.VerificationFailed) as caught:
            engine.promote(artifact)

        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse((self.library / "verified").exists())
        self.assertEqual([], self.inbox_lines())

    def test_engine_promote_accepts_verified_iso(self):
        dat = self.write_dat(dat_entry(self.source.name, DISC_ONE))
        self.set_env(SDRL_GC_DAT=dat)
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic GameCube Game")[0])
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

        promoted = engine.promote(artifact)

        self.assertEqual(self.library / "verified" / "gc" / self.source.name, promoted)
        self.assertEqual(artifact.sha256, sdrl.sha256_file(promoted))
        lines = self.inbox_lines()
        self.assertEqual(1, len(lines))
        self.assertEqual(sdrl.VERIFIED, lines[0]["verification"])
        self.assertEqual("own_media", lines[0]["source_type"])
        self.assertEqual(GRANTOR, lines[0]["grantor"])
        self.assertEqual("gc", lines[0]["platform"])
        self.assertEqual(str(promoted), lines[0]["path"])


class GcNoConversionTests(unittest.TestCase):
    def test_adapter_imports_no_download_or_network_module(self):
        tree = ast.parse(ADAPTER.read_text(encoding="utf-8"))
        imported = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imported.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom):
                imported.add((node.module or "").split(".")[0])
        forbidden = {"urllib", "requests", "socket", "http", "ftplib", "paramiko", "telnetlib"}
        self.assertEqual(set(), imported & forbidden)

    def test_adapter_never_invokes_a_rvz_converter(self):
        tree = ast.parse(ADAPTER.read_text(encoding="utf-8"))
        imported = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imported.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom):
                imported.add((node.module or "").split(".")[0])
        # Sin subprocess no hay conversor externo (dolphin-tool/wwt) que este adaptador pueda invocar.
        self.assertNotIn("subprocess", imported)
        source = ADAPTER.read_text(encoding="utf-8").lower()
        for tool in ("dolphin-tool", "dolphin_tool", "wwt", "wit ", "gcmutility"):
            self.assertNotIn(tool, source, tool)

    def test_fetch_output_contains_no_rvz(self):
        with tempfile.TemporaryDirectory(prefix="sdrl-gc-rvz-") as raw:
            tmp = Path(raw)
            dumps = tmp / "dumps"
            write_dump(dumps, "Synthetic Game (Disc 1)", DISC_ONE)
            dat = tmp / "gc.dat"
            dat.write_text(dat_xml(dat_entry("Synthetic Game (Disc 1).iso", DISC_ONE)), encoding="utf-8")
            environment = {
                "SDRL_ROMS_ROOT": str(tmp / "roms"),
                "SDRL_GC_SOURCE_DIRS": str(dumps),
                "SDRL_GC_DAT": str(dat),
            }
            with mock.patch.dict(os.environ, environment):
                driver = sdrl_gc_disc.GameCubeDiscDriver()
                destination = tmp / "staging"
                driver.fetch(driver.resolve("Synthetic GameCube Game")[0], destination)
            produced = sorted(path.suffix for path in destination.iterdir())
            self.assertEqual([".iso"], produced)


if __name__ == "__main__":
    unittest.main()
