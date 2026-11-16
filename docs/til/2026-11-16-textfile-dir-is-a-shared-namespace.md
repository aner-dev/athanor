# A textfile directory is a shared namespace with a whole-scrape blast radius

**Date:** 2026-11-16
**Context:** `--collector.textfile.directory` on node-exporter, used to expose the
pre-mangle guard's health (`odd/tasks/host-plane-guard-observability.md`).

## What happened

To prove an alert fires, I dropped a synthetic `.prom` into the same directory as
the real artifact, carrying the same metric name with a `sim="true"` label and an
old timestamp. It never reached VictoriaMetrics. node-exporter logged, on every
scrape:

```
error gathering metrics: [from Gatherer #2] collected metric
  cilium_pre_mangle_guard_last_run_timestamp_seconds label:{name:"sim" value:"true"}
  gauge:{value:...} has help "Metric read from <file1>, <file2>"
  but should have "Unix time of the last completed converge run."
```

**client_golang rejects the entire gather** when two samples of the same metric
name disagree about `# HELP`. Not the offending sample: the whole collector. The
fix was to repeat the identical `# HELP` and `# TYPE` lines in the probe.

## Why this matters beyond the test

- **The directory is a namespace, and it is shared.** Anyone who can write a file
  into it can delete every series the collector produces — silently, since the
  endpoint still answers 200 with an error in the log. If the directory is a host
  state dir (as here), that "anyone" includes any future cron, script or human.
- **Give the artifact its own subdirectory** when the directory is not exclusive
  to one producer. Isolation is the only real fix; discipline is not.
- **`absent()` is the only alert that sees this failure.** With the gather broken
  there is no series, so a staleness rule — which needs a series to be old — can
  never fire. This is the concrete case where "absence is not health" stops being
  a slogan.
- **A bootstrap probe must match the art it mimics**: same `# HELP`, same `# TYPE`,
  minimal difference (one label). Otherwise you are testing the collector's error
  path and calling it a test of your rule.
