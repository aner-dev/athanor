#!/usr/bin/env python3
"""Compact T7 probes: CLI shape, class gates, DAT-identity candidate, purity.

Synthetic policy in a fresh tempdir; no source enablement, tracker, download,
repository write or network call. Runner:
`python3 -m unittest discover -s tests/scripts -v`
"""

import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from dataclasses import asdict
from pathlib import Path
from unittest.mock import patch

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "bytes_source_selector.py"
DAT_ID = "redump-ps1-2026-02-14"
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
ENABLED = ("own_media", "purchase")
FORBIDDEN = (
    "tracker",
    "prowlarr",
    "torznab",
    "newznab",
    "jackett",
    "bitmagnet",
    "qbittorrent",
    "transmission",
    "deluge",
    "https://",
    "http://",
    "magnet:?",
    "xt=urn:btih",
    ".local",
    ".com",
)


def load_api():
    """Import the selector as a library without changing sys.path."""
    spec = importlib.util.spec_from_file_location("bytes_source_selector_t7_probe", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    # dataclasses resolves postponed annotations through sys.modules.
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def policy_document():
    return {
        "version": 1,
        "description": "Synthetic T7 probe policy; no concrete source",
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
                "enabled_classes": list(ENABLED),
            }
        ],
        "sources": [
            {
                "id": class_id.replace("_", "-"),
                "class": class_id,
                "enabled": class_id in ENABLED,
                "capability": f"synthetic {class_id}",
                "endpoint": f"class://{class_id}",
                "reason": "operator decision in synthetic fixture",
                "seccomp": True,
            }
            for class_id in CLASS_IDS
        ],
    }


class SelectorT7ProbeTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="selector-t7-probe-")
        self.addCleanup(self._tmp.cleanup)
        self.policy = Path(self._tmp.name) / "policy.json"
        self.policy.write_text(json.dumps(policy_document(), indent=2) + "\n", encoding="utf-8")
        self.api = load_api()

    def run_cli(self, *args):
        return subprocess.run(
            [sys.executable, str(SCRIPT), "select", *map(str, args)],
            cwd=self._tmp.name,
            capture_output=True,
            text=True,
            check=False,
        )

    def assert_no_leak(self, text):
        lowered = text.lower()
        for term in FORBIDDEN:
            self.assertNotIn(term, lowered, f"leaked {term!r}")

    def test_cli_shape_unchanged(self):
        result = self.run_cli("--title", "Resident Evil 1", "--policy", self.policy)

        self.assertEqual(0, result.returncode, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(list(CLASS_IDS), [entry["class"] for entry in report["classes"]])
        self.assertEqual(list(ENABLED), report["enabled_classes"])
        self.assertIsNone(report["selected_class"])

        text = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--format", "text"
        )
        self.assertEqual(0, text.returncode, text.stderr)
        self.assertTrue(text.stdout.endswith("  plugin-id: disabled\nSelected class: none\n\n"))
        self.assert_no_leak(result.stdout + text.stdout)

    def test_disabled_and_unknown_class_exit_codes_and_messages(self):
        disabled = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--class", "torrent"
        )
        self.assertEqual(3, disabled.returncode)
        self.assertEqual("", disabled.stdout)
        self.assertEqual(
            "bytes-source-selector: clase 'torrent' deshabilitada para "
            "'Resident Evil 1'; sin recomendación de fuente\n",
            disabled.stderr,
        )

        unknown = self.run_cli(
            "--title", "Resident Evil 1", "--policy", self.policy, "--class", "made-up"
        )
        self.assertEqual(2, unknown.returncode)
        self.assertEqual("", unknown.stdout)
        self.assertEqual(
            "bytes-source-selector: clase de fuente desconocida: made-up\n",
            unknown.stderr,
        )
        self.assert_no_leak(disabled.stdout + disabled.stderr + unknown.stdout + unknown.stderr)

    def test_candidate_carries_dat_identity_and_rejects_invalid_input(self):
        api = self.api
        policy = api.load_policy(self.policy)

        candidate = api.build_candidate(
            policy, "Resident Evil 1", "own_media", dat_id=DAT_ID
        )
        self.assertEqual(
            {
                "title",
                "platform",
                "source_class",
                "dat_id",
                "verifier_ref",
                "manifest_ref",
            },
            set(asdict(candidate)),
        )
        self.assertEqual("Resident Evil 1", candidate.title)
        self.assertEqual("own_media", candidate.source_class)
        self.assertEqual(DAT_ID, candidate.dat_id)
        self.assertFalse(hasattr(candidate, "category"))

        with self.assertRaises(TypeError):
            api.build_candidate(
                policy,
                "Resident Evil 1",
                "own_media",
                category="Console/PS3",
                dat_id=DAT_ID,
            )
        with self.assertRaises(TypeError):
            api.build_candidate(policy, "Resident Evil 1", "own_media")
        for kwargs in (
            {"dat_id": ""},
            {"verifier_ref": ""},
            {"manifest_ref": ""},
        ):
            options = {"dat_id": DAT_ID}
            options.update(kwargs)
            with self.subTest(kwargs=kwargs), self.assertRaises(api.CandidateError):
                api.build_candidate(policy, "Resident Evil 1", "own_media", **options)
        with self.assertRaises(api.DisabledClass):
            api.build_candidate(policy, "Resident Evil 1", "torrent", dat_id=DAT_ID)
        with self.assertRaises(api.SelectionError):
            api.build_candidate(policy, "Resident Evil 1", "made-up", dat_id=DAT_ID)
        with self.assertRaises(api.SelectionError):
            api.build_candidate(policy, "Resident Evil 4", "own_media", dat_id=DAT_ID)
        self.assert_no_leak(json.dumps(asdict(candidate)))

    def test_build_candidate_is_pure_with_io_and_network_blocked(self):
        api = self.api
        policy = api.load_policy(self.policy)

        with patch("builtins.open", side_effect=AssertionError("open() called")), patch(
            "socket.socket", side_effect=AssertionError("socket created")
        ):
            candidate = api.build_candidate(
                policy, "Resident Evil 1", "own_media", dat_id=DAT_ID
            )

        self.assertEqual(DAT_ID, candidate.dat_id)
        self.assertEqual("sdrl_dats.verify_file", candidate.verifier_ref)
        self.assertEqual("manifest.jsonl", candidate.manifest_ref)


if __name__ == "__main__":
    unittest.main()
