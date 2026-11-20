#!/usr/bin/env python3
"""CLI-level tests for the title-level bytes source selector (T5, S4/S9).

Everything is synthetic: the policy fixture lives in a fresh tempdir and no
byte of copyrighted media, tracker name, magnet URI or domain is involved.
Runner: `python3 -m unittest discover -s tests/scripts -v`
"""

import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from dataclasses import asdict
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "bytes_source_selector.py"
DEFAULT_POLICY = REPO / "config" / "arr-stack" / "romarr" / "source-allowlist.json"

CLASS_IDS = (
    "own_media",
    "purchase",
    "author_license",
    "public_domain",
    "magnet",
    "torrent",
    "usenet",
    "plugin-id",
)
ENABLED_BY_DEFAULT = ("own_media", "purchase")

# Names/localities that must never be recommended by the selector output.
FORBIDDEN_OUTPUT = (
    "tracker",
    "Prowlarr",
    "Torznab",
    "Newznab",
    "qBittorrent",
    "Transmission",
    "Deluge",
    "https://",
    "http://",
    "magnet:?",
    "xt=urn:btih",
    ".local",
    ".com",
)


def load_selector_api():
    """Load the script as a library without changing sys.path."""
    spec = importlib.util.spec_from_file_location("bytes_source_selector_api", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    # dataclasses resolves postponed annotations through sys.modules.
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def policy_fixture(*, enabled=ENABLED_BY_DEFAULT, version=1, include_magnet=True) -> dict:
    """Exact T4 schema: eight classes, no concrete source registered."""
    sources = []
    for class_id in CLASS_IDS:
        if not include_magnet and class_id == "magnet":
            continue
        sources.append(
            {
                "id": class_id.replace("_", "-"),
                "class": class_id,
                "enabled": class_id in enabled,
                "capability": f"synthetic {class_id} capability",
                "endpoint": "repo@ref" if class_id == "plugin-id" else f"class://{class_id}",
                "reason": "operator decision in synthetic fixture",
                "seccomp": True,
            }
        )
    return {
        "version": version,
        "description": "Synthetic policy fixture; no concrete sources",
        "policy": {
            "seccomp_required": True,
            "allow_unsandboxed_plugins": False,
            "flaresolverr": "separate_decision",
        },
        "titles": [
            {
                "id": "re1",
                "title": "Resident Evil 1",
                "platform": "PS1",
                "enabled_classes": list(enabled),
            }
        ],
        "sources": sources,
    }


class SelectorFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="bytes-source-selector-test-")
        self.tmp = Path(self._tmp.name)
        self.policy = self.write_policy("policy.json")

    def tearDown(self):
        self._tmp.cleanup()

    def write_policy(self, name: str, document=None) -> Path:
        path = self.tmp / name
        content = policy_fixture() if document is None else document
        path.write_text(json.dumps(content, indent=2) + "\n", encoding="utf-8")
        return path

    def run_cli(self, *args, cwd=None):
        return subprocess.run(
            [sys.executable, str(SCRIPT), "select", *map(str, args)],
            cwd=cwd or self.tmp,
            capture_output=True,
            text=True,
            check=False,
        )

    def assert_forbidden_absent(self, text: str):
        for forbidden in FORBIDDEN_OUTPUT:
            self.assertNotIn(forbidden, text, f"leaked {forbidden!r}")


class Re1SelectionTests(SelectorFixture):
    def test_json_lists_all_eight_classes_with_magnet_and_torrent_disabled(self):
        result = self.run_cli("--title", "Resident Evil 1", "--policy", self.policy)

        self.assertEqual(0, result.returncode, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(list(CLASS_IDS), [entry["class"] for entry in report["classes"]])
        flags = {entry["class"]: entry["enabled"] for entry in report["classes"]}
        self.assertEqual(
            {class_id: class_id in ENABLED_BY_DEFAULT for class_id in CLASS_IDS}, flags
        )
        self.assertIn("magnet", flags)
        self.assertIn("torrent", flags)
        self.assertFalse(flags["magnet"])
        self.assertFalse(flags["torrent"])

    def test_enabled_classes_are_exactly_own_media_and_purchase(self):
        result = self.run_cli("--title", "Resident Evil 1", "--policy", self.policy)

        self.assertEqual(0, result.returncode, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(list(ENABLED_BY_DEFAULT), report["enabled_classes"])
        self.assertEqual("PS1", report["platform"])
        self.assertEqual("Resident Evil 1", report["title"])

    def test_selecting_an_enabled_class_reports_the_selection(self):
        result = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--class", "own_media"
        )

        self.assertEqual(0, result.returncode, result.stderr)
        self.assertEqual("own_media", json.loads(result.stdout)["selected_class"])

    def test_selecting_disabled_torrent_exits_3_without_recommendation(self):
        result = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--class", "torrent"
        )

        self.assertEqual(3, result.returncode)
        self.assertEqual("", result.stdout)
        self.assertIn("torrent", result.stderr)
        self.assertTrue(
            "disabled" in result.stderr or "deshabilitada" in result.stderr,
            result.stderr,
        )
        self.assert_forbidden_absent(result.stdout + result.stderr)

    def test_selecting_disabled_magnet_class_exits_3(self):
        result = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--class", "magnet"
        )

        self.assertEqual(3, result.returncode)
        self.assertEqual("", result.stdout)


