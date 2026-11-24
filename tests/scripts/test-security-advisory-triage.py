#!/usr/bin/env python3
"""Hermetic fixture tests for scripts/security-advisory-triage.py.

Run with: python3 tests/scripts/test-security-advisory-triage.py
No network, cluster, package manager, ntfy or credential access is performed.
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
TRIAGE_SCRIPT = REPO_ROOT / "scripts" / "security-advisory-triage.py"
AUTHORED_INVENTORY = REPO_ROOT / "docs" / "inventory" / "rss-watch-targets.yaml"
AS_OF = "2026-11-23T00:00:00Z"


INVENTORY_TEMPLATE = """version: 1
hosts:
  - id: workstation
    distro: artix
    package_manager: pacman
    collected_at: "{collected_at}"
    evidence: "pacman -Q, pacman -Qu, checkupdates; sha256:not-provided"
    arch_equivalence: false
    arch_equivalence_status: ambiguous
    packages:
{packages}
repo:
  declared_versions:
    cilium: "1.20.4"
    envoy: "v1.35.9-1770979049-232ed4a26881e4ab4f766f251f258ed424fff663"
    forgejo: "17.0.1-rootless"
    postgres: "16.1"
    miniflux: "2.3.5"
"""

DEFAULT_PACKAGES = """      linux: "7.1.9.artix1-2"
      nginx: "1.30.7-1"
      podman: "6.2.0-1"
      openssl: "4.1.0-1"
"""


def inventory_text(collected_at=AS_OF, packages=DEFAULT_PACKAGES):
    return INVENTORY_TEMPLATE.format(collected_at=collected_at, packages=packages)


def atom(entries):
    if isinstance(entries, (list, tuple)):
        entries = "\n".join(entries)
    return """<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>Arch Linux Security Advisories</title>
  <updated>2026-11-23T00:00:00Z</updated>
{entries}
</feed>
""".format(entries=entries)


def entry(advisory_id, package, affected, fixed, severity="high", date="2026-11-22T00:00:00Z"):
    return """  <entry>
    <id>{advisory_id}</id>
    <title>{advisory_id}: {package} security advisory</title>
    <link rel="alternate" href="https://security.archlinux.org/{advisory_id}"/>
    <updated>{date}</updated>
    <category term="{severity}"/>
    <summary>Package: {package}
