#!/usr/bin/env python3
"""Contract tests for scripts/rom-acquire.py (T16 / S3).

The acquisition engine's manifest is the right-to-possess record consumed by
`verify-manifest` and by the publish side. Two behaviours were untested when
that contract was merged: a `convert` result never entered the manifest, and
`record_for` wrote whatever path form the caller supplied (a relative
`--library` therefore produced a cwd-relative relpath that died on restore).

These tests drive the public CLI only. The external `chdman` wrapper is
replaced by a fake converter that writes the CHD the real script writes, so the
suite needs neither optical media nor `chdman` and makes no network calls.
Legacy manifest lines (absolute and cwd-relative relpaths) are pinned too:
existing corpora must keep verifying after the writer changes shape.

STDLIB ONLY, no cluster, no network, no writes outside a fresh temp directory.

Usage: python3 -m unittest discover -s tests/scripts -v
"""
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
MODULE_PATH = ROOT / "scripts" / "rom-acquire.py"


def load_rom_acquire():
    spec = importlib.util.spec_from_file_location("rom_acquire_under_test", MODULE_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


rom_acquire = load_rom_acquire()


class RomAcquireTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="rom-acquire-test-")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.addCleanup(os.chdir, Path.cwd())

    def run_cli(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.object(sys, "argv", ["rom-acquire.py", *(str(a) for a in argv)]),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            rc = rom_acquire.main()
        return rc, out.getvalue(), err.getvalue()

    def add_source(self, library, source, platform="psx"):
        rc, out, err = self.run_cli(
            "add", "--file", source, "--platform", platform,
            "--source-type", "own_media", "--grantor", "disco propio",
            "--library", library,
        )
        self.assertEqual(rc, 0, f"add failed: {out}{err}")

    def manifest_rows(self, library):
        path = Path(library) / "manifest.jsonl"
        return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]

    def fake_converter(self, cmd):
        """Write the single CHD ps1-ingest.sh produces on success."""
        out_dir = Path(cmd[cmd.index("--out") + 1])
        source = Path(cmd[2])
        (out_dir / (source.stem + ".chd")).write_bytes(b"derived-chd-bytes")
        return 0

    def legacy_record(self, source, relpath):
        return {
            "ts": "2026-11-18T21:32:49Z",
            "platform": "psx",
            "file": source.name,
            "relpath": relpath,
            "size": source.stat().st_size,
            "sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
            "source_type": "own_media",
            "grantor": "disco propio",
            "ref": None,
            "origin_url": None,
        }

    def write_legacy_manifest(self, library, relpath):
        library = Path(library)
        (library / "psx").mkdir(parents=True, exist_ok=True)
        source = library / "psx" / "disc.cue"
        source.write_bytes(b"cue bytes")
        (library / "manifest.jsonl").write_text(
            json.dumps(self.legacy_record(source, relpath)) + "\n", encoding="utf-8"
        )

    def test_convert_records_derived_chd_with_source_provenance(self):
        library = self.root / "library"
        source = self.root / "disc.cue"
        source.write_text("cue", encoding="utf-8")
        self.add_source(library, source)
        admitted = library / "psx" / source.name

        with mock.patch.object(rom_acquire, "subprocess", SimpleNamespace(call=self.fake_converter)):
            rc, out, err = self.run_cli(
                "convert", "--file", admitted, "--platform", "psx", "--library", library
            )
        self.assertEqual(rc, 0, f"convert failed: {out}{err}")

        chd = library / "psx" / "disc.chd"
        self.assertTrue(chd.is_file())
        rows = self.manifest_rows(library)
        derived = [row for row in rows if row["file"] == "disc.chd"]
        self.assertEqual(len(derived), 1, f"derived CHD missing from manifest: {rows}")
        row = derived[0]
        self.assertEqual(row["platform"], "psx")
        self.assertEqual(row["size"], chd.stat().st_size)
        self.assertEqual(row["sha256"], hashlib.sha256(chd.read_bytes()).hexdigest())
        admitted_row = next(row for row in rows if row["file"] == source.name)
        self.assertEqual(row["source_type"], admitted_row["source_type"])
        self.assertEqual(row["grantor"], admitted_row["grantor"])

        rc, out, err = self.run_cli("verify-manifest", "--library", library)
        self.assertEqual(rc, 0, f"verify-manifest failed: {out}{err}")
        self.assertIn("2 entradas · 0 inconsistentes", out)

    def test_add_relpath_survives_library_restore(self):
        os.chdir(self.root)
        source = self.root / "disc.cue"
        source.write_text("cue", encoding="utf-8")
        self.add_source("library", source)

        rows = self.manifest_rows("library")
        self.assertEqual(rows[0]["relpath"], "psx/disc.cue")

        restored = self.root / "restored-library"
        shutil.copytree(self.root / "library", restored)
        elsewhere = self.root / "elsewhere"
        elsewhere.mkdir()
        os.chdir(elsewhere)
        rc, out, err = self.run_cli("verify-manifest", "--library", restored)
        self.assertEqual(rc, 0, f"verify-manifest failed after restore: {out}{err}")
        self.assertIn("1 entradas · 0 inconsistentes", out)

    def test_verify_manifest_accepts_legacy_absolute_relpath(self):
        library = self.root / "library"
        source = library / "psx" / "disc.cue"
        self.write_legacy_manifest(library, str(source))

        rc, out, err = self.run_cli("verify-manifest", "--library", library)
        self.assertEqual(rc, 0, f"legacy absolute relpath rejected: {out}{err}")
        self.assertIn("1 entradas · 0 inconsistentes", out)

    def test_verify_manifest_accepts_legacy_cwd_relative_relpath(self):
        os.chdir(self.root)
        library = self.root / "library"
        self.write_legacy_manifest(library, "library/psx/disc.cue")

        rc, out, err = self.run_cli("verify-manifest", "--library", "library")
        self.assertEqual(rc, 0, f"legacy cwd-relative relpath rejected: {out}{err}")
        self.assertIn("1 entradas · 0 inconsistentes", out)


if __name__ == "__main__":
    unittest.main()
