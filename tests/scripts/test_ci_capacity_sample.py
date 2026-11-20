import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "ci-capacity-sample.sh"
HOUR = 3600


class CiCapacitySampleTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.state = self.root / "samples.jsonl"
        self.env = os.environ.copy()
        self.env["CI_CAPACITY_STATE_FILE"] = str(self.state)
        self.env["CI_CAPACITY_NOW"] = "1763600000"

    def tearDown(self):
        self.tmp.cleanup()

    def run_script(self, *args, env=None):
        e = self.env.copy()
        if env:
            e.update(env)
        return subprocess.run(
            [str(SCRIPT), *args], cwd=self.root, env=e,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )

    def samples(self, count, load1, swap_total=100, gap=HOUR):
        base = 1763600000 - (count - 1) * gap
        return [
            {
                "ts": base + i * gap,
                "load1": load1,
                "load5": load1,
                "load15": load1,
                "cores": 12,
                "swap_in_total": swap_total,
                "swap_out_total": swap_total,
                "job_cores": 5.0,
                "jobs": 2,
            }
            for i in range(count)
        ]

    def write_samples(self, rows):
        self.state.write_text(
            "".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8"
        )

    def test_verdict_incomplete_on_short_window(self):
        self.write_samples(self.samples(3, 6.0))
        result = self.run_script("--verdict")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertEqual(result.stdout.strip(), "INCOMPLETE")

    def test_verdict_go_on_healthy_window(self):
        self.write_samples(self.samples(49, 6.0))
        result = self.run_script("--verdict")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "GO")

    def test_verdict_no_go_on_high_load(self):
        rows = self.samples(49, 6.0)
        for row in rows[-5:]:
            row["load1"] = 11.0
        self.write_samples(rows)
        result = self.run_script("--verdict")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.strip(), "NO-GO")

    def test_verdict_no_go_on_sustained_swap(self):
        rows = self.samples(49, 6.0)
        for i, row in enumerate(rows[-5:]):
            row["swap_out_total"] = 100 + (i + 1) * 50
        self.write_samples(rows)
        result = self.run_script("--verdict")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.strip(), "NO-GO")

    def test_sample_appends_record_with_overrides(self):
        loadavg = self.root / "loadavg"
        vmstat = self.root / "vmstat"
        loadavg.write_text("6.50 5.00 4.00 1/100 123\n", encoding="utf-8")
        vmstat.write_text("pswpin 10\npswpout 20\n", encoding="utf-8")
        result = self.run_script(
            "--sample",
            env={
                "CI_CAPACITY_PROC_LOADAVG": str(loadavg),
                "CI_CAPACITY_PROC_VMSTAT": str(vmstat),
                "CI_CAPACITY_CORES": "12",
                "CI_CAPACITY_JOB_CORES": "5.5",
                "CI_CAPACITY_JOBS": "3",
            },
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        rows = [json.loads(line) for line in self.state.read_text().splitlines()]
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["ts"], 1763600000)
        self.assertEqual(rows[0]["load1"], 6.5)
        self.assertEqual(rows[0]["cores"], 12)
        self.assertEqual(rows[0]["swap_in_total"], 10)
        self.assertEqual(rows[0]["swap_out_total"], 20)
        self.assertEqual(rows[0]["job_cores"], 5.5)
        self.assertEqual(rows[0]["jobs"], 3)


if __name__ == "__main__":
    unittest.main()
