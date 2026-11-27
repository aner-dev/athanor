import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "ci-docs-only.sh"


class CiDocsOnlyTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.env = os.environ.copy()
        self.env["GIT_AUTHOR_NAME"] = "Test"
        self.env["GIT_AUTHOR_EMAIL"] = "test@example.invalid"
        self.env["GIT_COMMITTER_NAME"] = "Test"
        self.env["GIT_COMMITTER_EMAIL"] = "test@example.invalid"
        self.git("init", "-q", "-b", "main")
        self.write("README.md", "base\n")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.git("branch", "base")

    def tearDown(self):
        self.tmp.cleanup()

    def git(self, *args):
        return subprocess.run(
            ["git", *args], cwd=self.root, env=self.env, check=True,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        ).stdout

    def write(self, rel, content):
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "change")

    def run_script(self):
        return subprocess.run(
            [str(SCRIPT), "--base", "base"], cwd=self.root, env=self.env,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )

    def test_docs_guide_is_docs_only(self):
        self.write("docs/guides/example.md", "doc\n")
        self.commit()
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "docs-only")

    def test_odd_tracker_is_docs_only(self):
        self.write("odd/tasks/example.md", "tracker\n")
        self.commit()
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "docs-only")

    def test_docs_adr_is_not_docs_only(self):
        self.write("docs/adr/099-example.md", "adr\n")
        self.commit()
        result = self.run_script()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.strip(), "mixed")

    def test_docs_til_is_not_docs_only(self):
        self.write("docs/til/2026-11-19-example.md", "til\n")
        self.commit()
        result = self.run_script()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.strip(), "mixed")

    def test_workflow_change_is_not_docs_only(self):
        self.write(".forgejo/workflows/pr-gate.yaml", "name: probe\n")
        self.commit()
        result = self.run_script()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.strip(), "mixed")

    def test_mixed_diff_is_not_docs_only(self):
        self.write("docs/guides/example.md", "doc\n")
        self.write("scripts/example.sh", "#!/bin/sh\n")
        self.commit()
        result = self.run_script()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.strip(), "mixed")

    def test_empty_diff_is_not_docs_only(self):
        result = self.run_script()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.strip(), "mixed")


if __name__ == "__main__":
    unittest.main()
