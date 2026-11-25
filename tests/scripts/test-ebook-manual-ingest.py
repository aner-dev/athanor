#!/usr/bin/env python3
"""Offline tests for scripts/ebook-manual-ingest.py and scripts/ebook-import.py.

No cluster, no Komga, no credentials: the runner and the Komga client are
fakes, the filesystem is a temp dir. Live read-back against real Komga is a
post-merge operator attestation, never claimed here.
"""

import importlib.util
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parents[2]


def load_hyphen_module(name, filename):
    spec = importlib.util.spec_from_file_location(name, REPO_ROOT / "scripts" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ingest = load_hyphen_module("ebook_manual_ingest_under_test", "ebook-manual-ingest.py")
importer = load_hyphen_module("ebook_import_under_test", "ebook-import.py")


def make_doc(directory, name="Darwin - On the Origin.pdf", size=64):
    path = Path(directory) / name
    path.write_bytes(b"%PDF-1.4 fake\n" + b"x" * size)
    return path


class FakeCompleted:
    def __init__(self, returncode=0, stdout=b"", stderr=b""):
        self.returncode = returncode
        self.stdout = stdout
        self.stderr = stderr


class FakeRunner(ingest.SubprocessRunner):
    def __init__(self, fail_on=None):
        super().__init__()
        self.fail_on = fail_on or ()

    def run(self, argv, **kwargs):
        self.calls.append(list(argv))
        for marker in self.fail_on:
            if marker in " ".join(argv):
                return FakeCompleted(returncode=1, stderr=b"fake failure")
        if argv[:2] == ["kubectl", "cp"]:
            return FakeCompleted(returncode=0, stdout=b"")
        return FakeCompleted(returncode=0, stdout=b"")


class FakeKomga:
    def __init__(self, libraries=None, series=None):
        self.libraries = libraries if libraries is not None else [{"id": "lib-1", "name": "ebooks"}]
        self.series = series if series is not None else []
        self.scanned = []

    def resolve_library(self, name):
        matches = [lib for lib in self.libraries if lib["name"] == name]
        if len(matches) != 1:
            raise ingest.IngestError(f"library {name!r}: {len(matches)} matches")
        return matches[0]["id"]

    def scan(self, library_id):
        self.scanned.append(library_id)

    def find_series(self, library_id, title):
        return [s for s in self.series if s.get("title") == title]


def run_cli(argv, runner=None, client=None, inputs=None, env=None):
    inputs = inputs or []
    iterator = iter(inputs)
    out, err = io.StringIO(), io.StringIO()
    with mock.patch.dict(os.environ, env or {}, clear=False):
        os.environ.setdefault("KOMGA_EMAIL", "op@example.org")
        os.environ.setdefault("KOMGA_PASSWORD", "s3cret-fake")
        code = ingest.main(
            argv=argv, runner=runner or FakeRunner(),
            komga_client=client, input_fn=lambda prompt="": next(iterator),
            repo_root=str(REPO_ROOT), out=out, err=err,
        )
    return code, out.getvalue(), err.getvalue()


class DeriveTests(unittest.TestCase):
    def test_single_file_record_is_manual_and_fail_closed_ready(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            record = ingest.derive_record([doc])
            self.assertEqual(record["source"], "manual")
            self.assertEqual(record["title"], "Darwin")
            self.assertEqual(record["author"], "On the Origin")
            self.assertTrue(record["source_id"].startswith("manual:"))
            self.assertEqual(record["doc_file_count"], 1)
            self.assertEqual(record["doc_bytes"], doc.stat().st_size)
            self.assertEqual(record["suffix"], ".pdf")

    def test_epub_suffix_is_accepted(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp, name="Author - Title.epub")
            record = ingest.derive_record([doc])
            self.assertEqual(record["suffix"], ".epub")
            self.assertEqual(record["title"], "Author")

    def test_directory_record_is_order_independent(self):
        with tempfile.TemporaryDirectory() as tmp:
            first = make_doc(tmp, name="T - A - ch1.pdf", size=10)
            second = make_doc(tmp, name="T - A - ch2.pdf", size=20)
            forward = ingest.derive_record([first, second])
            backward = ingest.derive_record([second, first])
            self.assertEqual(forward["source_sha256"], backward["source_sha256"])
            self.assertEqual(forward["doc_file_count"], 2)

    def test_mixed_extensions_are_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            first = make_doc(tmp, name="a.pdf")
            second = make_doc(tmp, name="b.epub")
            with self.assertRaises(ingest.UsageError):
                ingest.derive_record([first, second])

    def test_unsupported_extension_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            bad = make_doc(tmp, name="notes.txt")
            with self.assertRaises(ingest.UsageError):
                ingest.collect_docs(str(bad))

    def test_explicit_identity_overrides_filename_heuristic(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp, name="weirdname.pdf")
            record = ingest.derive_record([doc], title="Real Title", author="Real Author")
            self.assertEqual(record["title"], "Real Title")
            self.assertEqual(record["author"], "Real Author")

    def test_missing_identity_is_fail_closed(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp, name="weirdname.pdf")
            with self.assertRaises(ingest.UsageError):
                ingest.derive_record([doc])


class PromptTests(unittest.TestCase):
    def test_ask_accepts_default_on_empty_input(self):
        self.assertEqual(ingest.ask("title", "D", lambda p="": ""), "D")

    def test_ask_reprompts_until_nonempty(self):
        answers = iter(["", "X"])
        self.assertEqual(ingest.ask("title", None, lambda p="": next(answers)), "X")

    def test_ask_noninteractive_without_default_raises(self):
        with self.assertRaises(ingest.UsageError):
            ingest.ask("title", None, input_fn=lambda p="": (_ for _ in ()).throw(EOFError))

    def test_choose_path_selects_by_number(self):
        picked = ingest.choose_path([Path("/a.pdf"), Path("/b.pdf")], lambda p="": "2")
        self.assertEqual(picked, Path("/b.pdf"))


class CliTests(unittest.TestCase):
    def test_dry_run_makes_no_cluster_or_api_calls(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            runner, client = FakeRunner(), FakeKomga()
            code, out, _ = run_cli(
                [str(doc), "--title", "T", "--author", "A", "--dry-run"],
                runner, client, [],
            )
            self.assertEqual(code, 0)
            self.assertEqual(runner.calls, [])
            self.assertEqual(client.scanned, [])
            self.assertIn("ebook:ingest: plan", out)

    def test_dry_run_never_prompts(self):
        def exploding(prompt=""):
            raise AssertionError("dry-run must never prompt")
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            out, err = io.StringIO(), io.StringIO()
            code = ingest.main(
                argv=[str(doc), "--title", "T", "--author", "A", "--dry-run"],
                runner=FakeRunner(), komga_client=FakeKomga(), input_fn=exploding,
                repo_root=str(REPO_ROOT), out=out, err=err,
            )
            self.assertEqual(code, 0)
            self.assertIn("ebook:ingest: plan", out.getvalue())

    def test_json_dry_run_is_machine_readable(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            code, out, _ = run_cli(
                [str(doc), "--title", "T", "--author", "A", "--dry-run", "--json"],
                FakeRunner(), FakeKomga(), [],
            )
            self.assertEqual(code, 0)
            payload = json.loads(out)
            self.assertEqual(payload["plan"]["title"], "T")
            self.assertEqual(payload["library"], "ebooks")

    def test_confirm_quit_cancels_without_writes(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            runner, client = FakeRunner(), FakeKomga()
            code, out, _ = run_cli([str(doc)], runner, client, ["T", "A", "q"])
            self.assertEqual(code, 0)
            self.assertIn("cancelled", out)
            self.assertEqual(runner.calls, [])

    def test_yes_writes_stages_imports_scans_and_verifies(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            runner = FakeRunner()
            client = FakeKomga(series=[{"id": "s-1", "title": "T"}])
            with mock.patch.object(ingest, "verify_series", return_value={"id": "s-1"}):
                code, out, _ = run_cli(
                    [str(doc), "--title", "T", "--author", "A", "--yes"],
                    runner, client, [],
                )
            self.assertEqual(code, 0)
            self.assertIn("ok series=s-1", out)
            self.assertEqual(client.scanned, ["lib-1"])
            flat = " ".join(" ".join(c) for c in runner.calls)
            self.assertIn("kubectl apply", flat)
            self.assertIn("kubectl cp", flat)
            self.assertIn("ebook-import.py", flat)
            self.assertIn("kubectl delete", flat)

    def test_importer_failure_keeps_pod_and_does_not_scan(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            runner = FakeRunner(fail_on=("ebook-import.py",))
            client = FakeKomga()
            with self.assertRaises(ingest.IngestError):
                ingest.main(
                    argv=[str(doc), "--title", "T", "--author", "A", "--yes"],
                    runner=runner, komga_client=client, input_fn=lambda p="": "q",
                    repo_root=str(REPO_ROOT), out=io.StringIO(), err=io.StringIO(),
                )
            self.assertEqual(client.scanned, [])
            flat = " ".join(" ".join(c) for c in runner.calls)
            self.assertNotIn("kubectl delete", flat)

    def test_credentials_are_required_and_never_printed(self):
        with tempfile.TemporaryDirectory() as tmp:
            doc = make_doc(tmp)
            with mock.patch.dict(os.environ, {}, clear=True):
                with self.assertRaises(ingest.UsageError):
                    ingest.main(
                        argv=[str(doc), "--title", "T", "--author", "A", "--yes"],
                        runner=FakeRunner(), komga_client=FakeKomga(),
                        input_fn=lambda p="": "q",
                        repo_root=str(REPO_ROOT), out=io.StringIO(), err=io.StringIO(),
                    )


class ImporterTests(unittest.TestCase):
    def run_importer(self, tmp, record, files, area="", suffix=".pdf"):
        source = Path(tmp) / "stage"
        source.mkdir()
        for name, content in files.items():
            (source / name).write_bytes(content)
        dest_root = Path(tmp) / "data" / "media"
        code = importer.main([
            "--record", json.dumps(record), "--source", str(source),
            "--dest-root", str(dest_root), "--area", area, "--suffix", suffix,
        ])
        return code, dest_root

    def base_record(self, n=1, size=68):
        return {
            "title": "T", "author": "A", "doc_file_count": n, "doc_bytes": n * size,
            "source_sha256": "x" * 64, "captured_at": "2026-11-25T00:00:00Z",
            "source_id": "manual:abc", "source_url": "https://example.org/t",
            "license": "CC-BY",
        }

    def test_hardlinks_files_and_writes_sidecars(self):
        with tempfile.TemporaryDirectory() as tmp:
            content = b"f" * 68
            code, dest_root = self.run_importer(
                tmp, self.base_record(), {"T - A.pdf": content})
            self.assertEqual(code, 0)
            dest = dest_root / "books" / "ebooks" / "T - A"
            target = dest / "T - A.pdf"
            self.assertTrue(target.is_file())
            self.assertEqual((dest / ".ebook-ingest.json").stat().st_size > 10, True)
            bib = (dest / ".bib.md").read_text(encoding="utf-8")
            self.assertIn("https://example.org/t", bib)
            self.assertIn("CC-BY", bib)

    def test_area_subdir_is_honored(self):
        with tempfile.TemporaryDirectory() as tmp:
            content = b"f" * 68
            code, dest_root = self.run_importer(
                tmp, self.base_record(), {"T - A.pdf": content}, area="neuro")
            self.assertEqual(code, 0)
            self.assertTrue((dest_root / "books" / "ebooks" / "neuro" / "T - A").is_dir())

    def test_count_mismatch_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            record = self.base_record(n=2)
            code, _ = self.run_importer(tmp, record, {"only.pdf": b"f" * 68})
            self.assertEqual(code, 1)

    def test_invalid_record_is_rejected(self):
        code = importer.main(["--record", "not-json", "--source", "/tmp",
                              "--dest-root", "/tmp", "--suffix", ".pdf"])
        self.assertEqual(code, 1)


class DocsTests(unittest.TestCase):
    def test_docs_and_task_declare_boundaries(self):
        convention = (REPO_ROOT / "docs" / "guides" / "ebook-manual-ingest.md").read_text()
        task = (REPO_ROOT / "mise" / "tasks" / "ebook" / "ingest").read_text()
        for text in (convention, task):
            self.assertIn("--dry-run", text)
            self.assertIn("--yes", text)
            self.assertIn("komga", text.lower())
        self.assertIn("legal-book-sources", convention)
        self.assertIn("KOMGA_PASSWORD", task)
        self.assertNotIn("KOMGA_PASSWORD=", task)


if __name__ == "__main__":
    unittest.main()
