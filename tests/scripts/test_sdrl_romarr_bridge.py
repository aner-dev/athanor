#!/usr/bin/env python3
"""ROMarr staging bridge — sintético, offline y sin bytes con copyright.

Los "ROMs" son bytes deterministas en un tempdir, el DAT se arma con esos mismos
bytes y ninguna prueba toca ~/roms, media/games ni la red. Runner:
`python3 -m unittest discover -s tests/scripts -v`
"""

import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
SCRIPTS = REPO / "scripts"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

import sdrl  # noqa: E402
import sdrl_romarr_bridge as bridge  # noqa: E402

PAYLOAD = b"synthetic rom bytes, not a game" * 16
OTHER_PAYLOAD = b"another synthetic fixture" * 16
FILE_NAME = "Synthetic Game (USA).bin"


def rom_spec(name, payload, *, md5=None):
    spec = {
        "name": name,
        "size": len(payload),
        "crc": f"{zlib.crc32(payload):08x}",
    }
    spec["md5"] = hashlib.md5(payload).hexdigest() if md5 is None else md5
    return spec


def dat_xml(*specs, game="Synthetic Game (USA)") -> str:
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        "<datafile>",
        f"  <game name=\"{game}\">",
        f"    <description>{game}</description>",
    ]
    for spec in specs:
        attrs = " ".join(f'{key}="{value}"' for key, value in spec.items())
        lines.append(f"    <rom {attrs}/>")
    lines += ["  </game>", "</datafile>", ""]
    return "\n".join(lines)


class RomarrFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="sdrl-romarr-test-")
        self.tmp = Path(self._tmp.name)
        self.staging = self.tmp / "rom-hub"
        self.staging.mkdir()
        self.dat = self.tmp / "synthetic.dat"
        self.library = self.tmp / "roms"
        self.registry = self.tmp / "sources.json"
        self.write_registry()
        self.write_dat(rom_spec(FILE_NAME, PAYLOAD))

    def tearDown(self):
        self._tmp.cleanup()

    # -- helpers ----------------------------------------------------------
    def write_dat(self, *specs):
        self.dat.write_text(dat_xml(*specs), encoding="utf-8")
        return self.dat

    def write_staged(self, name, payload=PAYLOAD):
        path = self.staging / name
        path.write_bytes(payload)
        return path

    def write_registry(self, *, enabled=True, source_type="author_license",
                       grantor="synthetic fixture author"):
        entry = {
            "id": bridge.SOURCE_ID,
            "enabled": enabled,
            "kind": "game",
            "platform": "psx",
            "title": "ROMarr staging",
            "source_type": source_type,
            "grantor": grantor,
            "driver": None,
            "driver_class": None,
        }
        if not enabled:
            entry["disabled_reason"] = "fixture apagada"
        self.registry.write_text(
            json.dumps({"version": 1, "sources": [entry]}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        return self.registry

    def driver(self):
        return bridge.RomarrStagingDriver(
            staging_dir=self.staging, dat_path=self.dat, platform="psx"
        )

    def run_cli(self, *extra, use_registry=True, library=None, staging=None, dat=None):
        cmd = [
            sys.executable,
            str(SCRIPTS / "sdrl_romarr_bridge.py"),
            "--staging-dir", str(staging or self.staging),
            "--dat", str(dat or self.dat),
            "--platform", "psx",
            "--library", str(self.library if library is None else library),
        ]
        if use_registry:
            cmd += ["--registry", str(self.registry)]
        cmd += list(extra)
        return subprocess.run(cmd, capture_output=True, text=True, check=False)

    def inbox(self):
        path = self.library / "enrichment" / "inbox.jsonl"
        if not path.is_file():
            return []
        return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]

    def manifest(self):
        path = self.library / "incoming" / "manifest.jsonl"
        if not path.is_file():
            return []
        return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]

    def assert_no_repo_media_games_write(self, name=FILE_NAME):
        games = REPO / "media" / "games"
        if games.exists():
            self.assertEqual([], list(games.rglob(name)))


