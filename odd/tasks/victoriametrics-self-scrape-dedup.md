# vmsingle self-scraping vs vmagent — duplicated collection in the metrics plane

**Status:** Open · **Date:** 2026-10-20 · **Owner:** unassigned
**Found while:** `odd/tasks/llm-usage-observability.md` (T3 needed a working
metrics plane; the plane was down and the repair exposed this second defect).

## Problem

Both collectors scrape the same targets, and the two paths are not equivalent:

- `vmagent` scrapes the cluster (`podScrapeSelector`,
  `serviceScrapeSelector`, `probeSelector`, `nodeScrapeSelector`) and
  remote-writes to `vmsingle`, adding `externalLabels`
  (`cluster: athanor`, `datacenter: homelab`).
- `vmsingle` itself has `selectAllByDefault: true`, so it ALSO scrapes every
  target in the cluster and stores the series **without** those external
  labels.

Consequences visible in the live logs and in the data:

1. **Duplicate series.** Every scraped target is stored twice, under two
   different label sets (`job`/`instance` equal, `cluster`/`datacenter` present
   in one and absent in the other). Dashboards and alerts that filter on
   `cluster="athanor"` silently see only half the picture; queries that do not
   filter see both.
2. **Double the scrape load and the storage.** The same 32 targets are
   scraped twice every 30s, and both copies are retained for 3M.
3. **Noise in the logs.** The vmsingle self-scraping pod was the source of
   the `no route to host` / `context deadline exceeded` warning storm, which
   made the real faults (OOM-kill, refused remote write) harder to see.

## Why it is not fixed in the same worktree

The fix is a one-line change (`selectAllByDefault: false` on the VMSingle,
plus an explicit self-monitoring scrape if the operator's self-scrape is
still wanted), but it changes **what data exists cluster-wide** and it
touches the collection model that ADR-016 and ADR-060 own:

- ADR-016 moved the cluster to a distributed model: every app carries its own
  `VMServiceScrape`, and `vmagent` is the collector. A database that also
  scrapes everything contradicts that model.
- ADR-060 refines the distributed model per workload type.
- The sibling track `odd/tasks/observability-scrape-label-standardization.md`
  works on the same scrape labels and may own the decision. Silently
  changing the collection model from an unrelated feature's worktree would
  be exactly the kind of scope bleed this repo's ODD rules forbid.

## Scope of the fix (when picked up)

1. Decide the collection model: **vmagent only** (recommended — it is what
   ADR-016 mandates) or keep a vmsingle self-scrape limited to
   self-monitoring.
2. If vmagent only: set `selectAllByDefault: false` on the VMSingle, keep
   `disableSelfServiceScrape: false` so the operator still exposes the
   self-monitoring target, and verify that `job="victoriametrics/victoriametrics-self-monitoring"`
   still lands in the DB.
3. Re-check every dashboard and VMRule in the repo for queries that assume
   the presence (or absence) of the `cluster`/`datacenter` external labels.
4. Verify the duplicate series are gone: query one known target's metric
   with and without `cluster="athanor"` and confirm only the labelled copy
   remains.

## Acceptance criteria

- No target is scraped by both collectors: `count(up) by (job, instance)`
  returns one series per target, and the `cluster="athanor"` label is
  present on every scraped series.
- The self-monitoring series of the metrics DB itself is still present.
- Dashboards and alert rules in this repo still evaluate to the same
  results after the change.

## Applicable checks

- `scripts/validate-kustomize.sh infrastructure/controllers/extended/observability/victoriametrics`
- `scripts/validate-kubeconform.sh` (no new failures beyond the known
  pre-existing ones: the SOPS-encrypted `ntfy-auth` / `ntfy-webhook-auth`
  secrets and the `agent-observer` ClusterRole).
- Live: `curl -s http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/series?match[]=up` (from a pod) and a PromQL duplicate check.

## Log

- **L1 (evidence, 2026-10-20):** live `vmsingle` logs show 32 targets
  scraped by the database itself, with the `no route to host` /
  `context deadline exceeded` warning storm; `vmagent` scrapes the same set
  and remote-writes it with `cluster=athanor, datacenter=homelab` external
  labels. Both copies are retained for 3M on the same 20Gi volume.
