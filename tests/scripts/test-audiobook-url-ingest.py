#!/usr/bin/env python3
"""Offline tests for the URL->ABS wrapper. No network, cluster or credentials."""

import importlib.util
import io
import json
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path
from types import SimpleNamespace

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "audiobook-url-ingest.py"
URL = "https://www.youtube.com/watch?v=NS8I5GjTVpA"
INFO = {
    "id": "NS8I5GjTVpA",
    "channel": "AMA Audiolibros",
    "channel_id": "UCjgHGAoDMD0ERDJctpem1vA",
    "title": "Platón - La República (Audiolibro Completo en Español)",
    "description": "Audiolibro en español. Platón y La República.",
    "tags": ["platón", "la republica", "audiolibro"],
    "duration": 61491.0,
    "thumbnail": "https://img.invalid/thumb.jpg",
    "webpage_url": URL,
}
NOW = datetime(2026, 11, 21, 12, 0, tzinfo=timezone.utc)


def load_module():
    spec = importlib.util.spec_from_file_location("audiobook_url_ingest_under_test", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class FakeRunner:
    def __init__(self, work):
        self.work = Path(work)
        self.calls = []

    def run(self, argv, capture=True):
        self.calls.append(list(map(str, argv)))
        joined = " ".join(map(str, argv))
        if "yt-dlp" in argv and "--dump-single-json" in argv:
            return SimpleNamespace(returncode=0, stdout=json.dumps(INFO), stderr="")
        if "yt-dlp" in argv:
            downloads = self.work / "downloads"
            downloads.mkdir(parents=True, exist_ok=True)
            (downloads / "NS8I5GjTVpA.webm").write_bytes(b"source")
            return SimpleNamespace(returncode=0, stdout="", stderr="")
        if "abs-audio-optimize.py" in joined:
            downloads = self.work / "downloads"
            downloads.mkdir(parents=True, exist_ok=True)
            (downloads / "NS8I5GjTVpA.opus").write_bytes(b"opus")
            return SimpleNamespace(returncode=0, stdout="optimized", stderr="")
        if "ffprobe" in argv:
            if "-select_streams" in argv:
                return SimpleNamespace(returncode=0, stdout="opus\n", stderr="")
            return SimpleNamespace(returncode=0, stdout=json.dumps(
                {"format": {"size": 12345, "duration": 61491.0}}), stderr="")
        if "ffmpeg" in argv and "thumb.webp" in joined:
            target = Path(argv[-1])
            target.write_bytes(b"\xff\xd8\xffconverted-jpeg")
            return SimpleNamespace(returncode=0, stdout="", stderr="")
        return SimpleNamespace(returncode=0, stdout="ok", stderr="")


class FallbackRunner(FakeRunner):
    def run(self, argv, capture=True):
        if "bestaudio/best" in " ".join(map(str, argv)):
            self.calls.append(list(map(str, argv)))
            return SimpleNamespace(returncode=1, stdout="", stderr="HTTP Error 403")
        return super().run(argv, capture=capture)


class FakeAbs:
    def __init__(self, existing=None):
        self.existing = existing or []
        self.uploaded = False

    def libraries(self):
        return {"libraries": [{"id": "lib-1", "name": "audiobooks",
                               "folders": [{"id": "folder-1"}]}]}

    def library_items(self, library_id):
        rows = list(self.existing)
        if self.uploaded:
            rows.append({"id": "item-1",
                         "media": {"metadata": {"title": "La República"}}})
        return {"results": rows}

    def collections(self):
        return {"collections": [{"id": "col-1", "name": "AMA Audiolibros",
                                  "books": [{"id": "item-1"}]}]}

    def item(self, item_id):
        return {
            "id": item_id,
            "media": {
                "metadata": {"title": "La República"},
                "audioFiles": [{"codec": "opus", "duration": 61491.0,
                                "metadata": {"size": 12345}}],
                "coverPath": "/metadata/items/item-1/cover.jpg",
            },
        }


class UrlIngestTests(unittest.TestCase):
    def setUp(self):
        self.mod = load_module()
        self.tmp = tempfile.TemporaryDirectory(prefix="url-ingest-test-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.work = self.root / "work"
        self.titles = self.root / "titles"
        self.out, self.err = io.StringIO(), io.StringIO()

    def call(self, argv, runner=None, client=None, fetch=None):
        return self.mod.main(
            argv, runner=runner, client=client,
            fetch=fetch or (lambda _u: b"\xff\xd8\xfffake"),
            stdout=self.out, stderr=self.err, now=NOW,
            work=self.work, title_root=self.titles,
        )

    def test_splits_en_dash_and_strips_narration_suffix(self):
        author, title = self.mod.split_source_title(
            "Platón – Critón o del deber (Un diálogo sobre la ley) Audiolibro narrado por Artur Mas"
        )
        self.assertEqual(author, "Platón")
        self.assertEqual(title, "Critón o del deber")

    def test_dry_run_makes_no_calls(self):
        runner = FakeRunner(self.work)
        rc = self.call(["--dry-run", URL], runner=runner, client=FakeAbs())
        self.assertEqual(rc, 0, self.err.getvalue())
        self.assertEqual(len(runner.calls), 2)  # dump + discover --check
        self.assertIn("--check", runner.calls[1])
        self.assertNotIn("abs-batch-upload.py", " ".join(" ".join(c) for c in runner.calls))
        self.assertIn("dry-run", self.out.getvalue())

    def test_apply_uploads_enriches_and_verifies(self):
        runner = FakeRunner(self.work)
        client = FakeAbs()
        # The uploader call marks the fake client as having a new item.
        original_run = runner.run
        def run(argv, capture=True):
            result = original_run(argv, capture=capture)
            if "abs-batch-upload.py" in " ".join(map(str, argv)):
                client.uploaded = True
            return result
        runner.run = run
        rc = self.call(["--apply", "--audio-mode", "encode", "--json", URL], runner=runner, client=client)
        self.assertEqual(rc, 0, self.err.getvalue())
        joined = "\n".join(" ".join(c) for c in runner.calls)
        self.assertIn("abs-metadata-discover.py", joined)
        self.assertIn("abs-audio-optimize.py", joined)
        self.assertIn("--preset opus40", joined)
        self.assertIn("abs-batch-upload.py", joined)
        self.assertIn("abs-metadata-enrich.py", joined)
        payload = json.loads(self.out.getvalue().strip().splitlines()[-1])
        self.assertEqual(payload["items"][0]["item_id"], "item-1")
        self.assertEqual(payload["items"][0]["title"], "La República")

    def test_duplicate_title_fails_before_any_write(self):
        runner = FakeRunner(self.work)
        client = FakeAbs(existing=[{"id": "old",
                                    "media": {"metadata": {"title": "La República"}}}])
        rc = self.call(["--apply", "--audio-mode", "encode", URL], runner=runner, client=client)
        self.assertEqual(rc, 1)
        self.assertEqual(len(runner.calls), 1)
        self.assertIn("--dump-single-json", runner.calls[0])
        self.assertIn("refusing duplicate", self.err.getvalue())

    def test_duplicate_within_batch_fails_before_second_download(self):
        runner = FakeRunner(self.work)
        rc = self.call(["--apply", "--audio-mode", "encode", URL, URL], runner=runner, client=FakeAbs())
        self.assertEqual(rc, 1)
        downloads = [c for c in runner.calls if "-f" in c and "bestaudio/best" in c]
        self.assertEqual(len(downloads), 1)
        dumps = [c for c in runner.calls if "--dump-single-json" in c]
        self.assertEqual(len(dumps), 2)
        self.assertIn("refusing duplicate", self.err.getvalue())

    def test_hls_fallback_after_403(self):
        runner = FallbackRunner(self.work)
        client = FakeAbs()
        original_run = runner.run
        def run(argv, capture=True):
            result = original_run(argv, capture=capture)
            if "abs-batch-upload.py" in " ".join(map(str, argv)):
                client.uploaded = True
            return result
        runner.run = run
        rc = self.call(["--apply", "--audio-mode", "encode", URL], runner=runner, client=client)
        self.assertEqual(rc, 0, self.err.getvalue())
        joined = " ".join(" ".join(c) for c in runner.calls)
        self.assertIn("bestaudio/best", joined)
        self.assertIn("-f 140/bestaudio", joined)

    def test_existing_opus_is_reused_without_redownload(self):
        downloads = self.work / "downloads"
        downloads.mkdir(parents=True, exist_ok=True)
        (downloads / "NS8I5GjTVpA.opus").write_bytes(b"existing opus")
        runner = FakeRunner(self.work)
        client = FakeAbs()
        original_run = runner.run
        def run(argv, capture=True):
            result = original_run(argv, capture=capture)
            if "abs-batch-upload.py" in " ".join(map(str, argv)):
                client.uploaded = True
            return result
        runner.run = run
        rc = self.call(["--apply", "--audio-mode", "encode", URL], runner=runner, client=client)
        self.assertEqual(rc, 0, self.err.getvalue())
        joined = " ".join(" ".join(c) for c in runner.calls)
        self.assertNotIn("bestaudio/best", joined)
        self.assertIn("ffprobe", joined)

    def test_default_audio_mode_copies_source_without_optimizer(self):
        runner = FakeRunner(self.work)
        client = FakeAbs()
        original_run = runner.run
        def run(argv, capture=True):
            result = original_run(argv, capture=capture)
            if "abs-batch-upload.py" in " ".join(map(str, argv)):
                client.uploaded = True
            return result
        runner.run = run
        rc = self.call(["--apply", URL], runner=runner, client=client)
        self.assertEqual(rc, 0, self.err.getvalue())
        joined = " ".join(" ".join(c) for c in runner.calls)
        self.assertNotIn("abs-audio-optimize.py", joined)
        specs = [json.loads(p.read_text(encoding="utf-8"))
                 for p in self.titles.glob("*/title.json")]
        self.assertTrue(any(s["paths"][0].endswith(".webm") for s in specs))

    def test_webp_thumbnail_is_converted_to_jpeg(self):
        runner = FakeRunner(self.work)
        client = FakeAbs()
        original_run = runner.run
        def run(argv, capture=True):
            result = original_run(argv, capture=capture)
            if "abs-batch-upload.py" in " ".join(map(str, argv)):
                client.uploaded = True
            return result
        runner.run = run
        webp = b"RIFF" + b"\x00\x00\x00\x00" + b"WEBPVP8 fake"
        rc = self.call(["--apply", "--audio-mode", "encode", URL], runner=runner, client=client, fetch=lambda _u: webp)
        self.assertEqual(rc, 0, self.err.getvalue())
        covers = list(self.titles.glob("*/cover.jpg"))
        self.assertEqual(len(covers), 1)
        self.assertTrue(covers[0].read_bytes().startswith(b"\xff\xd8\xff"))

    def test_apply_with_dry_run_does_not_mutate(self):
        runner = FakeRunner(self.work)
        rc = self.call(["--apply", "--audio-mode", "encode", "--dry-run", URL], runner=runner, client=FakeAbs())
        self.assertEqual(rc, 0, self.err.getvalue())
        joined = " ".join(" ".join(c) for c in runner.calls)
        self.assertNotIn("abs-batch-upload.py", joined)
        self.assertNotIn("abs-metadata-enrich.py", joined)


if __name__ == "__main__":
    unittest.main()
