#!/usr/bin/env python3
"""Offline probes for the productized ABS audio replacement applier.

No live ABS, no encoder and no credential material: urlopen, subprocess and
sleep are injected fakes, and every file lives in a fresh system temp dir.
Covers T2 / S2-S4 of odd/tasks/abs-audio-standard.md.
"""

import hashlib
import importlib.util
import io
import json
import subprocess
import sys
import tempfile
import zipfile
import unittest
import urllib.error
from contextlib import contextmanager, nullcontext, redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock
from urllib.parse import urlsplit

sys.dont_write_bytecode = True

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "abs-audio-apply.py"
TOKEN = "SENTINEL-DO-NOT-PRINT"


def load():
    spec = importlib.util.spec_from_file_location("abs_audio_apply", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Response:
    """urlopen context manager whose read() honours the streaming chunk size."""

    def __init__(self, body):
        self.body = body if isinstance(body, bytes) else json.dumps(body).encode("utf-8")

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def read(self, size=-1):
        if size is None or size < 0:
            chunk, self.body = self.body, b""
        else:
            chunk, self.body = self.body[:size], self.body[size:]
        return chunk


class FakeABS:
    """Minimal ABS surface: item, download, upload, scan, collections."""

    def __init__(self, title, old_id, new_id, current_size, new_size,
                 *, download_bytes=None, delete_body=b"", scan_body=b"",
                 new_codec="opus", new_duration=1000.0, current_status=200):
        self.title = title
        self.old_id = old_id
        self.new_id = new_id
        self.current_size = current_size
        self.new_size = new_size
        self.download_bytes = (b"x" * current_size if download_bytes is None
                               else download_bytes)
        self.delete_body = delete_body
        self.scan_body = scan_body
        self.new_codec = new_codec
        self.new_duration = new_duration
        self.current_status = current_status
        self.calls = []
        self.collections = [{"id": "col-real", "name": "AMA Audiolibros",
                             "books": [{"id": old_id}]}]

    def current_item(self):
        return {"id": self.old_id, "title": self.title,
                "media": {"metadata": {"title": self.title},
                          "audioFiles": [{"metadata": {"size": self.current_size}}]}}

    def new_item(self):
        return {"id": self.new_id, "title": self.title,
                "media": {"metadata": {"title": self.title},
                          "audioFiles": [{"codec": self.new_codec,
                                          "duration": self.new_duration,
                                          "metadata": {"size": self.new_size}}]}}

    def handle(self, req, timeout=None):
        method = req.get_method()
        parts = urlsplit(req.full_url)
        path, query = parts.path, parts.query
        self.calls.append((method, path, query, dict(req.header_items()), req.data))

        if method == "GET" and path == f"/api/items/{self.old_id}":
            if self.current_status == 404:
                raise urllib.error.HTTPError(req.full_url, 404, "Not Found", {}, None)
            return Response(self.current_item())
        if method == "GET" and path == f"/api/items/{self.old_id}/download":
            return Response(self.download_bytes)
        if method == "DELETE" and path == f"/api/items/{self.old_id}":
            return Response(self.delete_body)
        if method == "GET" and path == "/api/libraries":
            return Response({"libraries": [{"id": "lib-real", "name": "audiobooks",
                                            "folders": [{"id": "folder-real"}]}]})
        if method == "POST" and path == "/api/upload":
            return Response(b"{}")
        if method == "POST" and path == "/api/libraries/lib-real/scan":
            return Response(self.scan_body)
        if method == "GET" and path == "/api/libraries/lib-real/items":
            return Response({"total": 1, "results": [
                {"id": self.new_id, "title": self.title,
                 "media": {"metadata": {"title": self.title}}}]})
        if method == "GET" and path == f"/api/items/{self.new_id}":
            return Response(self.new_item())
        if method == "GET" and path == "/api/collections":
            return Response({"collections": self.collections})
        if method == "DELETE" and path.startswith("/api/collections/col-real/book/"):
            stale = path.rsplit("/", 1)[1]
            self.collections[0]["books"] = [
                b for b in self.collections[0]["books"] if b["id"] != stale]
            return Response(b"")
        if method == "POST" and path == "/api/collections/col-real/book":
            payload = json.loads(req.data)
            self.collections[0]["books"].append({"id": payload["id"]})
            return Response(b"{}")
        raise AssertionError(f"unexpected API call: {method} {req.full_url}")


class ApplyTests(unittest.TestCase):
    def setUp(self):
        self.module = load()
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.title = "Los 53 Sutras de Buda"
        self.old_id = "old-item-id"
        self.new_id = "new-item-id"
        self.current_size = 100
        self.after_size = 250
        self.audio = self.root / "NJ0FkMyv1fw.opus"
        self.audio.write_bytes(b"o" * self.after_size)
        self.spec_path = self.root / "title.json"
        self.spec = {
            "metadata": {"title": self.title},
            "abs_item_id": self.old_id,
            "paths": ["/audiobooks/Los 53 Sutras de Buda/NJ0FkMyv1fw.mp3"],
            "collections": ["AMA Audiolibros"],
            "provenance": [{"role": "source-dump",
                            "url": "https://www.youtube.com/watch?v=NJ0FkMyv1fw",
                            "sha256": "a" * 64}],
        }
        self.spec_path.write_text(json.dumps(self.spec), encoding="utf-8")
        self.backup = self.root / "backup"
        self.backup.mkdir()
        self.fake = FakeABS(self.title, self.old_id, self.new_id,
                            self.current_size, self.after_size)

    def invoke(self, *, fake=None, applier_outputs=None, argv=None, env=None):
        fake = fake or self.fake
        outputs = list(applier_outputs or ["apply: 2 updated / 3 unchanged\n",
                                           "apply: 0 updated / 5 unchanged\n"])
        run_calls = []

        def fake_run(cmd, **kwargs):
            run_calls.append((list(cmd), kwargs))
            if "abs-metadata-enrich.py" in " ".join(cmd):
                return subprocess.CompletedProcess(cmd, 0, outputs.pop(0), "")
            if cmd[0] == "ffprobe":
                return subprocess.CompletedProcess(cmd, 0, "1000.0\n", "")
            raise AssertionError(f"unexpected subprocess: {cmd}")

        args = argv or ["--item", f"{self.spec_path}={self.audio}",
                        "--backup-dir", str(self.backup),
                        "--url", "https://abs.invalid", "--apply"]
        environment = env if env is not None else {"ABS_API_KEY": TOKEN}
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(self.module.urllib.request, "urlopen", fake.handle), \
             mock.patch.object(self.module.subprocess, "run", fake_run), \
             mock.patch.object(self.module.time, "sleep", lambda _s: None), \
             redirect_stdout(out), redirect_stderr(err):
            code = self.module.main(args, env=environment)
        return code, out.getvalue(), err.getvalue(), fake.calls, run_calls

    def test_dry_run_writes_nothing(self):
        before = self.spec_path.read_text(encoding="utf-8")
        code, out, err, calls, run_calls = self.invoke(
            argv=["--item", f"{self.spec_path}={self.audio}",
                  "--backup-dir", str(self.backup), "--url", "https://abs.invalid"])
        self.assertEqual(code, 0, err)
        self.assertTrue(all(method == "GET" for method, *_ in calls))
        self.assertEqual(list(self.backup.iterdir()), [])
        self.assertEqual(self.spec_path.read_text(encoding="utf-8"), before)
        self.assertEqual(run_calls, [])
        self.assertIn("dry-run", out)
        self.assertIn(self.title, out)
        self.assertNotIn(TOKEN, out + err)

    def test_apply_completes_and_never_leaks_token(self):
        code, out, err, calls, run_calls = self.invoke()
        self.assertEqual(code, 0, err)
        text = out + err + self.spec_path.read_text(encoding="utf-8")
        for path in self.backup.iterdir():
            text += path.read_text(encoding="utf-8", errors="replace")
        self.assertNotIn(TOKEN, text)
        self.assertTrue(all(header.get("Authorization") == "Bearer " + TOKEN
                            for _, _, _, header, _ in calls))
        self.assertTrue(all(TOKEN not in " ".join(cmd) for cmd, _ in run_calls))
        self.assertIn("VERIFY", out)
        self.assertIn("COLLECTION", out)

    def test_second_pass_rejects_multi_digit_update_count(self):
        code, out, err, _calls, _runs = self.invoke(
            applier_outputs=["apply: 2 updated / 3 unchanged\n",
                             "apply: 10 updated / 0 unchanged\n"])
        self.assertEqual(code, 1)
        self.assertIn("idempotent", err)
        self.assertNotIn(TOKEN, err)

    def test_guard_mismatch_fails_closed_before_delete(self):
        self.fake.download_bytes = b"x" * (self.current_size - 1)
        before = self.spec_path.read_text(encoding="utf-8")
        code, out, err, calls, _ = self.invoke()
        self.assertEqual(code, 1)
        self.assertIn("guard", err)
        self.assertFalse(any(method == "DELETE" or path == "/api/upload"
                             for method, path, *_ in calls))
        self.assertEqual(self.spec_path.read_text(encoding="utf-8"), before)
        backups = [p for p in self.backup.iterdir() if "manifest" not in p.name]
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].stat().st_size, self.current_size - 1)
        manifest = json.loads(next(p for p in self.backup.iterdir()
                                   if "manifest" in p.name).read_text())
        self.assertFalse(manifest["guard_matches"])

    def test_empty_delete_and_scan_bodies_are_tolerated(self):
        self.fake.delete_body = b""
        self.fake.scan_body = b"plain text scan response is not JSON"
        code, _out, err, calls, _ = self.invoke()
        self.assertEqual(code, 0, err)
        self.assertIn(("DELETE", f"/api/items/{self.old_id}", "hard=1"),
                      [(m, p, q) for m, p, q, *_ in calls])
        self.assertTrue(any(m == "POST" and p == "/api/libraries/lib-real/scan"
                            for m, p, *_ in calls))

    def test_backup_manifest_and_order_precede_hard_delete(self):
        code, _out, err, calls, _ = self.invoke()
        self.assertEqual(code, 0, err)
        download_at = next(i for i, (m, p, *_ ) in enumerate(calls)
                           if m == "GET" and p.endswith("/download"))
        delete_at = next(i for i, (m, p, q, *_ ) in enumerate(calls)
                         if m == "DELETE" and p == f"/api/items/{self.old_id}")
        self.assertLess(download_at, delete_at)
        manifest = json.loads(next(p for p in self.backup.iterdir()
                                   if "manifest" in p.name).read_text())
        self.assertEqual(manifest["sha256"], hashlib.sha256(b"x" * self.current_size).hexdigest())
        self.assertEqual(manifest["bytes"], self.current_size)
        self.assertEqual(manifest["measured_bytes"], self.current_size)
        self.assertTrue(manifest["guard_matches"])
        self.assertEqual(manifest["item_id"], self.old_id)

    def test_collection_fix_removes_stale_id_and_adds_new_id(self):
        code, _out, err, calls, _ = self.invoke()
        self.assertEqual(code, 0, err)
        self.assertIn(("DELETE", "/api/collections/col-real/book/old-item-id", ""),
                      [(m, p, q) for m, p, q, *_ in calls])
        posts = [(p, json.loads(data)) for m, p, _q, _h, data in calls
                 if m == "POST" and p == "/api/collections/col-real/book"]
        self.assertEqual(posts, [("/api/collections/col-real/book",
                                  {"id": self.new_id})])
        self.assertEqual(self.fake.collections[0]["books"], [{"id": self.new_id}])

    def test_spec_records_one_pass_provenance_and_new_path(self):
        code, _out, err, _calls, _ = self.invoke()
        self.assertEqual(code, 0, err)
        spec = json.loads(self.spec_path.read_text(encoding="utf-8"))
        self.assertEqual(spec["abs_item_id"], self.new_id)
        self.assertEqual(spec["paths"],
                         ["/audiobooks/Los 53 Sutras de Buda/NJ0FkMyv1fw.opus"])
        entry = [p for p in spec["provenance"] if p.get("preset") == "opus40"]
        self.assertEqual(len(entry), 1)
        self.assertEqual(entry[0]["role"], "audio-optimization")
        self.assertTrue(entry[0]["one_pass"])
        self.assertEqual(entry[0]["before_bytes"], self.current_size)
        self.assertEqual(entry[0]["after_bytes"], self.after_size)
        self.assertEqual(entry[0]["output_sha256"],
                         hashlib.sha256(self.audio.read_bytes()).hexdigest())
        self.assertEqual(entry[0]["script"], "scripts/abs-audio-apply.py")
        self.assertRegex(entry[0]["script_sha256"], r"^[0-9a-f]{64}$")
        self.assertRegex(entry[0]["retrieved_at"], r"^\d{4}-\d{2}-\d{2}$")

    def test_applier_runs_twice_and_second_pass_must_be_noop(self):
        code, _out, err, _calls, run_calls = self.invoke()
        self.assertEqual(code, 0, err)
        applies = [cmd for cmd, _ in run_calls
                   if "abs-metadata-enrich.py" in " ".join(cmd)]
        self.assertEqual(len(applies), 2)
        self.assertTrue(all("--apply" in cmd for cmd in applies))
        self.assertTrue(all("--title" in cmd for cmd in applies))
        self.assertTrue(all(TOKEN not in " ".join(cmd) for cmd in applies))

        self.spec_path.write_text(json.dumps(self.spec), encoding="utf-8")
        backup = self.root / "backup-nonidempotent"
        backup.mkdir()
        argv = ["--item", f"{self.spec_path}={self.audio}",
                "--backup-dir", str(backup),
                "--url", "https://abs.invalid", "--apply"]
        fake = FakeABS(self.title, self.old_id, self.new_id,
                       self.current_size, self.after_size)
        non_idempotent = self.invoke(fake=fake, argv=argv,
                                     applier_outputs=["apply: 2 updated\n",
                                                      "apply: 1 updated\n"])
        self.assertEqual(non_idempotent[0], 1)
        self.assertIn("idempotent", non_idempotent[2])

    def test_final_verification_rejects_bad_codec_size_and_duration(self):
        for field, value, needle in (("new_codec", "mp3", "codec"),
                                     ("new_size", self.after_size - 1, "size"),
                                     ("new_duration", 998.0, "duration")):
            with self.subTest(field=field):
                overrides = {field: value}
                fake = FakeABS(self.title, self.old_id, self.new_id,
                               self.current_size,
                               overrides.get("new_size", self.after_size),
                               **{k: v for k, v in overrides.items()
                                  if k != "new_size"})
                backup = self.root / f"backup-{field}"
                backup.mkdir()
                argv = ["--item", f"{self.spec_path}={self.audio}",
                        "--backup-dir", str(backup),
                        "--url", "https://abs.invalid", "--apply"]
                code, _out, err, calls, run_calls = self.invoke(fake=fake, argv=argv)
                self.assertEqual(code, 1)
                self.assertIn(needle, err)
                self.assertFalse(any("abs-metadata-enrich.py" in " ".join(cmd)
                                     for cmd, _ in run_calls))
                self.assertTrue(any(p == f"/api/items/{self.new_id}"
                                    for m, p, *_ in calls if m == "GET"))

    def test_missing_current_item_fails_closed(self):
        fake = FakeABS(self.title, self.old_id, self.new_id,
                       self.current_size, self.after_size, current_status=404)
        before = self.spec_path.read_text(encoding="utf-8")
        code, _out, err, calls, _ = self.invoke(fake=fake)
        self.assertEqual(code, 1)
        self.assertIn("HTTP 404", err)
        self.assertEqual(self.spec_path.read_text(encoding="utf-8"), before)
        self.assertEqual(list(self.backup.iterdir()), [])
        self.assertFalse(any(m != "GET" for m, *_ in calls))


