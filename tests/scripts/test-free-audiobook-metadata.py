#!/usr/bin/env python3
"""Offline CLI tests for the free-audiobook Internet Archive metadata ingester.

The item JSON is built inline in memory and written to a fresh system temp
directory. No network, credential, cluster or committed fixture is involved.
"""

import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "free-audiobook-metadata.py"

BTIH = "26e88899541a26f868b03cdc9e53f2e658559c30"
TORRENT_NAME = "legendsjewsvol4_1705_librivox_archive.torrent"

CAPTURED_AT = "2026-11-20T12:34:56Z"

# The whole stdout contract, byte for byte (compact, sorted keys, one newline).
EXPECTED_STDOUT_TEMPLATE = (
    '{"audio_bytes":764651571,"audio_file_count":25,"author":"Louis Ginzberg",'
    f'"captured_at":"{CAPTURED_AT}",'
    '"language":"eng","license_url":"http://creativecommons.org/publicdomain/mark/1.0/",'
    '"narrators":["Jim Locke","Mark Chulsky","Scarlett Martin"],'
    '"runtime_seconds":47783,"source":"archive.org",'
    '"source_id":"legendsjewsvol4_1705_librivox",'
    '"source_sha256":"{source_sha256}",'
    '"title":"The Legends of the Jews, Volume 4",'
    f'"torrent_btih":"{BTIH}","torrent_name":"{TORRENT_NAME}"}}\n'
)


def inline_item():
    """Minimal synthetic IA item with the T2 fixture's asserted totals."""
    sizes = [30586062] * 24 + [30586083]
    assert sum(sizes) == 764651571
    files = [
        {"name": f"part-{index:02d}.mp3", "format": "128Kbps MP3", "size": size}
        for index, size in enumerate(sizes, 1)
    ]
    files.extend([
        {"name": "duplicate-vbr.mp3", "format": "VBR MP3", "size": 999999999},
        {"name": TORRENT_NAME, "format": "Archive BitTorrent", "btih": BTIH},
    ])
    return {
        "metadata": {
            "identifier": "legendsjewsvol4_1705_librivox",
            "title": "The Legends of the Jews, Volume 4",
            "creator": "Louis Ginzberg",
            "language": "eng",
            "licenseurl": "http://creativecommons.org/publicdomain/mark/1.0/",
            "runtime": "13:16:23",
            "description": "Read in English by Jim Locke, Mark Chulsky and Scarlett Martin.",
        },
        "files": files,
    }


class MetadataIngesterTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="free-audiobook-metadata-")
        self.addCleanup(self.tmp.cleanup)
        self.input_path = Path(self.tmp.name) / "item.json"

    def run_cli(self, item=None, *, from_stdin=False, captured_at=CAPTURED_AT):
        """Run the public CLI once; assert it never modifies the input file."""
        payload = inline_item() if item is None else item
        original = json.dumps(payload, indent=2, ensure_ascii=False).encode("utf-8")
        self.last_input_bytes = original
        self.input_path.write_bytes(original)
        argv = [sys.executable, str(SCRIPT)]
        if captured_at is not None:
            argv += ["--captured-at", captured_at]
        stdin_text = None
        if from_stdin:
            stdin_text = original.decode("utf-8")
        else:
            argv += ["--input", str(self.input_path)]
        result = subprocess.run(argv, input=stdin_text, capture_output=True, text=True,
                                cwd=str(REPO), check=False)
        self.assertEqual(self.input_path.read_bytes(), original, "input file was modified")
        return result

    def expected_stdout(self):
        digest = hashlib.sha256(self.last_input_bytes).hexdigest()
        return EXPECTED_STDOUT_TEMPLATE.replace("{source_sha256}", digest)

    def assert_failed_closed(self, result, token):
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertNotEqual(result.stderr, "")
        self.assertIn(token, result.stderr)

    def test_success_from_file_prints_exact_json_and_no_stderr(self):
        result = self.run_cli()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, self.expected_stdout())
        self.assertEqual(result.stderr, "")

    def test_success_from_stdin_prints_the_same_record(self):
        result = self.run_cli(from_stdin=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, self.expected_stdout())
        self.assertEqual(result.stderr, "")

    def test_provenance_fields_use_exact_input_bytes_and_fixed_captured_at(self):
        result = self.run_cli()
        self.assertEqual(result.returncode, 0, result.stderr)
        record = json.loads(result.stdout)
        self.assertEqual(record["captured_at"], CAPTURED_AT)
        self.assertEqual(
            record["source_sha256"], hashlib.sha256(self.last_input_bytes).hexdigest()
        )
        self.assertEqual(result.stdout, self.expected_stdout())

    def test_default_captured_at_is_utc_iso8601_with_z(self):
        result = self.run_cli(captured_at=None)
        self.assertEqual(result.returncode, 0, result.stderr)
        captured_at = json.loads(result.stdout)["captured_at"]
        self.assertRegex(captured_at, r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")

    def test_oxford_comma_narrators_are_split_cleanly(self):
        item = inline_item()
        item["metadata"]["description"] = "Read in English by Ada White, and Bob Black."
        result = self.run_cli(item)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["narrators"], ["Ada White", "Bob Black"])

    def test_narrator_initials_are_not_truncated(self):
        item = inline_item()
        item["metadata"]["description"] = "Read in English by A. White, and Bob Black."
        result = self.run_cli(item)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["narrators"], ["A. White", "Bob Black"])

    def test_narrator_phrase_without_terminal_period_is_accepted(self):
        item = inline_item()
        item["metadata"]["description"] = "Read in English by Jim Locke, Mark Chulsky"
        result = self.run_cli(item)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["narrators"], ["Jim Locke", "Mark Chulsky"])

    def test_trailing_description_prose_is_not_a_narrator(self):
        item = inline_item()
        item["metadata"]["description"] = (
            "Read in English by Jim Locke, Mark Chulsky. Produced by LibriVox."
        )
        result = self.run_cli(item)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["narrators"], ["Jim Locke", "Mark Chulsky"])

    def test_invalid_captured_at_fails_closed(self):
        for value in ("2026-11-20 12:34:56", "2026-11-20T12:34:56+00:00", "not-a-timestamp", "", "2026-13-45T25:61:61Z"):
            with self.subTest(value=value):
                self.assert_failed_closed(self.run_cli(captured_at=value), "captured-at")

    def test_missing_required_metadata_fails_closed(self):
        required = ("identifier", "title", "creator", "language", "licenseurl",
                    "runtime", "description")
        for field in required:
            with self.subTest(field=field):
                item = inline_item()
                del item["metadata"][field]
                self.assert_failed_closed(self.run_cli(item), field)

    def test_missing_narrator_phrase_fails_closed(self):
        item = inline_item()
        item["metadata"]["description"] = "A book about legends."
        self.assert_failed_closed(self.run_cli(item), "description")

    def test_malformed_runtime_fails_closed(self):
        for runtime in ("13:16", "13:16:xx", "13:60:23", ""):
            with self.subTest(runtime=runtime):
                item = inline_item()
                item["metadata"]["runtime"] = runtime
                self.assert_failed_closed(self.run_cli(item), "runtime")

    def test_zero_mp3_files_fails_closed(self):
        item = inline_item()
        item["files"] = [entry for entry in item["files"]
                         if entry["format"] != "128Kbps MP3"]
        self.assert_failed_closed(self.run_cli(item), "128Kbps MP3")

    def test_no_archive_bit_torrent_fails_closed(self):
        item = inline_item()
        item["files"] = [entry for entry in item["files"]
                         if entry["format"] != "Archive BitTorrent"]
        self.assert_failed_closed(self.run_cli(item), "Archive BitTorrent")


if __name__ == "__main__":
    unittest.main()
