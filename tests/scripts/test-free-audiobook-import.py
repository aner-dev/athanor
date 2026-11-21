#!/usr/bin/env python3
"""Offline CLI tests for the free-audiobook audio-byte import writer.

Every fixture is written inline into a fresh system temp directory. No network,
credential, cluster, committed media or source-byte mutation is involved.
"""

import contextlib
import importlib.util
import io
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "free-audiobook-import.py"

TRACKS = {
    "02 - Closing.mp3": b"mp3-two-closed-bytes",
    "01 - Opening.mp3": b"mp3-one-opening-bytes",
}
SIDECAR = ".free-audiobook-import.json"


def compact(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":")) + "\n"


class ImportWriterTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="free-audiobook-import-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.source = self.root / "source"
        self.dest_root = self.root / "dest-root"
        self.source.mkdir()
        self.dest_root.mkdir()
        for name, payload in reversed(list(TRACKS.items())):
            (self.source / name).write_bytes(payload)
        self.record = self.make_record()
        self.record_path = self.root / "record.json"
        self.write_record()

    def make_record(self, **overrides):
        record = {
            "source": "archive.org",
            "source_id": "legendsjewsvol4_1705_librivox",
            "title": "The Legends of the Jews, Volume 4",
            "author": "Louis Ginzberg",
            "narrators": ["Jim Locke", "Mark Chulsky"],
            "language": "eng",
            "license_url": "http://creativecommons.org/publicdomain/mark/1.0/",
            "runtime_seconds": 47783,
            "audio_bytes": sum(len(data) for data in TRACKS.values()),
            "audio_file_count": len(TRACKS),
            "torrent_name": "legendsjewsvol4_1705_librivox_archive.torrent",
            "torrent_btih": "26e88899541a26f868b03cdc9e53f2e658559c30",
            "captured_at": "2026-11-20T12:34:56Z",
            "source_sha256": "a" * 64,
        }
        record.update(overrides)
        return record

    def write_record(self, record=None):
        payload = self.record if record is None else record
        self.record_path.write_text(compact(payload), encoding="utf-8")

    @property
    def destination(self):
        name = "The Legends of the Jews- Volume 4 - Louis Ginzberg"
        return self.dest_root / name

    def run_cli(self, *, source=None, dest_root=None, record_path=None, extra=()):
        return subprocess.run(
            [
                sys.executable, str(SCRIPT),
                "--record", str(self.record_path if record_path is None else record_path),
                "--source", str(self.source if source is None else source),
                "--dest-root", str(self.dest_root if dest_root is None else dest_root),
                *map(str, extra),
            ],
            capture_output=True, text=True, cwd=str(REPO), check=False,
        )

    def assert_failed_closed(self, result, token):
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertNotEqual(result.stderr, "")
        self.assertIn(token, result.stderr)

    def assert_source_intact(self):
        for name, payload in TRACKS.items():
            self.assertEqual((self.source / name).read_bytes(), payload)

    def test_success_links_bytes_and_writes_sidecar(self):
        result = self.run_cli()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, compact({
            "destination": str(self.destination),
            "linked_count": len(TRACKS),
            "linked_bytes": sum(len(data) for data in TRACKS.values()),
        }))
        for name in TRACKS:
            src = self.source / name
            dst = self.destination / name
            self.assertTrue(dst.is_file())
            self.assertEqual(os.lstat(src).st_ino, os.lstat(dst).st_ino)
            self.assertEqual(os.lstat(src).st_dev, os.lstat(dst).st_dev)
            self.assertEqual(dst.read_bytes(), src.read_bytes())
        self.assert_source_intact()
        sidecar = self.destination / SIDECAR
        self.assertEqual(
            sidecar.read_text(encoding="utf-8"),
            compact({**self.record, "imported_by": "free-audiobook-import"}),
        )
        payload = json.loads(sidecar.read_text(encoding="utf-8"))
        self.assertEqual(payload["imported_by"], "free-audiobook-import")
        for forbidden in ("p3", "p4", "imported_at"):
            self.assertNotIn(forbidden, payload)
        self.assertEqual(
            sorted(path.name for path in self.destination.iterdir()),
            sorted([*TRACKS, SIDECAR]),
        )

    def test_destination_collision_fails_closed(self):
        self.destination.mkdir()
        sentinel = self.destination / "keep-me.txt"
        sentinel.write_text("pre-existing", encoding="utf-8")
        result = self.run_cli()
        self.assert_failed_closed(result, "already exists")
        self.assertEqual(sentinel.read_text(encoding="utf-8"), "pre-existing")
        self.assert_source_intact()

    def test_broken_symlink_collision_fails_closed(self):
        self.destination.symlink_to(self.root / "nowhere")
        result = self.run_cli()
        self.assert_failed_closed(result, "already exists")
        self.assertTrue(os.path.lexists(self.destination))

    def test_missing_source_fails_closed(self):
        result = self.run_cli(source=self.root / "absent-source")
        self.assert_failed_closed(result, "source")
        self.assertFalse(os.path.lexists(self.destination))
        self.assert_source_intact()

    def test_source_file_instead_of_directory_fails_closed(self):
        not_a_dir = self.root / "not-a-directory"
        not_a_dir.write_bytes(b"x")
        result = self.run_cli(source=not_a_dir)
        self.assert_failed_closed(result, "directory")
        self.assertFalse(os.path.lexists(self.destination))

    def test_custom_suffix_imports_m4b_without_rewriting_bytes(self):
        payload = b"m4b-audiobook-bytes"
        book = self.source / "BOOK.M4B"
        book.write_bytes(payload)
        self.write_record(self.make_record(audio_file_count=1, audio_bytes=len(payload)))
        result = self.run_cli(extra=("--suffix", ".m4b"))
        self.assertEqual(result.returncode, 0, result.stderr)
        dst = self.destination / "BOOK.M4B"
        self.assertTrue(dst.is_file())
        self.assertEqual(os.lstat(book).st_ino, os.lstat(dst).st_ino)
        self.assertEqual(dst.read_bytes(), payload)
        self.assertEqual(
            sorted(p.name for p in self.destination.iterdir()),
            sorted(["BOOK.M4B", ".free-audiobook-import.json"]),
        )
        self.assert_source_intact()

    def test_zero_mp3_files_fails_closed(self):
        (self.source / "01 - Opening.mp3").unlink()
        (self.source / "02 - Closing.mp3").unlink()
        (self.source / "notes.txt").write_bytes(b"not audio")
        result = self.run_cli()
        self.assert_failed_closed(result, ".mp3")
        self.assertFalse(os.path.lexists(self.destination))

    def test_non_regular_mp3_is_not_counted(self):
        (self.source / "03 - Link.mp3").symlink_to(self.source / "01 - Opening.mp3")
        self.write_record(self.make_record(
            audio_file_count=3,
            audio_bytes=sum(len(d) for d in TRACKS.values()) + len(TRACKS["01 - Opening.mp3"]),
        ))
        result = self.run_cli()
        self.assert_failed_closed(result, "audio_file_count")
        self.assertFalse(os.path.lexists(self.destination))
        (self.source / "03 - Link.mp3").unlink()

    def test_audio_file_count_mismatch_fails_closed(self):
        self.write_record(self.make_record(audio_file_count=3))
        result = self.run_cli()
        self.assert_failed_closed(result, "audio_file_count")
        self.assertFalse(os.path.lexists(self.destination))
        self.assert_source_intact()

    def test_audio_bytes_mismatch_fails_closed(self):
        self.write_record(self.make_record(audio_bytes=sum(len(d) for d in TRACKS.values()) + 1))
        result = self.run_cli()
        self.assert_failed_closed(result, "audio_bytes")
        self.assertFalse(os.path.lexists(self.destination))
        self.assert_source_intact()

    def test_invalid_record_fails_closed(self):
        self.record_path.write_text("{not json\n", encoding="utf-8")
        result = self.run_cli()
        self.assert_failed_closed(result, "record")
        self.assertFalse(os.path.lexists(self.destination))

    def test_link_failure_rolls_back_only_this_run(self):
        spec = importlib.util.spec_from_file_location("free_audiobook_import_under_test", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        real_link = os.link
        calls = []

        def fail_second_link(src, dst, *args, **kwargs):
            calls.append(dst)
            if len(calls) == 2:
                raise OSError("injected link failure")
            return real_link(src, dst, *args, **kwargs)

        stdout, stderr = io.StringIO(), io.StringIO()
        with mock.patch.object(module.os, "link", side_effect=fail_second_link):
            with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
                rc = module.main([
                    "--record", str(self.record_path),
                    "--source", str(self.source),
                    "--dest-root", str(self.dest_root),
                ])
        self.assertEqual(rc, 1)
        self.assertEqual(stdout.getvalue(), "")
        self.assertIn("link", stderr.getvalue())
        self.assertFalse(os.path.lexists(self.destination))
        self.assertEqual(list(self.dest_root.iterdir()), [])
        self.assert_source_intact()

    def test_source_regular_files_stay_regular(self):
        result = self.run_cli()
        self.assertEqual(result.returncode, 0, result.stderr)
        for name in TRACKS:
            mode = os.lstat(self.source / name).st_mode
            self.assertTrue(stat.S_ISREG(mode))

    def test_missing_provenance_fails_closed(self):
        for field in ("captured_at", "source_sha256"):
            with self.subTest(field=field):
                record = self.make_record()
                del record[field]
                self.write_record(record)
                result = self.run_cli()
                self.assert_failed_closed(result, field)
                self.assertFalse(os.path.lexists(self.destination))
                self.assert_source_intact()

    def test_invalid_provenance_fails_closed(self):
        cases = (
            ("captured_at", "2026-11-20 12:34:56"),
            ("captured_at", "2026-11-20T12:34:56+00:00"),
            ("captured_at", "2026-13-45T25:61:61Z"),
            ("source_sha256", "not-a-sha256"),
            ("source_sha256", "A" * 64),
        )
        for field, value in cases:
            with self.subTest(field=field, value=value):
                self.write_record(self.make_record(**{field: value}))
                result = self.run_cli()
                self.assert_failed_closed(result, field)
                self.assertFalse(os.path.lexists(self.destination))
                self.assert_source_intact()

    def test_missing_required_args_fails_closed_with_exit_one(self):
        result = subprocess.run([sys.executable, str(SCRIPT)], capture_output=True,
                                text=True, cwd=str(REPO), check=False)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertIn("required", result.stderr)

    def test_sidecar_conflict_does_not_unlink_foreign_bytes(self):
        spec = importlib.util.spec_from_file_location("free_audiobook_sidecar_conflict", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        real_open = open
        foreign = self.destination / SIDECAR

        def fake_open(path, mode="r", *args, **kwargs):
            if str(path).endswith(SIDECAR) and "x" in mode:
                self.destination.mkdir(exist_ok=True)
                foreign.write_text("foreign-owner", encoding="utf-8")
                raise FileExistsError("foreign sidecar")
            return real_open(path, mode, *args, **kwargs)

        stdout, stderr = io.StringIO(), io.StringIO()
        with mock.patch("builtins.open", side_effect=fake_open):
            with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
                rc = module.main([
                    "--record", str(self.record_path),
                    "--source", str(self.source),
                    "--dest-root", str(self.dest_root),
                ])
        self.assertEqual(rc, 1)
        self.assertEqual(stdout.getvalue(), "")
        self.assertIn("sidecar", stderr.getvalue())
        self.assertEqual(foreign.read_text(encoding="utf-8"), "foreign-owner")
        self.assert_source_intact()


if __name__ == "__main__":
    unittest.main()