class DriverTests(RomarrFixture):
    def test_driver_implements_the_sdrl_source_driver_contract(self):
        self.assertTrue(issubclass(bridge.RomarrStagingDriver, sdrl.SourceDriver))
        self.assertEqual(Path("/downloads/rom-hub"), bridge.DEFAULT_STAGING_DIR)

    def test_resolve_enumerates_staged_files_as_candidates_without_moving_bytes(self):
        first = self.write_staged(FILE_NAME)
        second = self.write_staged("Second.bin", OTHER_PAYLOAD)

        candidates = self.driver().resolve("")

        self.assertEqual(["Second.bin", FILE_NAME], [Path(c.payload["staged_path"]).name for c in candidates])
        for candidate, path in zip(candidates, (second, first)):
            self.assertEqual(bridge.SOURCE_ID, candidate.source_id)
            self.assertEqual(path.stem, candidate.title)
            self.assertEqual("psx", candidate.platform)
            self.assertEqual(sdrl.KIND_GAME, candidate.kind)
            self.assertEqual(str(path), candidate.payload["staged_path"])
            self.assertEqual(str(self.dat), candidate.payload["dat_path"])
            self.assertTrue(path.is_file())
        self.assertFalse(self.library.exists())

    def test_resolve_query_filters_staged_files_by_name(self):
        self.write_staged(FILE_NAME)
        self.write_staged("Second.bin", OTHER_PAYLOAD)

        candidates = self.driver().resolve("second")

        self.assertEqual(["Second.bin"], [Path(c.payload["staged_path"]).name for c in candidates])

    def test_fetch_hardlinks_staged_bytes_and_keeps_the_original(self):
        staged = self.write_staged(FILE_NAME)
        destination = self.tmp / "engine-stage"

        artifact = self.driver().fetch(self.driver().resolve("")[0], destination)

        self.assertEqual(destination / FILE_NAME, artifact.path)
        self.assertEqual(PAYLOAD, artifact.path.read_bytes())
        self.assertEqual(sdrl.VERIFIED, artifact.verification)
        self.assertEqual("hardlink", artifact.extra["link_mode"])
        self.assertEqual(staged.stat().st_ino, artifact.path.stat().st_ino)
        self.assertEqual(staged.stat().st_dev, artifact.path.stat().st_dev)
        self.assertEqual(sdrl.sha256_file(artifact.path), artifact.sha256)
        self.assertTrue(staged.is_file())

    def test_fetch_falls_back_to_copy_when_link_is_impossible(self):
        staged = self.write_staged(FILE_NAME)
        destination = self.tmp / "engine-stage"

        with mock.patch.object(bridge.os, "link", side_effect=OSError("cross-device link")):
            artifact = self.driver().fetch(self.driver().resolve("")[0], destination)

        self.assertEqual("copy", artifact.extra["link_mode"])
        self.assertEqual(PAYLOAD, artifact.path.read_bytes())
        self.assertNotEqual(staged.stat().st_ino, artifact.path.stat().st_ino)
        self.assertTrue(staged.is_file())
        self.assertEqual(sdrl.VERIFIED, artifact.verification)

    def test_fetch_honours_declared_md5_and_rejects_a_drifted_file(self):
        self.write_dat(rom_spec(FILE_NAME, PAYLOAD, md5="0" * 32))
        staged = self.write_staged(FILE_NAME)

        artifact = self.driver().fetch(self.driver().resolve("")[0], self.tmp / "engine-stage")

        self.assertEqual(sdrl.UNVERIFIED, artifact.verification)
        self.assertIn("md5", artifact.extra["mismatch"])
        self.assertTrue(staged.is_file())

    def test_fetch_rejects_a_staged_path_outside_the_configured_directory(self):
        outside = self.tmp / "outside.bin"
        outside.write_bytes(PAYLOAD)
        self.write_staged(FILE_NAME)
        candidate = self.driver().resolve("")[0]
        candidate.payload["staged_path"] = str(outside)
        destination = self.tmp / "engine-stage"

        with self.assertRaises(sdrl.SourceUnavailable) as caught:
            self.driver().fetch(candidate, destination)

        self.assertEqual(sdrl.EXIT_MISSING, caught.exception.exit_code)
        self.assertFalse(destination.exists())

    def test_fetch_refuses_a_destination_under_media_games(self):
        self.write_staged(FILE_NAME)
        forbidden = self.tmp / "media" / "games" / "psx"
        candidate = self.driver().resolve("")[0]

        with self.assertRaises(sdrl.NotPromotable):
            self.driver().fetch(candidate, forbidden)

        self.assertFalse(forbidden.exists())


