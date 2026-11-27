#!/usr/bin/env python3
"""Offline contract tests for the CI sampler's job-lifecycle age gauge.

Upstream probe (T8, recorded in odd/tasks/ci-observability-hardening.md):
`GET /actions/runs/<id>/jobs` returns exactly 12 keys (id, run_id, attempt,
handle, repo_id, owner_id, name, html_url, needs, runs_on, task_id, status) and
NO timestamps. Job wall time therefore cannot come from Forgejo; it is derived
from the age series emitted by this sampler using the libpod container's own
creation field.

STDLIB ONLY, no socket, no environment secrets.

Runner: python3 tests/observability/test_sampler_job_lifecycle.py -v
"""

import importlib.util
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SAMPLER_PATH = ROOT / "apps/forgejo-runner/base/observability/sampler.py"
SPEC = importlib.util.spec_from_file_location("sampler_job_lifecycle", SAMPLER_PATH)
sampler = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(sampler)

# 2023-11-14T22:13:30Z == epoch 1700000010; sample is 90 s later.
SAMPLE_NS = 1_700_000_100_000_000_000
CREATED_SECONDS = 1_700_000_010
CREATED_NANOSECONDS = 1_700_000_010_000_000_000
CREATED_RFC3339 = "2023-11-14T22:13:30Z"
EXISTING_METRICS = (
    "forgejo_ci_job_cpu_cores",
    "forgejo_ci_job_memory_working_set_bytes",
    "forgejo_ci_job_memory_limit_bytes",
    "forgejo_ci_sampler_jobs",
    "forgejo_ci_sampler_heartbeat",
)
AGE_METRIC = "forgejo_ci_job_age_seconds"
DEFAULT_STATS = {
    "cpu_stats": {"cpu": 50.0},
    "memory_stats": {"usage": 1000, "stats": {"inactive_file": 200}, "limit": 2000},
}


class FakePodmanClient:
    """Minimal libpod seam: running_containers() plus stats()."""

    def __init__(self, entries, stats=None):
        self.entries = [dict(entry) for entry in entries]
        self.stats_by_id = stats or {}
        self.stats_calls = []

    def running_containers(self):
        return [dict(entry) for entry in self.entries]

    def stats(self, container_id):
        self.stats_calls.append(container_id)
        return dict(self.stats_by_id.get(container_id, DEFAULT_STATS))


def job_entry(container_id="ctr-1", task_id="4242", **extra):
    entry = {
        "Id": container_id,
        "Names": ["/FORGEJO-ACTIONS-TASK-%s_job" % task_id],
    }
    entry.update(extra)
    return entry


def metrics_by_name(metrics):
    by_name = {}
    for metric in metrics:
        assert metric["name"] not in by_name, "duplicate metric %s" % metric["name"]
        by_name[metric["name"]] = metric
    return by_name


def points(metrics, name):
    by_name = metrics_by_name(metrics)
    return by_name[name]["gauge"]["dataPoints"] if name in by_name else []


def attributes(point):
    return {
        attr["key"]: attr["value"]["stringValue"]
        for attr in point["attributes"]
    }


class CreationEpochTests(unittest.TestCase):
    def test_helper_parses_epoch_seconds_nanoseconds_and_rfc3339(self):
        parse = sampler.container_created_epoch
        self.assertEqual(parse({"Created": CREATED_SECONDS}), float(CREATED_SECONDS))
        self.assertEqual(parse({"Created": CREATED_NANOSECONDS}), float(CREATED_SECONDS))
        self.assertEqual(parse({"Created": CREATED_RFC3339}), float(CREATED_SECONDS))

    def test_helper_accepts_common_creation_aliases(self):
        parse = sampler.container_created_epoch
        for key in ("CreatedAt", "createdAt"):
            with self.subTest(key=key):
                self.assertEqual(parse({key: CREATED_RFC3339}), float(CREATED_SECONDS))

    def test_helper_returns_none_for_missing_or_unparseable_values(self):
        parse = sampler.container_created_epoch
        for entry in (
            {},
            {"Created": None},
            {"Created": ""},
            {"Created": "not-a-timestamp"},
            {"Created": True},
            {"Created": object()},
        ):
            with self.subTest(entry=entry):
                self.assertIsNone(parse(entry))

    def test_helper_does_not_mutate_the_container_entry(self):
        entry = {"Created": CREATED_SECONDS, "Id": "ctr-1"}
        before = dict(entry)
        sampler.container_created_epoch(entry)
        self.assertEqual(entry, before)


