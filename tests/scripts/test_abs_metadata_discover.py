#!/usr/bin/env python3
"""Offline tests for the yt-dlp source -> spoken-library title discoverer.

The synthetic info JSON is built in memory in a fresh system temp directory:
no raw dump, no credential, no live API and no committed DENY link.
"""

import copy
import hashlib
import importlib.util
import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

# Importing a hyphenated script from scripts/ must not leave a __pycache__.
sys.dont_write_bytecode = True

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "abs-metadata-discover.py"
FIXTURE = REPO / "config" / "spoken-library" / "titles" / "tao-te-king" / "title.json"

VIDEO_ID = "uJEYcCgZ7mI"
CHANNEL = "AMA Audiolibros"
SOURCE_URL = "https://www.youtube.com/watch?v=" + VIDEO_ID
CANONICAL_DESCRIPTION = (
    'El Tao Te King de Lao Tse «Viejo Maestro», texto clásico chino. Su nombre procede de las '
    'palabras con las que empiezan cada una de sus dos partes: Tao («El Camino», capítulo 1) y '
    'Virtud (capítulo 38), con el añadido King («libro clásico»). Según la tradición fue escrito '
    'alrededor del siglo VI a. C. Es uno de los fundamentos del taoísmo filosófico y tuvo fuerte '
    'influencia en el legalismo y el neoconfucianismo. Audiolibro completo en español con música '
    'y texto, en 81 capítulos, con voz real humana.'
)

# DENY links are assembled at runtime; the committed fixture never contains one.
DENY_SAMPLES = (
    "https://" + "www.amazon." + "com/dp/xyz",
    "https://" + "www.audible." + "com/pd/xyz",
    "https://" + "www.paypal." + "com/paypalme/xyz",
    "https://" + "www.goodreads." + "com/book/show/xyz",
    "https://" + "denied-acquisition-source." + "invalid/dl/xyz",
    "https://" + "denied-acquisition-source." + "invalid/md5/xyz",
    "https://" + "books.google." + "com/books?id=xyz",
)
DENY_TOKENS = ("amazon", "audible", "paypal", "goodreads",
               "denied acquisition source", "google books", "books.google", "amzn.to")

JPEG = b"\xff\xd8\xff\xe0" + b"fake jpeg payload" + b"\xff\xd9"
PNG = b"\x89PNG\r\n\x1a\n" + b"fake png payload"
NOT_AN_IMAGE = b"this is definitely not an image"


