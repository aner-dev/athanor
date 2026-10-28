# `0/0` in vmagent's `/targets` reads exactly like health

**Date:** 2026-10-21
**Domain:** observability (VictoriaMetrics)

## Context

The metrics plane had 24 scrape jobs. Fifteen of them were `0/0` - zero
targets resolved, out of zero targets expected. The plane was "green": the
pod was running, the CR was `STATUS=failed`, and every dashboard was empty
for ten days.

## Surprise

`0/0` is not a state that distinguishes "this target is fine" from "this
target does not exist".

- In `/targets`, a healthy job reads `1/1 up`. A job whose scrape object
  names a port the chart does not publish also reads `1/1 up` - it simply
  scrapes something else. A job whose selector matches nothing reads
  `0/0`.
- In the metric plane, `up{job="X"}` only exists when a target resolved.
  A job that resolves zero targets produces **no series at all**, so
  `up{job="X"} == 0` never becomes true and `absent(up{job="X"})` is the
  only expression that sees it.

So the two most common scrape defects - a wrong port name and a selector
that matches nothing - are indistinguishable from "nothing to scrape
here", and the alerting side sees "no data" instead of "failure". A
scrape that was broken for weeks was indistinguishable from a scrape that
was never supposed to exist.

The same blind spot has a second face: `up == 0` cannot fire when the
series disappears (that is
[ADR-092](../../adr/092-absence-semantics-and-deadman-switch.md)), and a
`0/0` job is exactly the case where there is no series to compare.

## What to do next time

- **Diff `/targets` against an inventory.** Not "is the job up" but "is
  every job I promised present, and does every unexpected job have a
  reason". The inventory is
  `tests/observability/expected-targets.yaml`; the checker is
  `scripts/check-scrape-labels.sh`.
- **Never read `0/0` as "nothing to do".** It is a contract violation
  until proven otherwise.
- **Check the port name against the LIVE Service**, never against the
  chart's docs: the chart owns the port name and the repo owns the
  scrape, and only the cluster knows which one is true today.
