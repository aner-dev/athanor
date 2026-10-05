# ODD Refine: scrape-label selector standard + Grafana-ready VMUser (NO secrets)

**Route:** gentle-orchestrator in a dedicated worktree (branch `refine/victoriametrics-observability`, base = current `main` HEAD at launch).
**Authorized by:** user 2026-10-05 (scout inventory confirmed 9 selector/label mismatches; ADR-063 Proposed as the norm).
**Launch gate:** record the L1→L4 baseline on the base HEAD first (base is known-red: ~15 pre-existing L2 failures in ntfy/atuin/linkding/trust-manager, measured 2026-10-03 and 2026-10-05). Proceed when: (a) the victoriametrics, ntfy, grafana-config, and touched per-app overlays build (kustomize + kubeconform on THOSE overlays green), and (b) the run introduces ZERO new failures versus the recorded baseline. Absolute repo-wide green is explicitly NOT required — label churn must not make red redder, nothing more. In-scope structural failures (e.g. ntfy missing networking/kustomization) are fixed as part of phase D, not as pre-gate.
**TDD:** disabled (manifest + docs patch). Verification = commands below, not tests.
**Delivery strategy:** `multi-pr`/`single-pr` at orchestrator discretion — 4 work-unit commits (A selectors, B probe lane, C VMUser, D mold+docs+verifier). One lane per commit, sequenced A→B→C→D.
**Scope constraint:** selectors + object labels + `VMUser` + ntfy mold + taxonomy/guide + verifier script ONLY. Explicitly OUT: alerting-path secrets reconciliation with ADR-029 (separate high-risk worktree), `network-zone` renames (verify CNP path only, do not rename), Loki/Grafana deployment (later phases per ADR-062), Cilium policy edits beyond verification reads. AGENTS.md + opencode.json untouched. Never print secret values; reference `vm-auth-credentials` / `grafana-auth-token` by name only.
**Reference:** ADR-063 (the norm), scout inventory 2026-10-05 (mismatches M1–M9), `docs/guides/labels-taxonomy.md` v3.3 (SSOT to become v3.4).

## Step 0 — verify inputs (do NOT skip)

1. Selector baseline unchanged:
   `rg -n "ScrapeSelector|probeSelector|ruleSelector|configSelector" infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml`
   (expected: pod→`scrape-target: pod`, service→`scrape-target: service`, probe→`scrape-target: service` (pre-flip), node→`scrape-target: node`).
2. Mismatch counts reproduce scout inventory:
   `rg -c "athanor.io/scrape-target: service" infrastructure/ apps/ | wc -l` (expected ~20 hits on VMServiceScrape metadata);
   `rg -l "kind: VMProbe" infrastructure/ apps/ | xargs rg -L "scrape-target: service"` (expected: ALL probes lack it → M1 live).
3. Grafana blockers present: no `kind: Namespace` named `grafana` in repo; `infrastructure/configs/observability/grafana/base/metrics-db-vmuser-grafana.yaml` still carries `bearerToken: "secret-token-here"`.
4. Known-good anchors (do not modify, use as ground truth):
   - `vmagent-metrics-collector.yaml:59` remoteWrite → `http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/write`
   - `openbao/base/observability/scrape-pod.yaml:10` (only correct kind-lane pod label in repo)
   - `node-exporter/base/observability/scrape-node.yaml:9` (only correct node label in repo)

If step 0 shows mismatches already fixed upstream, STOP and report back instead of patching.

## A — close the scrape-kind lane (objects, never selectors)

1. Add `athanor.io/scrape-target: pod` to `.../victoriametrics/base/observability/scrapes/scrape-pod.yaml` metadata.labels.
2. Add `athanor.io/scrape-target: node` to all 4 `VMNodeScrape`s in `.../observability/scrapes/node/kubelet-scrapes.yaml`.
3. Add `athanor.io/scrape-target: service` to the 4 `VMServiceScrape`s in `.../observability/scrapes/control-plane/cluster-services-scrape.yaml`.
4. Fix `apps/linkding/base/observability/scrape-service.yaml`: replace lone `metrics.athanor.local/agent` with `athanor.io/scrape-target: service`; fix `namespace: apps` if linkding runs elsewhere (verify, do not guess — flag if uncertain).
5. Fix `apps/linkding/base/observability/probe.yaml:8`: retire rogue `scrape-target: probe` value (probe metadata takes no kind-lane label; its targets are decided by lane B).
6. Commit: `fix(observability): close scrape-kind lane labels on VM selectors` (conventional commits only, no attribution).

