# Pre-Headscale Gates — session topics that must land BEFORE headscale-operator deploy

**Purpose:** temporary tracker so the 2026-10-05 session decisions don't evaporate. Each gate is ADR+ODD (or fix) scoped. Headscale worktree (`feat/headscale`) starts after ALL gates are green or explicitly waived. Delete this file when the gates close (it is a checklist, not a record — decisions live in their ADRs).

## Gate A — CRD management standard (ADR + ODD)

Establish how we manage `installCRDs`/`upgrade.crds` and CRD lifecycle in general (CreateReplace vs Skip vs absent; cf. ADR-043, flux-operator Skip-by-layer-01 precedent). Headscale-operator ships CRDs via its chart — its install policy must instantiate the standard, not improvise it.
Status: CLOSED (ADR-066 Accepted 2026-10-05; headscale-operator helm-release.yaml:22,24 CreateReplace/CreateReplace Class 1 instantiates standard; 12 absent are Class 3 verified-absent apps).

## Gate B — Path/layer structure re-rationalization (ADR)

Re-examine the execution layers and Flux Kustomization layout — specifically the `infrastructure/controllers/core` vs `extended` split. Open question: is extended-vs-core a good idea, or accumulated structure? Headscale-operator wiring (commented out, namespace override smell) lands wherever this verdict points.
Status: CLOSED (ADR-067 Accepted 2026-10-05; headscale-operator correctly in extended per membership test; wiring commented in extended/networking/kustomization.yaml:7).

## Gate C — HelmRelease agnostic baseline + kube-linter sync (skill + ODD worktree)

Dual-envelope baseline (chartRef/OCI + chart.spec), tier-mapping for priority classes, resources/secctx/probes guidance mapped key-by-key to the 7 kept kube-linter checks. Headscale-operator HelmRelease should be the FIRST consumer of the baseline, not another ad-hoc file (it currently ships zero `values:` and a 0.4.0-vs-0.5.0 version skew).
Status: scout inventory DONE (22 HelmReleases, envelope split 16/6, gaps listed); ODD plan TODO.

## Gate D — Scout anomalies (inline fixes, no worktree)

Small, mechanical, pre-existing — fix before they confuse the Headscale phases:
- [ ] `velero` HelmRelease `apiVersion: helmb.toolkit.fluxcd.io/v2` typo (invalid group).
- [ ] `atlas` 2-line stub (decide: real skeleton or delete).
- [ ] Bare `longhorn` storageClass (linkding, atuin) matches no defined class.
- [ ] Velero bucket `velero-backups` contradicts ADR-047 4-bucket taxonomy.
- [ ] ntfy `route-http.yaml` 0 bytes, unreferenced (delete or wire).
- [ ] `scrape-pod.yaml` stale selector comment (verify post-9069ab6 state).
- [ ] Drift `longhorn-static` (live `kubectl get sc`, absent from `storage-classes.yaml`): needs cluster to determine origin — add to SSOT or remove live.

## Explicitly NOT gates (tracked elsewhere, do not expand scope here)

- Backup standardization (standalone decision; unblocks reserved-pending label keys).
- Alertmanager regrouping on criticality (default: stays metadata).
- VM self-probe lever (needs LIVE cluster — ironically unblocked BY Headscale access).
- Loki / Grafana deploy (post-Headscale per sequence).
- KEDA ScaledObjects (post everything).
- README + screenshots (hiring track, parallel).
