#!/usr/bin/env python3
"""Operator-owned ROMarr source policy catalog (T4, S4-S6).

Static contract for the class-level catalog consumed by T5's title selector:
schema, RE1 defaults, representable-but-disabled network classes, no concrete
provider, seccomp/FlareSolverr policy, and the documentation links that make
enablement an operator decision. Runner:
`python3 -m unittest discover -s tests/scripts -v`
"""

import json
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CATALOG = REPO / "config" / "arr-stack" / "romarr" / "source-allowlist.json"
POLICY_DOC = REPO / "docs" / "conventions" / "romarr-source-policy.md"
SDRL_DOC = REPO / "docs" / "conventions" / "acquisition-sdrl.md"
GUIDES_INDEX = REPO / "docs" / "guides" / "README.md"

EXPECTED_CLASSES = {
    "own_media",
    "purchase",
    "author_license",
    "public_domain",
    "magnet",
    "torrent",
    "usenet",
    "plugin-id",
}
RE1_DEFAULT_CLASSES = ["own_media", "purchase"]
SOURCE_KEYS = {"id", "class", "enabled", "capability", "endpoint", "reason", "seccomp"}
POLICY_KEYS = {"seccomp_required", "allow_unsandboxed_plugins", "flaresolverr"}
TOP_KEYS = {"version", "description", "policy", "titles", "sources"}
DOMAIN_RE = re.compile(
    r"(?<![A-Za-z0-9_.-])(?:[A-Za-z0-9-]+\.)+"
    r"(?:com|net|org|io|info|tv|co|me|xyz|onion|cc|ws|eu|dev|edu|ru)(?![A-Za-z0-9_.-])",
    re.IGNORECASE,
)
SCHEME_RE = re.compile(r"[a-z][a-z0-9+.-]*://", re.IGNORECASE)
# Known tracker names are forbidden in the catalog even when no domain is present.
TRACKER_NAMES = ("1337x", "kickass", "thepiratebay", "rarbg", "nyaa", "torrentleech")


