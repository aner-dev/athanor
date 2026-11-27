#!/usr/bin/env python3
"""Offline tests for scripts/spoken-source-curate.py (T2, S1-S4).

Fixtures and destinations live in a fresh system temp directory. No vault
path, credential, network socket, ABS/API call or repository artifact is read
or written by these tests.
"""

from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "spoken-source-curate.py"

SOURCE_ID = "podcast:shawn-ryan-fixture"
TITLE = "Prueba de curaduría"
SOURCE_URL = "https://example.invalid/episode"
SLUG = "prueba-de-curaduria"
DATE = "2026-11-23"

LINES = [
    "[00:00:00] Primer segmento de prueba",
    "[00:00:10] Segundo segmento de prueba",
    "[00:00:20] Tercer segmento de prueba",
    "[00:00:30] Cuarto segmento de prueba",
    "[00:00:40] Quinto segmento de prueba",
    "[00:00:50] Sexto segmento de prueba",
    "[00:01:00] Septimo segmento de prueba",
    "[00:01:10] Octavo segmento de prueba",
    "[00:01:20] Noveno segmento de prueba",
    "[00:01:30] Decimo segmento de prueba",
    "[00:01:40] Undecimo segmento de prueba",
    "[00:01:50] Duodecimo segmento de prueba",
]

FRONTMATTER = (
    "---\n"
    f"id: {SOURCE_ID}\n"
    f"date: {DATE}\n"
    "language: es\n"
    "model: faster-whisper/base cpu-int8\n"
    "status: draft-raw\n"
    "---\n"
)
BODY = "\n" + "\n\n".join(LINES) + "\n"
TRANSCRIPT = FRONTMATTER + BODY
DIGEST = hashlib.sha256(TRANSCRIPT.encode("utf-8")).hexdigest()

SNAPSHOT_FRONT = [
    "id",
    "title",
    "source_url",
    "source_id",
    "sha256",
    "language",
    "model",
    "status",
]
WORKSHEET_FRONT = [
    "id",
    "source_id",
    "title",
    "sha256",
    "language",
    "model",
    "status",
    "kind",
    "snippet_count",
]
CAPTURE_FRONT = [
    "id",
    "title",
    "source_id",
    "source_url",
    "sha256",
    "date",
    "type",
    "status",
]
MANIFEST_KEYS = [
    "id",
    "source_id",
    "title",
    "source_url",
    "sha256",
    "slug",
    "language",
    "model",
    "status",
    "snapshot",
    "worksheet",
    "capture",
    "date",
]


def unquote(value: str):
    value = value.strip()
    if value.startswith('"') and value.endswith('"'):
        return json.loads(value)
    return value


def frontmatter(text: str):
    lines = text.splitlines()
    assert lines and lines[0] == "---", text[:200]
    end = lines.index("---", 1)
    values = {}
    order = []
    for line in lines[1:end]:
        key, separator, raw = line.partition(":")
        assert separator, line
        values[key.strip()] = unquote(raw)
        order.append(key.strip())
    return order, values


def body_of(text: str) -> str:
    """Return the bytes after the second frontmatter delimiter, verbatim."""
    lines = text.splitlines(keepends=True)
    assert lines and lines[0].strip() == "---", text[:200]
    end = lines.index("---\n", 1)
    return "".join(lines[end + 1 :])


def tree(base: Path):
    result = {}
    for path in sorted(base.rglob("*")):
        if path.is_file():
            result[str(path.relative_to(base))] = path.read_bytes()
        elif path.is_dir():
            result[str(path.relative_to(base)) + "/"] = b""
    return result


class SpokenSourceCurateTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.transcript = self.base / "transcript.md"
        self.out_dir = self.base / "vault"
        self.out_dir.mkdir()
        self.transcript.write_text(TRANSCRIPT, encoding="utf-8")
        self.sources = self.out_dir / "anexos" / "fuentes-audio"
        self.snapshot = self.sources / f"{SLUG}.md"
        self.worksheet = self.sources / f"{SLUG}.worksheet.md"
        self.manifest = self.sources / "manifest.jsonl"
        self.capture = self.out_dir / "001 - captura" / f"{DATE}-{SLUG}.md"

    def args(self, source_id=SOURCE_ID, title=TITLE, language=None, snippet_count=None):
        command = [
            "--transcript", str(self.transcript),
            "--title", title,
            "--source-url", SOURCE_URL,
            "--source-id", source_id,
            "--out-dir", str(self.out_dir),
        ]
        if language:
            command.extend(["--language", language])
        if snippet_count is not None:
            command.extend(["--snippet-count", str(snippet_count)])
        return command

    def run_curate(self, *extra, source_id=SOURCE_ID, title=TITLE,
                   language=None, snippet_count=None, args=None):
        command = [
            sys.executable, "-B", str(SCRIPT),
            *(args if args is not None else self.args(
                source_id=source_id, title=title, language=language,
                snippet_count=snippet_count)),
            *extra,
        ]
        return subprocess.run(
            command,
            capture_output=True,
            text=True,
            env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"},
            check=False,
        )

    def expect_no_writes(self):
        self.assertEqual(tree(self.out_dir), {"sentinel.txt": b"untouched\n"})

    def test_check_contract_is_exact_and_read_only(self):
        sentinel = self.out_dir / "sentinel.txt"
        sentinel.write_bytes(b"untouched\n")
        result = self.run_curate("--check")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            f"ok {SOURCE_ID} {SLUG} sha256={DIGEST} snippets=5\n",
        )
        self.expect_no_writes()

    def test_dry_run_contract_is_exact_and_read_only(self):
        sentinel = self.out_dir / "sentinel.txt"
        sentinel.write_bytes(b"untouched\n")
        result = self.run_curate("--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            f"dry-run: {self.snapshot}\n"
            f"dry-run: {self.worksheet}\n"
            f"dry-run: {self.capture}\n"
            f"dry-run: {self.manifest} (append)\n"
            "dry-run: no files written\n",
        )
        self.expect_no_writes()

    def test_apply_creates_four_artifacts_with_frozen_snapshot(self):
        result = self.run_curate("--apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            f"wrote: {self.snapshot}\n"
            f"wrote: {self.worksheet}\n"
            f"wrote: {self.capture}\n"
            f"appended: {self.manifest}\n",
        )
        self.assertEqual(
            sorted(str(p.relative_to(self.out_dir)) for p in self.out_dir.rglob("*") if p.is_file()),
            [
                f"001 - captura/{DATE}-{SLUG}.md",
                "anexos/fuentes-audio/manifest.jsonl",
                f"anexos/fuentes-audio/{SLUG}.md",
                f"anexos/fuentes-audio/{SLUG}.worksheet.md",
            ],
        )

        snapshot = self.snapshot.read_text(encoding="utf-8")
        order, values = frontmatter(snapshot)
        self.assertEqual(order, SNAPSHOT_FRONT)
        self.assertEqual(values["id"], SOURCE_ID)
        self.assertEqual(values["title"], TITLE)
        self.assertEqual(values["source_url"], SOURCE_URL)
        self.assertEqual(values["source_id"], SOURCE_ID)
        self.assertEqual(values["sha256"], DIGEST)
        self.assertEqual(values["language"], "es")
        self.assertEqual(values["model"], "faster-whisper/base cpu-int8")
        self.assertEqual(values["status"], "source-snapshot")
        self.assertEqual(body_of(snapshot), BODY)

        worksheet = self.worksheet.read_text(encoding="utf-8")
        w_order, w_values = frontmatter(worksheet)
        self.assertEqual(w_order, WORKSHEET_FRONT)
        self.assertEqual(w_values["status"], "derived/t3")
        self.assertEqual(w_values["kind"], "snippet-worksheet")
        self.assertEqual(int(w_values["snippet_count"]), 5)
        self.assertEqual(w_values["sha256"], DIGEST)

        stub = self.capture.read_text(encoding="utf-8")
        c_order, c_values = frontmatter(stub)
        self.assertEqual(c_order, CAPTURE_FRONT)
        self.assertEqual(c_values["type"], "fleeting")
        self.assertEqual(c_values["status"], "routing-stub")
        self.assertEqual(c_values["date"], DATE)
        self.assertIn(f"raw_ref: anexos/fuentes-audio/{SLUG}.md", stub)
        self.assertIn(f"worksheet_ref: anexos/fuentes-audio/{SLUG}.worksheet.md", stub)

        for generated in (snapshot, worksheet, stub):
            self.assertNotIn(" generated by ", generated)
            self.assertNotIn("generado por", generated)
            self.assertNotIn("agente", generated.lower())
            self.assertNotRegex(generated, r"\bAI\b")

    def test_manifest_is_append_only_and_duplicate_source_id_is_refused(self):
        first = self.run_curate("--apply")
        self.assertEqual(first.returncode, 0, first.stderr)
        original = self.manifest.read_bytes()

        other = self.base / "other-transcript.md"
        other.write_text(
            TRANSCRIPT.replace(SOURCE_ID, "podcast:otro-episodio"),
            encoding="utf-8",
        )
        result = self.run_curate(
            "--apply",
            args=[
                "--transcript", str(other),
                "--title", "Otro episodio",
                "--source-url", "https://example.invalid/otro",
                "--source-id", "podcast:otro-episodio",
                "--out-dir", str(self.out_dir),
            ],
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = self.manifest.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 2)
        self.assertEqual(lines[0], original.decode("utf-8").rstrip("\n"))
        entry = json.loads(lines[0])
        self.assertEqual(list(entry), MANIFEST_KEYS)
        self.assertEqual(entry["id"], SOURCE_ID)
        self.assertEqual(entry["source_id"], SOURCE_ID)
        self.assertEqual(entry["sha256"], DIGEST)
        self.assertEqual(entry["slug"], SLUG)
        self.assertEqual(entry["status"], "source-snapshot")
        self.assertEqual(entry["snapshot"], f"anexos/fuentes-audio/{SLUG}.md")
        self.assertEqual(entry["worksheet"], f"anexos/fuentes-audio/{SLUG}.worksheet.md")
        self.assertEqual(entry["date"], DATE)

        duplicate = self.run_curate("--apply")
        self.assertEqual(duplicate.returncode, 3, duplicate.stdout)
        self.assertEqual(duplicate.stdout, "")
        self.assertEqual(
            duplicate.stderr, f"error: duplicate source_id: {SOURCE_ID}\n"
        )
        self.assertEqual(self.manifest.read_bytes(), original + lines[1].encode("utf-8") + b"\n")
        self.assertEqual(len(self.manifest.read_text(encoding="utf-8").splitlines()), 2)

    def test_apply_refuses_existing_output_file(self):
        self.sources.mkdir(parents=True)
        self.snapshot.write_bytes(b"human-owned\n")
        result = self.run_curate("--apply")
        self.assertEqual(result.returncode, 4, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr, f"error: output already exists: {self.snapshot}\n"
        )
        self.assertEqual(self.snapshot.read_bytes(), b"human-owned\n")
        self.assertFalse(self.worksheet.exists())
        self.assertFalse(self.capture.exists())
        self.assertFalse(self.manifest.exists())

    def test_missing_transcript_fails_closed(self):
        missing = self.base / "missing.md"
        result = self.run_curate(
            "--apply",
            args=[
                "--transcript", str(missing),
                "--title", TITLE,
                "--source-url", SOURCE_URL,
                "--source-id", SOURCE_ID,
                "--out-dir", str(self.out_dir),
            ],
        )
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, f"error: cannot read transcript: {missing}\n")
        self.assertEqual(tree(self.out_dir), {})

    def test_invalid_frontmatter_and_body_fail_closed(self):
        cases = {
            "no closing delimiter": (
                "---\nid: podcast:bad\nlanguage: es\n" + BODY
            ),
            "duplicate key": (
                FRONTMATTER.replace("language: es\n", "language: es\nlanguage: en\n")
                + BODY
            ),
            "missing source id": (
                FRONTMATTER.replace(f"id: {SOURCE_ID}\n", "") + BODY
            ),
            "untimestamped body": FRONTMATTER + "\nsin marca de tiempo\n",
            "bad timestamp": FRONTMATTER + "\n[00:99:00] fuera de rango\n",
        }
        for label, text in cases.items():
            with self.subTest(label=label):
                self.transcript.write_text(text, encoding="utf-8")
                result = self.run_curate("--apply")
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertEqual(result.stdout, "")
                self.assertTrue(result.stderr.startswith("error: "), result.stderr)
                self.assertEqual(tree(self.out_dir), {})

    def test_source_id_mismatch_fails_closed(self):
        self.transcript.write_text(
            TRANSCRIPT.replace(SOURCE_ID, "podcast:otro"),
            encoding="utf-8",
        )
        result = self.run_curate("--apply")
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("source-id mismatch", result.stderr)
        self.assertEqual(tree(self.out_dir), {})

    def test_unsupported_language_fails_closed(self):
        cli = self.run_curate("--check", language="fr")
        self.assertEqual(cli.returncode, 2)
        self.assertEqual(cli.stdout, "")
        self.assertEqual(cli.stderr, "error: unsupported language: fr (supported: en, es)\n")

        self.transcript.write_text(
            TRANSCRIPT.replace("language: es", "language: de"), encoding="utf-8"
        )
        front = self.run_curate("--check")
        self.assertEqual(front.returncode, 2)
        self.assertIn("unsupported language: de", front.stderr)
        self.assertEqual(tree(self.out_dir), {})

    def test_snippet_selection_is_time_spread_deterministic_and_exact(self):
        first = self.run_curate("--apply")
        self.assertEqual(first.returncode, 0, first.stderr)
        worksheet = self.worksheet.read_text(encoding="utf-8")
        expected = [LINES[0], LINES[3], LINES[5], LINES[8], LINES[11]]
        for line in expected:
            self.assertIn(line, worksheet)
        for line in LINES:
            if line not in expected:
                self.assertNotIn(line, worksheet)
        self.assertIn("derived/t3", worksheet)
        self.assertIn("sin afirmaciones", worksheet.lower())

        other_out = self.base / "second-vault"
        other_out.mkdir()
        second = self.run_curate(
            "--apply",
            args=[
                "--transcript", str(self.transcript),
                "--title", TITLE,
                "--source-url", SOURCE_URL,
                "--source-id", SOURCE_ID,
                "--out-dir", str(other_out),
            ],
        )
        self.assertEqual(second.returncode, 0, second.stderr)
        second_worksheet = (
            other_out / "anexos" / "fuentes-audio" / f"{SLUG}.worksheet.md"
        ).read_bytes()
        self.assertEqual(second_worksheet, worksheet.encode("utf-8"))

    def test_snippet_count_boundaries(self):
        zero = self.run_curate("--check", snippet_count=0)
        self.assertEqual(zero.returncode, 2)
        self.assertEqual(
            zero.stderr, "error: snippet-count must be a positive integer\n"
        )
        too_many = self.run_curate("--check", snippet_count=99)
        self.assertEqual(too_many.returncode, 2)
        self.assertEqual(
            too_many.stderr,
            f"error: snippet-count 99 exceeds {len(LINES)} timestamped lines\n",
        )
        three = self.run_curate("--check", snippet_count=3)
        self.assertEqual(three.returncode, 0, three.stderr)
        self.assertEqual(
            three.stdout,
            f"ok {SOURCE_ID} {SLUG} sha256={DIGEST} snippets=3\n",
        )
        self.assertEqual(tree(self.out_dir), {})

    def test_optional_metadata_is_recorded_as_provenance(self):
        self.transcript.write_text(
            TRANSCRIPT.replace("language: es", "language: en"), encoding="utf-8"
        )
        result = self.run_curate(
            "--apply",
            args=self.args(language="en", snippet_count=2)
            + ["--model", "whisper-large-v3"],
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        _, snapshot = frontmatter(self.snapshot.read_text(encoding="utf-8"))
        self.assertEqual(snapshot["language"], "en")
        self.assertEqual(snapshot["model"], "whisper-large-v3")
        worksheet = self.worksheet.read_text(encoding="utf-8")
        self.assertIn(LINES[0], worksheet)
        self.assertIn(LINES[-1], worksheet)
        self.assertNotIn(LINES[5], worksheet)
        entry = json.loads(self.manifest.read_text(encoding="utf-8").splitlines()[0])
        self.assertEqual(entry["language"], "en")
        self.assertEqual(entry["model"], "whisper-large-v3")

    def test_check_and_dry_run_open_no_socket(self):
        wrapper = (
            "import runpy, socket, sys\n"
            "def forbidden(*args, **kwargs):\n"
            "    raise AssertionError('socket opened')\n"
            "socket.socket = forbidden\n"
            "socket.create_connection = forbidden\n"
            f"runpy.run_path({str(SCRIPT)!r}, run_name='__main__')\n"
        )
        for mode in ("--check", "--dry-run"):
            with self.subTest(mode=mode):
                result = subprocess.run(
                    [sys.executable, "-B", "-c", wrapper, *self.args(), mode],
                    capture_output=True,
                    text=True,
                    env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"},
                    check=False,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stderr, "")
                self.assertEqual(tree(self.out_dir), {})

    def test_modes_are_mutually_exclusive_and_required(self):
        none = self.run_curate(args=self.args())
        self.assertEqual(none.returncode, 2)
        self.assertEqual(none.stdout, "")
        self.assertIn("one of the arguments --check --dry-run --apply is required", none.stderr)
        both = self.run_curate("--check", "--apply")
        self.assertEqual(both.returncode, 2)
        self.assertIn("not allowed with argument", both.stderr)
        self.assertEqual(tree(self.out_dir), {})

    def test_no_hardcoded_vault_path_in_script(self):
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertNotIn("/home/aner/pkm", source)


if __name__ == "__main__":
    unittest.main()
