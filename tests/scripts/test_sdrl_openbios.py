#!/usr/bin/env python3
"""Adaptador OpenBIOS MIT — firma, tamaño, escritura atómica y procedencia.

Todo sintético: los 524288 bytes son ceros con la firma `OpenBIOS` en 0x78. No
hay red (el override `SDRL_OPENBIOS_LOCAL` apunta a un archivo del tempdir) y
nada se escribe en el home real.
"""

import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
SCRIPTS = REPO / "scripts"
REGISTRY = REPO / "config" / "arr-stack" / "sdrl" / "sources.json"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

import sdrl  # noqa: E402
import sdrl_openbios  # noqa: E402

SIGNATURE = b"OpenBIOS"
OFFSET = 0x78
SIZE = 524288


def synthetic_firmware(
    *,
    size=SIZE,
    signature=SIGNATURE,
    offset=OFFSET,
) -> bytes:
    """Firmware sintético: ceros con la firma donde el adaptador la espera."""
    payload = bytearray(size)
    if signature:
        payload[offset:offset + len(signature)] = signature
    return bytes(payload)


class OpenBiosAdapterTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-openbios-test-")
        self.tmp = Path(self._tmp.name)
        self.source = self.tmp / "openbios.bin"
        self.destination = self.tmp / "bios" / "openbios.bin"
        self.library = self.tmp / "roms"
        self.env = mock.patch.dict(
            os.environ,
            {"SDRL_OPENBIOS_LOCAL": str(self.source), "SDRL_ROMS_ROOT": str(self.library)},
        )
        self.env.start()

    def tearDown(self):
        self.env.stop()
        self._tmp.cleanup()

    def driver(self):
        return sdrl_openbios.OpenBiosDriver()

    def fetch(self):
        candidate = self.driver().resolve("")[0]
        return self.driver().fetch(candidate, self.destination)

    def engine(self):
        return sdrl.Engine(library=self.library, registry=REGISTRY)

    # -- resolución -------------------------------------------------------
    def test_resolve_returns_canonical_mit_candidate(self):
        candidates = self.driver().resolve("")
        self.assertEqual(1, len(candidates))
        candidate = candidates[0]
        self.assertEqual("openbios-mit", candidate.source_id)
        self.assertEqual("firmware", candidate.kind)
        self.assertEqual("psx", candidate.platform)
        self.assertEqual("author_license", candidate.source_type)
        self.assertEqual("PCSX-Redux contributors (MIT)", candidate.grantor)
        self.assertEqual(SIZE, candidate.payload["expected_size"])
        self.assertEqual(OFFSET, candidate.payload["signature_offset"])
        self.assertEqual("OpenBIOS", candidate.payload["signature"])
        self.assertEqual("MIT", candidate.payload["license"])

    def test_no_local_override_points_at_canonical_https_url(self):
        with mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop("SDRL_OPENBIOS_LOCAL", None)
            candidate = self.driver().resolve("")[0]
        self.assertIsNone(candidate.payload["local"])
        self.assertTrue(candidate.payload["url"].startswith("https://"), candidate.payload["url"])

    def test_default_destination_follows_home(self):
        fake_home = self.tmp / "home"
        with mock.patch.dict(os.environ, {"HOME": str(fake_home)}):
            destination = sdrl_openbios.default_destination()
        self.assertEqual(fake_home / ".config/duckstation/bios/openbios.bin", destination)
        self.assertFalse(fake_home.exists())

    # -- fetch verificado -------------------------------------------------
    def test_fetch_writes_verified_firmware_atomically(self):
        self.source.write_bytes(synthetic_firmware())
        artifact = self.fetch()

        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("firmware", artifact.kind)
        self.assertEqual(self.destination, artifact.path)
        self.assertEqual(SIZE, artifact.size)
        self.assertEqual(SIZE, self.destination.stat().st_size)
        self.assertEqual(sdrl.sha256_file(self.destination), artifact.sha256)
        leftovers = [p.name for p in self.destination.parent.iterdir() if p.name.endswith(".sdrl-tmp")]
        self.assertEqual([], leftovers)

    def test_provenance_json_written_next_to_firmware(self):
        self.source.write_bytes(synthetic_firmware())
        artifact = self.fetch()

        provenance_path = sdrl_openbios.provenance_path(self.destination)
        self.assertEqual(self.destination.parent / "openbios.bin.provenance.json", provenance_path)
        provenance = json.loads(provenance_path.read_text(encoding="utf-8"))
        self.assertEqual("openbios-mit", provenance["source_id"])
        self.assertEqual("author_license", provenance["source_type"])
        self.assertEqual("PCSX-Redux contributors (MIT)", provenance["grantor"])
        self.assertEqual("MIT", provenance["license"])
        self.assertEqual(SIZE, provenance["size"])
        self.assertEqual(artifact.sha256, provenance["sha256"])
        self.assertEqual(str(self.source), provenance["source"])
        self.assertEqual("OpenBIOS", provenance["signature"])
        self.assertEqual(OFFSET, provenance["signature_offset"])
        self.assertEqual(sdrl.VERIFIED, provenance["verification"])
        self.assertEqual(str(self.destination), provenance["destination"])
        self.assertRegex(provenance["fetched_at"], r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")

    # -- rechazos ---------------------------------------------------------
    def test_fetch_rejects_wrong_size(self):
        self.source.write_bytes(synthetic_firmware(size=SIZE - 8))
        with self.assertRaises(sdrl.VerificationFailed) as caught:
            self.fetch()
        self.assertEqual(9, caught.exception.exit_code)
        self.assertIn(str(SIZE), str(caught.exception))
        self.assertFalse(self.destination.exists())
        self.assertFalse(sdrl_openbios.provenance_path(self.destination).exists())
        self.assertFalse(self.destination.parent.exists())

    def test_fetch_rejects_missing_signature(self):
        self.source.write_bytes(synthetic_firmware(signature=None))
        with self.assertRaises(sdrl.VerificationFailed) as caught:
            self.fetch()
        self.assertEqual(9, caught.exception.exit_code)
        self.assertIn("OpenBIOS", str(caught.exception))
        self.assertFalse(self.destination.exists())

    def test_fetch_rejects_signature_at_wrong_offset(self):
        self.source.write_bytes(synthetic_firmware(offset=0))
        with self.assertRaises(sdrl.VerificationFailed):
            self.fetch()
        self.assertFalse(self.destination.exists())

    def test_failed_fetch_leaves_existing_destination_untouched(self):
        self.destination.parent.mkdir(parents=True)
        sentinel = b"previous-firmware-do-not-touch"
        self.destination.write_bytes(sentinel)
        self.source.write_bytes(synthetic_firmware(size=SIZE - 1))
        with self.assertRaises(sdrl.VerificationFailed):
            self.fetch()
        self.assertEqual(sentinel, self.destination.read_bytes())
        self.assertEqual([self.destination.name], [p.name for p in self.destination.parent.iterdir()])

    def test_fetch_refuses_missing_local_source(self):
        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.fetch()
        self.assertEqual(3, caught.exception.exit_code)
        self.assertFalse(self.destination.exists())

    # -- firmware nunca entra al corpus -----------------------------------
    def test_engine_firmware_never_touches_library_or_enrichment(self):
        self.source.write_bytes(synthetic_firmware())
        artifact = self.engine().firmware("openbios-mit", destination=self.destination)

        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual(self.destination, artifact.path)
        self.assertFalse(self.library.exists())
        with self.assertRaises(sdrl.NotPromotable) as caught:
            self.engine().promote(artifact)
        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse(self.library.exists())

    def test_engine_firmware_uses_registry_default_destination(self):
        self.source.write_bytes(synthetic_firmware())
        fake_home = self.tmp / "home"
        with mock.patch.dict(os.environ, {"HOME": str(fake_home)}):
            artifact = self.engine().firmware("openbios-mit")
        self.assertEqual(fake_home / ".config/duckstation/bios/openbios.bin", artifact.path)
        self.assertTrue(artifact.path.is_file())
        self.assertTrue(sdrl_openbios.provenance_path(artifact.path).is_file())

    def test_engine_refuses_firmware_destination_inside_library(self):
        self.source.write_bytes(synthetic_firmware())
        inside = self.library / "bios" / "openbios.bin"
        with self.assertRaises(sdrl.NotPromotable) as caught:
            self.engine().firmware("openbios-mit", destination=inside)
        self.assertEqual(9, caught.exception.exit_code)
        self.assertFalse(self.library.exists())

    def test_registry_loads_the_openbios_driver(self):
        driver = self.engine().driver("openbios-mit")
        self.assertIsInstance(driver, sdrl_openbios.OpenBiosDriver)
        self.assertEqual("firmware", driver.kind)


if __name__ == "__main__":
    unittest.main()