Affected: {affected}
Fixed: {fixed}
Severity: {severity}</summary>
  </entry>""".format(
        advisory_id=advisory_id,
        package=package,
        affected=affected.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"),
        fixed=fixed,
        severity=severity,
        date=date,
    )


class TriageCliTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="security-triage-test-")
        self.tmp = Path(self._tmp.name)
        self.inventory = self.tmp / "inventory.yaml"
        self.inventory.write_text(inventory_text(), encoding="utf-8")
        self.env = dict(os.environ)
        self.env["PYTHONDONTWRITEBYTECODE"] = "1"

    def tearDown(self):
        self._tmp.cleanup()

    def run_cli(self, feed_text, *extra_args, inventory_path=None, cwd=None):
        feed = self.tmp / "feed.atom"
        feed.write_text(feed_text, encoding="utf-8")
        command = [
            sys.executable,
            "-B",
            str(TRIAGE_SCRIPT),
            "--input",
            str(feed),
            "--inventory",
            str(inventory_path or self.inventory),
            "--now",
            AS_OF,
            *extra_args,
        ]
        return subprocess.run(
            command,
            cwd=str(cwd or self.tmp),
            env=self.env,
            text=True,
            capture_output=True,
            check=False,
        )

    def findings(self, result):
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["schema_version"], 1)
        self.assertFalse(payload["routing"]["publish"])
        self.assertEqual(payload["routing"]["publisher"], "none")
        return payload

    def test_affected_repo_declared_version(self):
        feed = atom([entry("ASA-202601-01", "miniflux", ">= 2.3.5 < 2.3.6", "2.3.6")])
        payload = self.findings(self.run_cli(feed))
        finding = payload["findings"][0]
        self.assertEqual(finding["classification"], "affected")
        self.assertEqual(finding["advisory"]["package"], "miniflux")
        self.assertEqual(finding["advisory"]["fixed_version"], "2.3.6")
        self.assertEqual(finding["advisory"]["affected_range"], ">= 2.3.5 < 2.3.6")
        self.assertTrue(any(t["source"] == "repo" for t in finding["targets"]))
        self.assertEqual(payload["routing"]["available_topics"][2]["topic"], "athanor-critical")

    def test_fixed_version_not_affected(self):
        feed = atom([entry("ASA-202601-02", "miniflux", "< 2.3.5", "2.3.5")])
        payload = self.findings(self.run_cli(feed))
        finding = payload["findings"][0]
        self.assertEqual(finding["classification"], "not_affected")
        self.assertIn("outside affected range", finding["reason"])

    def test_ambiguous_artix_mapping_is_possible(self):
        feed = atom([entry("ASA-202601-03", "linux", ">= 7.1.9 < 7.2.0", "7.2.0")])
        payload = self.findings(self.run_cli(feed))
        finding = payload["findings"][0]
        self.assertEqual(finding["classification"], "possible")
        self.assertNotEqual(finding["classification"], "not_affected")
        self.assertIn("Artix", finding["reason"])
        host_target = next(t for t in finding["targets"] if t["source"] == "host")
        self.assertFalse(host_target["arch_equivalence_verified"])

    def test_unrelated_package_not_affected(self):
        feed = atom([entry("ASA-202601-04", "totally-unrelated", "< 9.9.9", "9.9.9")])
        payload = self.findings(self.run_cli(feed))
        finding = payload["findings"][0]
        self.assertEqual(finding["classification"], "not_affected")
        self.assertEqual(finding["targets"], [])
        self.assertIn("absent", finding["reason"])

    def test_stale_inventory_downgrades_affected_and_absent(self):
        stale_inventory = self.tmp / "stale.yaml"
        stale_inventory.write_text(
            inventory_text(collected_at="2026-01-01T00:00:00Z"), encoding="utf-8"
        )
        feed = atom(
            [
                entry("ASA-202601-05", "miniflux", ">= 2.3.5 < 2.3.6", "2.3.6"),
                entry("ASA-202601-06", "totally-unrelated", "< 9.9.9", "9.9.9"),
            ]
        )
        payload = self.findings(self.run_cli(feed, inventory_path=stale_inventory))
        self.assertTrue(payload["inventory"]["stale"])
        classes = [f["classification"] for f in payload["findings"]]
        self.assertEqual(classes, ["possible", "possible"])
        for finding in payload["findings"]:
            self.assertIn("stale", finding["reason"])

    def test_unparseable_and_incomplete_advisories_are_unknown(self):
        malformed = self.run_cli("<feed><entry>")
        payload = self.findings(malformed)
        self.assertEqual(len(payload["findings"]), 1)
        self.assertEqual(payload["findings"][0]["classification"], "unknown")
        self.assertTrue(payload["errors"])

        missing_fields = atom(
            """  <entry>
    <id>ASA-202601-07</id>
    <title>ASA-202601-07: broken advisory</title>
    <updated>2026-11-22T00:00:00Z</updated>
    <summary>No package or version evidence here.</summary>
  </entry>"""
        )
        payload = self.findings(self.run_cli(missing_fields))
        self.assertEqual(payload["findings"][0]["classification"], "unknown")
        self.assertNotIn(
            "not_affected", [f["classification"] for f in payload["findings"]]
        )

    def test_missing_version_never_becomes_not_affected(self):
        no_version = self.tmp / "no-version.yaml"
        no_version.write_text(
            inventory_text(
                packages="      linux: \"\"\n      nginx: \"1.30.7-1\"\n"
            ),
            encoding="utf-8",
        )
        feed = atom([entry("ASA-202601-08", "linux", ">= 7.1.9 < 7.2.0", "7.2.0")])
        payload = self.findings(self.run_cli(feed, inventory_path=no_version))
        finding = payload["findings"][0]
        self.assertIn(finding["classification"], {"possible", "unknown"})
        self.assertNotEqual(finding["classification"], "not_affected")
        self.assertTrue(any("version evidence" in t["reason"] for t in finding["targets"]))

    def test_report_flag_controls_artifact_creation(self):
        feed = atom([entry("ASA-202601-09", "nginx", ">= 1.30.0 < 1.30.7-1", "1.30.7-1")])
        result = self.run_cli(feed)
        self.findings(result)
        self.assertEqual(
            sorted(path.name for path in self.tmp.iterdir()),
            ["feed.atom", "inventory.yaml"],
        )

        report = self.tmp / "draft.md"
        result = self.run_cli(feed, "--report", str(report))
        self.findings(result)
        self.assertTrue(report.is_file())
        text = report.read_text(encoding="utf-8")
        self.assertIn("HUMAN GATE", text)
        self.assertIn("pacman -Qi nginx", text)
        self.assertNotIn("pacman -Syu", text)
        self.assertIn("athanor-critical", text)

    def test_stdin_is_accepted_when_input_is_absent(self):
        feed = atom([entry("ASA-202601-10", "postgres", ">= 16.0 < 16.2", "16.2")])
        command = [
            sys.executable,
            "-B",
            str(TRIAGE_SCRIPT),
            "--inventory",
            str(self.inventory),
            "--now",
            AS_OF,
        ]
        result = subprocess.run(
            command,
            input=feed,
            cwd=str(self.tmp),
            env=self.env,
            text=True,
            capture_output=True,
            check=False,
        )
        payload = self.findings(result)
        self.assertEqual(payload["findings"][0]["classification"], "affected")

    def test_authored_inventory_matches_parser_shape(self):
        result = subprocess.run(
            [
                sys.executable,
                "-B",
                str(TRIAGE_SCRIPT),
                "--input",
                "/dev/null",
                "--inventory",
                str(AUTHORED_INVENTORY),
                "--now",
                AS_OF,
            ],
            cwd=str(self.tmp),
            env=self.env,
            text=True,
            capture_output=True,
            check=False,
        )
        payload = self.findings(result)
        self.assertEqual(payload["inventory"]["host_count"], 1)
        self.assertFalse(payload["inventory"]["stale"])
        self.assertEqual(payload["findings"][0]["classification"], "unknown")


    def test_malformed_bounds_never_becomes_not_affected(self):
        feed = atom([entry("ASA-202601-11", "miniflux", ">= nonsense < 9", "9")])
        payload = self.findings(self.run_cli(feed))
        finding = payload["findings"][0]
        self.assertEqual(finding["advisory"]["affected_range"], ">= nonsense < 9")
        self.assertNotEqual(finding["classification"], "not_affected")
        self.assertIn(finding["classification"], {"unknown", "possible"})


if __name__ == "__main__":
    unittest.main(verbosity=2)
