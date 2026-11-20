#!/usr/bin/env python3
"""Offline tests for the thin ABS audio optimization harness.

No live ffmpeg, no ABS API and no credential: subprocesses and urlopen are
injected as fakes. Covers S3/S4 of odd/tasks/abs-audio-optimization.md.
"""

import importlib.util
import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "abs-audio-optimize.py"


def load():
    spec = importlib.util.spec_from_file_location("abs_audio_optimize", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class HarnessTests(unittest.TestCase):
    def setUp(self):
        self.module = load()
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.audio = self.root / "book.mp3"
        self.audio.write_bytes(b"original-audio-bytes")
        self.backup = self.root / "backup"
        self.backup.mkdir()

    def probe(self, duration=1000.0, size=100000, channels=2):
        return {"duration": duration, "size": size, "channels": channels, "bit_rate": 128000}

    def test_plan_is_pure_and_preserves_stem(self):
        plan = self.module.plan(self.audio, "opus32", source=None,
                                probe=self.probe())
        self.assertEqual(plan["input"], str(self.audio))
        self.assertEqual(plan["output"], str(self.root / "book.opus"))
        self.assertEqual(plan["preset"], "opus32")
        self.assertFalse(plan["one_pass"])
        self.assertEqual(self.audio.read_bytes(), b"original-audio-bytes")

    def test_plan_marks_one_pass_when_source_is_supplied(self):
        source = self.root / "source.webm"
        source.write_bytes(b"webm")
        plan = self.module.plan(self.audio, "opus48", source=source,
                                probe=self.probe())
        self.assertTrue(plan["one_pass"])
        self.assertEqual(plan["source"], str(source))

    def test_check_output_rejects_truncation_and_no_saving(self):
        before = self.probe(duration=1000.0, size=100000)
        truncated = self.probe(duration=300.0, size=30000)
        larger = self.probe(duration=1000.0, size=200000)
        good = self.probe(duration=1000.2, size=25000)
        self.assertIn("duration", " ".join(self.module.check_output(before, truncated)))
        self.assertIn("size", " ".join(self.module.check_output(before, larger)))
        self.assertEqual(self.module.check_output(before, good), [])

    def test_dry_run_writes_nothing(self):
        def fake_run(cmd, **kwargs):
            if cmd[0] == "ffprobe":
                return mock.Mock(returncode=0, stdout=json.dumps({
                    "format": {"duration": "1000", "size": "100000", "bit_rate": "128000"},
                    "streams": [{"channels": 2}]}))
            raise AssertionError("ffmpeg must not run on dry-run")

        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            result = self.module.optimize(self.audio, "opus32", self.backup,
                                          run=fake_run, dry_run=True)
        self.assertFalse(result["applied"])
        self.assertFalse(list(self.backup.iterdir()))
        self.assertFalse((self.root / "book.opus").exists())
        self.assertIn("book.opus", out.getvalue())

    def test_apply_backs_up_before_atomic_replace(self):
        events = []

        def fake_run(cmd, **kwargs):
            events.append(cmd[0])
            if cmd[0] == "ffprobe":
                return mock.Mock(returncode=0, stdout=json.dumps({
                    "format": {"duration": "1000", "size": "100000", "bit_rate": "128000"},
                    "streams": [{"channels": 2}]}))
            if cmd[0] == "ffmpeg":
                Path(cmd[-1]).write_bytes(b"encoded-opus-bytes")
                return mock.Mock(returncode=0, stdout="", stderr="")
            raise AssertionError(cmd)

        # The second ffprobe (output) reports the encoded file's smaller size.
        sizes = iter(["100000", "25000"])
        def run_with_sizes(cmd, **kwargs):
            events.append(cmd[0])
            if cmd[0] == "ffprobe":
                payload = {"format": {"duration": "1000.1", "size": next(sizes),
                                      "bit_rate": "20000"},
                           "streams": [{"channels": 1}]}
                return mock.Mock(returncode=0, stdout=json.dumps(payload))
            return fake_run(cmd, **kwargs)

        with redirect_stdout(io.StringIO()):
            result = self.module.optimize(self.audio, "opus32", self.backup,
                                          run=run_with_sizes)
        self.assertTrue(result["applied"])
        self.assertEqual((self.root / "book.opus").read_bytes(), b"encoded-opus-bytes")
        backups = [p for p in self.backup.glob("book.mp3.*")
                   if "manifest" not in p.name]
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_bytes(), b"original-audio-bytes")
        manifest = json.loads((self.backup / "book.mp3.manifest.json").read_text())
        self.assertEqual(manifest["preset"], "opus32")
        self.assertFalse(manifest["one_pass"])
        self.assertIn("ffprobe", events)
        self.assertIn("ffmpeg", events)

    def test_apply_fails_closed_on_truncated_output(self):
        state = {"encoded": False}

        def run_truncated(cmd, **kwargs):
            payload = {"format": {"duration": "1000", "size": "100000",
                                  "bit_rate": "128000"},
                       "streams": [{"channels": 2}]}
            if cmd[0] == "ffmpeg":
                Path(cmd[-1]).write_bytes(b"partial")
                state["encoded"] = True
            elif state["encoded"]:
                payload["format"]["duration"] = "300"
                payload["format"]["size"] = "30000"
            return mock.Mock(returncode=0, stdout=json.dumps(payload))

        with redirect_stdout(io.StringIO()), \
             self.assertRaisesRegex(self.module.OptimizeError, "duration"):
            self.module.optimize(self.audio, "opus32", self.backup,
                                 run=run_truncated)
        self.assertEqual(self.audio.read_bytes(), b"original-audio-bytes")
        self.assertFalse((self.root / "book.opus").exists())
        # The backup is intentionally kept when conversion fails: it is the safety net.
        self.assertEqual(len([p for p in self.backup.iterdir()
                              if "manifest" not in p.name]), 1)

    def test_ffmpeg_failure_propagates_stderr(self):
        def failing_run(cmd, **kwargs):
            if cmd[0] == "ffprobe":
                return mock.Mock(returncode=0, stdout=json.dumps({
                    "format": {"duration": "1000", "size": "100000"},
                    "streams": [{"channels": 2}]}))
            return mock.Mock(returncode=1, stdout="", stderr="Unable to find a suitable output format")

        with self.assertRaisesRegex(self.module.OptimizeError,
                                    "suitable output format"):
            with redirect_stdout(io.StringIO()):
                self.module.optimize(self.audio, "opus32", self.backup,
                                     run=failing_run)
        self.assertEqual(self.audio.read_bytes(), b"original-audio-bytes")
        self.assertFalse((self.root / "book.opus").exists())

    def test_abs_item_probe_never_prints_token(self):
        token = "SENTINEL-DO-NOT-PRINT"
        responses = [
            {"libraries": [{"id": "lib1", "name": "audiobooks"}]},
            {"total": 1, "results": [{"id": "itm1", "path": "/audiobooks/book.opus"}]},
            {"id": "itm1", "media": {"audioFiles": [
                {"duration": 1000.2, "metadata": {"size": 25000}}]}},
        ]
        calls = []

        class Response:
            def __init__(self, body):
                self.body = json.dumps(body).encode()

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

            def read(self):
                return self.body

        def fake_urlopen(req, timeout=None):
            calls.append((req.full_url, dict(req.header_items())))
            return Response(responses[len(calls) - 1])

        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(self.module.urllib.request, "urlopen", fake_urlopen), \
             redirect_stdout(out), redirect_stderr(err):
            item = self.module.abs_item_probe("https://abs.invalid", token,
                                              "audiobooks", "/audiobooks/book.opus")
        self.assertEqual(item["id"], "itm1")
        self.assertEqual(item["duration"], 1000.2)
        self.assertNotIn(token, out.getvalue() + err.getvalue())
        self.assertTrue(all(h.get("Authorization") == "Bearer " + token
                            for _, h in calls))


