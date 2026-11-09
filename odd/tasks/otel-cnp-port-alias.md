# vmsingle-otel-cnp-port-alias — the post-NAT port the collector lane never had

Second defect found while verifying the OTLP metrics repair (#346). The endpoint path is now right and the collector posts to `…:8428/opentelemetry/v1/metrics`, but the request **times out** instead of being refused — the signature of a Cilium DROP, not a wrong URL (a bad path answers 400 immediately; measured).
Branch: `fix/vmsingle-otel-cnp-port-alias` from `forgejo/main@ba00ca0c`. Worktree: `~/workspaces/homelab.fix-vmsingle-otel-cnp-port-alias`.
TDD: n/a (network policy). Verification: the exporter's own counters must flip (`sent` > 0, `send_failed` stops climbing) and the CI series must appear — the same measurement that exposed it.
Delivery: single PR (two files, one lane each half).

## Specs

- S1 (continuity of the authorized objective): make the CI pilot's per-job metrics actually arrive. PR #346 fixed the URL; this fixes the policy that drops the request. User verbatim, latest instruction: "#346 mergeado, tira post-merge".
- S2 (measured defect): `cnp-victoriametrics-pipeline` admits the collector on `:8428` only. The vmsingle Service exposes `:8428` as an alias of the container's `:8429`, and Cilium evaluates `toPorts` **post-NAT** — so the packet is checked against `:8429`, matches nothing, and is dropped. The same file already carries this exact lesson for the grafana lane (both ports, with a live-proven note) and explicitly records "Same alias bug exists in the otel-collector lane below — recorded as drift for its owning ODD, not fixed here".
- S3 (symmetric half): the collector's own egress lane 4 allows `:8428` only, and its comment claims the destination half "already exists" on `:8428`. Both halves need both ports, exactly as the grafana precedent does.
- S4 (no widening): add the port alias only. No new peers, no namespace/zone change, no port beyond `8429`.

## Tasks

- [ ] T1 (route: direct-inline): tracker + branch. Commit: this commit.
- [x] T2: destination half — add `8429` to the collector lane in `cnp-victoriametrics-pipeline`, and replace the drift comment with the record of this fix. Commit: this commit.
- [x] T3: source half — add `8429` to the collector's egress lane 4 and correct its comment. Commit: this commit.
- [x] T4: verify live after merge — `otelcol_exporter_sent_metric_points` > 0, `send_failed` stops climbing, `forgejo_ci_*` series queryable, and the label/name mapping finally readable (the pilot's last open unknown). Commit: this commit (evidence in Log L5).

## Policy justification (the standard, not the author's judgment)

A CiliumNetworkPolicy change is not a typo fix: it moves who may talk to what. This change is therefore justified against the governing records rather than against "it made the timeout go away".

Governing: **ADR-061** (lane WHEN), **ADR-081** Gates A/B/C (matching HOW), **ADR-086** (peer tiers), **`docs/guides/new-workload-observability-standard.md` Rule 1** (post-NAT).

| Rule / gate | What the standard requires | What this change does | Verdict |
|---|---|---|---|
| Guide Rule 1 — post-NAT (`:142-145`) | "the lane carries the CONTAINER port, never the Service port", same class as VL `:9428`, VT `:10428`, gateway `:80`/`:3000` | both lanes now carry `:8428` (Service) **and** `:8429` (container) | **is** the rule, applied |
| ADR-106 `:27` | the post-NAT port pair is the standing norm "future lanes copy by default" | applied to the collector lane that had drifted from it | conforms |
| Gate A — exact vs set | one exact value → `matchLabels`; `In[]` reserved for moving categories | no selector touched; both lanes are `matchLabels`-only | conforms (unchanged) |
| Gate B — whitelist | every key traces to the cilium chart `labels:` list or auto-defaults | keys unchanged: `app.kubernetes.io/*` (auto-default), `io.cilium.k8s.namespace.labels.athanor.io/network-zone` (helm-release `labels:` carries `k8s:athanor.io`), `k8s:io.kubernetes.pod.namespace` (auto-default) | conforms; no labels-list edit needed |
| Gate C — lane form | singleton → short; open set → long; workload + placement → ANDed | destination keeps name + namespace-zone ANDed; source keeps short ns + instance | conforms (unchanged) |
| ADR-086 Tier 0 | `app.kubernetes.io/name` + namespace | destination key untouched; **source uses `app.kubernetes.io/instance`, not `name`** | **pre-existing deviation — flagged, not fixed here** (owner: ADR-086 §3) |
| Skill hard rule — no per-workload DNS lane | DNS is inherited from `ccnp-global-dns-egress` | the collector CNP still opens its own `kube-dns:53` lane | **pre-existing deviation — flagged, not fixed here** (owner: ADR-061) |
| Skill hard rule — labels live in the Kustomization | policy files declare none | none added | conforms |

Boundary: this PR adds one port to two existing lanes. It changes **no peer, no selector, no tier, no port beyond `:8429`**, and it fixes neither pre-existing deviation — silently blessing them would be the failure mode the standard exists to prevent.

### Verifier outputs (skill step 5)

- `scripts/check-namespaces.sh` → **PASS**: zone enum, capability allowlist, selector cross-reference, canonical long/short forms, `k8s:` short-form prefix (31 namespaces).
- bare-namespace scan → `rg --pcre2 '(?<!k8s:)io\.kubernetes\.pod\.namespace' --glob '*.yaml' apps/ infrastructure/` → **zero hits**.
- **Live peer proof** (a selector that matches nothing is the silent failure Gate B exists to prevent): the collector pod carries `app.kubernetes.io/name=opentelemetry-collector`; namespace `otel-collector` carries `athanor.io/network-zone=observability`; pod `vmsingle-athanor-metrics-db-…` carries `app.kubernetes.io/instance=athanor-metrics-db`. Both lanes select a real endpoint.
- **Behavioral proof for this lane**: `tests/network/zero-trust-smoke.sh` (12 asserts) asserts DNS, default-deny and the S3 contract — it has **no assert for an OTLP export lane**. Gap recorded below; this lane's own assertion is the exporter counter flip (`sent_metric_points` > 0, `send_failed_metric_points` flat) plus the series appearing, which is stronger and specific to what broke.

### Gaps this analysis surfaced (not fixed here)

1. **Smoke-matrix coverage**: no assert exercises the collector → VMSingle export path, so this class of breakage stays invisible to the matrix. Candidate follow-up: one allow/deny probe from a canary pod in `otel-collector` to the vmsingle container port.
2. **Tier-0 key drift** on the collector's vmsingle egress lane (`instance` instead of `name`) — ADR-086 §3 owns convergence.
3. **Collector's own DNS lane** contradicts the "no per-workload DNS lane" hard rule — ADR-061 owns it.

## Log

- L1 (2026-11-09, finding): after #346 merged and the collector rolled with the corrected endpoint (`…:8428/opentelemetry/v1/metrics` visible in its own error log), exports still failed — but with `context deadline exceeded`, never a 4xx. A wrong path answers fast (probed: `400 unsupported path requested`), so the new symptom is a drop. Root cause found in `cnp-victoriametrics-pipeline` (collector lane: `:8428` only) and confirmed by the repo's own drift note plus the grafana lane precedent.
- L2 (2026-11-09, why the drift note was right to exist): this is the same class of defect as the grafana `:8428`-vs-`:8429` incident (T6, 2026-10-30) — the service-port alias means the policy port and the listening port differ. The metrics leg was never exercised end-to-end, so its lane was never proven either; the path bug (#346) hid it, because a doubled path and a dropped packet both surface as a timeout.
- L3 (2026-11-09, offline validation): both `kustomize build` trees green; the built policies show the pair on both halves (`cnp-victoriametrics-pipeline` collector lane and `otel-collector-cnp` vmsingle egress = 8428 + 8429); `kubeconform` strict over the collector tree = 7 resources, 0 invalid. Over the victoriametrics tree one resource is flagged invalid (`ntfy-webhook-auth`, a SOPS-encrypted Secret whose `sops:` field is not in the upstream schema) — pre-existing, untouched by this change, and the same class every local full-tree validation hits.
- L4 (2026-11-09, policy audit): the change was re-justified against ADR-061/081/086 plus the observability standard's Rule 1 instead of against the symptom, and the gate table above is the result. Net finding: the change conforms and introduces no new drift (no peer, selector, tier or extra port touched), while the audit surfaced three gaps it deliberately does not fix — smoke-matrix coverage for this lane, the Tier-0 key drift, and the collector's own DNS lane. Reviewer-facing consequence: `fix` is still the right type (it repairs a drop, not a design), but the justification is doctrine, not convenience.
- L5 (2026-11-09, T4 post-merge proof, measured after #352 merged): `sent` +7574/5m, `send_failed` +0/5m; 13 `forgejo_ci_job_cpu_cores` series live. The label/name mapping — the pilot's last open unknown — is now readable: points carry `ci_task_id` + `container_name` (e.g. task 6833, `FORGEJO-ACTIONS-TASK-6833_WORKFLOW-…_JOB-L2-render-GATE`) plus the OTel resource labels (`k8s.pod.name`, `pod`, `scope.name/version`, `service.name/namespace`). No VMSingle renaming, no dropped attributes: the dashboard's `{{ci_task_id}}` legends and the phase-2 API join both work against these labels as-is. The three gaps from the audit stay open (smoke-matrix assert, Tier-0 key drift, collector DNS lane — owners unchanged).
