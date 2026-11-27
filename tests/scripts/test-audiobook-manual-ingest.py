#!/usr/bin/env python3
"""Offline tests for the ergonomic manual audiobook ingest orchestrator.

No cluster, no ABS API, no secrets. Runner and ABS client are injected fakes so
every observable effect (argv, manifest, scan, read-back, cleanup, output) is
asserted through the public CLI.
"""

import hashlib
import importlib.util
import io
import json
import os
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path
from types import SimpleNamespace

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "audiobook-manual-ingest.py"
NOW = datetime(2026, 11, 21, 12, 34, 56, tzinfo=timezone.utc)


def load_module():
    spec = importlib.util.spec_from_file_location("audiobook_manual_ingest_under_test", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class FakeRunner:
    def __init__(self, importer_stdout=None, importer_rc=0):
        self.calls = []
        self.importer_stdout = importer_stdout or json.dumps({
            "destination": "/data/media/audiobooks/T - A",
            "linked_count": 1,
            "linked_bytes": 3,
        })
        self.importer_rc = importer_rc

    def run(self, argv, input_text=None, capture=False):
        self.calls.append({"argv": list(map(str, argv)), "input": input_text, "capture": capture})
        joined = " ".join(map(str, argv))
        if "free-audiobook-import.py" in joined:
            return SimpleNamespace(returncode=self.importer_rc,
                                   stdout=self.importer_stdout if self.importer_rc == 0 else "",
                                   stderr="" if self.importer_rc == 0 else "injected importer failure")
        return SimpleNamespace(returncode=0, stdout="", stderr="")


class FailingCleanupRunner(FakeRunner):
    def run(self, argv, input_text=None, capture=False):
        result = super().run(argv, input_text=input_text, capture=capture)
        if "delete" in argv and "pod" in argv:
            return SimpleNamespace(returncode=1, stdout="", stderr="cleanup failed")
        return result


class FakeAbs:
    def __init__(self, item=None):
        self.detail = item or {"id": "item-1", "media": {"metadata": {"title": "T"}}}
        self.scan_calls = []
        self.item_calls = []

    def libraries(self):
        return [{"id": "lib-1", "name": "audiobooks"}]

    def scan(self, library_id):
        self.scan_calls.append(library_id)

    def library_items(self, library_id):
        return [{"id": "item-1", "media": {"metadata": {"title": "T"}}}]

    def item(self, item_id):
        self.item_calls.append(item_id)
        return self.detail


class DeriveTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="audiobook-manual-derive-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def test_single_file_record_is_manual_and_fail_closed_ready(self):
        path = self.root / "T - A.m4b"
        path.write_bytes(b"abc")
        mod = load_module()
        rec = mod.derive_record([path], now=NOW)
        self.assertEqual(rec["source"], "manual")
        self.assertEqual(rec["source_id"], "manual:" + hashlib.sha256(b"abc").hexdigest()[:12])
        self.assertEqual(rec["source_sha256"], hashlib.sha256(b"abc").hexdigest())
        self.assertEqual(rec["audio_bytes"], 3)
        self.assertEqual(rec["audio_file_count"], 1)
        self.assertEqual(rec["captured_at"], "2026-11-21T12:34:56Z")
        self.assertEqual(rec["title"], "T")
        self.assertEqual(rec["author"], "A")
        self.assertEqual(rec["license_url"], "local-manual")

    def test_directory_record_is_order_independent(self):
        a = self.root / "01 - one.mp3"
        b = self.root / "02 - two.mp3"
        a.write_bytes(b"one")
        b.write_bytes(b"two")
        mod = load_module()
        first = mod.derive_record([a, b], now=NOW)
        second = mod.derive_record([b, a], now=NOW)
        self.assertEqual(first, second)
        self.assertEqual(first["audio_bytes"], 6)
        self.assertEqual(first["audio_file_count"], 2)

    def test_mixed_extensions_are_rejected(self):
        (self.root / "one.mp3").write_bytes(b"one")
        (self.root / "two.m4b").write_bytes(b"two")
        mod = load_module()
        with self.assertRaises(mod.UsageError):
            mod.audio_suffix(mod.collect_audio(self.root))

    def test_unsupported_extension_is_rejected(self):
        path = self.root / "notes.wav"
        path.write_bytes(b"x")
        mod = load_module()
        with self.assertRaises(mod.IngestError):
            mod.derive_record([path], now=NOW)

    def test_explicit_identity_overrides_filename_heuristic(self):
        path = self.root / "T - A.m4b"
        path.write_bytes(b"abc")
        mod = load_module()
        rec = mod.derive_record([path], title="Real Title", author="Real Author", now=NOW)
        self.assertEqual((rec["title"], rec["author"]), ("Real Title", "Real Author"))


class PromptTests(unittest.TestCase):
    def setUp(self):
        self.mod = load_module()

    def test_ask_accepts_default_on_empty_input(self):
        answers = iter([""])
        self.assertEqual(self.mod.ask("Title", default="Default", input_fn=lambda _: next(answers)), "Default")

    def test_ask_reprompts_until_nonempty(self):
        answers = iter(["", "Ada"])
        self.assertEqual(self.mod.ask("Author", input_fn=lambda _: next(answers)), "Ada")

    def test_ask_noninteractive_without_default_raises(self):
        def eof(_):
            raise EOFError
        with self.assertRaises(self.mod.IngestError):
            self.mod.ask("Author", input_fn=eof)

    def test_choose_path_selects_by_number(self):
        answers = iter(["2"])
        chosen = self.mod.choose_path(["one.m4b", "two.m4b"], input_fn=lambda _: next(answers))
        self.assertEqual(chosen, "two.m4b")


class CliTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="audiobook-manual-cli-")
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / "T - A.m4b"
        self.path.write_bytes(b"abc")
        self.mod = load_module()

    def run_cli(self, argv, runner=None, abs_client=None, input_fn=None, env_token="test-token"):
        out, err = io.StringIO(), io.StringIO()
        fake_runner = runner or FakeRunner()
        fake_abs = abs_client or FakeAbs()
        rc = self.mod.main(
            argv,
            runner=fake_runner,
            abs_client=fake_abs,
            input_fn=input_fn or (lambda _: ""),
            stdout=out,
            stderr=err,
            now=NOW,
            token=env_token,
        )
        return rc, out.getvalue(), err.getvalue(), fake_runner, fake_abs

    def test_dry_run_makes_no_cluster_or_api_calls(self):
        rc, out, err, runner, abs_client = self.run_cli(
            ["--dry-run", "--title", "T", "--author", "A", str(self.path)]
        )
        self.assertEqual(rc, 0, err)
        self.assertEqual(runner.calls, [])
        self.assertEqual(abs_client.scan_calls, [])
        self.assertIn("/data/media/audiobooks/T - A", out)
        self.assertIn("dry-run", out)

    def test_dry_run_never_prompts(self):
        def eof(_):
            raise EOFError
        rc, out, err, runner, _ = self.run_cli(["--dry-run", str(self.path)], input_fn=eof)
        self.assertEqual(rc, 0, err)
        self.assertEqual(runner.calls, [])
        self.assertIn("dry-run", out)

    def test_confirm_inspect_repeats_plan_then_writes(self):
        answers = iter(["i", "w"])
        rc, out, err, runner, _ = self.run_cli(
            ["--title", "T", "--author", "A", "--source-id", "manual:test",
             "--license", "local-manual", str(self.path)],
            input_fn=lambda _: next(answers),
        )
        self.assertEqual(rc, 0, err)
        self.assertEqual(out.count("destination:"), 2)

    def test_json_mode_with_inspect_keeps_stdout_machine_readable(self):
        answers = iter(["i", "w"])
        rc, out, err, runner, _ = self.run_cli(
            ["--json", "--title", "T", "--author", "A", "--source-id", "manual:test",
             "--license", "local-manual", str(self.path)],
            input_fn=lambda _: next(answers),
        )
        self.assertEqual(rc, 0, err)
        self.assertNotIn("destination:", out)
        self.assertIn("destination:", err)
        self.assertEqual(json.loads(out.strip().splitlines()[-1])["item_id"], "item-1")

    def test_yes_writes_stages_imports_scans_and_verifies(self):
        rc, out, err, runner, abs_client = self.run_cli(
            ["--yes", "--json", "--title", "T", "--author", "A", str(self.path)]
        )
        self.assertEqual(rc, 0, err)
        manifest = next(c["input"] for c in runner.calls if c["argv"][-1] == "-f" or "apply" in c["argv"])
        self.assertIn("persistentVolumeClaim", manifest)
        self.assertEqual(manifest.count("persistentVolumeClaim"), 1)
        self.assertNotIn("subPath", manifest)
        self.assertIn("bf12ecc0bea3f171d55145dd02c78b5eeb09f30ee2ac9cc2b4c9e4e8f5e30741", manifest)
        cp_dests = [c["argv"][-1] for c in runner.calls if "kubectl" in c["argv"] and "cp" in c["argv"]]
        self.assertTrue(any(str(self.path) in " ".join(c["argv"]) for c in runner.calls if "cp" in c["argv"]))
        self.assertTrue(any("record.json" in d for d in cp_dests))
        self.assertTrue(any("free-audiobook-import.py" in " ".join(c["argv"]) for c in runner.calls if "exec" in c["argv"]))
        self.assertTrue(any("--suffix" in c["argv"] and ".m4b" in c["argv"]
                            for c in runner.calls if "exec" in c["argv"]))
        self.assertEqual(abs_client.scan_calls, ["lib-1"])
        self.assertEqual(abs_client.item_calls, ["item-1"])
        self.assertTrue(any("delete" in c["argv"] and "pod" in c["argv"] for c in runner.calls))
        payload = json.loads(out.strip().splitlines()[-1])
        self.assertEqual(payload["item_id"], "item-1")
        self.assertEqual(payload["title"], "T")
        self.assertEqual(payload["destination"], "/data/media/audiobooks/T - A")

    def test_importer_failure_keeps_pod_and_does_not_scan(self):
        runner = FakeRunner(importer_rc=1)
        rc, out, err, runner, abs_client = self.run_cli(
            ["--yes", "--title", "T", "--author", "A", str(self.path)], runner=runner
        )
        self.assertEqual(rc, 1)
        self.assertEqual(abs_client.scan_calls, [])
        self.assertFalse(any("delete" in c["argv"] and "pod" in c["argv"] for c in runner.calls))
        self.assertIn("kept for diagnosis", err)

    def test_cleanup_failure_is_reported_not_hidden(self):
        rc, out, err, runner, _ = self.run_cli(
            ["--yes", "--json", "--title", "T", "--author", "A", str(self.path)],
            runner=FailingCleanupRunner(),
        )
        self.assertEqual(rc, 0, err)
        payload = json.loads(out.strip().splitlines()[-1])
        self.assertIn("INCOMPLETE", payload["pod_cleanup"])
        self.assertIn("WARNING", err)

    def test_token_is_never_printed_or_passed_in_argv(self):
        rc, out, err, runner, _ = self.run_cli(
            ["--yes", "--title", "T", "--author", "A", str(self.path)], env_token="test-token"
        )
        self.assertEqual(rc, 0, err)
        all_text = out + err + " ".join(" ".join(c["argv"]) for c in runner.calls)
        self.assertNotIn("test-token", all_text)

    def test_missing_path_without_tty_fails_closed(self):
        def eof(_):
            raise EOFError
        rc, out, err, runner, _ = self.run_cli(["--dry-run"], input_fn=eof)
        self.assertEqual(rc, 2)
        self.assertEqual(runner.calls, [])
        self.assertIn("no source", err.lower())


if __name__ == "__main__":
    unittest.main()