def load_discoverer():
    spec = importlib.util.spec_from_file_location("abs_metadata_discover", SCRIPT)
    if spec is None or spec.loader is None:
        raise AssertionError(f"discoverer is missing: {SCRIPT}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def synthetic_info(**overrides):
    """Small yt-dlp-shaped mapping, independent of the real 176 kB dump."""
    info = {
        "id": VIDEO_ID,
        "channel": CHANNEL,
        "uploader": CHANNEL,
        "title": 'Lao Tse - Tao Te King (Audiolibro Completo en Español) "Voz Real Humana"',
        "description": "Audiolibro en español. El Tao Te King de Lao Tse, texto clásico chino.",
        "tags": ["tao te king", "taoismo", "TAO TE KING", "tao te king español", "audiolibro"],
        "webpage_url": SOURCE_URL,
    }
    info.update(overrides)
    return info


class DiscovererTests(unittest.TestCase):
    def setUp(self):
        self.discoverer = load_discoverer()
        self.fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
        # The public tree holds the synthetic offline fixture; the discoverer
        # under test derives source fields from a synthetic AMA/uJEY dump, so
        # normalize the in-memory base doc (never the file) to that identity.
        self.fixture["identity"]["p0"] = CHANNEL + ":" + VIDEO_ID
        self.fixture.setdefault("abs_item_id", "00000000-0000-4000-8000-000000000000")
        self.fixture["metadata"]["title"] = "Tao Te King"
        self.fixture["metadata"]["authors"] = ["Lao Tse"]
        self.fixture["metadata"]["description"] = CANONICAL_DESCRIPTION
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.info_path = self.root / "info.json"
        self.title_path = self.root / "title.json"
        self.cover_path = self.root / "source-cover.jpg"
        self.info_path.write_text(json.dumps(synthetic_info()), encoding="utf-8")
        self.title_path.write_text(json.dumps(self.fixture, indent=2, ensure_ascii=False) + "\n",
                                   encoding="utf-8")
        self.cover_path.write_bytes(JPEG)

    def run_cli(self, argv):
        stdout, stderr = io.StringIO(), io.StringIO()
        with redirect_stdout(stdout), redirect_stderr(stderr):
            code = self.discoverer.main([str(a) for a in argv])
        return code, stdout.getvalue(), stderr.getvalue()

    def apply(self, *, cover=True):
        argv = ["--info", self.info_path, "--title", self.title_path]
        if cover:
            argv += ["--cover", self.cover_path]
        return self.run_cli(argv)

    def derived(self, *, cover=True):
        info_bytes = self.info_path.read_bytes()
        cover_bytes = self.cover_path.read_bytes() if cover else None
        return self.discoverer.derive_document(
            json.loads(self.info_path.read_text(encoding="utf-8")),
            copy.deepcopy(self.fixture),
            info_sha256=hashlib.sha256(info_bytes).hexdigest(),
            cover_bytes=cover_bytes,
            title_path=self.title_path,
        )

    def assert_clean(self, value):
        text = value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)
        lowered = text.casefold()
        for token in DENY_TOKENS:
            self.assertNotIn(token, lowered, token)

    # -- derivation ---------------------------------------------------------

    def test_derives_source_fields_and_measured_sha256s(self):
        document = self.derived()
        metadata = document["metadata"]
        self.assertEqual(metadata["title"], "Tao Te King")
        self.assertEqual(metadata["authors"], ["Lao Tse"])
        self.assertEqual(metadata["narrators"], [CHANNEL])
        self.assertEqual(metadata["language"], "es")
        self.assertEqual(metadata["description"], CANONICAL_DESCRIPTION)
        self.assertEqual(metadata["genres"], ["tao te king", "taoismo", "tao te king español",
                                              "audiolibro"])
        self.assertEqual(document["identity"]["p0"], CHANNEL + ":" + VIDEO_ID)
        self.assertEqual(document["cover"]["mode"], "repo_file")
        self.assertEqual(document["cover"]["value"], str(self.root / "cover.jpg"))
        self.assertNotIn("_review_required", document["cover"])

        provenance = document["provenance"]
        source = next(entry for entry in provenance
                      if entry.get("url") == SOURCE_URL and entry.get("role") == "source-dump")
        self.assertEqual(source["retrieved_at"], "2026-11-20")
        self.assertEqual(source["sha256"],
                         hashlib.sha256(self.info_path.read_bytes()).hexdigest())
        self.assertEqual(source["cover_sha256"],
                         hashlib.sha256(self.cover_path.read_bytes()).hexdigest())
        self.assert_clean(document)
        self.assert_clean(provenance)

    def test_accepts_another_video_from_the_same_allowed_channel(self):
        new_id = "NS8I5GjTVpA"
        info = synthetic_info(
            id=new_id,
            channel_id="UCjgHGAoDMD0ERDJctpem1vA",
            title='Platón - La República (Audiolibro Completo en Español) "Voz Real Humana"',
            description="Audiolibro en español. Platón y La República, diálogo filosófico.",
            tags=["platón", "República", "audiolibro"],
            webpage_url="https://www.youtube.com/watch?v=" + new_id,
        )
        self.info_path.write_text(json.dumps(info, ensure_ascii=False), encoding="utf-8")
        title = copy.deepcopy(self.fixture)
        title["identity"]["p0"] = CHANNEL + ":" + new_id
        title["metadata"].update({
            "title": "La República",
            "authors": ["Platón"],
            "description": info["description"],
        })
        self.title_path.write_text(json.dumps(title, indent=2, ensure_ascii=False) + "\n",
                                   encoding="utf-8")
        document = self.discoverer.derive_document(
            info, title, info_sha256=hashlib.sha256(self.info_path.read_bytes()).hexdigest(),
            cover_bytes=None, title_path=self.title_path,
        )
        self.assertEqual(document["identity"]["p0"], CHANNEL + ":" + new_id)
        self.assertEqual(document["metadata"]["title"], "La República")
        self.assertEqual(document["metadata"]["authors"], ["Platón"])

    def test_rejects_unknown_channel_even_with_valid_title_shape(self):
        info = synthetic_info(channel="Canal Extraño", uploader="Canal Extraño",
                              channel_id="UCunknown0000000000000000")
        self.info_path.write_text(json.dumps(info, ensure_ascii=False), encoding="utf-8")
        with self.assertRaises(self.discoverer.DiscoverError):
            self.discoverer.derive_document(
                info, copy.deepcopy(self.fixture),
                info_sha256=hashlib.sha256(self.info_path.read_bytes()).hexdigest(),
                cover_bytes=None, title_path=self.title_path,
            )

    def test_rejects_channel_id_mismatch_for_allowed_channel_name(self):
        info = synthetic_info(channel_id="UCmismatch000000000000000")
        self.info_path.write_text(json.dumps(info, ensure_ascii=False), encoding="utf-8")
        with self.assertRaises(self.discoverer.DiscoverError):
            self.discoverer.derive_document(
                info, copy.deepcopy(self.fixture),
                info_sha256=hashlib.sha256(self.info_path.read_bytes()).hexdigest(),
                cover_bytes=None, title_path=self.title_path,
            )

    def test_preserves_repo_owned_data_and_clears_only_derived_review_markers(self):
        document = self.derived()
        for key in ("schema_version", "library", "paths", "abs_item_id", "collections",
                    "pkm", "_why_json"):
            self.assertEqual(document[key], self.fixture[key], key)
        self.assertEqual(document["metadata"]["_review_required"],
                         {"series": True, "isbn": True})
        self.assertEqual(document["metadata"]["series"], [])
        self.assertIsNone(document["metadata"]["isbn"])
        self.assertEqual(document["identity"], self.fixture["identity"])

    def test_deny_links_are_stripped_from_tags_and_never_reach_any_output(self):
        info = synthetic_info(
            description="Audiolibro en español. El Tao Te King de Lao Tse. "
                        + " ".join(DENY_SAMPLES),
            tags=["tao te king", "TAO TE KING", "español"] + list(DENY_SAMPLES),
        )
        self.info_path.write_text(json.dumps(info, ensure_ascii=False), encoding="utf-8")
        document = self.derived()
        self.assertEqual(document["metadata"]["genres"],
                         ["tao te king", "español"])
        self.assert_clean(document)
        code, out, err = self.run_cli(["--check", "--info", self.info_path,
                                       "--title", self.title_path, "--cover", self.cover_path])
        self.assertEqual(code, 0, err)
        self.assert_clean(out)
        self.assert_clean(err)

    def test_check_prints_plan_without_writing_descriptor_or_cover(self):
        title_before = self.title_path.read_bytes()
        code, out, err = self.run_cli(["--check", "--info", self.info_path,
                                       "--title", self.title_path, "--cover", self.cover_path])
        self.assertEqual(code, 0, err)
        self.assertEqual(self.title_path.read_bytes(), title_before)
        self.assertFalse((self.root / "cover.jpg").exists())
        self.assertIn("Tao Te King", out)
        self.assertIn("provenance.sha256: ", out)
        self.assertIn("no writes", out)
        self.assert_clean(out)

    def test_apply_copies_byte_identical_cover_and_second_apply_is_a_no_op(self):
        code, out, err = self.apply()
        self.assertEqual(code, 0, err)
        target = self.root / "cover.jpg"
        self.assertEqual(target.read_bytes(), self.cover_path.read_bytes())
        first_title = self.title_path.read_bytes()
        first_cover = target.read_bytes()
        document = json.loads(first_title.decode("utf-8"))
        self.assertEqual(document["cover"]["mode"], "repo_file")
        self.assertEqual(document["cover"]["value"], str(target))
        self.assertIn("wrote", out)

        code, out, err = self.apply()
        self.assertEqual(code, 0, err)
        self.assertEqual(self.title_path.read_bytes(), first_title)
        self.assertEqual(target.read_bytes(), first_cover)
        self.assertIn("unchanged", out)

    def test_check_then_apply_leaves_identical_document(self):
        self.run_cli(["--check", "--info", self.info_path, "--title", self.title_path,
                      "--cover", self.cover_path])
        check_document = self.derived()
        self.apply()
        applied = json.loads(self.title_path.read_text(encoding="utf-8"))
        self.assertEqual(applied, check_document)

    def test_preserves_existing_provenance_and_requires_role(self):
        old = {"url": "https://example.invalid/old", "retrieved_at": "2026-01-01",
               "sha256": "0" * 64, "role": "source-dump"}
        self.fixture["provenance"].append(old)
        self.title_path.write_text(
            json.dumps(self.fixture, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8")
        document = self.derived()
        self.assertIn(old, document["provenance"])
        source_entries = [entry for entry in document["provenance"]
                          if entry.get("url") == SOURCE_URL]
        self.assertEqual(source_entries[0]["role"], "source-dump")

    # -- fail closed --------------------------------------------------------

    def test_fail_closed_on_missing_or_invalid_info(self):
        title_before = self.title_path.read_bytes()
        self.info_path.unlink()
        code, _, err = self.apply()
        self.assertNotEqual(code, 0)
        self.assertTrue(err)
        self.assertEqual(self.title_path.read_bytes(), title_before)
        self.assertFalse((self.root / "cover.jpg").exists())

        self.info_path.write_text("{not json", encoding="utf-8")
        code, _, err = self.apply()
        self.assertNotEqual(code, 0)
        self.assertTrue(err)
        self.assertEqual(self.title_path.read_bytes(), title_before)

    def test_fail_closed_on_unknown_video_id_or_channel(self):
        title_before = self.title_path.read_bytes()
        for key, value in (("id", "someOtherVideo"), ("channel", "Another Channel"),
                           ("uploader", "Another Uploader")):
            with self.subTest(key=key):
                info = synthetic_info(**{key: value})
                self.info_path.write_text(json.dumps(info), encoding="utf-8")
                code, _, err = self.apply()
                self.assertNotEqual(code, 0)
                self.assertTrue(err)
                self.assertEqual(self.title_path.read_bytes(), title_before)
                self.assertFalse((self.root / "cover.jpg").exists())

    def test_denied_url_marker_fails_closed_before_any_write(self):
        title_before = self.title_path.read_bytes()
        info = synthetic_info(
            webpage_url=SOURCE_URL + "&denied-acquisition-source=1")
        self.info_path.write_text(json.dumps(info), encoding="utf-8")
        code, out, err = self.apply()
        self.assertNotEqual(code, 0)
        self.assertIn("URL gate", err)
        self.assertEqual(self.title_path.read_bytes(), title_before)
        self.assertFalse((self.root / "cover.jpg").exists())
        self.assert_clean(out)
        self.assert_clean(err)

    def test_fail_closed_on_non_jpeg_or_png_cover(self):
        title_before = self.title_path.read_bytes()
        self.cover_path.write_bytes(NOT_AN_IMAGE)
        code, _, err = self.apply()
        self.assertNotEqual(code, 0)
        self.assertTrue(err)
        self.assertEqual(self.title_path.read_bytes(), title_before)
        self.assertFalse((self.root / "cover.jpg").exists())

    def test_accepts_png_cover_and_derives_its_sha256(self):
        self.cover_path.write_bytes(PNG)
        document = self.derived()
        source = next(entry for entry in document["provenance"]
                      if entry.get("url") == SOURCE_URL)
        self.assertEqual(source["cover_sha256"],
                         hashlib.sha256(PNG).hexdigest())


if __name__ == "__main__":
    unittest.main()
