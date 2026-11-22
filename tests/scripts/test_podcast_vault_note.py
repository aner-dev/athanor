#!/usr/bin/env python3
"""Offline tests for scripts/podcast-vault-note.py (T3, S2-S4).

Every spec, transcript and destination is a system temp fixture: no live vault
path, ABS call or credential is read by these tests.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "podcast-vault-note.py"

TRANSCRIPT = """---
status: draft-raw
language: es
transcript_model: faster-whisper/base cpu-int8
transcript_rtf: 0.00
dedup: gap
---

[00:00:00] Primer segmento

[00:00:02] Segundo segmento
"""

EXPECTED_FRONTMATTER = [
    "id",
    "aliases",
    "tags",
    "date_created",
    "type",
    "status",
    "domain",
    "summary",
    "area",
    "resource",
]


def frontmatter(text: str):
    lines = text.splitlines()
    assert lines and lines[0] == "---", text[:200]
    end = lines.index("---", 1)
    values = {}
    order = []
    for line in lines[1:end]:
        key, separator, raw = line.partition(":")
        assert separator, line
        raw = raw.strip()
        if raw.startswith("[") or raw.startswith('"'):
            values[key.strip()] = json.loads(raw)
        else:
            values[key.strip()] = raw
        order.append(key.strip())
    return order, values


class PodcastVaultNoteTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.out_dir = self.base / "vault"
        self.out_dir.mkdir()
        self.spec = self.base / "title.json"
        self.transcript = self.base / "transcript.md"
        self.write_spec()
        self.transcript.write_text(TRANSCRIPT, encoding="utf-8")

    def write_spec(self, language="es", title="¿Qué es la Cábala?", with_source=True):
        data = {
            "schema_version": 1,
            "identity": {"p0": "podcast:cabala-01"},
            "library": "podcasts",
            "metadata": {
                "title": title,
                "language": language,
                "description": "Afirmacion inventada no permitida.",
            },
            "paths": ["/podcasts/episode.mp3"],
            "provenance": (
                [{"url": "https://example.invalid/episode", "retrieved_at": "2026-11-22"}]
                if with_source
                else []
            ),
        }
        self.spec.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")

    def run_note(self, *extra, spec=None, transcript=None, out_dir=None):
        command = [
            sys.executable,
            "-B",
            str(SCRIPT),
            "--transcript", str(transcript or self.transcript),
            "--spec", str(spec or self.spec),
            "--out-dir", str(out_dir or self.out_dir),
            *extra,
        ]
        return subprocess.run(
            command,
            capture_output=True,
            text=True,
            env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"},
            check=False,
        )

    def test_dry_run_prints_the_note_without_writing(self):
        sentinel = self.out_dir / "sentinel.txt"
        sentinel.write_bytes(b"untouched\n")
        target = self.out_dir / "que-es-la-cabala.md"

        result = self.run_note()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        prefix = f"note (dry-run): {target}\n\n"
        self.assertTrue(result.stdout.startswith(prefix), result.stdout)
        note = result.stdout[len(prefix) :]
        self.assertTrue(note.startswith("---\n"), note)
        self.assertEqual([p.name for p in self.out_dir.iterdir()], ["sentinel.txt"])
        self.assertEqual(sentinel.read_bytes(), b"untouched\n")

    def test_apply_creates_one_spanish_note_with_vault_contract(self):
        target = self.out_dir / "que-es-la-cabala.md"
        result = self.run_note("--apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, f"note: {target}\n")
        self.assertEqual([p.name for p in self.out_dir.iterdir()], ["que-es-la-cabala.md"])

        note = target.read_text(encoding="utf-8")
        order, values = frontmatter(note)
        self.assertEqual(order, EXPECTED_FRONTMATTER)
        self.assertEqual(values["id"], "podcast:cabala-01")
        self.assertEqual(values["aliases"], ["¿Qué es la Cábala?"])
        self.assertIn("podcast", values["tags"])
        self.assertIn("es", values["tags"])
        self.assertRegex(values["date_created"], r"^\d{4}-\d{2}-\d{2}$")
        self.assertEqual(values["type"], "fleeting")
        self.assertEqual(values["status"], "draft-raw")
        self.assertEqual(values["domain"], "podcast")
        self.assertEqual(values["area"], "podcasts")
        self.assertEqual(values["resource"], "https://example.invalid/episode")
        self.assertIn("Transcripción sin revisar", values["summary"])

        self.assertIn("# ¿Qué es la Cábala?", note)
        self.assertIn("## Fuente y procedencia", note)
        self.assertIn("https://example.invalid/episode", note)
        self.assertIn("2026-11-22", note)
        self.assertIn("## Transcripción con marcas de tiempo", note)
        self.assertIn("[00:00:00] Primer segmento", note)
        self.assertIn("[00:00:02] Segundo segmento", note)

        self.assertIn("# verificacion", note)
        self.assertIn(
            "- [x] transcripcion con marcas de tiempo: transcript.md (fuente: title.json)",
            note,
        )
        self.assertIn(
            "- [x] idioma declarado en el spec: es (fuente: title.json)", note
        )
        self.assertIn(
            "- [!] P3 analisis/critica: pendiente de revision humana; sin afirmaciones inventadas",
            note,
        )
        self.assertIn(
            "- [!] P4 valoracion personal: pendiente de revision humana; sin afirmaciones inventadas",
            note,
        )
        self.assertNotIn("Afirmacion inventada no permitida.", note)

    def test_apply_refuses_to_overwrite_an_existing_note(self):
        target = self.out_dir / "que-es-la-cabala.md"
        target.write_bytes(b"human-owned\n")
        result = self.run_note("--apply")
        self.assertEqual(result.returncode, 4)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, f"error: note already exists: {target}\n")
        self.assertEqual(target.read_bytes(), b"human-owned\n")
        self.assertEqual([p.name for p in self.out_dir.iterdir()], ["que-es-la-cabala.md"])

    def test_missing_source_is_an_explicit_gap_not_an_invented_url(self):
        self.write_spec(with_source=False)
        result = self.run_note()
        self.assertEqual(result.returncode, 0, result.stderr)
        note = result.stdout.split("\n\n", 1)[1]
        _, values = frontmatter(note)
        self.assertEqual(values["resource"], "")
        self.assertIn("- [!] fuente declarada: ausente en el spec", note)
        self.assertNotIn("- [x] fuente declarada:", note)

    def test_english_spec_keeps_english_language_in_spanish_scaffold(self):
        self.write_spec(language="en", title="English Episode")
        self.transcript.write_text(
            TRANSCRIPT.replace("[00:00:00] Primer segmento", "[00:00:00] First segment")
            .replace("language: es", "language: en")
            .replace("[00:00:02] Segundo segmento", "[00:00:02] Second segment"),
            encoding="utf-8",
        )
        result = self.run_note()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(result.stdout.startswith("note (dry-run): "))
        note = result.stdout.split("\n\n", 1)[1]
        _, values = frontmatter(note)
        self.assertIn("en", values["tags"])
        self.assertIn("## Transcripción con marcas de tiempo", note)
        self.assertIn("[00:00:00] First segment", note)
        self.assertIn(
            "- [x] idioma declarado en el spec: en (fuente: title.json)", note
        )

    def test_missing_transcript_is_rejected_without_writing(self):
        missing = self.base / "missing-transcript.md"
        result = self.run_note(transcript=missing)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, f"error: cannot read transcript: {missing}\n")
        self.assertEqual(list(self.out_dir.iterdir()), [])

    def test_script_has_no_hardcoded_vault_path(self):
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertNotIn("/home/aner/pkm", source)


if __name__ == "__main__":
    unittest.main()