class BridgeCliTests(RomarrFixture):
    def test_verified_file_promotes_to_verified_platform_and_writes_no_media_games(self):
        staged = self.write_staged(FILE_NAME)

        done = self.run_cli()

        self.assertEqual(sdrl.EXIT_OK, done.returncode, done.stderr)
        promoted = self.library / "verified" / "psx" / FILE_NAME
        self.assertTrue(promoted.is_file())
        self.assertEqual(PAYLOAD, promoted.read_bytes())
        self.assertEqual(staged.read_bytes(), promoted.read_bytes())
        self.assertTrue(staged.is_file())
        self.assert_no_repo_media_games_write()

    def test_unverified_file_is_rejected_without_any_promoted_artifact(self):
        staged = self.write_staged(FILE_NAME, OTHER_PAYLOAD)

        done = self.run_cli()

        self.assertEqual(sdrl.EXIT_UNVERIFIED, done.returncode)
        self.assertIn("RECHAZADO", done.stderr + done.stdout)
        self.assertFalse((self.library / "verified" / "psx" / FILE_NAME).exists())
        self.assertEqual([], self.inbox())
        # El engine admite en incoming/ (cuarentena) pero nada se promueve ni se encola.
        self.assertTrue((self.library / "incoming" / "psx" / FILE_NAME).is_file())
        self.assertEqual(sdrl.sha256_file(staged), self.manifest()[0]["sha256"])
        self.assertTrue(staged.is_file())

    def test_mixed_batch_promotes_only_the_dat_verified_file(self):
        good = self.write_staged(FILE_NAME)
        bad = self.write_staged("Drifted.bin", OTHER_PAYLOAD)
        self.write_dat(rom_spec(FILE_NAME, PAYLOAD), rom_spec("Drifted.bin", b"expected bytes"))

        done = self.run_cli()

        self.assertEqual(sdrl.EXIT_UNVERIFIED, done.returncode)
        self.assertTrue((self.library / "verified" / "psx" / good.name).is_file())
        self.assertFalse((self.library / "verified" / "psx" / bad.name).exists())
        self.assertEqual(1, len(self.inbox()))
        self.assertEqual(sdrl.sha256_file(good), self.inbox()[0]["sha256"])

    def test_staged_original_survives_ingest_unchanged(self):
        staged = self.write_staged(FILE_NAME)
        before = staged.stat()

        done = self.run_cli()

        self.assertEqual(sdrl.EXIT_OK, done.returncode, done.stderr)
        after = staged.stat()
        self.assertTrue(staged.is_file())
        self.assertEqual(before.st_ino, after.st_ino)
        self.assertEqual(before.st_mtime_ns, after.st_mtime_ns)
        self.assertEqual(PAYLOAD, staged.read_bytes())

    def test_provenance_is_recorded_by_the_engine_manifest_and_inbox(self):
        self.write_registry(source_type="author_license", grantor="synthetic fixture author")
        self.write_staged(FILE_NAME)

        done = self.run_cli()

        self.assertEqual(sdrl.EXIT_OK, done.returncode, done.stderr)
        records = self.manifest()
        self.assertEqual(1, len(records))
        self.assertEqual("author_license", records[0]["source_type"])
        self.assertEqual("synthetic fixture author", records[0]["grantor"])
        self.assertEqual(FILE_NAME, records[0]["file"])
        entries = self.inbox()
        self.assertEqual(1, len(entries))
        self.assertEqual("author_license", entries[0]["source_type"])
        self.assertEqual("synthetic fixture author", entries[0]["grantor"])
        self.assertEqual(sdrl.VERIFIED, entries[0]["verification"])
        self.assertEqual(str(self.library / "verified" / "psx" / FILE_NAME), entries[0]["path"])

    def test_without_registry_entry_the_engine_records_default_provenance(self):
        self.write_staged(FILE_NAME)

        done = self.run_cli(use_registry=False)

        self.assertEqual(sdrl.EXIT_OK, done.returncode, done.stderr)
        self.assertEqual(sdrl.DEFAULT_SOURCE_TYPE, self.manifest()[0]["source_type"])
        self.assertEqual("", self.manifest()[0]["grantor"])
        self.assertEqual(sdrl.DEFAULT_SOURCE_TYPE, self.inbox()[0]["source_type"])
        self.assertEqual("", self.inbox()[0]["grantor"])

    def test_library_under_media_games_is_refused_with_exit_two(self):
        self.write_staged(FILE_NAME)
        forbidden = self.tmp / "media" / "games" / "roms"

        done = self.run_cli(library=forbidden)

        self.assertEqual(sdrl.EXIT_USAGE, done.returncode)
        self.assertIn("media/games", done.stderr)
        self.assertFalse(forbidden.exists())
        self.assert_no_repo_media_games_write()

    def test_disabled_registry_entry_exits_seven_before_any_ingest(self):
        self.write_staged(FILE_NAME)
        self.write_registry(enabled=False)

        done = self.run_cli()

        self.assertEqual(sdrl.EXIT_SOURCE_DISABLED, done.returncode)
        self.assertFalse(self.library.exists())

    def test_missing_dat_exits_three_without_promoting(self):
        self.write_staged(FILE_NAME)

        done = self.run_cli(dat=self.tmp / "missing.dat")

        self.assertEqual(sdrl.EXIT_MISSING, done.returncode)
        self.assertFalse((self.library / "verified").exists())

    def test_empty_staging_dir_exits_three_without_promoting(self):
        done = self.run_cli()

        self.assertEqual(sdrl.EXIT_MISSING, done.returncode)
        self.assertFalse((self.library / "verified").exists())


if __name__ == "__main__":
    unittest.main()