class AgeGaugeTests(unittest.TestCase):
    def collect(self, entry, stats=None):
        stats_by_id = {"ctr-1": stats} if stats is not None else None
        client = FakePodmanClient([entry], stats_by_id)
        return sampler.collect(client, SAMPLE_NS)

    def test_age_gauge_value_and_attributes_for_supported_formats(self):
        for value in (CREATED_SECONDS, CREATED_NANOSECONDS, CREATED_RFC3339):
            with self.subTest(value=value):
                metrics, sampled = self.collect(job_entry(Created=value))
                age_points = points(metrics, AGE_METRIC)
                self.assertEqual(len(age_points), 1)
                self.assertEqual(age_points[0]["asDouble"], 90.0)
                self.assertEqual(age_points[0]["timeUnixNano"], str(SAMPLE_NS))
                cpu_points = points(metrics, "forgejo_ci_job_cpu_cores")
                self.assertEqual(len(cpu_points), 1)
                self.assertEqual(attributes(age_points[0]), attributes(cpu_points[0]))
                self.assertEqual(
                    attributes(age_points[0]),
                    {
                        "ci_task_id": "4242",
                        "container_name": "FORGEJO-ACTIONS-TASK-4242_job",
                        "pod": sampler.POD_NAME,
                    },
                )
                self.assertEqual(sampled, 1)

    def test_age_is_clamped_at_zero_for_a_future_creation_time(self):
        metrics, _ = self.collect(job_entry(Created=SAMPLE_NS // 1_000_000_000 + 60))
        age_points = points(metrics, AGE_METRIC)
        self.assertEqual(len(age_points), 1)
        self.assertEqual(age_points[0]["asDouble"], 0.0)

    def test_missing_creation_time_emits_no_age_point_and_changes_nothing_else(self):
        with_created, sampled_with = self.collect(job_entry(Created=CREATED_SECONDS))
        without_created, sampled_without = self.collect(job_entry())
        self.assertEqual(len(points(with_created, AGE_METRIC)), 1)
        self.assertEqual(points(without_created, AGE_METRIC), [])
        self.assertEqual(sampled_with, sampled_without)
        self.assertEqual(
            [metric for metric in with_created if metric["name"] != AGE_METRIC],
            [metric for metric in without_created if metric["name"] != AGE_METRIC],
        )
        self.assertEqual(
            set(metrics_by_name(with_created)), set(EXISTING_METRICS) | {AGE_METRIC}
        )
        self.assertEqual(set(metrics_by_name(without_created)), set(EXISTING_METRICS))

    def test_age_only_point_does_not_increment_sampled(self):
        stats = {"cpu_stats": {}, "memory_stats": {}}
        metrics, sampled = self.collect(job_entry(Created=CREATED_SECONDS), stats)
        self.assertEqual(len(points(metrics, AGE_METRIC)), 1)
        self.assertEqual(points(metrics, "forgejo_ci_job_cpu_cores"), [])
        self.assertEqual(sampled, 0)
        jobs = points(metrics, "forgejo_ci_sampler_jobs")
        self.assertEqual(jobs[0]["asInt"], "0")

    def test_two_cycles_with_fresh_clients_are_identical(self):
        entry = job_entry(Created=CREATED_SECONDS)
        first = sampler.collect(FakePodmanClient([entry]), SAMPLE_NS)
        second = sampler.collect(FakePodmanClient([entry]), SAMPLE_NS)
        self.assertEqual(first, second)

    def test_module_docstring_declares_the_age_contract(self):
        doc = sampler.__doc__ or ""
        self.assertIn("%s " % AGE_METRIC, doc)
        self.assertIn('unit: "s"', doc)
        self.assertIn("wall time", doc)
        self.assertIn("query time", doc)
        self.assertIn("not emitted as a counter", doc)


if __name__ == "__main__":
    unittest.main()
