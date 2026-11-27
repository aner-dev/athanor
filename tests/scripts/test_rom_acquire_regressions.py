#!/usr/bin/env python3
"""Fail-closed provenance regression for scripts/rom-acquire.py (T1 / S3).

`convert` used to append a derived `.chd` row even when the source bytes had no
admission record, producing a hash-valid manifest line nobody could name a
grantor for. The publish/verify consumer treats that line as evidence, so an
orphan row is worse than no row at all.

These tests drive the public CLI. The external `chdman` wrapper is replaced by
a fake converter: no optical media, no `chdman`, no network. All state lives in
a fresh temp directory. Legacy manifest shapes are pinned so the writer fix
cannot break existing corpora.

STDLIB ONLY. Usage: python3 -m unittest discover -s tests/scripts -v
"""
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
MODULE_PATH = ROOT / "scripts" / "rom-acquire.py"


def load_rom_acquire():
    spec = importlib.util.spec_from_file_location("rom_acquire_regression_under_test", MODULE_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


rom_acquire = load_rom_acquire()


class ConvertProvenanceRegressionTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="rom-acquire-regression-")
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

    def add_source(self, library, source):
        rc, out, err = self.run_cli(
            "add", "--file", source, "--platform", "psx",
            "--source-type", "own_media", "--grantor", "disco propio",
            "--library", library,
        )
        self.assertEqual(rc, 0, f"add failed: {out}{err}")

    def manifest(self, library):
        return Path(library) / "manifest.jsonl"

    def converter(self, rc=0):
        def fake(cmd):
            out_dir = Path(cmd[cmd.index("--out") + 1])
            source = Path(cmd[2])
            (out_dir / (source.stem + ".chd")).write_bytes(b"derived-chd-bytes")
            return rc
        return fake

    def legacy_row(self, source, relpath):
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

    def test_unadmitted_convert_fails_closed_without_touching_manifest(self):
        library = self.root / "library"
        admitted = self.root / "admitted.cue"
        admitted.write_text("admitted", encoding="utf-8")
        self.add_source(library, admitted)
        unadmitted = self.root / "unadmitted.cue"
        unadmitted.write_text("unadmitted", encoding="utf-8")
        manifest = self.manifest(library)
        before = manifest.read_bytes()
        calls = []

        def fake(cmd):
            calls.append(cmd)
            out_dir = Path(cmd[cmd.index("--out") + 1])
            source = Path(cmd[2])
            (out_dir / (source.stem + ".chd")).write_bytes(b"orphan-chd")
            return 0

        with mock.patch.object(rom_acquire, "subprocess", SimpleNamespace(call=fake)):
            rc, out, err = self.run_cli(
                "convert", "--file", unadmitted, "--platform", "psx", "--library", library
            )

        self.assertNotEqual(rc, 0, "unadmitted convert must fail closed")
        self.assertEqual(calls, [], "unadmitted convert must not run the converter")
        self.assertEqual(manifest.read_bytes(), before, "manifest changed for an unadmitted source")
        self.assertIn("RECHAZADO", out + err)
        self.assertFalse((library / "psx" / "unadmitted.chd").exists())

    def test_admitted_convert_records_derived_chd_with_inherited_provenance(self):
        library = self.root / "library"
        source = self.root / "disc.cue"
        source.write_text("cue", encoding="utf-8")
        self.add_source(library, source)
        admitted = library / "psx" / source.name

        with mock.patch.object(rom_acquire, "subprocess", SimpleNamespace(call=self.converter())):
            rc, out, err = self.run_cli(
                "convert", "--file", admitted, "--platform", "psx", "--library", library
            )
        self.assertEqual(rc, 0, f"convert failed: {out}{err}")

        chd = library / "psx" / "disc.chd"
        rows = [json.loads(line) for line in self.manifest(library).read_text(encoding="utf-8").splitlines()]
        derived = next(row for row in rows if row["file"] == "disc.chd")
        self.assertEqual(derived["relpath"], "psx/disc.chd")
        self.assertEqual(derived["sha256"], hashlib.sha256(chd.read_bytes()).hexdigest())
        self.assertEqual(derived["source_type"], "own_media")
        self.assertEqual(derived["grantor"], "disco propio")

    def test_failed_child_conversion_writes_no_manifest_row(self):
        library = self.root / "library"
        source = self.root / "disc.cue"
        source.write_text("cue", encoding="utf-8")
        self.add_source(library, source)
        admitted = library / "psx" / source.name
        before = self.manifest(library).read_bytes()

        with mock.patch.object(rom_acquire, "subprocess", SimpleNamespace(call=self.converter(rc=5))):
            rc, out, err = self.run_cli(
                "convert", "--file", admitted, "--platform", "psx", "--library", library
            )
        self.assertEqual(rc, 5, f"child exit code was not propagated: {out}{err}")
        self.assertEqual(self.manifest(library).read_bytes(), before)

    def test_legacy_absolute_and_cwd_relative_relpaths_still_verify(self):
        os.chdir(self.root)
        library = self.root / "library"
        (library / "psx").mkdir(parents=True)
        absolute = library / "psx" / "abs.cue"
        absolute.write_bytes(b"abs bytes")
        cwd_relative = library / "psx" / "cwd.cue"
        cwd_relative.write_bytes(b"cwd bytes")
        (library / "manifest.jsonl").write_text(
            "\n".join(json.dumps(row) for row in (
                self.legacy_row(absolute, str(absolute)),
                self.legacy_row(cwd_relative, "library/psx/cwd.cue"),
            )) + "\n",
            encoding="utf-8",
        )

        rc, out, err = self.run_cli("verify-manifest", "--library", "library")
        self.assertEqual(rc, 0, f"legacy relpaths rejected: {out}{err}")
        self.assertIn("2 entradas · 0 inconsistentes", out)


if __name__ == "__main__":
    unittest.main()
