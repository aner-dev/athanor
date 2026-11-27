#!/usr/bin/env python3
"""Adaptador PS3 por volcado propio — sólo ISO ya descifrado, clave como artefacto separado.

Todo sintético y offline: los discos son bytes deterministas con la firma
ISO9660 `CD001` en `0x8000`, el DAT se arma con los CRC32/MD5 de esos mismos
bytes y nada sale del tempdir. Lo que se prueba es el límite del adaptador: no
descarga, no descifra, no lee bytes de clave y no adivina un ISO cifrado.

Runner: `python3 -m unittest discover -s tests/scripts -v`
"""

import ast
import builtins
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
import sdrl_ps3_disc  # noqa: E402

SOURCE_ID = "ps3-own-media"
GRANTOR = "disco PS3 propio del operador"
SECTOR = 2048
PVD_OFFSET = 0x8000
ISO9660_PVD = b"\x01CD001\x01"


def iso_image(token: bytes, sectors: int = 40) -> bytes:
    """ISO9660 sintético: relleno determinista + Primary Volume Descriptor real."""
    unit = token + b"-"
    size = SECTOR * sectors
    data = bytearray((unit * (size // len(unit) + 1))[:size])
    data[PVD_OFFSET : PVD_OFFSET + len(ISO9660_PVD)] = ISO9660_PVD
    return bytes(data)


def encrypted_image(token: bytes, sectors: int = 40) -> bytes:
    """Mismo tamaño que un ISO, sin `CD001`: la forma de un volcado cifrado/crudo."""
    unit = token + b"-"
    size = SECTOR * sectors
    return (unit * (size // len(unit) + 1))[:size]


DISC_ONE = iso_image(b"synthetic ps3 disc one")
DISC_TWO = iso_image(b"synthetic ps3 disc two")
DISC_THREE = iso_image(b"synthetic ps3 disc three")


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


def dat_xml(*entries, game="Synthetic PS3 Game (USA)") -> str:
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


class Ps3Fixture(unittest.TestCase):
    """Tempdir + entorno aislado: el home real y ~/roms nunca se tocan."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-ps3-test-")
        self.tmp = Path(self._tmp.name)
        self.library = self.tmp / "roms"
        self.destination = self.tmp / "staging"
        self.dumps = self.tmp / "dumps"
        self.driver = sdrl_ps3_disc.PS3DiscDriver()
        self._env = mock.patch.dict(os.environ, {"SDRL_ROMS_ROOT": str(self.library)})
        self._env.start()
        for name in ("SDRL_PS3_SOURCE_DIRS", "SDRL_PS3_DAT", "SDRL_PS3_KEY_IDS"):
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

    def write_dat(self, *entries, name="ps3.dat") -> Path:
        path = self.tmp / name
        path.write_text(dat_xml(*entries), encoding="utf-8")
        return path

    def candidate(self, title="Synthetic PS3 Game", **payload):
        return sdrl.Candidate(
            source_id=SOURCE_ID,
            title=title,
            platform="ps3",
            source_type="own_media",
            grantor=GRANTOR,
            payload=payload,
        )

    def names(self):
        return sorted(path.name for path in self.destination.iterdir())


class PS3ResolveTests(Ps3Fixture):
    def test_resolve_returns_own_media_ps3_candidate(self):
        first = self.tmp / "dumps-a"
        second = self.tmp / "dumps-b"
        self.set_env(SDRL_PS3_SOURCE_DIRS=f"{first}:{second}")

        candidates = self.driver.resolve("Synthetic PS3 Game")

        self.assertEqual(1, len(candidates))
        candidate = candidates[0]
        self.assertEqual(SOURCE_ID, candidate.source_id)
        self.assertEqual("Synthetic PS3 Game", candidate.title)
        self.assertEqual("ps3", candidate.platform)
        self.assertEqual("own_media", candidate.source_type)
        self.assertEqual(GRANTOR, candidate.grantor)
        self.assertEqual("game", candidate.kind)
        self.assertEqual([str(first), str(second)], candidate.payload["source_dirs"])
        self.assertIsNone(candidate.payload["dat_path"])
        self.assertEqual([], candidate.payload["key_ids"])

    def test_resolve_without_env_declares_no_source_dirs(self):
        candidate = self.driver.resolve("")[0]

        self.assertEqual("PS3 own media", candidate.title)
        self.assertEqual([], candidate.payload["source_dirs"])
        self.assertIsNone(candidate.payload["dat_path"])
        self.assertEqual([], candidate.payload["key_ids"])

    def test_resolve_reads_dat_path_from_env(self):
        dat = self.write_dat(dat_entry("game.iso", DISC_ONE))
        self.set_env(SDRL_PS3_DAT=dat)

        self.assertEqual(str(dat), self.driver.resolve("")[0].payload["dat_path"])

    def test_resolve_records_key_identifiers_from_env_as_names(self):
        self.set_env(SDRL_PS3_KEY_IDS="own-console-key-1:own-console-key-1:ps3-disc-key-b")

        key_ids = self.driver.resolve("")[0].payload["key_ids"]

        self.assertEqual(["own-console-key-1", "ps3-disc-key-b"], key_ids)
        for name in key_ids:
            self.assertIsInstance(name, str)
            self.assertLessEqual(len(name), 64)

    def test_resolve_refuses_key_material_shaped_identifier_without_echoing_it(self):
        key_material = "0f" * 128  # 32 bytes de clave en hex: jamás un identificador
        self.set_env(SDRL_PS3_KEY_IDS=key_material)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.resolve("")

        message = str(caught.exception)
        self.assertEqual(3, caught.exception.exit_code)
        self.assertIn("identificador de clave", message)
        self.assertIn("nunca bytes", message)
        self.assertNotIn(key_material, message)
        self.assertNotIn(key_material[:8], message)

    def test_registry_enables_ps3_own_media_and_scopes_uniqueness_by_platform(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        enabled_games = [
            entry
            for entry in registry["sources"]
            if entry.get("enabled") and entry.get("kind") == "game"
        ]

        by_platform = {}
        for entry in enabled_games:
            by_platform.setdefault(entry["platform"], []).append(entry["id"])
        # Un adaptador habilitado por plataforma: PS1, PS2, N64, GameCube y PS3.
        self.assertEqual(
            {
                "psx": ["ps1-own-media"],
                "ps2": ["ps2-own-media"],
                "n64": ["n64-own-cart"],
                "gc": ["gc-own-media"],
                "ps3": [SOURCE_ID],
            },
            by_platform,
        )

        entries = [entry for entry in enabled_games if entry["id"] == SOURCE_ID]
        self.assertEqual(1, len(entries))
        entry = entries[0]
        self.assertEqual("game", entry["kind"])
        self.assertEqual("ps3", entry["platform"])
        self.assertEqual("own_media", entry["source_type"])
        self.assertEqual(GRANTOR, entry["grantor"])
        self.assertEqual(sdrl_ps3_disc.SOURCE_TYPE, entry["source_type"])
        self.assertEqual(sdrl_ps3_disc.GRANTOR, entry["grantor"])
        self.assertEqual("sdrl_ps3_disc", entry["driver"])
        self.assertEqual("PS3DiscDriver", entry["driver_class"])
        self.assertIn("dat_path", entry["params"])

    def test_registry_leaves_no_disabled_ps3_placeholder(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        ids = [entry["id"] for entry in registry["sources"]]

        self.assertNotIn("ps3-game-bytes", ids)
        disabled = [
            entry
            for entry in registry["sources"]
            if entry.get("kind") == "game" and not entry.get("enabled")
        ]
        self.assertEqual(
            ["ps1-game-bytes", "ps2-game-bytes", "n64-game-bytes", "gc-game-bytes"],
            [entry["id"] for entry in disabled],
        )
        for entry in disabled:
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
                        {"id": SOURCE_ID, "params": {"dat_path": "~/dat/ps3.dat"}},
                        {"id": "other", "params": {"dat_path": "/nope.dat"}},
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.assertEqual(Path("~/dat/ps3.dat").expanduser(), sdrl_ps3_disc.registry_dat_path(registry))

    def test_registry_dat_path_is_none_without_registry_or_params(self):
        self.assertIsNone(sdrl_ps3_disc.registry_dat_path(self.tmp / "missing.json"))
        bare = self.tmp / "bare.json"
        bare.write_text(json.dumps({"version": 1, "sources": []}), encoding="utf-8")
        self.assertIsNone(sdrl_ps3_disc.registry_dat_path(bare))


class PS3FetchTests(Ps3Fixture):
    def test_fetch_accepts_decrypted_iso_and_verifies_against_dat(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry(source.name, DISC_ONE))
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(["Synthetic Game (Disc 1).iso"], self.names())
        self.assertEqual(self.destination / source.name, artifact.path)
        # Copia 1:1: el adaptador inspecciona la firma, no reescribe ni descifra bytes.
        self.assertEqual(DISC_ONE, artifact.path.read_bytes())
        self.assertEqual(sdrl.sha256_file(artifact.path), artifact.sha256)
        self.assertEqual(len(DISC_ONE), artifact.size)
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("ps3", artifact.platform)
        self.assertEqual("game", artifact.kind)
        self.assertEqual("own_media", artifact.source_type)
        self.assertEqual(GRANTOR, artifact.grantor)
        self.assertEqual(["Synthetic Game (Disc 1).iso"], artifact.extra["files"])
        self.assertIsNone(artifact.extra["m3u"])
        self.assertEqual([str(dat)], [artifact.extra["dat"]])
        self.assertIsNone(artifact.extra["dat_error"])
        self.assertEqual(["Synthetic Game (Disc 1).iso"], artifact.extra["verified_discs"])
        self.assertEqual([], artifact.extra["unverified_discs"])
        self.assertEqual("CD001 en 0x8000", artifact.extra["iso9660"])

    def test_fetch_rejects_iso_without_cd001_signature_explaining_key_separation(self):
        raw = encrypted_image(b"synthetic encrypted ps3 disc")
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", raw)
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        message = str(caught.exception)
        self.assertEqual(3, caught.exception.exit_code)
        self.assertIn("CD001", message)
        self.assertIn("0x8000", message)
        self.assertIn(str(source), message)
        # La clave es un artefacto separado: el adaptador no descifra ni hace circumvention.
        self.assertIn("artefacto separado", message)
        self.assertIn("no descifra", message)
        self.assertIn("circumvention", message)
        self.assertIn("SDRL_PS3_KEY_IDS", message)
        # Se rechaza antes de escribir: ni staging, ni copia, ni descifrado in-place.
        self.assertFalse(self.destination.exists())
        self.assertEqual(raw, source.read_bytes())

    def test_fetch_rejects_iso_truncated_before_the_volume_descriptor(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE[: SECTOR * 8])
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        message = str(caught.exception)
        self.assertIn(str(source), message)
        self.assertIn("fin de archivo", message)
        self.assertFalse(self.destination.exists())

    def test_fetch_without_dat_is_unverified(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_DAT=None)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIsNone(artifact.extra["dat"])
        self.assertIn("SDRL_PS3_DAT", artifact.extra["dat_error"])

    def test_fetch_dat_mismatch_is_unverified(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry(source.name, DISC_TWO))
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(str(dat), artifact.extra["dat"])
        self.assertEqual([], artifact.extra["verified_discs"])
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_iso_missing_from_dat_is_unverified(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        dat = self.write_dat(dat_entry("Unrelated Game (Disc 1).iso", DISC_ONE))
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_unreadable_dat_is_unverified(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_DAT=self.tmp / "no-such.dat")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIn("no existe el DAT", artifact.extra["dat_error"])

    def test_fetch_dat_with_md5_and_sha1_is_enforced(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        entry = dat_entry(source.name, DISC_ONE, sha1=True)
        entry["sha1"] = "0" * 40
        dat = self.write_dat(entry)
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual([source.name], artifact.extra["unverified_discs"])

    def test_fetch_multi_disc_writes_m3u_in_natural_disc_order(self):
        write_iso(self.dumps, "Synthetic Game (Disc 10)", DISC_TWO)
        write_iso(self.dumps, "Synthetic Game (Disc 2)", DISC_ONE)
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_THREE)
        dat = self.write_dat(
            dat_entry("Synthetic Game (Disc 1).iso", DISC_THREE),
            dat_entry("Synthetic Game (Disc 2).iso", DISC_ONE),
            dat_entry("Synthetic Game (Disc 10).iso", DISC_TWO),
        )
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_DAT=dat)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        expected_order = [
            "Synthetic Game (Disc 1).iso",
            "Synthetic Game (Disc 2).iso",
            "Synthetic Game (Disc 10).iso",
        ]
        self.assertEqual(sorted(expected_order + ["Synthetic PS3 Game.m3u"]), self.names())
        # El set completo queda declarado en extra['files'].
        self.assertEqual(expected_order + ["Synthetic PS3 Game.m3u"], artifact.extra["files"])
        self.assertEqual("Synthetic PS3 Game.m3u", artifact.extra["m3u"])
        self.assertEqual(self.destination / "Synthetic PS3 Game.m3u", artifact.path)
        self.assertEqual("\n".join(expected_order) + "\n", artifact.path.read_text(encoding="utf-8"))
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(expected_order, artifact.extra["verified_discs"])
        self.assertEqual([], artifact.extra["unverified_discs"])
        self.assertEqual(expected_order, [disc["name"] for disc in artifact.extra["discs"]])

    def test_fetch_preserves_declared_directory_order(self):
        second = self.tmp / "discs-set-2"
        first = self.tmp / "discs-set-1"
        write_iso(second, "Synthetic Game (Disc 2)", DISC_TWO)
        write_iso(first, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS3_SOURCE_DIRS=f"{second}:{first}")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(
            ["Synthetic Game (Disc 2).iso", "Synthetic Game (Disc 1).iso"],
            [disc["name"] for disc in artifact.extra["discs"]],
        )
        self.assertEqual(
            "Synthetic Game (Disc 2).iso\nSynthetic Game (Disc 1).iso\n",
            artifact.path.read_text(encoding="utf-8"),
        )

    def test_fetch_multi_disc_without_dat_is_unverified(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        write_iso(self.dumps, "Synthetic Game (Disc 2)", DISC_TWO)
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps)

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertEqual(3, len(artifact.extra["files"]))

    def test_fetch_records_key_ids_as_names_only_and_never_key_bytes(self):
        source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        # Artefacto de clave al lado del ISO (lo que un volcado propio deja): se ignora,
        # no se copia y no entra al registro del artefacto.
        key_file = self.dumps / "console-key.dkey"
        key_file.write_bytes(b"SECRET-KEY-MATERIAL-DO-NOT-COPY")
        sfb = self.dumps / "PS3_DISC.SFB"
        sfb.write_bytes(b"synthetic-sfb")
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps, SDRL_PS3_KEY_IDS="own-console-key-1")

        artifact = self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual(["own-console-key-1"], artifact.extra["key_ids"])
        self.assertEqual(["Synthetic Game (Disc 1).iso"], artifact.extra["files"])
        self.assertEqual(["Synthetic Game (Disc 1).iso"], self.names())
        record = json.dumps(artifact.extra, ensure_ascii=False)
        self.assertNotIn("SECRET-KEY-MATERIAL", record)
        self.assertEqual(b"SECRET-KEY-MATERIAL-DO-NOT-COPY", key_file.read_bytes())
        self.assertEqual(b"synthetic-sfb", sfb.read_bytes())
        self.assertEqual(DISC_ONE, (self.destination / source.name).read_bytes())

    def test_fetch_never_opens_the_key_artifact_next_to_the_iso(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        key_file = self.dumps / "console-key.dkey"
        key_file.write_bytes(b"SECRET-KEY-MATERIAL-DO-NOT-COPY")
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps)
        opened = []
        real_open = builtins.open

        def spy(file, *args, **kwargs):
            opened.append(str(file))
            return real_open(file, *args, **kwargs)

        with mock.patch("builtins.open", spy):
            self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertNotIn(str(key_file), opened)
        non_iso = [
            path
            for path in opened
            if not path.endswith(".iso") and not path.endswith(".iso.sdrl-tmp")
        ]
        self.assertEqual([], non_iso)

    def test_fetch_reads_key_ids_from_candidate_payload_over_env(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS3_KEY_IDS="env-key-name")
        candidate = self.candidate(
            title="Synthetic PS3 Game",
            source_dirs=[str(self.dumps)],
            key_ids=["payload-key-name"],
        )

        artifact = self.driver.fetch(candidate, self.destination)

        self.assertEqual(["payload-key-name"], artifact.extra["key_ids"])

    def test_fetch_refuses_key_material_shaped_identifier_without_storing_it(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        key_material = "a1" * 128
        candidate = self.candidate(
            title="Synthetic PS3 Game",
            source_dirs=[str(self.dumps)],
            key_ids=[key_material],
        )

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(candidate, self.destination)

        message = str(caught.exception)
        self.assertEqual(3, caught.exception.exit_code)
        self.assertIn("identificador de clave", message)
        self.assertNotIn(key_material, message)
        self.assertFalse(self.destination.exists())

    def test_fetch_rejects_raw_and_encrypted_container_formats_without_writing(self):
        for suffix in (".bin", ".cue", ".img", ".mdf", ".nrg", ".3k3y"):
            with self.subTest(suffix=suffix):
                raw_dir = self.tmp / f"raw{suffix.replace('.', '-')}"
                rejected = write_iso(raw_dir, "Synthetic Game", DISC_ONE, suffix=suffix)
                self.set_env(SDRL_PS3_SOURCE_DIRS=raw_dir)
                with self.assertRaises(sdrl.SourceUnavailable) as caught:
                    self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)
                message = str(caught.exception)
                self.assertEqual(3, caught.exception.exit_code)
                self.assertIn(str(rejected), message)
                self.assertIn("ISO9660", message)
                self.assertIn("artefacto separado", message)
                self.assertFalse(self.destination.exists())

    def test_fetch_refuses_directory_only_jb_dump_without_assembling_an_iso(self):
        (self.dumps / "PS3_GAME").mkdir(parents=True)
        (self.dumps / "PS3_GAME" / "PARAM.SFO").write_bytes(b"synthetic")
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps)

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        message = str(caught.exception)
        self.assertIn("no hay ningún .iso", message)
        self.assertIn("no descarga", message)
        self.assertFalse(self.destination.exists())

    def test_fetch_without_source_dirs_refuses(self):
        candidate = self.candidate(title="Synthetic PS3 Game")

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(candidate, self.destination)

        self.assertIn("SDRL_PS3_SOURCE_DIRS", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_rejects_missing_declared_directory(self):
        candidate = self.candidate(
            title="Synthetic PS3 Game", source_dirs=[str(self.tmp / "nope")]
        )

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver.fetch(candidate, self.destination)

        self.assertIn("nope", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_leaves_no_temporary_files(self):
        write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps)

        self.driver.fetch(self.driver.resolve("Synthetic PS3 Game")[0], self.destination)

        self.assertEqual([], [name for name in self.names() if name.endswith(".sdrl-tmp")])


class PS3EngineTests(Ps3Fixture):
    def setUp(self):
        super().setUp()
        self.source = write_iso(self.dumps, "Synthetic Game (Disc 1)", DISC_ONE)
        self.set_env(SDRL_PS3_SOURCE_DIRS=self.dumps)

    def engine(self):
        return sdrl.Engine(library=self.library, registry=REGISTRY)

    def inbox_lines(self):
        inbox = self.library / "enrichment" / "inbox.jsonl"
        if not inbox.is_file():
            return []
        return [json.loads(line) for line in inbox.read_text(encoding="utf-8").splitlines() if line]

    def test_engine_resolve_returns_registry_candidate(self):
        candidates = self.engine().resolve(SOURCE_ID, "Synthetic PS3 Game")

        self.assertEqual(1, len(candidates))
        self.assertEqual(SOURCE_ID, candidates[0].source_id)
        self.assertEqual("ps3", candidates[0].platform)
        self.assertEqual(GRANTOR, candidates[0].grantor)
        self.assertEqual([str(self.dumps)], candidates[0].payload["source_dirs"])

    def test_engine_acquire_stages_iso_into_incoming(self):
        dat = self.write_dat(dat_entry(self.source.name, DISC_ONE))
        self.set_env(SDRL_PS3_DAT=dat)
        engine = self.engine()
        candidate = engine.resolve(SOURCE_ID, "Synthetic PS3 Game")[0]

        artifact = engine.acquire(candidate)

        incoming = self.library / "incoming" / "ps3" / "Synthetic Game (Disc 1).iso"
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
        self.assertEqual("ps3", records[0]["platform"])
        self.assertEqual("own_media", records[0]["source_type"])
        self.assertEqual(GRANTOR, records[0]["grantor"])
        self.assertEqual(artifact.sha256, records[0]["sha256"])
        self.assertFalse((self.library / "verified").exists())
        self.assertFalse((self.library / "enrichment").exists())

    def test_engine_promote_refuses_unverified_iso(self):
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic PS3 Game")[0])
        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)

        with self.assertRaises(sdrl.VerificationFailed) as caught:
            engine.promote(artifact)

        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse((self.library / "verified").exists())
        self.assertEqual([], self.inbox_lines())

    def test_engine_promote_accepts_verified_iso(self):
        dat = self.write_dat(dat_entry(self.source.name, DISC_ONE))
        self.set_env(SDRL_PS3_DAT=dat)
        engine = self.engine()
        artifact = engine.acquire(engine.resolve(SOURCE_ID, "Synthetic PS3 Game")[0])
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

        promoted = engine.promote(artifact)

        self.assertEqual(self.library / "verified" / "ps3" / self.source.name, promoted)
        self.assertEqual(artifact.sha256, sdrl.sha256_file(promoted))
        lines = self.inbox_lines()
        self.assertEqual(1, len(lines))
        self.assertEqual(sdrl.VERIFIED, lines[0]["verification"])
        self.assertEqual("own_media", lines[0]["source_type"])
        self.assertEqual(GRANTOR, lines[0]["grantor"])
        self.assertEqual(str(promoted), lines[0]["path"])


class PS3BoundaryTests(unittest.TestCase):
    def test_adapter_imports_no_download_network_or_crypto_module(self):
        tree = ast.parse((SCRIPTS / "sdrl_ps3_disc.py").read_text(encoding="utf-8"))
        imported = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imported.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom):
                imported.add((node.module or "").split(".")[0])
        forbidden = {
            "urllib",
            "requests",
            "socket",
            "http",
            "ftplib",
            "paramiko",
            "telnetlib",
            "ssl",
            "Crypto",
            "cryptography",
            "Cryptodome",
            "subprocess",
        }
        self.assertEqual(set(), imported & forbidden)

    def test_adapter_implements_no_decryption_or_external_tooling(self):
        source = (SCRIPTS / "sdrl_ps3_disc.py").read_text(encoding="utf-8")
        tree = ast.parse(source)

        names = [
            node.name for node in ast.walk(tree) if isinstance(node, (ast.FunctionDef, ast.ClassDef))
        ]
        decrypting = [
            name
            for name in names
            if any(word in name.lower() for word in ("decrypt", "descifr", "crack", "circumvent"))
        ]
        self.assertEqual([], decrypting)
        self.assertEqual([], [name for name in dir(sdrl_ps3_disc) if "decrypt" in name.lower()])

        # Sin procesos externos ni shell: nada que invoque una herramienta de descifrado.
        attributes = {
            node.attr for node in ast.walk(tree) if isinstance(node, ast.Attribute)
        }
        self.assertEqual(
            set(), attributes & {"system", "popen", "spawn", "execv", "run", "call", "check_output"}
        )
        for banned in ("subprocess", "ctypes", "os.system", "Popen"):
            self.assertNotIn(banned, source)


if __name__ == "__main__":
    unittest.main()
