#!/usr/bin/env python3
"""Offline tests for the declarative Audiobookshelf metadata applier.

No live API, no credential value and no socket: the applier is driven through
its injectable client, and the two preview modes are additionally guarded by a
socket that raises on construction.
"""

import copy
import importlib.util
import io
import json
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock
from urllib import request as url_request

# Importing the applier from scripts/ must not leave a __pycache__ in the tree.
sys.dont_write_bytecode = True

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "abs-metadata-enrich.py"
SCHEMA = REPO / "config" / "spoken-library" / "schema" / "v1.schema.json"
FIXTURE = REPO / "config" / "spoken-library" / "titles" / "tao-te-king" / "title.json"
MISE_TASK = REPO / "mise" / "tasks" / "audiobookshelf" / "metadata-enrichment"
OIDC_TASK = REPO / "mise" / "tasks" / "audiobookshelf" / "oidc-settings"

ENV = {"ABS_TOKEN": "test-token"}


def load_applier():
    spec = importlib.util.spec_from_file_location("abs_metadata_enrich", SCRIPT)
    if spec is None or spec.loader is None:
        raise AssertionError(f"applier is missing: {SCRIPT}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def delete_path(document, dotted):
    node = document
    parts = dotted.split(".")
    for part in parts[:-1]:
        node = node[part]
    del node[parts[-1]]


def fake_cover_bytes(raw: bytes) -> bytes:
    """Model ABS transcoding: keep source-specific bytes, serve a valid image."""
    body = b"\xff\xd8\xff\xe0" + raw
    return body + b"\x00" * max(0, 1024 - len(body)) + b"\xff\xd9"


class FakeClient:
    """In-memory stand-in for the small client surface the applier uses."""

    def __init__(self, base_url="https://abs.invalid", token="test-token",
                 libraries=None, items=None, collections=None):
        self.base_url = base_url
        self.token = token
        self.libraries = copy.deepcopy(libraries if libraries is not None
                                       else [{"id": "lib1", "name": "audiobooks"}])
        self.items = copy.deepcopy(items if items is not None else [{
            "id": "itm1",
            "path": "/audiobooks/tao-te-king-library.mp3",
            "media": {"metadata": {"title": "Old title"}, "coverPath": None},
        }])
        self.collections = copy.deepcopy(collections or [])
        self.cover_bytes = {}
        self.calls = []

    def get(self, path):
        self.calls.append(("GET", path, None))
        if path == "/api/libraries":
            return {"libraries": self.libraries}
        if path.endswith("/items"):
            return {"items": self.items}
        if path == "/api/collections":
            return {"collections": self.collections}
        if path.startswith("/api/items/"):
            return self.items[0]
        raise AssertionError(f"unexpected GET {path}")

    def patch_json(self, path, payload):
        self.calls.append(("PATCH", path, copy.deepcopy(payload)))
        if path.endswith("/media"):
            self.items[0]["media"]["metadata"].update(copy.deepcopy(payload["metadata"]))
        elif path.endswith("/cover"):
            self.items[0]["media"]["coverPath"] = "/metadata/items/itm1/cover.jpg"
            self.cover_bytes[path.split("/")[3]] = fake_cover_bytes(
                Path(payload["cover"]).read_bytes())
        else:
            raise AssertionError(f"unexpected PATCH {path}")

    def post_json(self, path, payload):
        self.calls.append(("POST", path, copy.deepcopy(payload)))
        if path == "/api/collections":
            assert "libraryId" in payload
            assert payload.get("books")
            new_id = f"col{len(self.collections) + 1}"
            self.collections.append({"id": new_id, "name": payload["name"],
                                     "libraryId": payload["libraryId"],
                                     "books": [{"id": b} for b in payload["books"]]})
        elif path.endswith("/book"):
            collection_id = path.split("/")[3]
            for collection in self.collections:
                if collection["id"] == collection_id:
                    collection["books"].append({"id": payload["id"]})
        else:
            raise AssertionError(f"unexpected POST {path}")

    def post_cover_file(self, path, file_path):
        self.calls.append(("POST_COVER", path, str(file_path)))
        self.items[0]["media"]["coverPath"] = "/metadata/items/itm1/cover.jpg"
        self.cover_bytes[path.split("/")[3]] = fake_cover_bytes(
            Path(file_path).read_bytes())

    def get_cover_bytes(self, path):
        self.calls.append(("GET", path, None))
        # Missing bytes model the API's 404: no cover on the item yet.
        return self.cover_bytes.get(path.split("/")[3])

    def delete(self, path):
        self.calls.append(("DELETE", path, None))
        parts = path.split("/")
        collection_id, book_id = parts[3], parts[5]
        for collection in self.collections:
            if collection["id"] == collection_id:
                collection["books"] = [book for book in collection["books"]
                                       if book.get("id") != book_id]

    def writes(self):
        return [call for call in self.calls if call[0] != "GET"]


class ApplierTests(unittest.TestCase):
    def setUp(self):
        self.applier = load_applier()
        self.schema = json.loads(SCHEMA.read_text(encoding="utf-8"))
        self.fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
        # Apply-path tests exercise the real flow: normalize the in-memory doc
        # (never the file) to a non-synthetic identity so the fail-closed
        # synthetic guard does not trip the whole suite.
        self.fixture["identity"]["p0"] = "test:enrich-fixture"
        self.fixture["provenance"] = [{
            "url": "https://example.invalid/fixture",
            "retrieved_at": "2026-11-29",
            "role": "source-dump",
        }]
        ENV["ABS_ENRICH_STATE"] = str(
            Path(tempfile.mkdtemp()) / "cover-applied.json")

    def spec(self, directory, *, metadata=None, cover=None, collections=None):
        """Write a derived spec into a tempdir; absent overrides use the fixture."""
        document = copy.deepcopy(self.fixture)
        if metadata:
            document["metadata"].update(metadata)
        if cover:
            document["cover"].update(cover)
        if collections is not None:
            document["collections"] = collections
        path = Path(directory) / "title.json"
        path.write_text(json.dumps(document, indent=2, ensure_ascii=False), encoding="utf-8")
        return path

    def run_cli(self, argv, *, client=None, env=None):
        factory = None
        if client is not None:
            factory = lambda base_url, token: client  # noqa: E731 - tiny test adapter
        stdout, stderr = io.StringIO(), io.StringIO()
        with redirect_stdout(stdout), redirect_stderr(stderr):
            code = self.applier.main(argv, client_factory=factory,
                                     env=ENV if env is None else env)
        return code, stdout.getvalue(), stderr.getvalue()

    # -- schema and fixture -------------------------------------------------

    def test_schema_accepts_fixture_and_enforces_required_fields(self):
        self.assertEqual(self.applier.validate_document(self.fixture, self.schema), [])
        # The committed file stays synthetic; the in-memory doc is normalized.
        file_fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
        self.assertEqual(file_fixture["identity"]["p0"], "synthetic:tao-te-king-fixture")

    # -- SPOKEN_LIBRARY_ROOT (private split) ----------------------------------

    def test_titles_root_defaults_to_public_and_honors_env(self):
        self.assertEqual(
            self.applier.titles_root({}),
            REPO / "config" / "spoken-library" / "titles")
        self.assertEqual(
            self.applier.titles_root({"SPOKEN_LIBRARY_ROOT": "/tmp/private-titles"}),
            Path("/tmp/private-titles"))

    def test_private_cover_mapping_resolves_and_traversal_is_rejected(self):
        directory = Path(tempfile.mkdtemp())
        slug_dir = directory / "someslug"
        slug_dir.mkdir()
        (slug_dir / "cover.jpg").write_bytes(b"cover-bytes")
        env = {"SPOKEN_LIBRARY_ROOT": str(directory)}
        mapped = self.applier._map_private_cover(
            "config/spoken-library/titles/someslug/cover.jpg", env)
        self.assertEqual(mapped, (slug_dir / "cover.jpg").resolve())
        (directory / "escape.jpg").write_bytes(b"escape")
        self.assertIsNone(self.applier._map_private_cover(
            "config/spoken-library/titles/../escape.jpg", env))
        self.assertIsNone(self.applier._map_private_cover(
            "config/spoken-library/titles/missing/cover.jpg", env))
        self.assertIsNone(self.applier._map_private_cover(
            "config/spoken-library/titles/someslug/cover.jpg", {}))

    def test_apply_refuses_the_public_synthetic_fixture(self):
        code, out, err = self.run_cli(
            ["--apply"], env={"ABS_API_KEY": "test-token"})
        self.assertEqual(code, 1)
        self.assertIn("refusing --apply of the public synthetic fixture", err)

    def test_default_title_with_private_env_missing_fails_closed(self):
        directory = Path(tempfile.mkdtemp())
        code, out, err = self.run_cli(
            ["--check"],
            env={"SPOKEN_LIBRARY_ROOT": str(directory), "ABS_API_KEY": "test-token"})
        self.assertEqual(code, 1)
        self.assertIn("holds no tao-te-king/title.json", err)

    def test_default_title_prefers_the_private_root_when_present(self):
        directory = Path(tempfile.mkdtemp())
        slug_dir = directory / "tao-te-king"
        slug_dir.mkdir()
        document = copy.deepcopy(self.fixture)
        document["cover"] = {
            "mode": "repo_file",
            "value": "tao-te-king/cover.placeholder.txt",
            "provenance": "tmp private cover",
        }
        (slug_dir / "title.json").write_text(
            json.dumps(document, ensure_ascii=False), encoding="utf-8")
        (slug_dir / "cover.placeholder.txt").write_text("tmp-cover", encoding="utf-8")
        code, out, err = self.run_cli(
            ["--check"],
            env={"SPOKEN_LIBRARY_ROOT": str(directory), "ABS_API_KEY": "test-token"})
        self.assertEqual(code, 0, err)
        self.assertIn("cover.placeholder.txt", out)
        self.assertEqual(self.fixture["library"], "audiobooks")
        self.assertEqual(self.fixture["paths"], ["/audiobooks/tao-te-king-library.mp3"])
        self.assertEqual(self.fixture["cover"]["mode"], "repo_file")

    def test_schema_rejects_missing_required_fields_and_wrong_version(self):
        for dotted in ("identity.p0", "identity.isbn", "metadata.narrators",
                       "metadata.language", "cover.mode", "pkm.dedup", "provenance"):
            with self.subTest(missing=dotted):
                document = copy.deepcopy(self.fixture)
                delete_path(document, dotted)
                with self.assertRaises(self.applier.SpecError):
                    self.applier.validate_document(document, self.schema)

        document = copy.deepcopy(self.fixture)
        document["schema_version"] = 2
        with self.assertRaises(self.applier.SpecError):
            self.applier.validate_document(document, self.schema)

    def test_fixture_keeps_only_undiscovered_fields_for_review(self):
        review = self.fixture["metadata"]["_review_required"]
        for field in ("series", "isbn"):
            self.assertTrue(review[field], field)
        for field in ("authors", "narrators", "genres", "description", "language"):
            self.assertNotIn(field, review, field)
        self.assertNotIn("_review_required", self.fixture["cover"])
        self.assertIn("_why_json", self.fixture)

    # -- zero-socket preview modes -----------------------------------------

    def test_check_validates_and_prints_plan_without_opening_a_socket(self):
        with mock.patch.object(socket, "socket", side_effect=AssertionError("socket opened")):
            code, out, err = self.run_cli(["--check"])
        self.assertEqual(code, 0, err)
        self.assertIn("schema", out)
        self.assertIn("cover", out)
        self.assertEqual(err, "")

    def test_dry_run_prints_exact_payloads_and_targets_without_opening_a_socket(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={
                "title": "Tao Te King",
                "authors": ["Laozi"],
                "narrators": ["Narrator One"],
                "series": ["Series A"],
                "genres": ["philosophy"],
                "description": "desc",
                "isbn": None,
                "language": "es",
                "_review_required": {},
            }, cover={"_review_required": False}, collections=[])
            with mock.patch.object(socket, "socket", side_effect=AssertionError("socket opened")):
                code, out, err = self.run_cli(["--dry-run", "--title", str(spec_path)])
        self.assertEqual(code, 0, err)
        self.assertIn("PATCH /api/items/<item_id>/media", out)
        self.assertIn('"narrators": ["Narrator One"]', out)
        self.assertIn('"authors": [{"name": "Laozi"}]', out)
        self.assertIn("https://audiobookshelf.athanor.local/api/items/<item_id>/media", out)

    # -- apply behavior -----------------------------------------------------

    def test_apply_sends_exact_metadata_payload_with_implicit_authors_and_series(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={
                "title": "Tao Te King",
                "authors": ["Laozi"],
                "narrators": ["Narrator One", "Narrator Two"],
                "series": ["Series A"],
                "genres": ["philosophy"],
                "description": "desc",
                "isbn": None,
                "language": "es",
                "_review_required": {},
            }, cover={"_review_required": True})
            client = FakeClient()
            code, out, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertEqual(code, 0, err)
        media_patches = [call for call in client.writes()
                         if call[0] == "PATCH" and call[1].endswith("/media")]
        self.assertEqual(len(media_patches), 1)
        payload = media_patches[0][2]
        self.assertEqual(payload, {"metadata": {
            "title": "Tao Te King",
            "authors": [{"name": "Laozi"}],
            "narrators": ["Narrator One", "Narrator Two"],
            "series": [{"name": "Series A"}],
            "genres": ["philosophy"],
            "description": "desc",
            "isbn": None,
            "language": "es",
        }})
        self.assertTrue(all(isinstance(n, str)
                            for n in payload["metadata"]["narrators"]))
        self.assertTrue(all(set(author) == {"name"}
                            for author in payload["metadata"]["authors"]))
        self.assertTrue(all(set(series) == {"name"}
                            for series in payload["metadata"]["series"]))
        self.assertNotIn("test-token", out + err)

    def test_cover_local_path_uses_media_cover_patch(self):
        with tempfile.TemporaryDirectory() as tmp:
            cover = Path(tmp) / "cover.jpg"
            cover.write_bytes(b"fake jpeg bytes")
            spec_path = self.spec(tmp, metadata={"_review_required": True},
                                  cover={"mode": "local_path", "value": str(cover),
                                         "_review_required": False})
            client = FakeClient()
            code, out, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertEqual(code, 0, err)
        cover_writes = [call for call in client.writes() if call[1].endswith("/cover")]
        self.assertEqual(cover_writes, [("PATCH", "/api/items/itm1/cover",
                                          {"cover": str(cover)})])

    def test_changed_cover_path_replaces_existing_abs_cover(self):
        with tempfile.TemporaryDirectory() as tmp:
            first = Path(tmp) / "cover-first.jpg"
            second = Path(tmp) / "cover-second.jpg"
            first.write_bytes(b"first")
            second.write_bytes(b"second")
            spec_path = self.spec(tmp, metadata={"_review_required": True},
                                  cover={"mode": "local_path", "value": str(first),
                                         "_review_required": False})
            client = FakeClient()
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
            self.assertEqual(code, 0, err)
            spec_path = self.spec(tmp, metadata={"_review_required": True},
                                  cover={"mode": "local_path", "value": str(second),
                                         "_review_required": False})
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
            self.assertEqual(code, 0, err)
            cover_writes = [c for c in client.writes() if c[1].endswith("/cover")]
            self.assertEqual(cover_writes[-1],
                             ("PATCH", "/api/items/itm1/cover", {"cover": str(second)}))

    def test_get_cover_bytes_reads_binary_and_returns_none_on_404(self):
        class Response:
            def __init__(self, body):
                self.body = body

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

            def read(self):
                return self.body

        real_client = self.applier.AbsClient("https://abs.invalid", "test-token")
        path = "/api/items/itm1/cover"
        with mock.patch.object(url_request, "urlopen",
                               lambda req, timeout=None: Response(b"cover-bytes")):
            self.assertEqual(real_client.get_cover_bytes(path), b"cover-bytes")

        def not_found(req, timeout=None):
            raise self.applier.url_error.HTTPError(
                req.full_url, 404, "Not Found", {}, None)

        with mock.patch.object(url_request, "urlopen", not_found):
            self.assertIsNone(real_client.get_cover_bytes(path))

    def test_cover_readback_accepts_abs_reencoded_image(self):
        # ABS transcodes uploaded covers (measured: 256 KiB JPEG -> 16 KiB JPEG),
        # so byte equality is not a valid post-write assertion. A served image is.
        reencoded = b"\xff\xd8\xff\xe0" + b"\x00" * 2048 + b"\xff\xd9"
        with tempfile.TemporaryDirectory() as tmp:
            cover = Path(tmp) / "cover.jpg"
            cover.write_bytes(b"\xff\xd8\xff\xe0" + b"\x11" * 4096 + b"\xff\xd9")
            spec_path = self.spec(tmp, metadata={"_review_required": True},
                                  cover={"mode": "local_path", "value": str(cover),
                                         "_review_required": False})
            client = FakeClient()
            client.get_cover_bytes = lambda path: reencoded
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertEqual(code, 0, err)

    def test_cover_readback_empty_fails_closed_without_other_deletes(self):
        with tempfile.TemporaryDirectory() as tmp:
            cover = Path(tmp) / "cover.jpg"
            cover.write_bytes(b"\xff\xd8\xff\xe0" + b"\x11" * 4096 + b"\xff\xd9")
            spec_path = self.spec(tmp, metadata={"_review_required": True},
                                  cover={"mode": "local_path", "value": str(cover),
                                         "_review_required": False},
                                  collections=["Philosophy"])
            client = FakeClient()
            client.get_cover_bytes = lambda path: None
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertNotEqual(code, 0)
        self.assertIn("readback", err.lower())
        cover_writes = [c for c in client.writes() if c[1].endswith("/cover")]
        self.assertEqual(len(cover_writes), 1)
        self.assertFalse(any(c[0] == "DELETE" for c in client.writes()))

    def test_cover_repo_file_uses_multipart_post_shape(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={"_review_required": True},
                                  cover={"mode": "repo_file",
                                         "value": "config/spoken-library/titles/tao-te-king/cover.placeholder.txt",
                                         "_review_required": False})
            client = FakeClient()
            code, out, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertEqual(code, 0, err)
        cover_writes = [call for call in client.writes() if call[1].endswith("/cover")]
        self.assertEqual(len(cover_writes), 1)
        self.assertEqual(cover_writes[0][0], "POST_COVER")
        self.assertEqual(cover_writes[0][1], "/api/items/itm1/cover")
        self.assertTrue(cover_writes[0][2].endswith("cover.placeholder.txt"))

        # The real client builds the multipart body in memory; urlopen is faked.
        with tempfile.TemporaryDirectory() as tmp:
            cover = Path(tmp) / "cover.jpg"
            cover.write_bytes(b"fake jpeg bytes")
            captured = {}

            class Response:
                def __enter__(self):
                    return self

                def __exit__(self, *args):
                    return False

                def read(self):
                    return b"{}"

            def fake_urlopen(req, timeout=None):
                captured["request"] = req
                return Response()

            real_client = self.applier.AbsClient("https://abs.invalid", "test-token")
            with mock.patch.object(url_request, "urlopen", fake_urlopen):
                real_client.post_cover_file("/api/items/itm1/cover", str(cover))
            request_obj = captured["request"]
            self.assertEqual(request_obj.get_method(), "POST")
            self.assertIn("multipart/form-data; boundary=", request_obj.headers["Content-type"])
            body = request_obj.data
            self.assertIn(b'name="cover"', body)
            self.assertIn(b'filename="cover.jpg"', body)
            self.assertIn(b"fake jpeg bytes", body)
            self.assertNotIn(b"test-token", body)

    def test_second_apply_reports_zero_updated_and_sends_no_writes(self):
        with tempfile.TemporaryDirectory() as tmp:
            cover = Path(tmp) / "cover.jpg"
            cover.write_bytes(b"fake jpeg bytes")
            spec_path = self.spec(tmp, metadata={
                "title": "Tao Te King", "authors": ["Laozi"], "narrators": ["N1"],
                "series": [], "genres": [], "description": "", "isbn": None,
                "language": "es", "_review_required": {},
            }, cover={"mode": "local_path", "value": str(cover),
                      "_review_required": False}, collections=["Philosophy"])
            client = FakeClient()
            first_code, first_out, first_err = self.run_cli(
                ["--apply", "--title", str(spec_path)], client=client)
            writes_after_first = len(client.writes())
            second_code, second_out, second_err = self.run_cli(
                ["--apply", "--title", str(spec_path)], client=client)
        self.assertEqual(first_code, 0, first_err)
        self.assertEqual(second_code, 0, second_err)
        self.assertIn("apply: 10 updated", first_out)
        self.assertIn("apply: 0 updated", second_out)
        self.assertEqual(len(client.writes()), writes_after_first)

    def test_collections_added_only_when_declared_and_removal_is_explicit(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={"_review_required": True},
                                  cover={"_review_required": True},
                                  collections=["Philosophy"])
            client = FakeClient(collections=[
                {"id": "col0", "name": "Other", "books": [{"id": "itm1"}]},
            ])
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
            self.assertEqual(code, 0, err)
            self.assertFalse(any(call[0] == "DELETE" for call in client.writes()))

            code, _, err = self.run_cli(
                ["--apply", "--remove-collections", "--title", str(spec_path)],
                client=client)
            self.assertEqual(code, 0, err)
            self.assertIn(("DELETE", "/api/collections/col0/book/itm1", None), client.writes())

    def test_readback_is_a_get_after_all_writes(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={"title": "Tao Te King",
                                                 "_review_required": {}})
            client = FakeClient()
            code, out, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertEqual(code, 0, err)
        self.assertIn("readback", out)
        self.assertTrue(client.calls)
        self.assertEqual(client.calls[-1][0], "GET")
        self.assertEqual(client.calls[-1][1], "/api/items/itm1")
        last_write = max(index for index, call in enumerate(client.calls)
                         if call[0] != "GET")
        self.assertGreater(len(client.calls) - 1, last_write)

    # -- fail-closed paths --------------------------------------------------

    def test_api_key_env_var_is_accepted(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={"title": "Tao Te King",
                                                 "_review_required": {}})
            code, _, err = self.run_cli(
                ["--apply", "--title", str(spec_path)],
                client=FakeClient(), env={"ABS_API_KEY": "api-key"})
        self.assertEqual(code, 0, err)

    def test_api_key_takes_precedence_over_legacy_token(self):
        seen = {}

        def factory(base_url, token):
            seen["token"] = token
            return FakeClient()

        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={"title": "Tao Te King",
                                                 "_review_required": {}})
            out, err = io.StringIO(), io.StringIO()
            with redirect_stdout(out), redirect_stderr(err):
                code = self.applier.main(
                    ["--apply", "--title", str(spec_path)],
                    client_factory=factory,
                    env={"ABS_API_KEY": "canonical", "ABS_TOKEN": "legacy"})
        self.assertEqual(code, 0, err.getvalue())
        self.assertEqual(seen["token"], "canonical")

    def test_library_items_results_shape_is_supported(self):
        class ResultsClient(FakeClient):
            def get(self, path):
                data = super().get(path)
                if path.endswith("/items"):
                    return {"results": data["items"], "total": len(data["items"])}
                return data

        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp, metadata={"title": "Tao Te King",
                                                 "_review_required": {}})
            client = ResultsClient()
            code, _, err = self.run_cli(
                ["--apply", "--title", str(spec_path)], client=client,
                env={"ABS_API_KEY": "api-key"})
        self.assertEqual(code, 0, err)
        self.assertTrue(any(call[0] != "GET" for call in client.calls))

    def test_missing_token_fails_before_any_client_call(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp)
            client = FakeClient()
            code, out, err = self.run_cli(["--apply", "--title", str(spec_path)],
                                          client=client, env={})
        self.assertNotEqual(code, 0)
        self.assertIn("ABS_API_KEY", err)
        self.assertIn("ABS_TOKEN", err)
        self.assertEqual(client.calls, [])
        self.assertNotIn("test-token", out + err)

    def test_ambiguous_library_match_fails_without_writes(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp)
            client = FakeClient(libraries=[{"id": "lib1", "name": "audiobooks"},
                                           {"id": "lib2", "name": "audiobooks"}])
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertNotEqual(code, 0)
        self.assertIn("librar", err.lower())
        self.assertEqual(client.writes(), [])

    def test_ambiguous_item_match_fails_without_writes(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp)
            client = FakeClient(items=[
                {"id": "itm1", "path": "/audiobooks/tao-te-king-library.mp3",
                 "media": {"metadata": {"title": "Tao Te King"}}},
                {"id": "itm2", "path": "/audiobooks/tao-te-king-library.mp3",
                 "media": {"metadata": {"title": "Tao Te King"}}},
            ])
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)], client=client)
        self.assertNotEqual(code, 0)
        self.assertIn("item", err.lower())
        self.assertEqual(client.writes(), [])

    def test_missing_cover_and_unknown_cover_mode_fail_closed(self):
        with tempfile.TemporaryDirectory() as tmp:
            missing = self.spec(tmp, cover={"value": str(Path(tmp) / "nope.jpg"),
                                            "_review_required": False})
            with mock.patch.object(socket, "socket", side_effect=AssertionError("socket opened")):
                code, _, err = self.run_cli(["--check", "--title", str(missing)])
            self.assertNotEqual(code, 0)
            self.assertIn("cover", err.lower())

            unknown = self.spec(tmp, cover={"mode": "url", "value": "https://example.invalid/a.jpg"})
            code, _, err = self.run_cli(["--check", "--title", str(unknown)])
            self.assertNotEqual(code, 0)
            self.assertIn("cover.mode", err)

    def test_fixture_review_markers_suppress_writes_of_unknown_fields(self):
        client = FakeClient()
        with tempfile.TemporaryDirectory() as tmp:
            spec_path = self.spec(tmp)
            code, _, err = self.run_cli(["--apply", "--title", str(spec_path)],
                                         client=client)
        self.assertEqual(code, 0, err)
        # Source-derived P1 is writable; only fields with no source evidence
        # stay suppressed. Cover bytes now come from the repo, not a placeholder.
        for call in client.writes():
            if call[1].endswith("/media"):
                self.assertNotIn("series", call[2]["metadata"])
                self.assertNotIn("isbn", call[2]["metadata"])

    # -- mise task regression ----------------------------------------------

    def test_oidc_settings_task_still_exists_with_original_flags(self):
        self.assertTrue(OIDC_TASK.is_file())
        text = OIDC_TASK.read_text(encoding="utf-8")
        self.assertIn('#MISE description="Apply Audiobookshelf\'s native OpenID', text)
        self.assertIn('#USAGE flag "--dry-run" help="', text)
        self.assertIn('#USAGE flag "--check" help="', text)
        self.assertIn('#USAGE flag "--url <url>" help="', text)

    def test_metadata_enrichment_mise_task_has_house_shape(self):
        self.assertTrue(MISE_TASK.is_file())
        text = MISE_TASK.read_text(encoding="utf-8")
        self.assertIn('#MISE description="', text)
        for flag in ("--check", "--dry-run", "--apply", "--title <path>",
                     "--schema <path>", "--url <url>", "--remove-collections"):
            self.assertIn(f'#USAGE flag "{flag}" help="', text)
        self.assertIn("abs-metadata-enrich.py", text)
        self.assertIn('"$@"', text)

    @unittest.skipUnless(shutil.which("mise"), "mise is not installed")
    def test_metadata_enrichment_mise_wrapper_runs_offline_check(self):
        # A wrong repo_root in the wrapper resolves to mise/scripts and fails
        # before the applier is reached; --check must stay credential-free.
        proc = subprocess.run(
            ["mise", "run", "audiobookshelf:metadata-enrichment", "--check"],
            cwd=REPO, capture_output=True, text=True, timeout=60,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("check: schema ok", proc.stdout)


if __name__ == "__main__":
    unittest.main()