class Preset40Tests(unittest.TestCase):
    """S1/S4: the operator-selected one-pass preset must be available and default."""

    def setUp(self):
        spec = importlib.util.spec_from_file_location("abs_audio_optimize_40", SCRIPT)
        self.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.module)

    def test_opus40_registered_with_expected_args(self):
        preset = self.module.PRESETS["opus40"]
        self.assertEqual(preset["ext"], ".opus")
        self.assertIn("libopus", preset["args"])
        self.assertIn("40k", preset["args"])
        self.assertIn("-ac", preset["args"])
        self.assertIn("1", preset["args"])

    def test_cli_defaults_to_opus40(self):
        with mock.patch.object(self.module, "optimize",
                               return_value={"applied": False}) as optimize:
            code = self.module.main(["--input", "book.mp3",
                                     "--backup-dir", "backup", "--dry-run"])
        self.assertEqual(code, 0)
        self.assertEqual(optimize.call_args.args[1], "opus40")


class IndependentSpecProbeTests(unittest.TestCase):
    """Extra fail-closed probes from the fresh review."""

    def setUp(self):
        spec = importlib.util.spec_from_file_location("abs_audio_optimize_probe", SCRIPT)
        self.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.module)
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.audio = self.root / "book.mp3"
        self.audio.write_bytes(b"ORIGINAL")
        self.backup = self.root / "backup"
        self.backup.mkdir()

    def test_probe_failure_fails_closed(self):
        bad = mock.Mock(returncode=1, stdout="", stderr="probe exploded")
        with redirect_stdout(io.StringIO()), \
             self.assertRaisesRegex(self.module.OptimizeError, "ffprobe failed"):
            self.module.optimize(self.audio, "opus32", self.backup,
                                 run=lambda *a, **k: bad)
        self.assertEqual(self.audio.read_bytes(), b"ORIGINAL")
        self.assertEqual(list(self.backup.iterdir()), [])

    def test_forbidden_preset_rejected_before_writes(self):
        with self.assertRaisesRegex(self.module.OptimizeError, "unknown preset"):
            self.module.plan(self.audio, "xhe-aac", None,
                             {"duration": 1.0, "size": 10, "channels": 2})
        self.assertEqual(self.audio.read_bytes(), b"ORIGINAL")


if __name__ == "__main__":
    unittest.main()
