#!/usr/bin/env python3
"""Offline CLI tests for the free-audiobook Internet Archive metadata ingester.

The item JSON is built inline in memory and written to a fresh system temp
directory. No network, credential, cluster or committed fixture is involved.
"""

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

# The whole stdout contract, byte for byte (compact, sorted keys, one newline).
EXPECTED_STDOUT = (
    '{"audio_bytes":764651571,"audio_file_count":25,"author":"Louis Ginzberg",'
    '"language":"eng","license_url":"http://creativecommons.org/publicdomain/mark/1.0/",'
    '"narrators":["Jim Locke","Mark Chulsky","Scarlett Martin"],'
    '"runtime_seconds":47783,"source":"archive.org",'
    '"source_id":"legendsjewsvol4_1705_librivox",'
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

    def run_cli(self, item=None, *, from_stdin=False):
        """Run the public CLI once; assert it never modifies the input file."""
        payload = inline_item() if item is None else item
        original = json.dumps(payload, indent=2, ensure_ascii=False).encode("utf-8")
        self.input_path.write_bytes(original)
        argv = [sys.executable, str(SCRIPT)]
        stdin_text = None
        if from_stdin:
            stdin_text = original.decode("utf-8")
        else:
            argv += ["--input", str(self.input_path)]
        result = subprocess.run(argv, input=stdin_text, capture_output=True, text=True,
                                cwd=str(REPO), check=False)
        self.assertEqual(self.input_path.read_bytes(), original, "input file was modified")
        return result

    def assert_failed_closed(self, result, token):
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertNotEqual(result.stderr, "")
        self.assertIn(token, result.stderr)

    def test_success_from_file_prints_exact_json_and_no_stderr(self):
        result = self.run_cli()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, EXPECTED_STDOUT)
        self.assertEqual(result.stderr, "")

    def test_success_from_stdin_prints_the_same_record(self):
        result = self.run_cli(from_stdin=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, EXPECTED_STDOUT)
        self.assertEqual(result.stderr, "")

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
