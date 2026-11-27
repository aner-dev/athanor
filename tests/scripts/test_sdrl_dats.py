#!/usr/bin/env python3
"""DAT XML sintético — carga, tamaño + CRC32 y MD5/SHA1 cuando el DAT los trae.

Todo sintético: los "discos" son bytes deterministas en un tempdir. Nada de red,
nada con copyright. Runner: `python3 -m unittest discover -s tests/scripts -v`
"""

import hashlib
import sys
import tempfile
import unittest
import zlib
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPTS = REPO / "scripts"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

import sdrl_dats  # noqa: E402

PAYLOAD = bytes(range(256)) * 4
OTHER_PAYLOAD = bytes(reversed(range(256))) * 4


def digests(payload: bytes) -> dict:
    return {
        "size": len(payload),
        "crc": f"{zlib.crc32(payload):08x}",
        "md5": hashlib.md5(payload).hexdigest(),
        "sha1": hashlib.sha1(payload).hexdigest(),
    }


def rom_spec(name, payload, *, md5=True, sha1=False) -> dict:
    values = digests(payload)
    spec = {"name": name, "size": values["size"], "crc": values["crc"]}
    if md5:
        spec["md5"] = values["md5"]
    if sha1:
        spec["sha1"] = values["sha1"]
    return spec


def dat_xml(roms, game="Synthetic Game (USA)") -> str:
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        "<datafile>",
        "  <header>",
        "    <name>synthetic</name>",
        "  </header>",
        f'  <game name="{game}">',
        f"    <description>{game}</description>",
    ]
    for rom in roms:
        attributes = " ".join(f'{key}="{value}"' for key, value in rom.items())
        lines.append(f"    <rom {attributes}/>")
    lines += ["  </game>", "</datafile>", ""]
    return "\n".join(lines)


class DatFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-dats-test-")
        self.tmp = Path(self._tmp.name)

    def tearDown(self):
        self._tmp.cleanup()

    def write_dat(self, roms, name="psx.dat", **kwargs) -> Path:
        path = self.tmp / name
        path.write_text(dat_xml(roms, **kwargs), encoding="utf-8")
        return path

    def write_payload(self, name, payload=PAYLOAD) -> Path:
        path = self.tmp / name
        path.write_bytes(payload)
        return path


class LoadDatTests(DatFixture):
    def test_load_dat_parses_game_and_rom_entries(self):
        dat = sdrl_dats.load_dat(self.write_dat([rom_spec("game.bin", PAYLOAD)]))

        self.assertEqual(1, len(dat.roms))
        rom = dat.roms[0]
        self.assertEqual("game.bin", rom.name)
        self.assertEqual(len(PAYLOAD), rom.size)
        self.assertEqual(f"{zlib.crc32(PAYLOAD):08x}", rom.crc)
        self.assertEqual(hashlib.md5(PAYLOAD).hexdigest(), rom.md5)
        self.assertIsNone(rom.sha1)
        self.assertEqual("Synthetic Game (USA)", rom.game)
        self.assertEqual(("size", "crc32", "md5"), rom.checked)

    def test_load_dat_reads_optional_md5_and_sha1(self):
        dat = sdrl_dats.load_dat(
            self.write_dat([rom_spec("game.bin", PAYLOAD, md5=False, sha1=True)])
        )
        rom = dat.roms[0]
        self.assertIsNone(rom.md5)
        self.assertEqual(hashlib.sha1(PAYLOAD).hexdigest(), rom.sha1)
        self.assertEqual(("size", "crc32", "sha1"), rom.checked)

    def test_load_dat_finds_entries_by_exact_file_name(self):
        dat = sdrl_dats.load_dat(self.write_dat([rom_spec("game.bin", PAYLOAD)]))
        self.assertEqual("game.bin", dat.find("game.bin").name)
        self.assertIsNone(dat.find("GAME.BIN"))

    def test_load_dat_raises_when_dat_is_missing(self):
        missing = self.tmp / "nope.dat"
        with self.assertRaises(sdrl_dats.DatUnavailable) as caught:
            sdrl_dats.load_dat(missing)
        self.assertIn(str(missing), str(caught.exception))

    def test_load_dat_raises_on_malformed_xml(self):
        path = self.tmp / "broken.dat"
        path.write_text("<datafile><game>", encoding="utf-8")
        with self.assertRaises(sdrl_dats.DatFormatError) as caught:
            sdrl_dats.load_dat(path)
        self.assertIn(str(path), str(caught.exception))

    def test_load_dat_raises_when_dat_declares_no_rom(self):
        path = self.tmp / "empty.dat"
        path.write_text(dat_xml([]), encoding="utf-8")
        with self.assertRaises(sdrl_dats.DatFormatError) as caught:
            sdrl_dats.load_dat(path)
        self.assertIn("<rom>", str(caught.exception))

    def test_load_dat_raises_when_rom_lacks_required_attributes(self):
        no_crc = self.tmp / "no-crc.dat"
        no_crc.write_text(dat_xml([{"name": "game.bin", "size": 1}]), encoding="utf-8")
        with self.assertRaises(sdrl_dats.DatFormatError) as caught:
            sdrl_dats.load_dat(no_crc)
        self.assertIn("crc", str(caught.exception))

        no_size = self.tmp / "no-size.dat"
        no_size.write_text(dat_xml([{"name": "game.bin", "crc": "00000000"}]), encoding="utf-8")
        with self.assertRaises(sdrl_dats.DatFormatError) as caught:
            sdrl_dats.load_dat(no_size)
        self.assertIn("size", str(caught.exception))

        bad_crc = self.tmp / "bad-crc.dat"
        bad_crc.write_text(
            dat_xml([{"name": "game.bin", "size": 1, "crc": "zzzz"}]), encoding="utf-8"
        )
        with self.assertRaises(sdrl_dats.DatFormatError) as caught:
            sdrl_dats.load_dat(bad_crc)
        self.assertIn("crc", str(caught.exception))