class ErrorContractTests(SelectorFixture):
    def test_unknown_title_exits_2(self):
        result = self.run_cli("--title", "Resident Evil 4", "--policy", self.policy)

        self.assertEqual(2, result.returncode)
        self.assertEqual("", result.stdout)
        self.assertIn("Resident Evil 4", result.stderr)

    def test_missing_policy_exits_2(self):
        missing = self.tmp / "missing-policy.json"
        result = self.run_cli("--title", "Resident Evil 1", "--policy", missing)

        self.assertEqual(2, result.returncode)
        self.assertEqual("", result.stdout)
        self.assertIn(str(missing), result.stderr)

    def test_default_policy_path_is_reported_when_absent(self):
        result = self.run_cli("--title", "Resident Evil 1")

        self.assertEqual(2, result.returncode)
        self.assertEqual("", result.stdout)
        self.assertIn("config/arr-stack/romarr/source-allowlist.json", result.stderr)

    def test_malformed_policy_json_exits_2(self):
        broken = self.tmp / "broken.json"
        broken.write_text("{not json", encoding="utf-8")
        result = self.run_cli("--title", "Resident Evil 1", "--policy", broken)

        self.assertEqual(2, result.returncode)
        self.assertEqual("", result.stdout)

    def test_policy_without_all_eight_classes_exits_2(self):
        incomplete = self.write_policy("incomplete.json", policy_fixture(include_magnet=False))
        result = self.run_cli("--title", "Resident Evil 1", "--policy", incomplete)

        self.assertEqual(2, result.returncode)
        self.assertEqual("", result.stdout)
        self.assertIn("magnet", result.stderr)

    def test_wrong_policy_version_exits_2(self):
        wrong = self.write_policy("wrong-version.json", policy_fixture(version=2))
        result = self.run_cli("--title", "Resident Evil 1", "--policy", wrong)

        self.assertEqual(2, result.returncode)
        self.assertEqual("", result.stdout)

    def test_unknown_source_class_exits_2(self):
        result = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--class", "made-up"
        )

        self.assertEqual(2, result.returncode)
        self.assertEqual("", result.stdout)
        self.assertIn("made-up", result.stderr)


class OutputContractTests(SelectorFixture):
    def test_no_tracker_name_magnet_uri_or_domain_in_stdout(self):
        for fmt in ("json", "text"):
            with self.subTest(format=fmt):
                result = self.run_cli(
                    "--title", "Resident Evil 1", "--policy", self.policy, "--format", fmt
                )
                self.assertEqual(0, result.returncode, result.stderr)
                self.assert_forbidden_absent(result.stdout)

    def test_text_format_is_readable(self):
        result = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--format", "text"
        )

        self.assertEqual(0, result.returncode, result.stderr)
        self.assertIn("Title: Resident Evil 1", result.stdout)
        self.assertIn("Platform: PS1", result.stdout)
        self.assertIn("Enabled classes: own_media, purchase", result.stdout)
        self.assertIn("magnet: disabled", result.stdout)
        self.assertIn("torrent: disabled", result.stdout)
        self.assertIn("Selected class: none", result.stdout)

    def test_cli_writes_nothing_to_repo_or_policy_fixture(self):
        def snapshot(directory: Path):
            return {
                str(path.relative_to(directory)): (path.stat().st_size, path.stat().st_mtime_ns)
                for path in directory.rglob("*")
                if path.is_file()
            }

        before_scripts = snapshot(REPO / "scripts")
        before_tests = snapshot(REPO / "tests" / "scripts")
        before_policy = self.policy.read_bytes()
        before_default = (
            (DEFAULT_POLICY.stat().st_size, DEFAULT_POLICY.stat().st_mtime_ns)
            if DEFAULT_POLICY.exists()
            else None
        )

        for args in (
            ("--title", "Resident Evil 1", "--policy", self.policy),
            ("--title", "Resident Evil 1", "--policy", self.policy, "--class", "torrent"),
            ("--title", "unknown", "--policy", self.policy),
        ):
            self.run_cli(*args)

        self.assertEqual(before_scripts, snapshot(REPO / "scripts"))
        self.assertEqual(before_tests, snapshot(REPO / "tests" / "scripts"))
        self.assertEqual(before_policy, self.policy.read_bytes())
        after_default = (
            (DEFAULT_POLICY.stat().st_size, DEFAULT_POLICY.stat().st_mtime_ns)
            if DEFAULT_POLICY.exists()
            else None
        )
        self.assertEqual(before_default, after_default)
        self.assertEqual(["policy.json"], sorted(p.name for p in self.tmp.iterdir()))


