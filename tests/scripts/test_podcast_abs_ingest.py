#!/usr/bin/env python3
"""Offline contract tests for the repo-only ABS podcast ingest lane.

Every probe injects a fake ABS client and blocks urllib: no socket, credential
store, live service or host path outside a fresh temp directory is touched.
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
SCRIPT = REPO / "scripts" / "podcast-abs-ingest.py"
WRAPPER = REPO / "mise" / "tasks" / "podcast" / "ingest"
FIXTURE_SLUG = "podcast-shawn-ryan-trial"
TOKEN = "SENTINEL-DO-NOT-PRINT"
TITLE = "TRIAL: Shawn Ryan Show — episode intake"
SHOW = "Shawn Ryan Show"


def load_module():
    spec = importlib.util.spec_from_file_location("podcast_abs_ingest", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def base_spec():
    return {
        "schema_version": 1,
        "identity": {"p0": "trial:shawn-ryan-intake", "isbn": None, "olid": None},
        "library": "podcasts",
        "paths": ["/tmp/podcast-ingest-contract/trial.mp3"],
        "show": SHOW,
        "metadata": {
            "title": TITLE,
            "authors": [],
            "narrators": [],
            "series": [],
            "genres": [],
            "description": "Trial podcast episode descriptor for offline contract tests.",
            "isbn": None,
            "language": "en",
        },
        "cover": {
            "mode": "local_path",
            "value": "/tmp/podcast-ingest-contract/cover.placeholder.txt",
            "provenance": "trial cover descriptor",
        },
        "collections": [f"show:{SHOW}", "language:en"],
        "pkm": {"note": "podcast-trial.md", "dedup": "gap", "watch_status": "pending"},
        "provenance": [{
            "url": "https://example.org/podcasts/trial-episode",
            "retrieved_at": "2026-11-22",
            "role": "source",
        }],
    }


DESIRED = {
    "authors": [],
    "description": "Trial podcast episode descriptor for offline contract tests.",
    "genres": [f"show:{SHOW}", "language:en"],
    "isbn": None,
    "language": "en",
    "narrators": [],
    "series": [],
    "title": TITLE,
}


class FakeClient:
    """Records every API effect and serves the minimum ABS response shapes."""

    def __init__(self, base_url, token):
        self.base_url = base_url
        self.token = token
        self.calls = []
        self.libraries = []
        self.collections = []
        self.item = {
            "id": "itm-1",
            "path": "/podcasts/Shawn Ryan Show/trial.mp3",
            "media": {"metadata": {}},
            "libraryFiles": [{"id": "file-1", "path": "/podcasts/Shawn Ryan Show/trial.mp3"}],
        }
        # ABS lists an item only after an upload and a successful scan.
        self.library_items = []

    def get(self, path):
        self.calls.append(("GET", path, None))
        if path == "/api/libraries":
            return {"libraries": list(self.libraries)}
        if path.endswith("/items"):
            return {"results": list(self.library_items), "total": len(self.library_items)}
        if path == "/api/collections":
            return {"collections": list(self.collections)}
        if path.startswith("/api/items/"):
            return self.item
        raise AssertionError(f"unexpected GET {path}")

    def post_json(self, path, payload=None, allow_text=False):
        self.calls.append(("POST", path, payload))
        if path == "/api/libraries":
            created = dict(payload)
            created["id"] = "lib-1"
            created["folders"] = [{"id": "folder-1", "fullPath": "/podcasts"}]
            self.libraries.append(created)
            return created
        if path.endswith("/scan"):
            return {}
        if path == "/api/collections":
            collection = {
                "id": f"col-{len(self.collections) + 1}",
                "name": payload["name"],
                "libraryId": payload["libraryId"],
                "books": [{"id": book} for book in payload["books"]],
            }
            self.collections.append(collection)
            return collection
        raise AssertionError(f"unexpected POST {path}")

    def post_upload(self, path, fields, file_path):
        self.calls.append(("UPLOAD", path, dict(fields, file=str(file_path))))
        self.library_items.append(self.item)
        return {}

    def patch_json(self, path, payload):
        self.calls.append(("PATCH", path, payload))
        self.item["media"]["metadata"].update(payload["metadata"])
        return self.item


class RecordingFactory:
    def __init__(self):
        self.constructions = []
        self.client = None

    def __call__(self, base_url, token):
        self.constructions.append((base_url, token))
        self.client = FakeClient(base_url, token)
        return self.client


class SeededLibraryFactory(RecordingFactory):
    def __init__(self, libraries):
        super().__init__()
        self.libraries = list(libraries)

    def __call__(self, base_url, token):
        self.constructions.append((base_url, token))
        self.client = FakeClient(base_url, token)
        self.client.libraries = list(self.libraries)
        return self.client


class SeededItemsFactory(RecordingFactory):
    """A library that already holds the declared episode."""

    def __call__(self, base_url, token):
        client = super().__call__(base_url, token)
        client.library_items = [client.item]
        return client


class AmbiguousItemsFactory(RecordingFactory):
    """A library holding two items that match the declared episode."""

    def __call__(self, base_url, token):
        client = super().__call__(base_url, token)
        second = dict(client.item, id="itm-2")
        client.library_items = [client.item, second]
        return client


class SeededItemFactory(RecordingFactory):
    """One existing item described by the caller's match signals."""

    def __init__(self, *, title=None, path=None, library_files=None):
        super().__init__()
        self.title = title
        self.path = path
        self.library_files = library_files

    def __call__(self, base_url, token):
        client = super().__call__(base_url, token)
        if self.title is not None:
            client.item["media"]["metadata"]["title"] = self.title
        if self.path is not None:
            client.item["path"] = self.path
        if self.library_files is not None:
            client.item["libraryFiles"] = self.library_files
        client.library_items = [client.item]
        return client


