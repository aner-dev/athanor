#!/usr/bin/env python3
"""Offline tests for scripts/spoken-pkm-bridge.py (T4, S3/S4).

The descriptor fixtures live in a system temp directory: no vault path, no
network and no repository config is read or written by these tests.
"""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "spoken-pkm-bridge.py"


def unquote(value):
    value = value.strip()
    if value.startswith('"') and value.endswith('"'):
        return json.loads(value)
    if value.startswith("'") and value.endswith("'"):
        return value[1:-1]
    return value


def frontmatter(text):
    lines = text.splitlines()
    assert lines and lines[0] == "---", text[:200]
    end = lines.index("---", 1)
    values = {}
    for line in lines[1:end]:
        if not line.strip():
            continue
        key, separator, value = line.partition(":")
        assert separator, line
        values[key.strip()] = unquote(value)
    return values


class SpokenPkmBridgeTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.titles = self.base / "titles"
        self.titles.mkdir()
        self.out = self.base / "out"
        self.out.mkdir()

    def descriptor(self, **overrides):
        identity = {"p0": "canal:uJEYcCgZ7mI", "isbn": None, "olid": None}
        pkm = {
            "note": "tao-te-king.md",
            "dedup": "gap",
            "watch_status": "pending",
        }
        data = {
            "schema_version": 1,
            "identity": identity,
            "library": "audiobooks",
            "paths": ["/audiobooks/tao-te-king"],
            "metadata": {
                "title": "Tao Te King",
                "authors": ["Lao Tzu"],
                "narrators": ["AMA Audiolibros"],
                "series": [],
                "genres": ["philosophy"],
                "description": "A declarative fixture.",
                "isbn": None,
                "language": "es",
            },
            "cover": {
                "mode": "path",
                "value": "cover.jpg",
                "provenance": "local",
            },
            "collections": [],
            "pkm": pkm,
            "provenance": [{"kind": "vendoreado", "source_url": "https://example.invalid/v"}],
        }
        if "p0" in overrides:
            p0 = overrides.pop("p0")
            if p0 is None:
                identity.pop("p0")
            else:
                identity["p0"] = p0
        if "dedup" in overrides:
            pkm["dedup"] = overrides.pop("dedup")
        if "watch_status" in overrides:
            pkm["watch_status"] = overrides.pop("watch_status")
        if "note" in overrides:
            pkm["note"] = overrides.pop("note")
        if "abs_item_id" in overrides:
            data["abs_item_id"] = overrides.pop("abs_item_id")
        if "provenance_override" in overrides:
            data["provenance"] = overrides.pop("provenance_override")
        data.update(overrides)
        return data

    def write_descriptor(self, folder, data):
        path = self.titles / folder / "title.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        return path

    def run_bridge(self, mode, *extra, out=True):
        command = [
            sys.executable,
            str(SCRIPT),
            "--titles-root",
            str(self.titles),
            mode,
        ]
        if out:
            command.extend(["--out", str(self.out)])
        command.extend(extra)
        return subprocess.run(command, capture_output=True, text=True, check=False)

    def test_dry_run_frontmatter_shape(self):
        self.write_descriptor("tao", self.descriptor(abs_item_id="abs-7"))
        result = self.run_bridge("--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        values = frontmatter(result.stdout)
        self.assertEqual(
            list(values),
            ["origen", "identidad", "dedup", "watch_status", "abs_item_id"],
        )
        self.assertEqual(values["origen"], "vendoreado")
        self.assertEqual(values["identidad"], "canal:uJEYcCgZ7mI")
        self.assertEqual(values["dedup"], "gap")
        self.assertEqual(values["watch_status"], "pending")
        self.assertEqual(values["abs_item_id"], "abs-7")

    def test_abs_item_id_is_omitted_when_absent(self):
        self.write_descriptor("tao", self.descriptor())
        result = self.run_bridge("--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        values = frontmatter(result.stdout)
        self.assertEqual(list(values), ["origen", "identidad", "dedup", "watch_status"])
        self.assertNotIn("abs_item_id", values)

    def test_dedup_match_is_preserved(self):
        self.write_descriptor("tao", self.descriptor(dedup="match:text-42"))
        result = self.run_bridge("--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(frontmatter(result.stdout)["dedup"], "match:text-42")

    def test_watch_status_enum_accepts_partial_and_rejects_unknown(self):
        self.write_descriptor("tao", self.descriptor(watch_status="parcial:42"))
        accepted = self.run_bridge("--dry-run")
        self.assertEqual(accepted.returncode, 0, accepted.stderr)
        self.assertEqual(frontmatter(accepted.stdout)["watch_status"], "parcial:42")

        self.write_descriptor("tao", self.descriptor(watch_status="visto"))
        rejected = self.run_bridge("--apply")
        self.assertEqual(rejected.returncode, 3, rejected.stdout)
        self.assertIn("watch_status", rejected.stderr)
        self.assertEqual(list(self.out.iterdir()), [])

    def test_missing_p0_fails_closed(self):
        self.write_descriptor("tao", self.descriptor(p0=None))
        result = self.run_bridge("--apply")
        self.assertEqual(result.returncode, 3, result.stdout)
        self.assertIn("P0", result.stderr)
        self.assertEqual(list(self.out.iterdir()), [])

    def test_duplicate_identity_fails_closed(self):
        self.write_descriptor("tao", self.descriptor())
        self.write_descriptor("copy", self.descriptor(note="copy.md"))
        result = self.run_bridge("--apply")
        self.assertEqual(result.returncode, 3, result.stdout)
        self.assertIn("duplicate identity", result.stderr)
        self.assertEqual(list(self.out.iterdir()), [])

    def test_check_and_dry_run_do_not_write(self):
        self.write_descriptor("tao", self.descriptor())
        sentinel = self.out / "sentinel.txt"
        sentinel.write_bytes(b"untouched\n")
        for mode in ("--check", "--dry-run"):
            result = self.run_bridge(mode)
            self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([p.name for p in self.out.iterdir()], ["sentinel.txt"])
        self.assertEqual(sentinel.read_bytes(), b"untouched\n")

    def test_apply_is_idempotent(self):
        self.write_descriptor("tao", self.descriptor())
        first = self.run_bridge("--apply")
        self.assertEqual(first.returncode, 0, first.stderr)
        note = self.out / "tao-te-king.md"
        first_bytes = note.read_bytes()
        self.assertEqual(frontmatter(first_bytes.decode("utf-8"))["identidad"],
                         "canal:uJEYcCgZ7mI")

        second = self.run_bridge("--apply")
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertIn("unchanged", second.stdout)
        self.assertEqual(note.read_bytes(), first_bytes)
        self.assertEqual([p.name for p in self.out.iterdir()], ["tao-te-king.md"])

    def test_apply_refuses_conflicting_p0(self):
        self.write_descriptor("tao", self.descriptor())
        note = self.out / "tao-te-king.md"
        original = (
            "---\n"
            "origen: vendoreado\n"
            "identidad: canal:another-video\n"
            "dedup: gap\n"
            "watch_status: pending\n"
            "---\n\n"
            "# Another work\n"
        )
        note.write_text(original, encoding="utf-8")
        result = self.run_bridge("--apply")
        self.assertEqual(result.returncode, 4, result.stdout)
        self.assertIn("identity conflict", result.stderr)
        self.assertEqual(note.read_text(encoding="utf-8"), original)
        self.assertEqual([p.name for p in self.out.iterdir()], ["tao-te-king.md"])


class RepositoryFixtureIntegrationTest(unittest.TestCase):
    """T1/T2/T4/T5: the vendored fixture satisfies both offline check CLIs."""

    def assert_check_passes(self, *args):
        result = subprocess.run(
            ["python3", *args],
            cwd=REPO,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(
            result.returncode,
            0,
            f"python3 {' '.join(args)}\nstdout: {result.stdout}stderr: {result.stderr}",
        )
        return result

    def test_real_fixture_passes_bridge_and_applier_checks(self):
        bridge = self.assert_check_passes(
            "scripts/spoken-pkm-bridge.py",
            "--check",
            "--titles-root",
            "config/spoken-library/titles",
        )
        # One synthetic fixture is public; real specs live in SPOKEN_LIBRARY_ROOT.
        self.assertIn("checked 1 descriptor(s)", bridge.stdout)
        applier = self.assert_check_passes("scripts/abs-metadata-enrich.py", "--check")
        self.assertIn("check: schema ok", applier.stdout)


if __name__ == "__main__":
    unittest.main()
