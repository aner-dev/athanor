#!/usr/bin/env python3
"""Adaptador N64 por volcado propio de cartucho — byte-order, DAT y promoción.

Todo sintético y offline: los cartuchos son bytes deterministas en un tempdir,
el DAT se arma con los CRC32/MD5/SHA1 de esos mismos bytes ya normalizados, y
nada sale del tempdir. Runner:
`python3 -m unittest discover -s tests/scripts -v`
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
import sdrl_n64_cart  # noqa: E402

SOURCE_ID = "n64-own-cart"
GRANTOR = "cartucho N64 propio del operador"
Z64_MAGIC = bytes([0x80, 0x37, 0x12, 0x40])
V64_MAGIC = bytes([0x37, 0x80, 0x40, 0x12])
N64_MAGIC = bytes([0x40, 0x12, 0x37, 0x80])
CART_ONE = b"cart-one"
CART_TWO = b"cart-two"


# --- bytes sintéticos y sus tres órdenes de byte ---------------------------
def canonical(tag: bytes = CART_ONE, repeats: int = 48) -> bytes:
    """Volcado canónico big-endian (z64): magic + relleno determinista."""
    return Z64_MAGIC + tag * repeats


def swapped(canonical_bytes: bytes) -> bytes:
    """Byte order v64: cada par de bytes invertido (16-bit byte-swapped)."""
    body = bytearray(canonical_bytes)
    body[0::2], body[1::2] = body[1::2], body[0::2]
    return bytes(body)


def word_reversed(canonical_bytes: bytes) -> bytes:
    """Byte order n64: cada palabra de 32 bits invertida (little-endian)."""
    body = bytearray(canonical_bytes)
    body[0::4], body[1::4], body[2::4], body[3::4] = (
        body[3::4],
        body[2::4],
        body[1::4],
        body[0::4],
    )
    return bytes(body)


SUFFIX = {"z64": ".z64", "v64": ".v64", "n64": ".n64"}


def write_cart(directory, stem: str, canonical_bytes: bytes, byte_order: str = "z64") -> Path:
    """Escribe un volcado en el byte order pedido, con la extensión que le toca."""
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    payload = {
        "z64": lambda: canonical_bytes,
        "v64": lambda: swapped(canonical_bytes),
        "n64": lambda: word_reversed(canonical_bytes),
    }[byte_order]()
    path = directory / f"{stem}{SUFFIX[byte_order]}"
    path.write_bytes(payload)
    return path


def dat_entry(name: str, payload: bytes, *, md5=True, sha1=True) -> dict:
    entry = {"name": name, "size": len(payload), "crc": f"{zlib.crc32(payload):08x}"}
    if md5:
        entry["md5"] = hashlib.md5(payload).hexdigest()
    if sha1:
        entry["sha1"] = hashlib.sha1(payload).hexdigest()
    return entry


def dat_xml(*entries, game="Synthetic N64 Game (USA)") -> str:
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        "<datafile>",
        f'  <game name="{game}">',
        f"    <description>{game}</description>",
        "  </game>",
        f'  <game name="{game} (BigEndian)">',
    ]
    for entry in entries:
        attributes = " ".join(f'{key}="{value}"' for key, value in entry.items())
        lines.append(f"    <rom {attributes}/>")
    lines += ["  </game>", "</datafile>", ""]
    return "\n".join(lines)


class N64Fixture(unittest.TestCase):
    """Tempdir + entorno aislado: el home real y ~/roms nunca se tocan."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-n64-test-")
        self.tmp = Path(self._tmp.name)
        self.library = self.tmp / "roms"
        self.destination = self.tmp / "staging"
        self.carts = self.tmp / "carts"
        self.driver = sdrl_n64_cart.N64CartDriver()
        self._env = mock.patch.dict(os.environ, {"SDRL_ROMS_ROOT": str(self.library)})
        self._env.start()
        for name in ("SDRL_N64_SOURCE_DIRS", "SDRL_N64_DAT"):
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

    def write_dat(self, *entries, name="n64.dat") -> Path:
        path = self.tmp / name
        path.write_text(dat_xml(*entries), encoding="utf-8")
        return path

    def candidate(self, title="Synthetic N64 Game", **payload):
        return sdrl.Candidate(
            source_id=SOURCE_ID,
            title=title,
            platform="n64",
            source_type="own_media",
            grantor=GRANTOR,
            payload=payload,
        )

    def names(self):
        return sorted(path.name for path in self.destination.iterdir())