class SourceCopyGuardTests(unittest.TestCase):
    def setUp(self):
        self.module = load()
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.backup = self.root / "backups"
        self.backup.mkdir()
        self.audio = self.root / "NS8I5GjTVpA.webm"
        self.audio.write_bytes(b"native-source-bytes")
        self.sha = hashlib.sha256(self.audio.read_bytes()).hexdigest()
        (self.backup / f"{self.audio.name}.manifest.json").write_text(
            json.dumps({"input_sha256": self.sha}), encoding="utf-8")

    def test_refuses_opus_input(self):
        stale = self.root / "NS8I5GjTVpA.opus"
        stale.write_bytes(b"old-lossy")
        with self.assertRaises(self.module.ApplyError):
            self.module.verify_source_copy(stale, self.backup)

    def test_refuses_changed_source_bytes(self):
        self.audio.write_bytes(b"different-bytes")
        with self.assertRaises(self.module.ApplyError):
            self.module.verify_source_copy(self.audio, self.backup)

    def test_accepts_manifest_proven_source(self):
        self.assertEqual(self.module.verify_source_copy(self.audio, self.backup), self.sha)

    def test_download_backup_unwraps_abs_zip(self):
        payload = b"current-opus-bytes"
        zipped = io.BytesIO()
        with zipfile.ZipFile(zipped, "w") as archive:
            archive.writestr("old.opus", payload)

        class ZipClient:
            def download_stream(self, _path):
                return nullcontext(io.BytesIO(zipped.getvalue()))

        item = {"id": "item-zip", "title": "Zip Title", "size": len(payload)}
        manifest = self.module.download_backup(ZipClient(), item,
                                               self.root / "zip-backups")
        self.assertTrue(manifest["guard_matches"])
        self.assertEqual((self.root / "zip-backups" / "item-zip.audio").read_bytes(),
                         payload)

    def test_update_spec_records_source_sha_and_native_suffix(self):
        spec_path = self.root / "title.json"
        spec = {
            "metadata": {"title": "La República"},
            "paths": ["/audiobooks/AMA Audiolibros/old.opus"],
            "provenance": [{"role": "source-dump",
                            "url": "https://www.youtube.com/watch?v=NS8I5GjTVpA"}],
        }
        spec_path.write_text(json.dumps(spec), encoding="utf-8")
        new_rel = self.module.update_spec(spec_path, spec, "new-id", self.audio, 123,
                                          "source-copy", self.sha)
        self.assertTrue(new_rel.endswith(".webm"))
        written = json.loads(spec_path.read_text(encoding="utf-8"))
        entry = written["provenance"][-1]
        self.assertEqual(entry["preset"], "source-copy")
        self.assertFalse(entry["one_pass"])
        self.assertEqual(entry["source_audio_sha256"], self.sha)


if __name__ == "__main__":
    unittest.main()
