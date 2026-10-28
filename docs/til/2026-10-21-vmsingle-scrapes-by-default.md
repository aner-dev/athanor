# VMSingle scrapes by default, and the second collector is silent

**Date:** 2026-10-21
**Domain:** observability (VictoriaMetrics)

## Context

The VictoriaMetrics operator manages the four components of the plane
(`VMSingle`, `VMAgent`, `VMAlert`, `VMAlertmanager`) as CRs. The repo
deploys them as **manual** CRs on purpose: the chart never owns what
GitOps owns.

## Surprise

A manual CR is not a silent one. The operator's default for a managed
component is `selectAllByDefault: true`, which means it GENERATES a scrape
configuration for the component's own Service - so `VMSingle`, the TSDB
that stores everything, was also a collector that scraped things and
wrote them into itself. The repo asked for one collector (`vmagent`); the
cluster ran two.

The second collector did not look like a second collector:

- it wrote under a **different job name** (`victoriametrics/victoriametrics-
  self-monitoring` instead of `vmsingle`), so no rule could hold a stable
  identity for "is the TSDB up";
- it broke the identity of the FIRST one. An endpoint relabel that read
  the `job` label could delete it: the operator wrote the label, removed
  it again, the relabel then wrote an empty value, and the target reported
  `up` **with no job label at all**. `up{job="vmsingle"}` matched nothing
  while the scrape was green;
- the same applied to the other three components, so the plane carried six
  self-monitoring scrape objects for four components.

The lesson is not "operators are dangerous". It is that a CR's DEFAULT is
part of its contract, and a default that generates resources is invisible
in the repo - the object only exists in the cluster.

## What to do next time

- **Read the CRD's default, not the CR.** `selectAllByDefault`,
  `disableSelfServiceScrape` and their siblings decide what the operator
  creates for you. For every managed component, decide explicitly:
  `selectAllByDefault: false` (no generated scrape) and
  `disableSelfServiceScrape: true` (no self-service scrape) when the
  repo owns the lane.
- **Census the cluster, not the repo.** `kubectl get vm*scrape -A` shows
  what actually exists; the repository is not the source of truth for
  operator-generated objects.
- **Pin the job label.** Never let a relabel read a label the target
  might not carry: `up{job="X"}` only works if `job` is guaranteed.