class VerifyFileTests(DatFixture):
    def test_verify_file_matches_size_crc_and_md5(self):
        dat = sdrl_dats.load_dat(self.write_dat([rom_spec("game.bin", PAYLOAD)]))
        result = sdrl_dats.verify_file(self.write_payload("game.bin"), dat)

        self.assertTrue(result.ok)
        self.assertTrue(result)
        self.assertIsNone(result.mismatch)
        self.assertEqual(("size", "crc32", "md5"), result.checked)
        self.assertEqual(len(PAYLOAD), result.size)
        self.assertEqual(f"{zlib.crc32(PAYLOAD):08x}", result.crc)
        self.assertEqual("game.bin", result.rom.name)

    def test_verify_file_checks_sha1_when_dat_declares_it(self):
        dat = sdrl_dats.load_dat(
            self.write_dat([rom_spec("game.bin", PAYLOAD, md5=False, sha1=True)])
        )
        result = sdrl_dats.verify_file(self.write_payload("game.bin"), dat)
        self.assertTrue(result.ok)
        self.assertEqual(("size", "crc32", "sha1"), result.checked)

    def test_verify_file_rejects_size_mismatch(self):
        dat = sdrl_dats.load_dat(self.write_dat([rom_spec("game.bin", PAYLOAD)]))
        result = sdrl_dats.verify_file(self.write_payload("game.bin", PAYLOAD + b"\x00"), dat)

        self.assertFalse(result.ok)
        self.assertIn("tamaño", result.mismatch)
        self.assertIn(str(len(PAYLOAD) + 1), result.mismatch)

    def test_verify_file_rejects_crc_mismatch(self):
        dat = sdrl_dats.load_dat(self.write_dat([rom_spec("game.bin", PAYLOAD)]))
        result = sdrl_dats.verify_file(self.write_payload("game.bin", OTHER_PAYLOAD), dat)

        self.assertFalse(result)
        self.assertIn("crc32", result.mismatch)

    def test_verify_file_rejects_md5_mismatch_when_crc_matches(self):
        spec = rom_spec("game.bin", PAYLOAD)
        spec["md5"] = "0" * 32
        dat = sdrl_dats.load_dat(self.write_dat([spec]))
        result = sdrl_dats.verify_file(self.write_payload("game.bin"), dat)

        self.assertFalse(result.ok)
        self.assertIn("md5", result.mismatch)
        self.assertNotIn("crc32", result.mismatch)

    def test_verify_file_rejects_sha1_mismatch_when_crc_matches(self):
        spec = rom_spec("game.bin", PAYLOAD, md5=False, sha1=True)
        spec["sha1"] = "0" * 40
        dat = sdrl_dats.load_dat(self.write_dat([spec]))
        result = sdrl_dats.verify_file(self.write_payload("game.bin"), dat)

        self.assertFalse(result.ok)
        self.assertIn("sha1", result.mismatch)

    def test_verify_file_without_dat_entry_is_unverified(self):
        dat = sdrl_dats.load_dat(self.write_dat([rom_spec("other.bin", PAYLOAD)]))
        result = sdrl_dats.verify_file(self.write_payload("game.bin"), dat)

        self.assertFalse(result)
        self.assertIsNone(result.rom)
        self.assertEqual((), result.checked)
        self.assertIn("no figura en el DAT", result.mismatch)


if __name__ == "__main__":
    unittest.main()