## B — flip the probe lane (1 selector edit + target labels)

1. VMAgent `probeSelector` (`vmagent-metrics-collector.yaml:36-38`): `athanor.io/scrape-target: service` → `athanor.io/probe: blackbox` (per ADR-063 Decision §2).
2. Add `athanor.io/probe: blackbox` to probed Services lacking it (atuin, forgejo, plus any Service referenced by S8–S11 target selectors — enumerate from the manifests, do not assume).
3. Do NOT touch `metrics-scrape` namespace labels (red plane, out of scope).
4. Commit: `fix(observability): flip probeSelector to the probe lane`.

## C — make VMUser grafana-reader deployable (blocks Grafana, no secrets printed)

1. Create the `grafana` namespace manifest (labels per namespace-contract: `network-zone`, `gateway` as applicable — load that skill).
2. `metrics-db-vmuser-grafana.yaml`: drop the `secret-token-here` placeholder, wire real `tokenRef` via the repo's secret path decision (reference by name only), add Grafana-required paths (`/api/v1/label/*`, `/api/v1/metadata`) alongside `/query`, `/query_range`.
3. Commit: `feat(observability): make VMUser grafana-reader deployable`.

## D — ntfy mold + taxonomy v3.4 + verifier (docs that enforce)

1. Complete `apps/observability/ntfy/base/observability/{scrape-service,probe,alerts-rules}.yaml` (kind-lane label, probe target label where applicable, one real rule) + pin the commented-out image tag per ADR-015.
2. `docs/guides/labels-taxonomy.md` → v3.4: add `athanor.io/scrape` (retired → kind lane), `metrics.athanor.local/agent` (retired per ADR-063 §3), `athanor.io/metrics-scrape` (red plane, Cilium-only); mark `scrape-port`/`telemetry-path` reserved-or-removed; fix the `probe` row; close the `scrape-target` enum (no `probe` value).
3. Refresh `docs/guides/observability-stack.md` "Known drift" section (drift fixed by `be0de65` — section now misdirects; rewrite as history); fix ntfy `server.yaml` placeholder S3 URL + GreptimeDB log comment (post-ADR-062 Loki).
4. `scripts/check-scrape-labels.sh` (mirror `scripts/check-adr.sh` conventions: `set -euo pipefail`, join selectors-vs-labels, nonzero mismatch = FAIL): every VMAgent selector must match ≥1 object; every scrape/probe object label must be selected by exactly its lane selector; every used key must exist in taxonomy v3.4.
5. Verify `network-zone: infra` (ns) vs `zone: observability` (CNP/podMetadata) path by READ-ONLY inspection for the future Grafana CNP — report the verdict, do NOT rename zones here.
6. Commit: `docs(observability): complete ntfy mold, taxonomy v3.4 and scrape-label verifier`.

## Acceptance criteria

- `scripts/check-scrape-labels.sh` PASS (zero mismatches) — the M1–M9 list from the scout inventory is empty.
- `scripts/check-adr.sh` still PASS 6/6 (ADR-063 file + INDEX row consistent; this task must not break it).
- `kustomize build` (or Flux dry-run) of the victoriametrics + ntfy + grafana-config overlays succeeds; see `docs/guides/testing-and-validation.md` (L1→L4 local; L6 needs kubeconfig, never blind).
- kube-linter harness reports no new findings on touched files.
- 4 work-unit commits with the messages above (conventional commits only, no attribution).
- Follow-ups (NOT this task): alerting-path secrets vs ADR-029 (own worktree); Loki deploy; Grafana deploy; live-cluster proof (`up{job=...}` per plane, CronJob success) after Headscale unblocks access.
