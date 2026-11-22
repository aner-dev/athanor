#!/usr/bin/env python3
"""Regression probes for the ABS v2.38.0 collection contract and AMA uploader.

Offline only: mocked urllib, no credential material, no live API and no writes
outside a fresh system temp directory. Covers S2 and S4.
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


def load(name, rel):
    spec = importlib.util.spec_from_file_location(name, REPO / rel)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class CollectionContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.applier = load("abs_enrich_contract_probe", "scripts/abs-metadata-enrich.py")

    def setUp(self):
        self.collections, self.calls = [], []

    def client(self):
        outer = self

        class Client:
            def get(self, path):
                outer.calls.append(("GET", path, None))
                return {"collections": outer.collections}

            def post_json(self, path, payload):
                outer.calls.append(("POST", path, dict(payload)))
                if path == "/api/collections":
                    assert set(payload) == {"name", "libraryId", "books"}
                    assert payload["libraryId"] == "lib-real"
                    assert payload["books"] == ["itm-real"]
                    collection = {"id": "col-real", "name": payload["name"],
                                  "libraryId": payload["libraryId"],
                                  "books": [{"id": b} for b in payload["books"]]}
                    outer.collections.append(collection)
                    return collection
                assert path == "/api/collections/col-real/book"
                assert payload == {"id": "itm-real"}
                outer.collections[0]["books"].append({"id": payload["id"]})
                return {}

            def delete(self, path):
                outer.calls.append(("DELETE", path, None))
                assert path == "/api/collections/col-real/book/itm-real"
                outer.collections[0]["books"] = []
                return {}

        return Client()

    def test_create_add_remove_contract(self):
        self.assertEqual(self.applier.apply_collections(
            self.client(), "itm-real", ["AMA Audiolibros"], False,
            library_id="lib-real"), (1, 0, 0))
        self.assertEqual(self.calls, [
            ("GET", "/api/collections", None),
            ("POST", "/api/collections", {"name": "AMA Audiolibros",
             "libraryId": "lib-real", "books": ["itm-real"]})])
        self.collections[0]["books"] = []
        self.assertEqual(self.applier.apply_collections(
            self.client(), "itm-real", ["AMA Audiolibros"], False), (0, 1, 0))
        self.assertEqual(self.applier.apply_collections(
            self.client(), "itm-real", [], True), (0, 0, 1))

    def test_create_without_library_id_fails_closed(self):
        with self.assertRaisesRegex(self.applier.SpecError,
                                    "collection creation needs the resolved library id"):
            self.applier.apply_collections(self.client(), "itm-real",
                                           ["AMA Audiolibros"], False)
        self.assertEqual([c for c in self.calls if c[0] != "GET"], [])


class UploaderTests(unittest.TestCase):
    TOKEN = "SENTINEL-DO-NOT-PRINT"

    def setUp(self):
        self.uploader = load("abs_upload_probe", "scripts/abs-batch-upload.py")
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.downloads = Path(self.tmp.name) / "downloads"
        self.downloads.mkdir()
        (self.downloads / "4PyyBCRpco8.mp3").write_bytes(b"audio-bytes-0123456789")
        self.spec = Path(self.tmp.name) / "probe-title.json"
        self.spec.write_text(json.dumps({"metadata": {"title": "Wen-tzu"},
            "paths": ["/audiobooks/AMA Audiolibros/Wen-tzu.mp3"],
            "provenance": [{"role": "source-dump",
                            "url": "https://www.youtube.com/watch?v=4PyyBCRpco8"}]}))

    def invoke(self, totals, timeout=2, env=None):
        calls = []

        class Response:
            def __init__(self, body):
                self.body = body

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

            def read(self):
                return self.body

        def fake(req, timeout=None):
            calls.append((req.get_method(), req.full_url,
                          dict(req.header_items()), req.data))
            path = req.full_url.split("abs.invalid", 1)[1]
            if path == "/api/libraries":
                return Response(json.dumps({"libraries": [{"id": "lib-real",
                    "name": "audiobooks", "folders": [{"id": "folder-real"}]}]}).encode())
            if path.startswith("/api/libraries/lib-real/items?"):
                return Response(json.dumps({"total": totals.pop(0)}).encode())
            if path == "/api/upload":
                return Response(b"{}")
            if path == "/api/libraries/lib-real/scan":
                return Response(b"plain-text-scan-response-is-not-json")
            raise AssertionError(path)

        out, err = io.StringIO(), io.StringIO()
        argv = ["--url", "https://abs.invalid", "--downloads", str(self.downloads),
                "--timeout", str(timeout), "--spec", str(self.spec)]
        with mock.patch.object(self.uploader.urllib.request, "urlopen", fake), \
             mock.patch.object(self.uploader.time, "sleep", lambda _s: None), \
             mock.patch.dict(self.uploader.os.environ,
                             {"ABS_API_KEY": self.TOKEN} if env is None else env,
                             clear=True):
            with redirect_stdout(out), redirect_stderr(err):
                try:
                    code, message = self.uploader.main(argv), None
                except self.uploader.UploadError as exc:
                    code, message = None, str(exc)
        return code, message, calls, out.getvalue(), err.getvalue()

    def test_upload_verifies_count_and_never_leaks_token(self):
        code, message, calls, out, err = self.invoke([3, 3, 7])
        self.assertEqual((code, message), (0, None), err)
        self.assertIn("verified 1 item(s): 3 -> 7", out)
        self.assertNotIn(self.TOKEN, out + err + self.spec.read_text())
        self.assertTrue(all(h.get("Authorization") == "Bearer " + self.TOKEN
                            for _, _, h, _ in calls))
        uploads = [c for c in calls if c[1].endswith("/api/upload")]
        self.assertEqual(len(uploads), 1)
        self.assertIn(b'filename="4PyyBCRpco8.mp3"', uploads[0][3])
        self.assertTrue(any(c[0] == "POST" and c[1].endswith("/scan") for c in calls))
        self.assertEqual([p.name for p in self.downloads.iterdir()],
                         ["4PyyBCRpco8.mp3"])

    def test_uses_spec_path_suffix_for_local_audio(self):
        (self.downloads / "NS8I5GjTVpA.opus").write_bytes(b"opus-bytes")
        self.spec.write_text(json.dumps({"metadata": {"title": "La República"},
            "paths": ["/audiobooks/AMA Audiolibros/La Republica.opus"],
            "provenance": [{"role": "source-dump",
                            "url": "https://www.youtube.com/watch?v=NS8I5GjTVpA"}]}))
        code, message, calls, out, err = self.invoke([3, 3, 4])
        self.assertEqual((code, message), (0, None), err)
        uploads = [c for c in calls if c[1].endswith("/api/upload")]
        self.assertIn(b'filename="NS8I5GjTVpA.opus"', uploads[0][3])

    def test_no_growth_fails_closed(self):
        code, message, _calls, out, err = self.invoke([3, 3, 3])
        self.assertEqual(message, "scan completed but library total grew 0 of 1")
        self.assertNotIn(self.TOKEN, message + out + err)

    def test_missing_token_exits_two_without_requests(self):
        code, _message, calls, _out, err = self.invoke([], env={})
        self.assertEqual(code, 2)
        self.assertEqual(err,
            "abs-batch-upload: ABS_API_KEY is required (host-plane only)\n")
        self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
