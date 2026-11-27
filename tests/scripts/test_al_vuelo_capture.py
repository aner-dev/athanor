#!/usr/bin/env python3
"""Offline tests for the al-vuelo capture bridge (T1-T5, S1-S6).

Every fixture lives in a fresh system temp directory; the fake Komga API is a
loopback HTTP server and ASR is delegated to the existing pipeline through an
injectable WhisperModel module. No live cluster, no fork, no real vault, no
credential value is baked into this file.
"""

from __future__ import annotations

import hashlib
import json
import os
import secrets
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CAPTURE = REPO / "scripts" / "al-vuelo" / "capture.py"
WRAPPER = REPO / "mise" / "tasks" / "al-vuelo" / "capture"
SCHEMA = REPO / "scripts" / "al-vuelo" / "schema" / "locator.schema.json"
CONVENTION = REPO / "docs" / "conventions" / "al-vuelo-capture.md"
GUIDE = REPO / "docs" / "guides" / "al-vuelo-capture.md"
PLAN = REPO / "odd" / "al-vuelo-capture-bridge" / "testing-plan.md"

READ_PROGRESS = "/api/v1/books/{book_id}/read-progress"
PROGRESSION = "/api/v1/books/{book_id}/progression"


def canonical_digest(locator: dict) -> str:
    payload = {key: value for key, value in locator.items() if key != "sha256"}
    raw = json.dumps(payload, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


class KomgaHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_args: object) -> None:
        pass

    def _reply(self, status: int, body: dict) -> None:
        raw = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self) -> None:  # noqa: N802 - stdlib callback spelling
        server = self.server
        server.requests.append((self.path, self.headers.get("Authorization")))
        expected = "Bearer " + server.api_key
        if self.headers.get("Authorization") != expected:
            self._reply(401, {"error": "unauthorized"})
            return
        if self.path == READ_PROGRESS.format(book_id=server.book_id):
            self._reply(
                200,
                {"page": server.page, "completed": server.completed, "readDate": None},
            )
            return
        if self.path == PROGRESSION.format(book_id=server.book_id):
            self._reply(
                200,
                {
                    "page": server.page,
                    "percentage": server.percentage,
                    "completed": server.completed,
                },
            )
            return
        self._reply(404, {"error": "not found"})