class N64ResolveTests(N64Fixture):
    def test_resolve_returns_own_media_n64_candidate(self):
        first = self.tmp / "dump-a"
        second = self.tmp / "dump-b"
        self.set_env(SDRL_N64_SOURCE_DIRS=f"{first}:{second}")

        candidates = self.driver.resolve("Synthetic N64 Game")

        self.assertEqual(1, len(candidates))
        candidate = candidates[0]
        self.assertEqual(SOURCE_ID, candidate.source_id)
        self.assertEqual("Synthetic N64 Game", candidate.title)
        self.assertEqual("n64", candidate.platform)
        self.assertEqual("own_media", candidate.source_type)
        self.assertEqual(GRANTOR, candidate.grantor)
        self.assertEqual("game", candidate.kind)
        self.assertEqual([str(first), str(second)], candidate.payload["source_dirs"])

    def test_resolve_without_env_declares_no_source_dirs(self):
        candidate = self.driver.resolve("")[0]

        self.assertEqual("N64 own cart", candidate.title)
        self.assertEqual([], candidate.payload["source_dirs"])
        self.assertIsNone(candidate.payload["dat_path"])

    def test_resolve_reads_dat_path_from_env(self):
        dat = self.write_dat(dat_entry("game.z64", canonical()))
        self.set_env(SDRL_N64_DAT=dat)

        self.assertEqual(str(dat), self.driver.resolve("")[0].payload["dat_path"])

    def test_registry_enables_n64_own_cart_with_named_grantor(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        entries = [entry for entry in registry["sources"] if entry.get("id") == SOURCE_ID]

        self.assertEqual(1, len(entries))
        entry = entries[0]
        self.assertTrue(entry["enabled"])
        self.assertEqual("game", entry["kind"])
        self.assertEqual("n64", entry["platform"])
        self.assertEqual("own_media", entry["source_type"])
        self.assertEqual(GRANTOR, entry["grantor"])
        self.assertEqual(sdrl_n64_cart.SOURCE_TYPE, entry["source_type"])
        self.assertEqual(sdrl_n64_cart.GRANTOR, entry["grantor"])
        self.assertEqual("sdrl_n64_cart", entry["driver"])
        self.assertEqual("N64CartDriver", entry["driver_class"])
        self.assertIn("dat_path", entry["params"])

        all_enabled_games = [
            item
            for item in registry["sources"]
            if item.get("enabled") and item.get("kind") == "game"
        ]
        # Unicidad por plataforma: PS1, N64, PS2, GC y PS3, un adaptador habilitado cada una.
        self.assertEqual(
            {
                "psx": "ps1-own-media",
                "ps2": "ps2-own-media",
                "n64": "n64-own-cart",
                "gc": "gc-own-media",
                "ps3": "ps3-own-media",
            },
            {item["platform"]: item["id"] for item in all_enabled_games},
        )

    def test_registry_dat_path_reads_entry_params(self):
        registry = self.tmp / "sources.json"
        registry.write_text(
            json.dumps(
                {
                    "version": 1,
                    "sources": [
                        {"id": SOURCE_ID, "params": {"dat_path": "~/dat/n64.dat"}},
                        {"id": "other", "params": {"dat_path": "/nope.dat"}},
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.assertEqual(
            Path("~/dat/n64.dat").expanduser(), sdrl_n64_cart.registry_dat_path(registry)
        )

    def test_registry_dat_path_is_none_without_registry_or_params(self):
        self.assertIsNone(sdrl_n64_cart.registry_dat_path(self.tmp / "missing.json"))
        bare = self.tmp / "bare.json"
        bare.write_text(json.dumps({"version": 1, "sources": []}), encoding="utf-8")
        self.assertIsNone(sdrl_n64_cart.registry_dat_path(bare))


class N64ByteOrderTests(N64Fixture):
    def test_z64_passthrough_keeps_bytes_and_verifies(self):
        source = write_cart(self.carts, "Synthetic N64 Game", canonical())
        dat = self.write_dat(dat_entry("Synthetic N64 Game.z64", canonical()))
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts, SDRL_N64_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(["Synthetic N64 Game.z64"], self.names())
        self.assertEqual(self.destination / "Synthetic N64 Game.z64", artifact.path)
        self.assertEqual(source.read_bytes(), artifact.path.read_bytes())
        self.assertEqual(Z64_MAGIC, artifact.path.read_bytes()[:4])
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("n64", artifact.platform)
        self.assertEqual("game", artifact.kind)
        self.assertEqual("own_media", artifact.source_type)
        self.assertEqual(GRANTOR, artifact.grantor)
        self.assertEqual(sdrl.sha256_file(artifact.path), artifact.sha256)
        self.assertEqual(artifact.path.stat().st_size, artifact.size)
        self.assertEqual(["Synthetic N64 Game.z64"], artifact.extra["files"])
        self.assertEqual("z64", artifact.extra["carts"][0]["byte_order"])
        self.assertEqual(str(source), artifact.extra["carts"][0]["source"])
        self.assertEqual(["Synthetic N64 Game.z64"], artifact.extra["verified_roms"])
        self.assertEqual([], artifact.extra["unverified_roms"])
        self.assertEqual(str(dat), artifact.extra["dat"])
        self.assertIsNone(artifact.extra["dat_error"])
        self.assertEqual([str(self.carts)], artifact.extra["source_dirs"])

    def test_v64_is_normalized_to_big_endian_z64_before_verification(self):
        source = write_cart(self.carts, "Synthetic N64 Game", canonical(), "v64")
        self.assertEqual(V64_MAGIC, source.read_bytes()[:4])
        dat = self.write_dat(dat_entry("Synthetic N64 Game.z64", canonical()))
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts, SDRL_N64_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(["Synthetic N64 Game.z64"], self.names())
        self.assertEqual(canonical(), artifact.path.read_bytes())
        self.assertEqual(Z64_MAGIC, artifact.path.read_bytes()[:4])
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("v64", artifact.extra["carts"][0]["byte_order"])
        self.assertTrue(artifact.extra["carts"][0]["source"].endswith(".v64"))

    def test_n64_is_normalized_to_big_endian_z64_before_verification(self):
        source = write_cart(self.carts, "Synthetic N64 Game", canonical(), "n64")
        self.assertEqual(N64_MAGIC, source.read_bytes()[:4])
        dat = self.write_dat(dat_entry("Synthetic N64 Game.z64", canonical()))
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts, SDRL_N64_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(["Synthetic N64 Game.z64"], self.names())
        self.assertEqual(canonical(), artifact.path.read_bytes())
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("n64", artifact.extra["carts"][0]["byte_order"])

    def test_every_byte_order_normalizes_to_the_same_canonical_bytes(self):
        for order in ("z64", "v64", "n64"):
            with self.subTest(byte_order=order):
                write_cart(self.carts, "Synthetic N64 Game", canonical(), order)
                self.set_env(SDRL_N64_SOURCE_DIRS=self.carts)
                artifact = self.driver.fetch(
                    self.driver.resolve("Synthetic N64 Game")[0], self.destination / order
                )
                self.assertEqual(canonical(), artifact.path.read_bytes())

    def test_unknown_byte_order_is_rejected_without_writing(self):
        self.carts.mkdir(parents=True, exist_ok=True)
        bad = self.carts / "Synthetic N64 Game.z64"
        bad.write_bytes(b"NOT-A-ROM-HEADER" + b"\x00" * 64)
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(3, caught.exception.exit_code)
        message = str(caught.exception)
        self.assertIn("byte-order", message)
        self.assertIn(bad.name, message)
        self.assertFalse(self.destination.exists())

    def test_empty_file_is_rejected_as_unknown_byte_order(self):
        self.carts.mkdir(parents=True, exist_ok=True)
        (self.carts / "Empty.z64").write_bytes(b"")
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.driver.resolve("Empty")[0], self.destination)

        self.assertIn("byte-order", str(caught.exception))
        self.assertFalse(self.destination.exists())


class N64VerificationTests(N64Fixture):
    def setUp(self):
        super().setUp()
        self.source = write_cart(self.carts, "Synthetic N64 Game", canonical())
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts)

    def test_dat_match_with_size_crc_md5_sha1_is_verified(self):
        dat = self.write_dat(dat_entry("Synthetic N64 Game.z64", canonical()))
        self.set_env(SDRL_N64_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(["Synthetic N64 Game.z64"], artifact.extra["verified_roms"])

    def test_dat_mismatch_is_unverified(self):
        dat = self.write_dat(
            dat_entry("Synthetic N64 Game.z64", canonical(CART_TWO))
        )
        self.set_env(SDRL_N64_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([], artifact.extra["verified_roms"])
        self.assertEqual(["Synthetic N64 Game.z64"], artifact.extra["unverified_roms"])
        self.assertEqual(canonical(), artifact.path.read_bytes())

    def test_dat_declaring_a_different_size_is_unverified(self):
        entry = dat_entry("Synthetic N64 Game.z64", canonical())
        entry["size"] = entry["size"] - 4
        dat = self.write_dat(entry)
        self.set_env(SDRL_N64_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(["Synthetic N64 Game.z64"], artifact.extra["unverified_roms"])

    def test_rom_absent_from_dat_is_unverified(self):
        dat = self.write_dat(dat_entry("Other Game.z64", canonical()))
        self.set_env(SDRL_N64_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(["Synthetic N64 Game.z64"], artifact.extra["unverified_roms"])

    def test_missing_dat_is_unverified_and_reported(self):
        missing = self.tmp / "nope.dat"
        self.set_env(SDRL_N64_DAT=missing)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(str(missing), artifact.extra["dat"])
        self.assertIn(str(missing), artifact.extra["dat_error"])

    def test_without_dat_is_unverified_and_says_so(self):
        artifact = self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIsNone(artifact.extra["dat"])
        self.assertIn("sin DAT", artifact.extra["dat_error"])
        self.assertEqual([], artifact.extra["verified_roms"])
        self.assertEqual([], artifact.extra["unverified_roms"])

    def test_dat_path_from_candidate_payload_wins(self):
        dat = self.write_dat(dat_entry("Synthetic N64 Game.z64", canonical()))
        candidate = self.driver.resolve("Synthetic N64 Game")[0]
        candidate.payload["dat_path"] = str(dat)

        artifact = self.driver.fetch(candidate, self.destination)

        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(str(dat), artifact.extra["dat"])

    def test_payload_source_dirs_override_environment(self):
        other = self.tmp / "other-carts"
        write_cart(other, "Payload Game", canonical(CART_TWO))
        candidate = self.candidate(source_dirs=[str(other)])

        artifact = self.driver.fetch(candidate, self.destination)

        self.assertEqual(["Payload Game.z64"], self.names())
        self.assertEqual([str(other)], artifact.extra["source_dirs"])

    def test_missing_source_dirs_is_rejected_without_writing(self):
        os.environ.pop("SDRL_N64_SOURCE_DIRS", None)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)

        self.assertEqual(3, caught.exception.exit_code)
        self.assertIn("SDRL_N64_SOURCE_DIRS", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_missing_source_dir_is_rejected(self):
        self.set_env(SDRL_N64_SOURCE_DIRS=self.tmp / "nope")

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)

        self.assertIn("no existe el directorio", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_dir_without_rom_dumps_is_rejected(self):
        empty = self.tmp / "empty"
        empty.mkdir()
        self.set_env(SDRL_N64_SOURCE_DIRS=empty)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.candidate(), self.destination)

        self.assertIn("no hay ningún", str(caught.exception))


class N64MultiCartTests(N64Fixture):
    def test_carts_preserve_the_declared_directory_order(self):
        first = self.tmp / "dump-a"
        second = self.tmp / "dump-b"
        write_cart(first, "CART-A", canonical(CART_ONE))
        write_cart(second, "CART-B", canonical(CART_TWO))
        self.set_env(SDRL_N64_SOURCE_DIRS=f"{second}:{first}")

        artifact = self.driver.fetch(self.driver.resolve("Two Carts")[0], self.destination)

        self.assertEqual(["CART-B.z64", "CART-A.z64"], artifact.extra["files"])
        self.assertEqual([1, 2], [cart["index"] for cart in artifact.extra["carts"]])
        self.assertEqual(self.destination / "CART-B.z64", artifact.path)
        self.assertEqual(sdrl.sha256_file(artifact.path), artifact.sha256)
        self.assertEqual(["CART-A.z64", "CART-B.z64"], self.names())

    def test_carts_order_naturally_within_one_dir(self):
        for number in (10, 2, 1):
            write_cart(self.carts, f"Synthetic Cart {number}", canonical(CART_ONE + bytes([number])))
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic Carts")[0], self.destination)

        self.assertEqual(
            ["Synthetic Cart 1.z64", "Synthetic Cart 2.z64", "Synthetic Cart 10.z64"],
            artifact.extra["files"],
        )

    def test_mixed_byte_orders_are_all_normalized_in_order(self):
        first = self.tmp / "dump-a"
        second = self.tmp / "dump-b"
        third = self.tmp / "dump-c"
        write_cart(first, "CART-1", canonical(CART_ONE), "z64")
        write_cart(second, "CART-2", canonical(CART_TWO), "v64")
        write_cart(third, "CART-3", canonical(CART_ONE + CART_TWO), "n64")
        self.set_env(SDRL_N64_SOURCE_DIRS=f"{first}:{second}:{third}")

        artifact = self.driver.fetch(self.driver.resolve("Three Carts")[0], self.destination)

        self.assertEqual(["CART-1.z64", "CART-2.z64", "CART-3.z64"], artifact.extra["files"])
        self.assertEqual(
            [canonical(CART_ONE), canonical(CART_TWO), canonical(CART_ONE + CART_TWO)],
            [(self.destination / name).read_bytes() for name in artifact.extra["files"]],
        )
        self.assertEqual(
            ["z64", "v64", "n64"], [cart["byte_order"] for cart in artifact.extra["carts"]]
        )

    def test_name_collision_after_normalization_is_prefixed(self):
        first = self.tmp / "dump-a"
        second = self.tmp / "dump-b"
        write_cart(first, "game", canonical(CART_ONE), "z64")
        write_cart(second, "game", canonical(CART_TWO), "v64")
        self.set_env(SDRL_N64_SOURCE_DIRS=f"{first}:{second}")

        artifact = self.driver.fetch(self.driver.resolve("Colliding Carts")[0], self.destination)

        self.assertEqual(["game.z64", "c2-game.z64"], artifact.extra["files"])
        self.assertEqual(canonical(CART_ONE), (self.destination / "game.z64").read_bytes())
        self.assertEqual(canonical(CART_TWO), (self.destination / "c2-game.z64").read_bytes())

    def test_fetch_leaves_no_temporary_files(self):
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts)
        write_cart(self.carts, "Synthetic N64 Game", canonical())

        self.driver.fetch(self.driver.resolve("Synthetic N64 Game")[0], self.destination)

        self.assertEqual([], [name for name in self.names() if name.endswith(".sdrl-tmp")])


class N64EngineTests(N64Fixture):
    def setUp(self):
        super().setUp()
        self.source = write_cart(self.carts, "Synthetic N64 Game", canonical(), "v64")
        self.set_env(SDRL_N64_SOURCE_DIRS=self.carts)

    def engine(self):
        return sdrl.Engine(library=self.library, registry=REGISTRY)

    def inbox_lines(self):
        inbox = self.library / "enrichment" / "inbox.jsonl"
        if not inbox.is_file():
            return []
        return [json.loads(line) for line in inbox.read_text(encoding="utf-8").splitlines() if line]

    def test_engine_resolve_returns_registry_candidate(self):
        candidates = self.engine().resolve(SOURCE_ID, "Synthetic N64 Game")

        self.assertEqual(1, len(candidates))
        self.assertEqual(SOURCE_ID, candidates[0].source_id)
        self.assertEqual("n64", candidates[0].platform)
        self.assertEqual(GRANTOR, candidates[0].grantor)
        self.assertEqual([str(self.carts)], candidates[0].payload["source_dirs"])

    def test_engine_acquire_stages_normalized_cart_into_incoming(self):
        dat = self.write_dat(dat_entry("Synthetic N64 Game.z64", canonical()))
        self.set_env(SDRL_N64_DAT=dat)
        engine = self.engine()
        candidate = engine.resolve(SOURCE_ID, "Synthetic N64 Game")[0]

        artifact = engine.acquire(candidate)

        incoming = self.library / "incoming" / "n64" / "Synthetic N64 Game.z64"
        self.assertEqual(incoming, artifact.path)
        self.assertTrue(incoming.is_file())
        self.assertEqual(canonical(), incoming.read_bytes())
        self.assertEqual(sdrl.sha256_file(incoming), artifact.sha256)
        self.assertEqual(artifact.path.stat().st_size, artifact.size)
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        records = [
            json.loads(line)
            for line in (self.library / "incoming" / "manifest.jsonl").read_text(encoding="utf-8").splitlines()
            if line
        ]
        self.assertEqual(1, len(records))
        self.assertEqual("n64", records[0]["platform"])
        self.assertEqual("own_media", records[0]["source_type"])
        self.assertEqual(GRANTOR, records[0]["grantor"])
        self.assertEqual(artifact.sha256, records[0]["sha256"])
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())

    def test_engine_promote_refuses_unverified_cart(self):
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic N64 Game")[0])
        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)

        with self.assertRaises(sdrl.VerificationFailed) as caught:
            engine.promote(artifact)

        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse((self.library / "verified").exists())
        self.assertEqual([], self.inbox_lines())

    def test_engine_promote_accepts_verified_cart(self):
        dat = self.write_dat(dat_entry("Synthetic N64 Game.z64", canonical()))
        self.set_env(SDRL_N64_DAT=dat)
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic N64 Game")[0])
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

        promoted = engine.promote(artifact)

        self.assertEqual(self.library / "verified" / "n64" / "Synthetic N64 Game.z64", promoted)
        self.assertEqual(artifact.sha256, sdrl.sha256_file(promoted))
        self.assertEqual(canonical(), promoted.read_bytes())
        lines = self.inbox_lines()
        self.assertEqual(1, len(lines))
        self.assertEqual("n64", lines[0]["platform"])
        self.assertEqual("own_media", lines[0]["source_type"])
        self.assertEqual(GRANTOR, lines[0]["grantor"])
        self.assertEqual(sdrl.VERIFIED, lines[0]["verification"])
        self.assertEqual(str(promoted), lines[0]["path"])


class N64NetworkBoundaryTests(unittest.TestCase):
    def test_adapter_imports_no_download_or_network_module(self):
        tree = ast.parse((SCRIPTS / "sdrl_n64_cart.py").read_text(encoding="utf-8"))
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