class CandidateApiTests(SelectorFixture):
    """The selector must also hand a structured candidate to a writer."""

    DAT_ID = "redump-ps1-2026-02-14"

    def setUp(self):
        super().setUp()
        self.api = load_selector_api()

    def build(self, source_class="own_media", **kwargs):
        options = {"dat_id": self.DAT_ID}
        options.update(kwargs)
        return self.api.build_candidate(
            self.api.load_policy(self.policy),
            "Resident Evil 1",
            source_class,
            **options,
        )

    def test_build_candidate_returns_a_structured_object(self):
        candidate = self.build()

        self.assertIsInstance(candidate, self.api.SourceCandidate)
        self.assertEqual("Resident Evil 1", candidate.title)
        self.assertEqual("PS1", candidate.platform)
        self.assertEqual("own_media", candidate.source_class)
        self.assertEqual(self.DAT_ID, candidate.dat_id)
        self.assertEqual("sdrl_dats.verify_file", candidate.verifier_ref)
        self.assertEqual("manifest.jsonl", candidate.manifest_ref)

    def test_candidate_identity_is_dat_identity_not_index_category(self):
        candidate = self.build()
        fields = asdict(candidate)

        self.assertEqual(
            {
                "title",
                "platform",
                "source_class",
                "dat_id",
                "verifier_ref",
                "manifest_ref",
            },
            set(fields),
        )
        self.assertEqual(self.DAT_ID, fields["dat_id"])
        self.assertNotIn("category", fields)
        self.assertFalse(hasattr(candidate, "category"))
        with self.assertRaises(TypeError):
            self.api.build_candidate(
                self.api.load_policy(self.policy),
                "Resident Evil 1",
                "own_media",
                category="Console/PS3",
                dat_id=self.DAT_ID,
            )
        with self.assertRaises(TypeError):
            self.api.build_candidate(
                self.api.load_policy(self.policy),
                "Resident Evil 1",
                "own_media",
            )

    def test_candidate_rejects_empty_identity_and_refs(self):
        for kwargs in (
            {"dat_id": ""},
            {"verifier_ref": ""},
            {"manifest_ref": ""},
        ):
            with self.subTest(kwargs=kwargs):
                with self.assertRaises(self.api.CandidateError):
                    self.build(**kwargs)

    def test_disabled_class_cannot_produce_a_candidate(self):
        with self.assertRaises(self.api.DisabledClass):
            self.build("torrent")

    def test_unknown_title_or_class_cannot_produce_a_candidate(self):
        policy = self.api.load_policy(self.policy)
        with self.assertRaises(self.api.SelectionError):
            self.api.build_candidate(policy, "Resident Evil 4", "own_media", dat_id=self.DAT_ID)
        with self.assertRaises(self.api.SelectionError):
            self.api.build_candidate(policy, "Resident Evil 1", "made-up", dat_id=self.DAT_ID)

    def test_candidate_build_is_pure_and_names_no_source_or_download_details(self):
        before_policy = self.policy.read_bytes()
        before_files = sorted(path.name for path in self.tmp.iterdir())

        candidate = self.build()
        payload = json.dumps(asdict(candidate))

        self.assert_forbidden_absent(payload)
        self.assertFalse(hasattr(candidate, "endpoint"))
        self.assertFalse(hasattr(candidate, "url"))
        self.assertEqual(before_policy, self.policy.read_bytes())
        self.assertEqual(before_files, sorted(path.name for path in self.tmp.iterdir()))

    def test_cli_output_contract_survives_the_candidate_api(self):
        before_json = self.run_cli("--title", "Resident Evil 1", "--policy", self.policy).stdout
        candidate = self.build()
        after_json = self.run_cli("--title", "Resident Evil 1", "--policy", self.policy).stdout
        text = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--format", "text"
        ).stdout

        self.assertEqual(before_json, after_json)
        report = json.loads(after_json)
        self.assertEqual(candidate.title, report["title"])
        self.assertEqual(candidate.platform, report["platform"])
        self.assertIsNone(report["selected_class"])
        self.assertIn("Title: Resident Evil 1", text)
        self.assertIn("Selected class: none", text)
        self.assert_forbidden_absent(after_json + text)


if __name__ == "__main__":
    unittest.main()