class RomarrSourcePolicyTests(unittest.TestCase):
    def setUp(self):
        self.catalog_exists = CATALOG.is_file()
        self.raw = CATALOG.read_text(encoding="utf-8") if self.catalog_exists else ""
        self.catalog = json.loads(self.raw) if self.catalog_exists else {}
        self.policy_doc = POLICY_DOC.read_text(encoding="utf-8") if POLICY_DOC.is_file() else ""
        self.sdrl_doc = SDRL_DOC.read_text(encoding="utf-8") if SDRL_DOC.is_file() else ""
        self.guides_index = GUIDES_INDEX.read_text(encoding="utf-8") if GUIDES_INDEX.is_file() else ""

    def sources_for(self, source_class):
        return [s for s in self.catalog.get("sources", []) if s.get("class") == source_class]

    def test_catalog_has_exact_t5_schema(self):
        self.assertTrue(self.catalog_exists, f"missing {CATALOG}")
        self.assertEqual(TOP_KEYS, set(self.catalog))
        self.assertEqual(1, self.catalog["version"])
        self.assertIsInstance(self.catalog["description"], str)
        self.assertTrue(self.catalog["description"].strip())
        self.assertEqual(POLICY_KEYS, set(self.catalog["policy"]))
        sources = self.catalog["sources"]
        self.assertIsInstance(sources, list)
        self.assertTrue(sources)
        for source in sources:
            self.assertEqual(SOURCE_KEYS, set(source), source.get("id"))
            self.assertTrue(source["id"].strip())
            self.assertIsInstance(source["enabled"], bool)
            self.assertTrue(source["capability"].strip())
            self.assertTrue(source["endpoint"].strip())
            self.assertTrue(source["reason"].strip())
        ids = [s["id"] for s in sources]
        self.assertEqual(len(ids), len(set(ids)))
        self.assertEqual(EXPECTED_CLASSES, {s["class"] for s in sources})

    def test_re1_default_classes_are_exactly_own_media_and_purchase(self):
        titles = self.catalog.get("titles", [])
        re1 = [t for t in titles if t.get("id") == "re1"]
        self.assertEqual(1, len(re1), "RE1 must be a single titled fixture")
        title = re1[0]
        self.assertEqual({"id", "title", "platform", "enabled_classes"}, set(title))
        self.assertEqual("Resident Evil 1", title["title"])
        self.assertEqual("PS1", title["platform"])
        self.assertEqual(RE1_DEFAULT_CLASSES, title["enabled_classes"])
        enabled = {s["class"] for s in self.catalog.get("sources", []) if s["enabled"]}
        self.assertEqual(set(RE1_DEFAULT_CLASSES), enabled)

    def test_magnet_and_torrent_are_disabled_class_placeholders(self):
        for source_class in ("magnet", "torrent"):
            with self.subTest(source_class=source_class):
                entries = self.sources_for(source_class)
                self.assertEqual(1, len(entries))
                entry = entries[0]
                self.assertFalse(entry["enabled"])
                self.assertEqual(f"class://{source_class}", entry["endpoint"])
                self.assertEqual(entry["class"], source_class)
                self.assertIn("operator", entry["reason"].lower())

    def test_catalog_contains_no_concrete_provider_or_domain(self):
        self.assertTrue(self.catalog_exists, f"missing {CATALOG}")
        blob = self.raw.lower()
        for forbidden in ("magnet:?", "xt=urn:btih", "www.", *TRACKER_NAMES):
            self.assertNotIn(forbidden, blob, forbidden)
        self.assertEqual({"class://"}, {m.group(0).lower() for m in SCHEME_RE.finditer(blob)})
        self.assertEqual([], DOMAIN_RE.findall(blob))
        plugin = self.sources_for("plugin-id")
        self.assertEqual(1, len(plugin))
        self.assertEqual("repo@ref", plugin[0]["endpoint"])

    def test_seccomp_is_mandatory_and_flaresolverr_is_a_separate_decision(self):
        policy = self.catalog.get("policy", {})
        self.assertIs(policy.get("seccomp_required"), True)
        self.assertIs(policy.get("allow_unsandboxed_plugins"), False)
        self.assertEqual("separate_decision", policy.get("flaresolverr"))
        for source in self.catalog.get("sources", []):
            with self.subTest(source=source.get("id")):
                self.assertIs(source["seccomp"], True)
        doc = self.policy_doc.lower()
        for needle in (
            "seccomp",
            "romarr_allow_unsandboxed_plugins=1",
            "prohibited",
            "flaresolverr",
            "separate decision",
            "rom hub",
            "dat",
            "adr-129",
            "verified/",
        ):
            self.assertIn(needle, doc, needle)

    def test_enablement_is_operator_owned_and_recorded_in_docs(self):
        self.assertTrue(POLICY_DOC.is_file(), f"missing {POLICY_DOC}")
        self.assertRegex(
            self.policy_doc,
            re.compile(r"(?i)(operator[^\n]*(?:decision|enabl|record)|(?:decision|enabl|record)[^\n]*operator)"),
        )
        for source in self.catalog.get("sources", []):
            if not source["enabled"]:
                with self.subTest(source=source["id"]):
                    self.assertRegex(source["reason"], r"(?i)operator|policy")
        plugin = self.sources_for("plugin-id")[0]
        self.assertFalse(plugin["enabled"])
        self.assertIn("source", plugin["capability"].lower())
        sdrl_section_5 = self.sdrl_doc.split("## 5.", 1)[-1].split("## 6.", 1)[0]
        self.assertIn("romarr-source-policy.md", sdrl_section_5)
        self.assertEqual(1, self.guides_index.count("romarr-source-policy.md"))
        self.assertEqual(1, self.guides_index.count("../conventions/romarr-source-policy.md"))


if __name__ == "__main__":
    unittest.main()