class TitleAndFilenameMatchFactory(SeededItemFactory):
    """Two distinct items: one matches by title, the other by audio filename."""

    def __call__(self, base_url, token):
        client = super().__call__(base_url, token)
        client.library_items.append({
            "id": "itm-2",
            "path": "/podcasts/other/unrelated.webm",
            "media": {"metadata": {"title": "An unrelated podcast episode"}},
            "libraryFiles": [{"id": "file-2",
                               "metadata": {"filename": "trial.mp3"}}],
        })
        return client


class MaterializedGenresFactory(RecordingFactory):
    """An item that already carries the declarative collections as genres."""

    def __call__(self, base_url, token):
        client = super().__call__(base_url, token)
        client.item["media"]["metadata"].update(DESIRED)
        client.library_items = [client.item]
        return client


class DriftFactory(RecordingFactory):
    def __call__(self, base_url, token):
        self.constructions.append((base_url, token))
        client = FakeClient(base_url, token)
        original = client.patch_json

        def patch_then_drift(path, payload):
            result = original(path, payload)
            client.item["media"]["metadata"]["language"] = "es"
            return result

        client.patch_json = patch_then_drift
        self.client = client
        return client


class PodcastIngestContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = load_module()

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.slug = "trial-show-episode"
        self.spec_dir = self.root / "titles"
        self.title_dir = self.spec_dir / self.slug
        self.title_dir.mkdir(parents=True)
        self.audio = self.title_dir / "trial.mp3"
        self.audio.write_bytes(b"trial-audio-bytes")
        self.cover = self.title_dir / "cover.placeholder.txt"
        self.cover.write_text("trial cover descriptor", encoding="utf-8")
        self.spec = base_spec()
        self.spec["paths"] = [str(self.audio)]
        self.spec["cover"]["value"] = str(self.cover)

    def write_spec(self, spec=None):
        path = self.title_dir / "title.json"
        path.write_text(json.dumps(self.spec if spec is None else spec, indent=2), encoding="utf-8")
        return path

    def invoke(self, argv, *, env=None, factory=None):
        factory = factory or RecordingFactory()
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(self.mod.url_request, "urlopen",
                               side_effect=AssertionError("socket opened")), \
             redirect_stdout(out), redirect_stderr(err):
            try:
                code = self.mod.main(
                    argv, client_factory=factory,
                    env={"ABS_API_KEY": TOKEN} if env is None else env)
            except SystemExit as exc:
                code = exc.code
        return code, out.getvalue(), err.getvalue(), factory

    def argv(self, mode, *, library="podcasts", slug=None):
        return [mode, "--spec-dir", str(self.spec_dir), "--slug", slug or self.slug,
                "--library", library, "--abs-url", "https://abs.invalid"]

    def assert_rejected(self, spec, *, mode="--check", message, code=1, library="podcasts"):
        self.write_spec(spec)
        got_code, out, err, factory = self.invoke(self.argv(mode, library=library))
        self.assertEqual(got_code, code, err)
        self.assertEqual(out, "")
        self.assertEqual(err, f"podcast-abs-ingest: {message}\n")
        self.assertEqual(factory.constructions, [])

    # 1. check mode is socket-free, credential-free and validates schema v1.
    def test_check_is_socket_free_and_reports_the_v1_plan(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--check"))
        self.assertEqual((code, err), (0, ""), err)
        self.assertEqual(out,
            f"check: ok slug={self.slug} library=podcasts language=en show={SHOW} "
            "collections=2 paths=1 cover=local_path provenance=1\n"
            "check: socket-free; credential-free\n")
        self.assertEqual(factory.constructions, [])

    def test_check_rejects_a_schema_version_that_is_not_v1(self):
        spec = base_spec()
        spec["schema_version"] = 2
        self.assert_rejected(spec, message="schema violation: $.schema_version: expected 1")

    def test_check_rejects_a_missing_required_v1_field(self):
        spec = base_spec()
        del spec["identity"]["p0"]
        self.assert_rejected(spec, message="schema violation: $.identity.p0: required")

    # 2. language enum, including the explicit und marker.
    def test_check_rejects_a_non_lowercase_language(self):
        spec = base_spec()
        spec["metadata"]["language"] = "EN"
        self.assert_rejected(spec,
            message="language must be one of es, en "
                    "(und requires metadata._review_required.language=true)")

    def test_check_rejects_und_without_an_explicit_review_marker(self):
        spec = base_spec()
        spec["metadata"]["language"] = "und"
        spec["collections"] = [f"show:{SHOW}", "language:und"]
        self.assert_rejected(spec,
            message="language must be one of es, en "
                    "(und requires metadata._review_required.language=true)")

    def test_check_accepts_und_with_an_explicit_review_marker(self):
        spec = dict(self.spec)
        spec["metadata"] = dict(self.spec["metadata"], language="und",
                                _review_required={"language": True})
        spec["collections"] = [f"show:{SHOW}", "language:und"]
        self.write_spec(spec)
        code, out, err, factory = self.invoke(self.argv("--check"))
        self.assertEqual((code, err), (0, ""), err)
        self.assertIn("language=und", out)
        self.assertEqual(factory.constructions, [])

    # 3. explicit show + language collections only.
    def test_check_rejects_a_missing_show_field(self):
        spec = base_spec()
        del spec["show"]
        self.assert_rejected(spec, message="show is required (non-empty string)")

    def test_check_rejects_a_missing_show_collection(self):
        spec = base_spec()
        spec["collections"] = ["language:en"]
        self.assert_rejected(spec, message=f"collections must include show:{SHOW}")

    def test_check_rejects_a_missing_language_collection(self):
        spec = base_spec()
        spec["collections"] = [f"show:{SHOW}"]
        self.assert_rejected(spec, message="collections must include language:en")

    def test_check_rejects_a_semantic_domain_collection(self):
        spec = base_spec()
        spec["collections"] = [f"show:{SHOW}", "language:en", "domain:philosophy"]
        self.assert_rejected(spec,
            message="collections must contain only show:<show> and language:<language>")

    # 4. cover mode/path and provenance.
    def test_check_rejects_an_unknown_cover_mode(self):
        spec = base_spec()
        spec["cover"]["mode"] = "remote_url"
        spec["cover"]["value"] = "https://example.org/cover.jpg"
        self.assert_rejected(spec,
            message='schema violation: $.cover.mode: expected one of ["local_path", "repo_file"]')

    def test_check_rejects_a_missing_cover_file(self):
        spec = base_spec()
        spec["cover"]["value"] = str(self.title_dir / "absent-cover.txt")
        self.assert_rejected(spec,
            message=f"cover file not found for local_path: {self.title_dir / 'absent-cover.txt'}")

    def test_check_rejects_a_repo_relative_cover_outside_the_repo(self):
        spec = base_spec()
        spec["cover"]["mode"] = "repo_file"
        spec["cover"]["value"] = "../outside.txt"
        self.assert_rejected(spec,
            message="cover.value for repo_file must stay inside the repo")

    def test_check_rejects_missing_provenance(self):
        spec = base_spec()
        spec["provenance"] = []
        self.assert_rejected(spec, message="provenance must contain at least one entry")

    def test_check_rejects_provenance_without_a_retrieved_at(self):
        spec = base_spec()
        del spec["provenance"][0]["retrieved_at"]
        self.assert_rejected(spec, message="schema violation: $.provenance[0].retrieved_at: required")

    # 5. single podcasts library, never a per-language library.
    def test_audio_path_expands_tilde_to_the_invoking_home(self):
        module = load_module()
        resolved = module._audio_path(
            "~/.cache/podcast-knowledge-ingest/en-shawn.webm", Path("/repo"))
        self.assertEqual(
            resolved,
            Path.home() / ".cache" / "podcast-knowledge-ingest" / "en-shawn.webm")

    def test_non_podcast_library_is_a_usage_error_without_a_client(self):
        self.write_spec()
        code, out, err, factory = self.invoke(
            self.argv("--check", library="podcasts-es"))
        self.assertEqual(code, 2)
        self.assertEqual(out, "")
        self.assertTrue(err.endswith(
            "podcast-abs-ingest: error: --library must be exactly 'podcasts' "
            "(no per-language libraries)\n"), err)
        self.assertEqual(factory.constructions, [])

    # 6. dry-run prints the exact plan and opens no socket.
    def test_dry_run_prints_the_plan_and_opens_no_socket(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--dry-run"))
        self.assertEqual((code, err), (0, ""), err)
        payload = json.dumps({"metadata": DESIRED}, ensure_ascii=False, sort_keys=True)
        self.assertEqual(out, "\n".join([
            "dry-run: socket-free; credential-free",
            'plan: ensure-library POST /api/libraries '
            '{"folders": [{"fullPath": "/podcasts"}], "mediaType": "podcast", "name": "podcasts"}',
            "plan: pre-upload scan POST /api/libraries/<library_id>/scan",
            "plan: pre-upload resolve GET /api/libraries/<library_id>/items ; "
            "reuse exactly one match, otherwise upload",
            f"plan: upload POST /api/upload file=trial.mp3 folder=<folder> "
            f"library=<library_id> title={TITLE} ; only when no existing item matches",
            "plan: scan POST /api/libraries/<library_id>/scan ; only after an upload",
            "plan: resolve GET /api/libraries/<library_id>/items ; GET /api/items/<item_id> "
            "; only after an upload",
            f"plan: metadata PATCH /api/items/<item_id>/media {payload}",
            "plan: readback GET /api/libraries/<library_id>/items ; GET /api/items/<item_id>",
            "dry-run: nothing sent",
        ]) + "\n")
        self.assertEqual(factory.constructions, [])

    def test_dry_run_has_no_collection_post_lines_and_shows_genre_patch(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--dry-run"))
        self.assertEqual((code, err), (0, ""), err)
        self.assertNotIn("collection POST", out)
        self.assertNotIn("/api/collections", out)
        patch_lines = [line for line in out.splitlines() if "metadata PATCH" in line]
        self.assertEqual(len(patch_lines), 1)
        payload = json.loads(patch_lines[0].split(
            " /api/items/<item_id>/media ", 1)[1])
        self.assertEqual(payload["metadata"]["genres"],
                         [f"show:{SHOW}", "language:en"])
        self.assertEqual(factory.constructions, [])

    def test_dry_run_includes_the_pre_upload_scan_and_resolve_step(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--dry-run"))
        self.assertEqual((code, err), (0, ""), err)
        self.assertIn("plan: pre-upload scan POST /api/libraries/<library_id>/scan\n", out)
        self.assertIn("plan: pre-upload resolve GET /api/libraries/<library_id>/items ; "
                      "reuse exactly one match, otherwise upload\n", out)
        self.assertEqual(factory.constructions, [])

    # 7. apply: required key and missing local audio both fail closed.
    def test_apply_without_the_named_key_exits_two_without_a_client(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--apply"), env={})
        self.assertEqual(code, 2)
        self.assertEqual(out, "")
        self.assertEqual(err, "podcast-abs-ingest: ABS_API_KEY is not set "
                              "(apply requires a host-plane key)\n")
        self.assertEqual(factory.constructions, [])

    def test_apply_with_a_missing_audio_file_mutates_nothing(self):
        spec = dict(self.spec)
        spec["paths"] = [str(self.title_dir / "absent.mp3")]
        self.write_spec(spec)
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual(code, 1, err)
        self.assertEqual(out, "")
        self.assertEqual(err, f"podcast-abs-ingest: audio file not found: "
                              f"{self.title_dir / 'absent.mp3'}\n")
        self.assertEqual(factory.constructions, [])

    def test_apply_with_an_unknown_language_mutates_nothing(self):
        spec = base_spec()
        spec["metadata"]["language"] = "fr"
        spec["collections"] = [f"show:{SHOW}", "language:fr"]
        self.write_spec(spec)
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual(code, 1, err)
        self.assertEqual(out, "")
        self.assertEqual(err, "podcast-abs-ingest: language must be one of es, en "
                              "(und requires metadata._review_required.language=true)\n")
        self.assertEqual(factory.constructions, [])

    # 8. successful apply: upload, metadata, collections, scan and readback.
    def test_apply_creates_the_single_library_and_exercises_every_write(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual((code, err), (0, ""), err)
        self.assertEqual(out,
            "apply: library=podcasts id=lib-1 mediaType=podcast created=1\n"
            "apply: uploaded=1\n"
            "apply: metadata=8\n"
            "apply: genres=2\n"
            "apply: readback items=1 files=1 language=en\n")
        client = factory.client
        self.assertEqual(client.calls, [
            ("GET", "/api/libraries", None),
            ("POST", "/api/libraries", {"name": "podcasts", "mediaType": "podcast",
                                        "folders": [{"fullPath": "/podcasts"}]}),
            ("POST", "/api/libraries/lib-1/scan", None),
            ("GET", "/api/libraries/lib-1/items", None),
            ("UPLOAD", "/api/upload", {"title": TITLE, "library": "lib-1",
                                       "folder": "folder-1", "file": str(self.audio)}),
            ("POST", "/api/libraries/lib-1/scan", None),
            ("GET", "/api/libraries/lib-1/items", None),
            ("GET", "/api/items/itm-1", None),
            ("PATCH", "/api/items/itm-1/media", {"metadata": DESIRED}),
            ("GET", "/api/libraries/lib-1/items", None),
            ("GET", "/api/items/itm-1", None),
        ])
        self.assertEqual(client.item["media"]["metadata"]["language"], "en")
        self.assertEqual(client.collections, [])
        self.assertNotIn(TOKEN, out + err)
        self.assertEqual([token for _base, token in factory.constructions], [TOKEN])

    def test_apply_makes_zero_collection_api_calls(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual((code, err), (0, ""), err)
        calls = [call for call in factory.client.calls if "collections" in call[1]]
        self.assertEqual(calls, [])
        self.assertEqual(factory.client.collections, [])
        self.assertNotIn("POST /api/collections", out)

    def test_apply_patches_show_and_language_as_genres(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual((code, err), (0, ""), err)
        patches = [call for call in factory.client.calls if call[0] == "PATCH"]
        self.assertEqual(len(patches), 1)
        self.assertEqual(patches[0][1], "/api/items/itm-1/media")
        self.assertEqual(patches[0][2]["metadata"]["genres"],
                         [f"show:{SHOW}", "language:en"])
        self.assertEqual(factory.client.item["media"]["metadata"]["genres"],
                         [f"show:{SHOW}", "language:en"])

    def test_apply_preserves_spec_genres_and_deduplicates_in_order(self):
        genres = ["interview", f"show:{SHOW}", "philosophy", "language:en", "interview"]
        spec = dict(self.spec)
        spec["metadata"] = dict(self.spec["metadata"], genres=genres)
        self.write_spec(spec)
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual((code, err), (0, ""), err)
        patches = [call for call in factory.client.calls if call[0] == "PATCH"]
        self.assertEqual(len(patches), 1)
        self.assertEqual(patches[0][2]["metadata"]["genres"],
                         ["interview", f"show:{SHOW}", "philosophy", "language:en"])

    def test_apply_omits_review_marked_fields_from_metadata_patch(self):
        spec = dict(self.spec)
        spec["metadata"] = dict(
            self.spec["metadata"], language="und",
            _review_required={"language": True})
        spec["collections"] = [f"show:{SHOW}", "language:und"]
        self.write_spec(spec)
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual((code, err), (0, ""), err)
        patches = [call for call in factory.client.calls if call[0] == "PATCH"]
        self.assertEqual(len(patches), 1)
        self.assertNotIn("language", patches[0][2]["metadata"])
        self.assertEqual(patches[0][2]["metadata"]["genres"],
                         [f"show:{SHOW}", "language:und"])
        self.assertIn("apply: metadata=7\n", out)

    def test_apply_with_materialized_genres_makes_no_redundant_patch(self):
        self.write_spec()
        code, out, err, factory = self.invoke(
            self.argv("--apply"), factory=MaterializedGenresFactory())
        self.assertEqual((code, err), (0, ""), err)
        self.assertIn("apply: metadata=0\n", out)
        self.assertEqual([call for call in factory.client.calls if call[0] == "PATCH"], [])
        self.assertEqual(factory.client.item["media"]["metadata"]["genres"],
                         [f"show:{SHOW}", "language:en"])

    def test_apply_reuses_an_existing_item_with_zero_uploads(self):
        self.write_spec()
        factory = SeededItemsFactory()
        code, out, err, factory = self.invoke(self.argv("--apply"), factory=factory)
        self.assertEqual((code, err), (0, ""), err)
        self.assertIn("apply: reused id=itm-1\n", out)
        self.assertNotIn("apply: uploaded=", out)
        calls = factory.client.calls
        self.assertEqual([call for call in calls if call[0] == "UPLOAD"], [])
        self.assertEqual(calls[:4], [
            ("GET", "/api/libraries", None),
            ("POST", "/api/libraries", {"name": "podcasts", "mediaType": "podcast",
                                        "folders": [{"fullPath": "/podcasts"}]}),
            ("POST", "/api/libraries/lib-1/scan", None),
            ("GET", "/api/libraries/lib-1/items", None),
        ])
        self.assertIn("apply: metadata=8\n", out)
        self.assertIn("apply: genres=2\n", out)
        self.assertIn("apply: readback items=1 files=1 language=en\n", out)
        self.assertEqual([call for call in factory.client.calls
                          if "collections" in call[1]], [])

    def test_apply_reuses_an_item_whose_title_was_sanitized(self):
        title = "TRIAL: Shawn Ryan Show - episode intake"
        spec = dict(self.spec)
        spec["metadata"] = dict(self.spec["metadata"], title=title)
        self.write_spec(spec)
        for item_title in (
            "TRIAL - Shawn Ryan Show - episode intake",
            "  trial   --   SHAWN RYAN SHOW -  episode   intake  ",
        ):
            with self.subTest(item_title=item_title):
                factory = SeededItemFactory(
                    title=item_title, path="/podcasts/other/renamed.webm")
                code, out, err, observed = self.invoke(
                    self.argv("--apply"), factory=factory)
                self.assertEqual((code, err), (0, ""), err)
                self.assertIn("apply: reused id=itm-1\n", out)
                self.assertNotIn("apply: uploaded=", out)
                self.assertEqual([call for call in observed.client.calls
                                  if call[0] == "UPLOAD"], [])
                self.assertEqual(
                    observed.client.item["media"]["metadata"]["title"], title)

    def test_apply_reuses_a_distinct_title_item_by_its_library_file_name(self):
        audio = self.title_dir / "en-shawn.webm"
        audio.write_bytes(b"trial-audio-bytes")
        spec = dict(self.spec)
        spec["paths"] = [str(audio)]
        self.write_spec(spec)
        factory = SeededItemFactory(
            title="An unrelated podcast episode",
            path="/podcasts/other/renamed.webm",
            library_files=[
                {"id": "file-9", "path": "/podcasts/other/renamed.webm",
                 "metadata": {"filename": "other-episode.webm"}},
                {"id": "file-10", "path": "/podcasts/other/en-shawn.webm",
                 "metadata": {"filename": "en-shawn.webm"}},
            ])
        code, out, err, observed = self.invoke(self.argv("--apply"), factory=factory)
        self.assertEqual((code, err), (0, ""), err)
        self.assertIn("apply: reused id=itm-1\n", out)
        self.assertNotIn("apply: uploaded=", out)
        self.assertEqual([call for call in observed.client.calls
                          if call[0] == "UPLOAD"], [])
        self.assertIn("apply: readback items=1", out)
        self.assertEqual(
            observed.client.item["media"]["metadata"]["title"], TITLE)

    def test_apply_with_no_existing_item_uploads_once_after_a_pre_upload_scan(self):
        self.write_spec()
        code, out, err, factory = self.invoke(self.argv("--apply"))
        self.assertEqual((code, err), (0, ""), err)
        self.assertNotIn("apply: reused", out)
        uploads = [call for call in factory.client.calls if call[0] == "UPLOAD"]
        self.assertEqual(uploads, [
            ("UPLOAD", "/api/upload", {"title": TITLE, "library": "lib-1",
                                        "folder": "folder-1", "file": str(self.audio)}),
        ])
        calls = factory.client.calls
        self.assertEqual(calls[:5], [
            ("GET", "/api/libraries", None),
            ("POST", "/api/libraries", {"name": "podcasts", "mediaType": "podcast",
                                        "folders": [{"fullPath": "/podcasts"}]}),
            ("POST", "/api/libraries/lib-1/scan", None),
            ("GET", "/api/libraries/lib-1/items", None),
            ("UPLOAD", "/api/upload", {"title": TITLE, "library": "lib-1",
                                        "folder": "folder-1", "file": str(self.audio)}),
        ])
        self.assertEqual(calls[5:7], [
            ("POST", "/api/libraries/lib-1/scan", None),
            ("GET", "/api/libraries/lib-1/items", None),
        ])

    def test_apply_fails_closed_on_an_ambiguous_existing_item_without_uploading(self):
        self.write_spec()
        factory = AmbiguousItemsFactory()
        code, out, err, factory = self.invoke(self.argv("--apply"), factory=factory)
        self.assertEqual(code, 1, err)
        self.assertEqual(out, "apply: library=podcasts id=lib-1 mediaType=podcast created=1\n")
        self.assertEqual(err, "podcast-abs-ingest: uploaded item match is not unique; "
                              "expected exactly one item\n")
        self.assertEqual([call for call in factory.client.calls if call[0] == "UPLOAD"], [])

    def test_apply_fails_closed_when_title_and_filename_match_different_items(self):
        spec = dict(self.spec)
        spec["metadata"] = dict(
            self.spec["metadata"], title="TRIAL: Shawn Ryan Show - episode intake")
        self.write_spec(spec)
        factory = TitleAndFilenameMatchFactory(
            title="TRIAL - Shawn Ryan Show - episode intake",
            path="/podcasts/other/renamed.webm")
        code, out, err, observed = self.invoke(self.argv("--apply"), factory=factory)
        self.assertEqual(code, 1, err)
        self.assertEqual(out, "apply: library=podcasts id=lib-1 mediaType=podcast created=1\n")
        self.assertEqual(err, "podcast-abs-ingest: uploaded item match is not unique; "
                              "expected exactly one item\n")
        self.assertEqual([call for call in observed.client.calls if call[0] == "UPLOAD"], [])

    def test_apply_reuses_an_existing_podcasts_library_and_ignores_other_names(self):
        self.write_spec()
        factory = SeededLibraryFactory([
            {"id": "lib-es", "name": "podcasts-es", "mediaType": "podcast",
             "folders": [{"id": "folder-es", "fullPath": "/podcasts-es"}]},
            {"id": "lib-existing", "name": "podcasts", "mediaType": "podcast",
             "folders": [{"id": "folder-existing", "fullPath": "/podcasts"}]},
        ])
        code, out, err, _ = self.invoke(self.argv("--apply"), factory=factory)
        self.assertEqual((code, err), (0, ""), err)
        self.assertIn("id=lib-existing mediaType=podcast created=0", out)
        self.assertNotIn(("POST", "/api/libraries", mock.ANY), factory.client.calls)
        self.assertTrue(any(call[2] and call[2].get("folder") == "folder-existing"
                            and call[2].get("library") == "lib-existing"
                            for call in factory.client.calls if call[0] == "UPLOAD"))

    def test_apply_rejects_a_podcasts_library_with_the_wrong_media_type(self):
        self.write_spec()
        factory = SeededLibraryFactory([{"id": "lib-wrong", "name": "podcasts",
                                         "mediaType": "book",
                                         "folders": [{"id": "folder-wrong",
                                                       "fullPath": "/podcasts"}]}])
        code, out, err, _ = self.invoke(self.argv("--apply"), factory=factory)
        self.assertEqual(code, 1, err)
        self.assertEqual(out, "")
        self.assertEqual(err, "podcast-abs-ingest: library 'podcasts' has mediaType 'book'; "
                              "expected 'podcast'\n")

    def test_apply_fails_closed_when_readback_language_drifts(self):
        self.write_spec()
        factory = DriftFactory()
        code, out, err, _ = self.invoke(self.argv("--apply"), factory=factory)
        self.assertEqual(code, 1, err)
        self.assertEqual(err, "podcast-abs-ingest: readback failed: language is 'es', "
                              "expected 'en'\n")
        self.assertNotIn("apply: readback", out)

    # 9. committed surfaces: synthetic public fixture shape + thin mise wrapper.
    def test_tmp_trial_shaped_spec_passes_check(self):
        # The committed trial specs moved to the private root with the split;
        # this contract is now proven against an equivalent tmp spec, never the
        # public tree.
        slug = FIXTURE_SLUG
        title_dir = self.spec_dir / slug
        title_dir.mkdir(parents=True, exist_ok=True)
        audio = title_dir / "trial.mp3"
        audio.write_bytes(b"trial-audio-bytes")
        cover = title_dir / "cover.placeholder.txt"
        cover.write_text("trial cover descriptor", encoding="utf-8")
        spec = base_spec()
        spec["paths"] = [str(audio)]
        spec["cover"]["value"] = str(cover)
        (title_dir / "title.json").write_text(json.dumps(spec, indent=2), encoding="utf-8")
        code, out, err, factory = self.invoke(
            ["--check", "--spec-dir", str(self.spec_dir), "--slug", slug,
             "--library", "podcasts", "--abs-url", "https://abs.invalid"])
        self.assertEqual((code, err), (0, ""), err)
        self.assertEqual(out,
            f"check: ok slug={slug} library=podcasts language=en show={SHOW} "
            "collections=2 paths=1 cover=local_path provenance=1\n"
            "check: socket-free; credential-free\n")
        self.assertEqual(factory.constructions, [])

    def test_mise_wrapper_only_execs_the_script_with_args(self):
        text = WRAPPER.read_text(encoding="utf-8")
        self.assertIn('exec python3 "${repo_root}/scripts/podcast-abs-ingest.py" "$@"', text)
        self.assertNotIn("ABS_API_KEY=", text)

    def test_script_carries_no_audiobook_source_or_provider_gates(self):
        text = SCRIPT.read_text(encoding="utf-8")
        for forbidden in ("AMA", "DENY", "youtube"):
            self.assertNotIn(forbidden, text)


class AbsClientResponseTests(unittest.TestCase):
    def test_post_json_accepts_an_empty_scan_body(self):
        module = load_module()

        class EmptyResponse:
            def __enter__(self):
                return self

            def __exit__(self, *_args):
                return False

            def read(self):
                return b"<!DOCTYPE html><html><body>ok</body></html>"

        with mock.patch.object(module.url_request, "urlopen",
                               return_value=EmptyResponse()):
            client = module.AbsClient("https://abs.invalid", TOKEN)
            self.assertEqual(client.post_json("/api/libraries/lib-1/scan",
                                               allow_text=True), {})


if __name__ == "__main__":
    unittest.main()