class AlVueloCaptureTest(unittest.TestCase):
    def setUp(self) -> None:
        scratch = tempfile.TemporaryDirectory(prefix="al-vuelo-", dir="/tmp")
        self.addCleanup(scratch.cleanup)
        self.base = Path(scratch.name)
        self.vault = self.base / "vault"
        (self.vault / "001 - captura").mkdir(parents=True)
        self.home = self.base / "home"
        self.home.mkdir()
        self.modules = self.base / "modules"
        self.modules.mkdir()
        self.marker = self.base / "asr-invocation.txt"
        self.audio = self.base / "fragmento.mp3"
        self.audio.write_bytes(b"fixture audio, not decoded")

        self.key = secrets.token_hex(16)
        self.book_id = "42"
        self.page = 42
        self.percentage = 37.5
        self.completed = False
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), KomgaHandler)
        self.server.api_key = self.key
        self.server.book_id = self.book_id
        self.server.page = self.page
        self.server.percentage = self.percentage
        self.server.completed = self.completed
        self.server.requests = []
        thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(self.server.shutdown)
        self.addCleanup(self.server.server_close)

        (self.modules / "al_vuelo_fake_whisper.py").write_text(
            "import os\n"
            "from pathlib import Path\n"
            "class _Segment:\n"
            "    def __init__(self, start, text):\n"
            "        self.start, self.end, self.text = start, start + 3.0, text\n"
            "class _Info:\n"
            "    duration = 6.0\n"
            "class WhisperModel:\n"
            "    def __init__(self, model, device=None, compute_type=None):\n"
            "        self.model = model\n"
            "    def transcribe(self, audio, language=None, beam_size=None):\n"
            "        marker = os.environ.get('AL_VUELO_TEST_MARKER')\n"
            "        if marker:\n"
            "            leaked = bool(os.environ.get('AL_VUELO_KOMGA_API_KEY'))\n"
            "            Path(marker).write_text(f'{language} {self.model} {audio} credential={leaked}\\n', encoding='utf-8')\n"
            "        segments = [_Segment(0.0, 'Bla bla bla bla.'), _Segment(3.0, 'Idea.')]\n"
            "        return iter(segments), _Info()\n",
            encoding="utf-8",
        )

        self.works = {
            "schema_version": 1,
            "works": {
                "one-piece": {
                    "title": "One Piece",
                    "author": "Eiichiro Oda",
                    "language": "es",
                    "kind": "manga",
                    "chapters": 150,
                    "komga_book_id": self.book_id,
                },
                "watchmen": {
                    "title": "Watchmen",
                    "author": "Alan Moore",
                    "language": "es",
                    "kind": "comic",
                    "chapters": 12,
                    "komga_book_id": self.book_id,
                },
                "sapiens": {
                    "title": "Sapiens",
                    "author": "Yuval Noah Harari",
                    "language": "es",
                    "kind": "ebook",
                    "chapters": 8,
                    "komga_book_id": self.book_id,
                },
                "paper-book": {
                    "title": "Paper Book",
                    "author": "Test Author",
                    "language": "en",
                    "kind": "pdf",
                    "chapters": 4,
                    "komga_book_id": self.book_id,
                },
            },
        }
        self.works_path = self.base / "works.json"
        self.works_path.write_text(json.dumps(self.works), encoding="utf-8")
        self.locator_path = self.base / "locator.json"
        self.write_locator()

    def write_locator(self, **overrides) -> None:
        locator = {
            "work_id": "one-piece",
            "kind": "manga",
            "chapter": 15,
            "page": self.page,
            "sha256": "",
            "progress_source": "komga:" + READ_PROGRESS.format(book_id=self.book_id),
        }
        locator.update(overrides)
        if locator.get("sha256") in ("", None):
            locator["sha256"] = canonical_digest(locator)
        self.locator_path.write_text(json.dumps(locator), encoding="utf-8")
        self.locator = locator

    def env(self, *, apply: bool = False, key: str | None = None) -> dict[str, str]:
        result = os.environ.copy()
        result["AL_VUELO_KOMGA_BASE_URL"] = f"http://127.0.0.1:{self.server.server_port}"
        if key is None:
            key = self.key
        if key:
            result["AL_VUELO_KOMGA_API_KEY"] = key
        else:
            result.pop("AL_VUELO_KOMGA_API_KEY", None)
        if apply:
            result["AL_VUELO_VAULT_WRITE"] = "1"
        else:
            result.pop("AL_VUELO_VAULT_WRITE", None)
        result["AL_VUELO_TEST_MARKER"] = str(self.marker)
        result["PYTHONPATH"] = os.pathsep.join(
            [str(self.modules), result.get("PYTHONPATH", "")]
        )
        result["HOME"] = str(self.home)
        result["PYTHONDONTWRITEBYTECODE"] = "1"
        return result

    def run_cli(self, mode: str, *extra: str, env=None, vault=True, wrapper=False) -> subprocess.CompletedProcess:
        command = []
        if wrapper:
            command += ["bash", str(WRAPPER)]
        else:
            command += [sys.executable, str(CAPTURE)]
        command += [mode, "--locator", str(self.locator_path), "--audio", str(self.audio),
                    "--works", str(self.works_path),
                    "--whisper-module", "al_vuelo_fake_whisper"]
        if vault:
            command += ["--vault", str(self.vault)]
        command += list(extra)
        return subprocess.run(
            command, capture_output=True, text=True, check=False, env=env or self.env(apply=(mode == "--apply"))
        )

    def vault_files(self) -> list[Path]:
        return sorted(path for path in self.vault.rglob("*") if path.is_file())

    def assert_no_home_vault(self) -> None:
        self.assertFalse(list(self.home.rglob("*")), "bridge wrote under the process HOME")

    def assert_no_credential_leak(self, *texts: str) -> None:
        for text in texts:
            self.assertNotIn(self.key, text)

    def note(self, root: Path | None = None) -> Path:
        folder = (root or self.vault) / "001 - captura"
        notes = [path for path in sorted(folder.glob("*.md"))
                 if "origen: voz" in path.read_text(encoding="utf-8")]
        self.assertEqual(len(notes), 1, notes)
        return notes[0]

    def manifest_rows(self) -> list[dict]:
        path = self.vault / "anexos" / "fuentes-audio" / "manifest.jsonl"
        return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]

    def test_locator_schema_declares_contract_fields(self):
        schema = json.loads(SCHEMA.read_text(encoding="utf-8"))
        self.assertEqual(
            set(schema["required"]),
            {"work_id", "kind", "chapter", "page", "sha256", "progress_source"},
        )
        self.assertNotIn("fragment", schema["required"])
        self.assertEqual(schema["properties"]["kind"]["enum"], ["ebook", "pdf", "comic", "manga"])
        self.assertEqual(set(schema["properties"]), set(schema["required"]) | {"fragment"})

    def test_check_reads_both_komga_endpoints_without_writes(self):
        result = self.run_cli("--check")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(f"ok al-vuelo:{self.locator['sha256']}", result.stdout)
        self.assertIn("progress=37.5%", result.stdout)
        self.assertEqual(
            [path for path, _ in self.server.requests],
            [READ_PROGRESS.format(book_id=self.book_id), PROGRESSION.format(book_id=self.book_id)],
        )
        self.assertTrue(all(header for _, header in self.server.requests))
        self.assertEqual(self.vault_files(), [])
        self.assert_no_home_vault()
        self.assert_no_credential_leak(result.stdout, result.stderr)

    def test_dry_run_prints_plan_without_writes(self):
        result = self.run_cli("--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("snapshot)", result.stdout)
        self.assertIn("c15-p42.md", result.stdout)
        self.assertIn("dry-run: no files written", result.stdout)
        self.assertEqual(self.vault_files(), [])
        self.assert_no_home_vault()
        self.assert_no_credential_leak(result.stdout, result.stderr)

    def test_apply_writes_note_snapshot_manifest_and_uses_existing_pipeline(self):
        result = self.run_cli("--apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.marker.is_file(), "existing ASR script was not invoked")
        self.assertIn(
            f"es base {self.audio} credential=False",
            self.marker.read_text(encoding="utf-8"),
        )

        note = self.note()
        text = note.read_text(encoding="utf-8")
        self.assertIn('origen: voz', text)
        self.assertIn('work_id: one-piece', text)
        self.assertIn('author: "Eiichiro Oda"', text)
        self.assertIn('chapter: 15', text)
        self.assertIn('page: 42', text)
        self.assertIn(f'sha256: {self.locator["sha256"]}', text)
        self.assertIn("progress_source: komga:/api/v1/books/42/read-progress", text)
        self.assertIn('> [!idea]+', text)
        self.assertIn('[00:00:00] Bla bla bla bla.', text)
        self.assertIn('[00:00:03] Idea.', text)
        self.assertIn('- [!]', text)
        self.assertIn('sin OCR ni visión', text)

        self.assertTrue((self.vault / "anexos" / "fuentes-audio" / "one-piece-c15-p42.md").is_file())
        self.assertTrue((self.vault / "anexos" / "fuentes-audio" / "one-piece-c15-p42.worksheet.md").is_file())
        rows = self.manifest_rows()
        self.assertEqual(len(rows), 2)
        capture_row = rows[1]
        self.assertEqual(capture_row["schema"], "al-vuelo/v1")
        self.assertEqual(capture_row["work_id"], "one-piece")
        self.assertEqual(capture_row["chapter"], 15)
        self.assertEqual(capture_row["page"], 42)
        self.assertEqual(capture_row["locator_sha256"], self.locator["sha256"])
        self.assertEqual(capture_row["progress_percentage"], self.percentage)
        self.assertEqual(capture_row["color"], "idea")
        self.assertEqual(capture_row["note"], str(note.relative_to(self.vault)))
        self.assert_no_home_vault()
        self.assert_no_credential_leak(text, result.stdout, result.stderr,
                                       *(path.read_text(encoding="utf-8") for path in self.vault_files()))
        self.assertEqual(
            [path for path, _ in self.server.requests],
            [READ_PROGRESS.format(book_id=self.book_id), PROGRESSION.format(book_id=self.book_id)],
        )

    def test_comic_and_manga_are_page_plus_spoken_idea(self):
        for work_id, kind, fragment in (("watchmen", "comic", "viñeta 3"), ("one-piece", "manga", None)):
            with self.subTest(kind=kind):
                overrides = {"work_id": work_id, "kind": kind}
                if fragment:
                    overrides["fragment"] = fragment
                self.write_locator(**overrides)
                alt_vault = self.base / f"vault-{kind}"
                (alt_vault / "001 - captura").mkdir(parents=True)
                result = self.run_cli(
                    "--apply",
                    "--vault", str(alt_vault),
                    env=self.env(apply=True),
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                text = self.note(alt_vault).read_text(encoding="utf-8")
                self.assertIn(f'kind: {kind}', text)
                self.assertIn('sin OCR ni visión', text)
                self.assertIn('[00:00:03] Idea.', text)
                if fragment:
                    self.assertIn('fragment:', text)
                    self.assertIn(fragment, text)
                else:
                    self.assertNotIn('fragment:', text)
        self.assert_no_home_vault()

    def test_ebook_and_pdf_locators_are_accepted(self):
        for work_id, kind in (("sapiens", "ebook"), ("paper-book", "pdf")):
            with self.subTest(kind=kind):
                self.write_locator(work_id=work_id, kind=kind)
                result = self.run_cli("--check")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"kind={kind}", result.stdout)
        self.assertEqual(self.vault_files(), [])

    def test_fail_closed_missing_locator(self):
        missing = self.base / "absent.json"
        result = self.run_cli("--apply", "--locator", str(missing), env=self.env(apply=True))
        self.assertEqual(result.returncode, 2)
        self.assertIn("locator", result.stderr.lower())
        self.assertEqual(self.server.requests, [])
        self.assertEqual(self.vault_files(), [])
        self.assert_no_home_vault()

    def test_fail_closed_unregistered_work(self):
        self.write_locator(work_id="not-in-registry")
        result = self.run_cli("--apply", env=self.env(apply=True))
        self.assertEqual(result.returncode, 3)
        self.assertIn("unregistered work", result.stderr)
        self.assertEqual(self.server.requests, [])
        self.assertEqual(self.vault_files(), [])

    def test_fail_closed_locator_digest_mismatch_and_bad_kind(self):
        self.write_locator(sha256="0" * 64)
        mismatch = self.run_cli("--apply", env=self.env(apply=True))
        self.assertEqual(mismatch.returncode, 2)
        self.assertIn("sha256 mismatch", mismatch.stderr)
        self.write_locator(kind="novel")
        invalid = self.run_cli("--check")
        self.assertEqual(invalid.returncode, 2)
        self.assertIn("kind", invalid.stderr)
        self.assertEqual(self.server.requests, [])
        self.assertEqual(self.vault_files(), [])

    def test_fail_closed_missing_or_rejected_credential(self):
        missing = self.run_cli("--check", env=self.env(key=""))
        self.assertEqual(missing.returncode, 2)
        self.assertIn("AL_VUELO_KOMGA_API_KEY", missing.stderr)
        self.assertEqual(self.server.requests, [])

        rejected = self.run_cli("--check", env=self.env(key=secrets.token_hex(16)))
        self.assertEqual(rejected.returncode, 4)
        self.assertIn("HTTP 401", rejected.stderr)
        self.assert_no_credential_leak(rejected.stdout, rejected.stderr)
        self.assertEqual(self.vault_files(), [])

    def test_fail_closed_progress_mismatch(self):
        self.server.page = 9
        self.server.percentage = 6.0
        result = self.run_cli("--apply", env=self.env(apply=True))
        self.assertEqual(result.returncode, 4)
        self.assertIn("progress", result.stderr.lower())
        self.assertEqual(self.vault_files(), [])
        self.assert_no_home_vault()

    def test_apply_requires_explicit_write_grant_and_explicit_vault(self):
        no_grant = self.run_cli("--apply", env=self.env(apply=False))
        self.assertEqual(no_grant.returncode, 2)
        self.assertIn("AL_VUELO_VAULT_WRITE", no_grant.stderr)
        self.assertEqual(self.server.requests, [])

        no_vault = self.run_cli("--apply", env=self.env(apply=True), vault=False)
        self.assertNotEqual(no_vault.returncode, 0)
        self.assertEqual(self.vault_files(), [])
        self.assert_no_home_vault()

    def test_wrapper_dispatches_and_has_no_credential_flag(self):
        result = self.run_cli("--check", wrapper=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("ok al-vuelo:", result.stdout)
        rejected = self.run_cli(
            "--check", "--api-key", secrets.token_hex(8), wrapper=True
        )
        self.assertNotEqual(rejected.returncode, 0)
        self.assertIn("unrecognized arguments", rejected.stderr)
        self.assert_no_credential_leak(result.stdout, result.stderr, rejected.stdout, rejected.stderr)

    def test_docs_and_plan_declare_boundaries(self):
        convention = CONVENTION.read_text(encoding="utf-8")
        guide = GUIDE.read_text(encoding="utf-8")
        plan = PLAN.read_text(encoding="utf-8")
        for text in (convention, guide, plan):
            self.assertIn("--check", text)
            self.assertIn("--dry-run", text)
            self.assertIn("--apply", text)
        for text in (convention, guide):
            self.assertIn("AL_VUELO_KOMGA_API_KEY", text)
            self.assertIn("sin OCR", text)


if __name__ == "__main__":
    unittest.main()
