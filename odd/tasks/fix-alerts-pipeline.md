# ODD: fix/alerts-pipeline — cluster alerts pipeline end-to-end (Flux + VMAlertmanager + ntfy)

**Route:** dedicated worktree, branch `fix/alerts-pipeline`, base = `main` HEAD recorded at launch. One feature, three work-unit slices (see Delivery strategy). Read-only outside the worktree.
**Authorized by:** user 2026-10-18 ("terminé de ejecutar feat/ntfy y ya lo mergeé … crea directamente el ODD plan en odd/tasks y commitealo aca en main"). Plan file authored here; implementation authorized only inside the worktree.
**Scope verdict (read-only exploration 2026-10-18):** the alerts pipeline is broken at four independent points; Flux notifications API **does** need changes, and VMAlertmanager configuration **does too** — same feature, one plan, one branch. Evidence per point in `## Evidence` below.
**TDD:** not applicable — declarative IaC + cluster policy, no unit runner. Verification = `scripts/validate-yaml.sh` (L1 signal), `scripts/validate-kustomize.sh` (L2 gate), `scripts/validate-kubeconform.sh` (L3 gate), `flux diff` / server dry-run (L6), plus post-reconcile live smoke (forced alert per topic). No invented RED.
**Delivery strategy:** `feature-branch-chain` (forecast ≈650 authored changed lines, above the ~400 heuristic; user may override in-worktree). Slices: **A** = runtime/auth plane (T2–T4), **B** = network lanes + dedup/standard (T5–T6), **C** = docs + ADR + close-out (T7–T10). Record slice boundaries and holding commits in this document as they land. Never push/PR/merge without an explicit user order.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return `file:line` evidence. Scouts return evidence only. Note: `gentle-ai-explore` was **unavailable** in the planning session (subagent failed with 0 tool calls); the parent resolved the VM-operator auth question inline from operator source — see `## Evidence` E5. In the worktree, retry the scout once; if still unavailable, execute inline in task order and record the fallback in `## Log`.
**Risk line (plan-level):** Risk: item 2 (security — alerting credentials + a `deny-all` broker), item 3 (shared contracts — CNP lanes, Flux Provider/Alert objects, VMAlertmanager receiver config), item 5 (SOPS decryption stanza added to three Flux layer Kustomizations). Per-task Risk lines below; the decryption/layer unit (T2) is high-risk and carries its own commit.

---

## What the pipeline is (as-built vs required)

Two independent producer lanes converge on one ntfy sink:

| Lane | Producer | Path today | Required |
|---|---|---|---|
| GitOps | `notification-controller` (`flux-system`) | `Provider/ntfy` `type: generic` → `http://ntfy.ntfy.svc.cluster.local:8080/flux-alerts`, `secretRef: ntfy-auth` (ESO) | direct POST, ClusterIP svc only, credential from Flux-native SOPS, topic `athanor-flux` |
| Metrics | `vmalertmanager` (`victoriametrics`) | 3 `webhook_configs` → `…:8080/athanor-{critical,system,services}`, **no auth** | same routes + `Authorization: Bearer` from a mounted SOPS Secret |

Both lanes are currently non-functional, for independent reasons (E1–E4). The decision to keep **two independent lanes** (not one lane through VMAlertmanager) is recorded in `## Decided`.

---

## Specs (S# — user strings quoted verbatim, never summarized)

### S1 — Flux lane credential must come from Flux-native SOPS
User ask: **"verificar si flux notifications API necesita cambios"**. The Flux Provider/Alert objects stay a direct POST to the ntfy ClusterIP Service, and the credential is delivered by Flux-native SOPS/Age decryption — never by ESO/OpenBao. Authority, verbatim (ADR-029, `docs/adr/029-…:42`):
> We decide to **use FluxCD native SOPS (Age) encryption for all secret management along the core alerting pipeline**, explicitly **rejecting the use of ESO + OpenBao** for `VMAlertmanager` and `Flux Notification Controller` credentials.

Flux `Provider` secret contract (upstream, `generic`): the referenced Secret may carry the keys `address`, `proxy`, `token`, `username`, `headers`; `headers` is a YAML string-to-string dictionary added to the POST ("You can add additional headers to the POST request using a `headers` key in the referenced Secret", https://fluxcd.io/flux/components/notification/providers/). Therefore: `headers: "Authorization: Bearer <ntfy-token>"` is the supported mechanism; no adapter, no bridge, no new provider type (there is no native `ntfy` provider type in Flux v2.9.1).

### S2 — VMAlertmanager webhook credential by Secret reference
All three ntfy `webhook_configs` receivers MUST send `Authorization: Bearer <token>`, and the token MUST NOT appear as a literal in any Git-committed manifest. Mechanism (evidence E5):
- `VMAlertmanager.spec.secrets: ["<secret-name>"]` mounts that Secret read-only at `<vmv1beta1.SecretsDir>/<secret-name>` (operator source: `makeStatefulSetSpec`, `MountPath: path.Join(vmv1beta1.SecretsDir, s)`).
- each receiver's `http_config.authorization` = `{type: Bearer, credentials_file: <mount>/<key>}`; `http_config` is `x-kubernetes-preserve-unknown-fields: true`, so the value is emitted verbatim into the generated `alertmanager.yaml` — which is exactly why `credentials_file` (a path, not a credential) is the correct field here.
- `VMAlertmanagerConfig` CRs merge into the same generated config as `spec.configRawYaml`/`spec.configSecret` (operator `CreateOrUpdateConfig` → `buildAlertmanagerConfigWithCRDs(ctx, rclient, cr, alertmanagerConfig, ac)`), so routing stays in `alerts-manager-ntfy.yaml`; moving routing into `configRawYaml` is NOT required.
- Fallback only if the mount path proves wrong at runtime: `webhook_configs[].url_secret` (typed `SecretKeySelector`, schema-confirmed) with the complete URL including ntfy's documented `?auth=` parameter. Record whichever wins in `docs/guides/alerts-pipeline.md`.
**MUST:** verify the live mount directory before writing the config (`kubectl -n victoriametrics exec vmalertmanager-vmalertmanager-0 -- ls -l /etc/vm/secrets/` — read-only). Never assume; the operator docs page does not state `spec.secrets`.

### S3 — Cilium lanes must be symmetric and match LIVE pod labels
For each producer→ntfy edge, BOTH sides must be open: producer egress **and** ntfy ingress, with peers matching live pod labels (repo precedent: `ccnp-infra-observability-baseline.yaml:21-26` "the egress side had NO symmetric lane"; `flux-operator/base/networking/cnp.yaml:83-91` already opens egress to ntfy). Verdict today (E3, E4):
- Flux lane: `apps/observability/ntfy/base/networking/cnp.yaml` grants ingress to `cilium-envoy` (kube-system), `vmagent` and `vmalert` only — **no `flux-system` peer** → notification-controller POSTs are dropped by default-deny (`ccnp-global-zero-trust-baseline.yaml:10-19`).
- VMA lane: ntfy ingress names `app.kubernetes.io/name: "vmalert"` (the rule evaluator) and `namespace-labels athanor.io/network-zone: "observability"`, while the actual webhook POSTer is the alertmanager pod whose label is `vmalertmanager` (proven at `cnp.yaml:148-155`, and by `alerts-engine-vmalert.yaml:20` `http://vmalertmanager-vmalertmanager…`) and whose namespace is labeled `athanor.io/network-zone: "infra"` (`victoriametrics/base/namespace.yaml:8`) → two label mismatches → **nothing matches**.
- VMA egress: `victoriametrics/base/networking/cnp.yaml:54-68` allows only intra-namespace + `world:80/443` → a cross-namespace call to `ntfy:8080` is denied even if ingress were fixed.
Requirement: prove each label against the LIVE pod (`kubectl get pod --show-labels`), never the chart.

### S4 — no duplicate error notifications on the Flux lane
`Alert.spec.eventSeverity: info` forwards **all** events "including errors" (upstream: https://fluxcd.io/flux/components/notification/alerts/ — "When not specified, or when the value is set to `info`, all events are forwarded to the alert provider API, **including errors**. To receive alerts only on errors, set the field value to `error`"). Today `flux-error-alerts` (error) and `flux-info-alerts` (info) both POST to the same provider (E6) → every error is delivered twice. Fix must keep exactly one error path and give the info lane a real filter (`inclusionList`/`exclusionList`), or drop the info Alert with the reason recorded.

### S5 — ntfy topic + auth standard, written down
User ask: **"Hay estandares y reglas para crear un ntfy topic? hay estandares de flux notification api? estamos usando best practices?"** — Verdict: **no standard exists today** (zero hits for a topic/ACL/token standard under `docs/`), and the topic set is inconsistent: VMA publishes to `athanor-{critical,system,services}` while the Flux lane invents `flux-alerts` (E7). A written standard MUST ship in `docs/`, with these rules:
1. Every self-hosted topic is prefixed `athanor-`; lowercase ASCII kebab-case.
2. One topic per **consumer class**, never one per alert or per producer instance. The authoritative set is the registry table in `docs/guides/observability-stack.md` (do NOT redesign the existing three topics or their severity mapping — `odd/tasks/ntfy-feat.md:10` constraint).
3. Severity/priority is a **message property** (`priority`, `tags`, `title` in the receiver URL), never part of the topic name.
4. One ntfy **user per producer**, ACL `wo` on exactly the topics it publishes; one **access token per user**; tokens are never shared between producers. Note upstream: "access tokens grant users **full access to the user account**" (https://docs.ntfy.sh/config/) — the ACL on the *user* is the real scope, so a leaked producer token can publish but cannot subscribe to the phone's history.
5. Subscribers (the phone) use a distinct user with `ro` on the topics they read. The `admin` user exists for CLI operations only and is never used by a producer or a subscriber.
6. ntfy has no separate "create topic" step: with `auth-default-access: deny-all` a topic exists once an ACL entry and a first publish exist. Deleting a topic means deleting its ACL entry AND updating the registry.
7. Rotation: the rotation runbook lives in the same convention file; a rotated token is re-encrypted with `sops` and reconciled — never edited in a live database by hand.
Files: `docs/conventions/ntfy-topics-and-auth.md` (new), indexed from `docs/guides/README.md`.

### S6 — one docs/ file that records every why of the cluster alerts pipeline
User ask: **"tiene que haber un docs/ file que explique y documente todos los porqué del 'cluster alerts pipeline'"**. New `docs/guides/alerts-pipeline.md` must answer, with file:line or live evidence per claim: why one sink (ntfy) and two lanes; why the Flux lane does NOT go through VMAlertmanager; why no adapter/bridge; why `generic` + `headers` instead of a native provider type; why SOPS and not ESO on this path (ADR-029); why the routing table looks like this and why severity lives in the URL params; the topic/ACL/token model (link to S5); the CNP lane map for both lanes; the failure modes of each lane (what breaks if VMA is down, if OpenBao is down, if ntfy is down) and what the independent fallback is (the external ntfy.sh watcher lane, `odd/tasks/ntfy-feat.md` O2); the verification procedure and the troubleshooting order. Extend `docs/guides/observability-stack.md` with the Flux lane + the registry row, and link the new guide from `docs/guides/README.md`.

### S7 — ADR-071 accepted; ntfy app README authored
`docs/adr/071-alerts-notifications-pipeline-record.md` is still `Status: Proposed` (E8). T8 accepts it on **Option A** (re-affirm ADR-029, migrate the pipeline to SOPS, delete/narrow the ESO objects on the alerting path, fix the `bao-seed-all` ntfy stanza), adds the alerting-plane placement clause, and updates `docs/adr/INDEX.md` atomically (file row + status + chain section in one change — ADR-055 §5). ADR-071 is `Proposed`, so its Decision section may be rewritten; **ADR-029 is `Accepted`**, so the only permitted edits there are a `## Related ADRs` line and a `## Last Reviewed` date (ADR-053 §3). Also author `apps/observability/ntfy/base/README.md` covering the **pipeline-relevant** sections (topology, auth plane + why SOPS, CNP lanes, topics/owners registry, Flux lane). Storage-strategy and phone-matrix sections remain owned by `odd/tasks/ntfy-feat.md` T3.6 — do not duplicate or silently redefine them here.

### S8 — the leaked token is rotated
`TODO.md:2` verbatim: `- [ ] rotate bear token because it was leaked in the ODD session of \`feat/ntfy\` (PENDING)`. Rotation happens as part of the migration (the token moves from Vault to SOPS, so a fresh token is generated once); the stale Vault property is removed with the ESO object (S1); the `TODO.md` line is closed with a commit reference.

### S9 — no adapter, no bridge
`src/flux2alertmanager/` (proposed in the superseded plan) is **rejected and must not be built**: Flux 2.9.1 has no native `ntfy` provider type, but `generic` + `headers` already emits the required `Authorization` header with zero new components on the incident path (S1). Rejection reason to record in `docs/guides/alerts-pipeline.md`: a bridge/adapter adds a component on the incident path and contradicts ADR-029's simplicity driver. `provider-api/flux-ntfy-alerts.yaml` is rewritten in place.

---

## Decided (plan-level, with rationale — record in the guide, do not re-litigate)

- **D1 — Two independent lanes, not one hub.** Flux keeps its direct POST to ntfy; Flux alerts are NOT routed through VMAlertmanager (neither via an adapter nor via `Provider.type: alertmanager` + a `source=flux` matcher). Why: a Flux alert that VMAlertmanager is down must not depend on VMAlertmanager. This is ADR-029's circular-dependency argument applied one level up, and it keeps the GitOps lane independent of the metrics lane. VMA stays the hub for *metric* alerts only, and its routing table is not redesigned.
- **D2 — Topic naming converges on the `athanor-` prefix.** The Flux topic becomes `athanor-flux` (from `flux-alerts`), because the auth plane, the Provider address and the phone subscription are already being re-touched in this feature — migrating now is the cheapest moment. `docs/guides/hardware-inventory.md:31` counts four self-hosted topics; that count stays 4.
- **D3 — Auth plane = SOPS, mechanized two ways.** Flux lane: `headers` key in a SOPS Secret. VMA lane: `credentials_file` pointing at a Secret mounted by `VMAlertmanager.spec.secrets`. Both credentials come from Flux-native SOPS/Age. Zero ESO objects remain on the alerting path.
- **D4 — decluttering is in scope, redesign is not.** Topic *rename* and Alert dedup are in scope; changing the severity→topic mapping, the receiver receivers, or the VMA grouping policy is out of scope.

---

## Evidence (read-only, 2026-10-18)

| ID | Finding | Evidence |
|---|---|---|
| **E1** | Flux Provider's Secret cannot sync: the ESO `ExternalSecret ntfy-auth` reads key `secret/data/k8s/ntfy` property `auth_header`, but the seeder writes `secret/k8s/ntfy/ntfy` with only `admin_password`. Wrong path AND wrong property → no `headers` header → 401 against `deny-all`. | `infrastructure/…/provider-api/flux-ntfy-alerts.yaml:9-10`; `infrastructure/…/security/external-secret-ntfy.yaml:16-18`; `mise/tasks/cluster/bao-seed-all:116-123`; ADR-071 Context (`…071-…md:11-15`) |
| **E2** | VMAlertmanager's three ntfy receivers carry no auth of any kind against a `deny-all` + `require-login` broker. | `infrastructure/…/alerts/alerts-manager-ntfy.yaml:29-43`; `apps/observability/ntfy/base/server.yaml:25-35` |
| **E3** | ntfy's CNP has no `flux-system` ingress peer (Flux egress exists on the other side): the lane is one-sided. | `apps/observability/ntfy/base/networking/cnp.yaml:11-38`; `infrastructure/…/flux-operator/base/networking/cnp.yaml:83-91`; `infrastructure/…/ccnp-global-zero-trust-baseline.yaml:10-19` |
| **E4** | ntfy's CNP peer for the metrics lane is `vmalert` + network-zone `observability`; the POSTer is `vmalertmanager` in a namespace labeled `infra`; and `cnp-victoriametrics-pipeline` egress allows only intra-ns + world → double-blocked. | `apps/observability/ntfy/base/networking/cnp.yaml:30-38`; `infrastructure/…/victoriametrics/base/namespace.yaml:8`; `infrastructure/…/victoriametrics/base/networking/cnp.yaml:54-68`; `…/alerts/alerts-engine-vmalert.yaml:20` |
| **E5** | VM-operator auth mechanism resolved from operator source: `spec.secrets` → mounted at `path.Join(vmv1beta1.SecretsDir, <secret-name>)`; `webhook_configs[].http_config` is `x-kubernetes-preserve-unknown-fields` (verbatim emit) so `credentials_file` is the correct field; `VMAlertmanagerConfig` merges with the base config. | `https://github.com/VictoriaMetrics/operator/blob/master/internal/controller/operator/factory/vmalertmanager/statefulset.go` (`makeStatefulSetSpec` secret loop; `CreateOrUpdateConfig` → `buildAlertmanagerConfigWithCRDs`); `schemas/operator.victoriametrics.com/vmalertmanagerconfig_v1beta1.json` (`webhook_configs.items.properties.http_config`, `url_secret`); `schemas/…/vmalertmanager_v1beta1.json` (`spec.secrets`) |
| **E6** | Every Flux error is delivered twice: two Alerts, same Provider, `error` + `info` (info includes errors upstream). | `infrastructure/…/provider-api/flux-ntfy-alerts.yaml:12-48`; upstream Alert docs (S4) |
| **E7** | No ntfy topic/ACL/token standard exists; topic naming is inconsistent (`flux-alerts` vs `athanor-*`). | `rg` over `docs/` for a topic standard → 0 hits; `docs/guides/observability-stack.md:58-62`; `…/flux-ntfy-alerts.yaml:8` |
| **E8** | ADR-071 still `Proposed` (INDEX row agrees); no `docs/guides/flux-notifications-api.md`; no `apps/observability/ntfy/base/README.md`; `observability-stack.md` documents the metrics lane only. | `docs/adr/071-…md:4`; `docs/adr/INDEX.md:119`; `docs/guides/observability-stack.md:9-43` |
| **E9** | The SOPS path for Kubernetes manifests is not wired: ZERO `spec.decryption` stanzas under `clusters/`, so a SOPS-encrypted Secret would be applied as ciphertext. | `rg -n 'decryption' clusters/` → 0 hits; `clusters/athanor/{02,03,05}-*.yaml`; `tofu/flux-bootstrap/base/templates/sops-age-secret.yaml.tpl` |
| **E10** | `feat/ntfy` landed the app-side fixes only; the auth plane (T1/T2), the CNP peer fix (T3.2) and the workload README (T3.6) of `odd/tasks/ntfy-feat.md` are still open, and `odd/tasks/ntfy-followup.md` lines the runtime runbook up. | `git log --oneline -12 -- apps/observability/ntfy` (6f53907, 9220d75, e8d2dfb, 0e766e4, 1761a5f); `odd/tasks/ntfy-feat.md:20-32,37-54`; `odd/tasks/ntfy-followup.md` |

### T1 — Fase 0 live evidence (2026-10-18) — **PLAN STALE, STOPPED**

Worktree base `c858bcf` (historical base; the current branch base is `0babdf7`); live cluster reconciling `main@sha1:8f558e4` on layers 02/03/05; local `forgejo/main` stale at `7b1c007`. Local ref `feat/ntfy` = `85b04a2` (present in this clone, merge-base with this branch `fdacb2a`) already contains the SOPS auth implementation. **`c858bcf` is not an ancestor of `feat/ntfy`** — the branch base must be reconciled before any manifest edit.

| Probe | Live result | Verdict on the plan |
|---|---|---|
| T1.2 E1 | `externalsecret ntfy-auth` → NotFound; `secret/ntfy-auth` exists, key `headers`, `kustomize.toolkit.fluxcd.io/name=layer-02-controllers-core`, age 2d | **E1 STALE** — the ESO object is gone and a SOPS-shaped Secret already exists → T2 already shipped (`e471f7f`) |
| T1.3 E2 | anonymous POST from `vmalertmanager-vmalertmanager-0` → `HTTP/1.1 403 Forbidden` (connects, rejected by auth) | network lane is open; anonymous auth is correctly denied |
| T1.4 E3/E4 | `ntfy-cnp` ingress peers = `notification-controller` SA in `flux-system`, `cilium-envoy`, `vmalertmanager` in `victoriametrics`; no `vmalert` peer | **E3/E4 STALE** — the symmetric lanes already landed (`78d022e`, `075387d`) |
| T1.4 hubble | `hubble observe --since 60s --verdict DROPPED` → zero ntfy/flux/victoriametrics drops after a forced `flux reconcile source git flux-system` | no pipeline drops today |
| T1.5 E5 | `ls /etc/vm/secrets/` → No such file or directory; `vmalertmanager.spec.secrets` empty | the implemented mechanism is `webhook_configs[].http_config.bearer_token_secret` → `secret/ntfy-webhook-auth` key `token` (`vmalertmanagerconfig ntfy-channel-routing`), **not** `credentials_file`/mount |
| T1.6 E9 | `rg -c decryption clusters/` → 0 in this worktree; `feat/ntfy` has the 3 stanzas (`clusters/athanor/{02,03,05}-*.yaml`); live `secret/sops-age` exists | **E9 STALE** on the merged branch (`9a4a2d0`..`e471f7f`) |
| T1.7 E6 | `flux-error-alerts` (error) and `flux-info-alerts` (info) both `providerRef: ntfy`, no `inclusionList`/`exclusionList` | **E6 CONFIRMED** — S4 dedup still open |
| topic | live Provider address still `…:8080/flux-alerts` | **D2 rename still open** |
| ntfy auth plane | `secret/ntfy-server-auth` keys `NTFY_AUTH_USERS`, `NTFY_AUTH_ACCESS`, `NTFY_AUTH_TOKENS`, `metrics-bearer-token`; HelmRelease injects all three as env; `server.yaml` keeps `deny-all`, `require-login`, `enable-signup: false` | **T3 already shipped** (`5e731ca`, `414af1b`) — secret name is `ntfy-server-auth`, not the plan's `ntfy-auth-config` |
| E8 docs | `feat/ntfy` has `apps/observability/ntfy/base/README.md`; ADR-071 is `Accepted (Option A)`; `docs/guides/alerts-pipeline.md` and `docs/conventions/ntfy-topics-and-auth.md` are **absent** | T9 + README already shipped; T7 still open, T8 observability-stack extension unverified |

**Conclusion:** T2, T3, T4, T5 and T9 are already implemented on `feat/ntfy`, merged and live. The genuinely remaining work is **T6** (dedup + `flux-alerts` → `athanor-flux`), **T7** (the two docs), the **T8 observability-stack extension**, **T10** verification and the `TODO.md` closure — re-scoped against the as-built mechanisms, not the plan's proposed ones. No manifest edit was made.

### Reconciliation (2026-10-18, user-authorized)

`git fetch forgejo` pulled `main@8f558e4` (merge of PR #59 `feat/ntfy`); `fix/alerts-pipeline` was rebased onto it (branch had no upstream; private → rebase allowed). The plan is re-scoped as follows:

| Task | Verdict | As-built evidence / mechanism |
|---|---|---|
| T1 | DONE | evidence committed (`7cbb394`), superseded by `cab83da` after rebase |
| T2 | SHIPPED on `feat/ntfy` | Flux Provider SOPS Secret `ntfy-auth` (key `headers`) + `spec.decryption` in `clusters/athanor/{02,03,05}-*.yaml`; live Secret managed by `layer-02-controllers-core` |
| T3 | SHIPPED on `feat/ntfy` | ntfy auth plane Secret is `ntfy-server-auth` (not `ntfy-auth-config`); keys `NTFY_AUTH_USERS/ACCESS/TOKENS` + `metrics-bearer-token`; injected as env by the HelmRelease. **As-built auth model is one `alerting` user with `rw` on the 4 topics — it does NOT implement S5 rules 4–5 (one user per producer, distinct `ro` subscriber).** Recorded as an open T7 decision, not retrofitted here |
| T4 | SHIPPED on `feat/ntfy` | receivers use `http_config.bearer_token_secret` → `secret/ntfy-webhook-auth` key `token` (not `credentials_file`/`spec.secrets`; `/etc/vm/secrets/` does not exist) |
| T5 | SHIPPED on `feat/ntfy` | `ntfy-cnp` peers = notification-controller SA (`flux-system`) + `vmalertmanager` (`victoriametrics`) + `cilium-envoy`; `vmalertmanager` egress added (`075387d`); Hubble shows zero drops |
| T9 | SHIPPED on `feat/ntfy` | ADR-071 `Status: Accepted (Option A — 2026-10-16)`; INDEX updated |
| T6 | **DONE** (`59890f1`) | Provider → `athanor-flux`; `flux-info-alerts` deleted (reason in-file); ACL renamed in the SOPS Secret; README topic refs updated. Live prune/reconcile deferred to T10 (needs merge) |
| T7 | **DONE** (`5027005`, `ae57ec2`) | `docs/guides/alerts-pipeline.md` + `docs/conventions/ntfy-topics-and-auth.md` authored, indexed from `docs/guides/README.md`; S5 deviation recorded as debt |
| T8 | **DONE** (`5027005`, `ae57ec2`) | `docs/guides/observability-stack.md` gained the Flux lane + `athanor-flux` row; README topic refs updated; stale ntfy-CNP comment fixed |
| T10 | **DONE (worktree) — live verification partially blocked** | T10.0–T10.4 implemented in the worktree; live smoke passed only with layers 02/03/05 suspended, resume reverted to the stale artifact (Finding 1). Hubble zero-drop, PromQL asserts and reconcile 02→03→05 remain **BLOCKED** (Findings 1 and 3), and the forced alert landing on the phone is still **PENDING**. T10.4 blackbox pod label in `356f4e1`. Push and PR are done; merge is the user's decision |
| `TODO.md` | **DONE** | rotation line `TODO.md:2` checked in `09e1d57` |

**T6 mechanism change:** the ACL rename now edits `apps/observability/ntfy/base/security/ntfy-server-auth.yaml` (SOPS) instead of the plan's `ntfy-auth-config` Secret. The rename must keep the `alerting` user's `rw` on the other three topics intact.

**Slice boundaries (feature-branch-chain):** A = T2–T4 (shipped on `feat/ntfy`, merged as `8f558e4`); B = T5–T6 (`T5` shipped on `feat/ntfy`; `T6` = `59890f1`, merged to main by PR #60 → merge commit `0babdf7`); C = T7–T9 (`T9` shipped on `feat/ntfy`; `T7`/`T8` = `5027005`+`ae57ec2`, also merged by PR #60); close-out = T10 (**PARTIAL** in this worktree — live verification blocked). The current branch `fix/alerts-pipeline-t10` is based on `0babdf7`; `59890f1` is already an ancestor of `forgejo/main`.

---

## Tasks (ID, S#, route, commit)

| ID | Specs | Route | Commit message | Risk |
|----|-------|-------|----------------|------|
| **T1** | E1–E10 | inline, read-only | `docs(alerts): record fase-0 pipeline evidence` | none (no manifest change) |
| **T2** | S1, S8, S9, E1, E9 | delegated writer if a scout is available, else inline | `fix(flux): deliver ntfy provider auth via sops and enable flux decryption` | **item 2 + item 3 + item 5** (own commit) |
| **T3** | S5, S8, E2 | delegated writer if a scout is available, else inline | `fix(ntfy): provision users, acls and tokens declaratively from sops` | item 2 |
| **T4** | S2, E2, E5 | inline | `fix(vmalertmanager): authenticate ntfy webhook receivers by file reference` | item 2 |
| **T5** | S3, E3, E4 | inline | `fix(cilium): open symmetric ntfy lanes for both alert producers` | item 3 |
| **T6** | S4, S5, D2, E6 | inline | `fix(flux): dedupe flux alerts and align the ntfy topic name` | item 3 |
| **T7** | S5, S6 | inline | `docs(alerts): add the alerts pipeline guide and the ntfy topic standard` | none |
| **T8** | S6, S7 | inline | `docs(alerts): extend the observability guide and author the ntfy workload readme` | none |
| **T9** | S7, E8 | inline | `docs(adr): accept 071 with option A and update the index` | none |
| **T10** | S3, S6, all | inline (live) | `test(alerts): verify end-to-end delivery on every topic` | none (verification only) |
| **T10.4** | T10 / Finding 2 | inline (live) | `fix(ntfy): label pod as blackbox scrape target` | `356f4e1` |

**Order:** T1 → T2 → T3 → T4 → T5 → T6 → T10 → T7 → T8 → T9. Slices: A = T2–T4, B = T5–T6, C = T7–T9, close-out = T10 + `TODO.md`.

### Task detail

**T1 — Fase 0, read-only, live. Do not skip; STOP and report if any item contradicts.**
1. `git log --oneline -3`; record the worktree base commit here. `git status --short` clean.
2. E1: `kubectl -n flux-system get externalsecret ntfy-auth -o wide` → status must be `SecretSyncedError`; `kubectl -n flux-system get secret ntfy-auth` → absent. If the Secret exists and syncs, E1 is stale — record the real value source and re-check S1 before editing.
3. E2: prove a real 401/403 on the anonymous path by POSTing from inside the cluster (never print the response body of a successful auth): `kubectl -n victoriametrics exec vmalertmanager-vmalertmanager-0 -- wget -qO- --post-data=test http://ntfy.ntfy.svc.cluster.local:8080/athanor-system` → expect failure; if CNP blocks it first you will see a timeout — that is E4, record which one.
4. E3/E4: live pod labels — `kubectl -n flux-system get pod -l app.kubernetes.io/name=notification-controller --show-labels`; `kubectl -n victoriametrics get pod --show-labels | rg vmalertmanager`; `kubectl get ns victoriametrics ntfy flux-system --show-labels`. Then `hubble observe --verdict DROPPED` filtered on `ntfy` while forcing one Flux event (e.g. `flux reconcile source git flux-system`) — record the exact drop identities.
5. E5: `kubectl -n victoriametrics exec vmalertmanager-vmalertmanager-0 -- ls -l /etc/vm/secrets/` after T2/T3 stage the Secret — or, if the Secret is not yet mounted, `kubectl -n victoriametrics get statefulset vmalertmanager-vmalertmanager -o jsonpath='{.spec.template.spec.containers[0].volumeMounts}'`. **The mount path used in T4 comes from this output, not from an assumption.**
6. E8: `rg -c 'decryption' clusters/` → confirm 0; `kubectl -n flux-system get secret sops-age` → existence only (never read it).
7. E6: `kubectl -n flux-system get alerts.notification.toolkit.fluxcd.io -o wide` → both Alerts present, same providerRef.
8. Commit the evidence block as the first work unit (no manifest edits).

**T2 — Flux lane auth + SOPS decryption wiring (HIGH RISK, own commit).**
1. Create `infrastructure/controllers/core/system/flux-operator/base/security/ntfy-provider-auth.sops.yaml`: `kind: Secret`, `metadata: {name: ntfy-auth, namespace: flux-system}`, `stringData.headers: "Authorization: Bearer <ntfy-token>"`, encrypted with `sops -e` (the CLI resolves `.sops.yaml`; **never `cat`/read `.sops.yaml`, `*secret*`, `*credential*`, `*key*` files** — repo non-negotiable). Generate a NEW token for this (S8) via the declarative ntfy auth plane from T3; the ordering between T2 and T3 is: T3 generates + records the token material in its SOPS Secret, T2 references the same value. If executing T2 first, stage T3's token material first and keep both in the same slice.
2. Delete `infrastructure/controllers/core/system/flux-operator/base/security/external-secret-ntfy.yaml` and drop its line from `security/kustomization.yaml` (E1's ESO object dies here; the stale Vault property is removed in T3).
3. Add `spec.decryption` to the layer Kustomizations that own SOPS content: `clusters/athanor/02-controllers-core.yaml` (this Secret), plus `03-controllers-extended.yaml` (T4's Secret) and `05-applications.yaml` (T3's Secret) — exactly the three-line stanza (`provider: sops`, `secretRef.name: sops-age`), nothing else in `clusters/`. Verify the exact field shape against the Flux schema (`schemas/kustomize.toolkit.fluxcd.io/kustomization_v1.json`) and confirm the `sops-age` Secret name from `tofu/flux-bootstrap/base/templates/sops-age-secret.yaml.tpl` (name only).
4. Keep `provider-api/flux-ntfy-alerts.yaml`'s `secretRef` (already wired in `0e766e4`) but change the address in T6; do not duplicate the wiring.
5. Fix `mise/tasks/cluster/bao-seed-all:116-123`: remove the unreferenced ntfy stanza (S7's seed-hygiene clause), and note in the commit body that the path/property mismatch of E1 dies with it.
6. Record in this document: the layer(s) touched, the reconcile order, and the rollback (revert the stanza + restore the ESO object; the Secret is additive).
7. Validation: L1–L4 on `infrastructure/controllers/core` and on `clusters/`; **L6 only** with `flux diff kustomization layer-02-controllers-core -n flux-system` before any live apply. A mis-set decryption stanza must be caught here, not by a broken core layer.

**T3 — ntfy app auth plane, declarative from SOPS.**
1. `apps/observability/ntfy/base/security/ntfy-auth-config.sops.yaml`: Secret in namespace `ntfy` holding only the *auth-plane values* — `NTFY_AUTH_USERS`, `NTFY_AUTH_ACCESS`, `NTFY_AUTH_TOKENS` (verify the exact key names against the chart's env contract and upstream `docs.ntfy.sh/config/`: the docs confirm `auth-users` / `auth-access` / `auth-tokens` as config keys and the `NTFY_AUTH_USERS` / `NTFY_AUTH_ACCESS` env forms; confirm the tokens env key in-worktree before writing it).
   - users: one per producer (`flux-alerts` publisher, `vmalertmanager` publisher) + one subscriber user for the phone + `admin`. Password hashes via `ntfy user hash` (bcrypt) — hashes are safe to store in SOPS, plaintext passwords are not.
   - `auth-access`: `flux-producer:athanor-flux:wo`, `vma-producer:athanor-{critical,system,services}:wo`, `phone:athanor-*:ro`, no wildcard `wo` shortcut, no `everyone`/`*` entry (deny-all stays).
   - `auth-tokens`: one token per producer user; the same token values are consumed by T2's Service headers and T4's Secret. Never print a token value in a commit message, a doc, a comment, or this file — reference it by owner only.
2. Wire the Secret into the HelmRelease as container env (`envFrom`/`env` — follow the app-template field shape in `docs/conventions/kinds/helm-release.md` and the sibling precedent, do not invent it), and state in a comment why the values are a Secret and not part of the `ntfy-config` ConfigMap (`server.yaml` becomes a ConfigMap; tokens must never land there).
3. `server.yaml` keeps only structural auth options (`auth-file`, `auth-default-access: deny-all`, `auth-access-cache`, `enable-login`, `require-login`, `enable-signup: false`) — add a comment pointing at the SOPS Secret for the values, replacing the current open TODO at `server.yaml:28`.
4. Wire `security/kustomization.yaml` (`resources: [/ntfy-auth-config.sops.yaml]`) and note the placement clause from T9 in the file header comment.
5. Close `TODO.md:2` (rotation) with the commit reference, and remove the stale Vault ntfy property (the path that E1's ESO object read) — name it, never print its value.
6. The secret must not be readable after reconcile: `kubectl -n ntfy get secret ntfy-auth-config -o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'` (key names only — `-o jsonpath='{.data}'` would print values and is forbidden).

**T4 — VMAlertmanager receiver auth (S2).**
1. Add `spec.secrets: ["vmalertmanager-ntfy-auth"]` to `…/alerts/alerts-manager.yaml` (mounting only; no other change to that CR).
2. Add to `…/alerts/alerts-manager-ntfy.yaml`, on all three receivers:
   ```yaml
   webhook_configs:
     - url: "http://ntfy.ntfy.svc.cluster.local:8080/athanor-critical?priority=5&tags=rotating_light,fire&title=CRITICAL:%20Athanor%20System%20Alert"
       send_resolved: true
       http_config:
         authorization:
           type: Bearer
           credentials_file: /etc/vm/secrets/vmalertmanager-ntfy-auth/token
   ```
   Use the mount path proven in T1.5. Do NOT route the three receivers through fewer receivers and do NOT touch `route`/`group_by`/receivers' severity mapping (D4).
3. `…/security/` gains the SOPS Secret `vmalertmanager-ntfy-auth` (namespace `victoriametrics`, key `token`, containing the raw token value — Bearer type does not require a prefix in the file) and its `kustomization.yaml` line.
4. Verify the rendered config carries NO literal credential: `kubectl -n victoriametrics get secret vmalertmanager-vmalertmanager-conf… ` — inspect **key names and the receiver URL lines only**, never dump the secret. The rendered `alertmanager.yaml` legitimately contains the `credentials_file` path and the topic URLs; it must not contain a `tk_`-prefixed token value.
5. Structural validation: L1–L4 on the victoriametrics kustomization; L6 `flux diff` before apply.

**T5 — Cilium lanes (S3).**
1. `apps/observability/ntfy/base/networking/cnp.yaml`: replace the mislabeled third ingress rule with two exact peers — (a) `k8s:io.kubernetes.pod.namespace: flux-system` + the live notification-controller label, (b) the live `vmalertmanager` label in `victoriametrics` — both `toPorts: [8080/TCP]`. Delete the `vmalert`-named rule (it matches nothing and never sends webhooks). Keep the envoy and vmagent rules; keep the egress section as-is (including the S3-label WARN comment).
2. `infrastructure/…/victoriametrics/base/networking/cnp.yaml`: add a cross-namespace egress rule from the alertmanager pod to the ntfy pod on `8080/TCP`. Prefer namespace-prefixed `matchLabels` per ADR-040/ADR-025 and the `cilium-selector-standard` convention — check both before writing, and prove the labels live (E4).
3. `infrastructure/…/flux-operator/base/networking/cnp.yaml` egress to ntfy already exists (`:83-91`): verify it matches the live ntfy Service/pod labels; fix only if it does not.
4. `kubectl kustomize` + `kubeconform` on all three; annotate with `(verified against live labels <date>)` in each comment — the repo requires evidence, not assumption.

**T6 — Flux Alert dedup + topic rename (S4, D2).**
1. `flux-ntfy-alerts.yaml`: address → `http://ntfy.ntfy.svc.cluster.local:8080/athanor-flux`.
2. `flux-info-alerts`: keep the alert only with a real filter (`inclusionList`/`exclusionList` proving it cannot match error-class messages) — or delete it, recording the reason. Never leave `eventSeverity: info` pointing at the same topic as the error Alert without a filter (E6).
3. `flux-error-alerts` stays the single error path; add `exclusionList` entries for known-transient Flux messages only if evidence exists (do not invent patterns).
4. Rename the ntfy ACL topic accordingly (T3), and update the phone-subscription step in `docs/guides/alerts-pipeline.md`.

**T7 — the two new docs (S5, S6).** `docs/conventions/ntfy-topics-and-auth.md` and `docs/guides/alerts-pipeline.md`, both indexed in `docs/guides/README.md` (Full index) — the convention linked from the guide, and the guide linked from `observability-stack.md`. Every claim carries `file:line` or live evidence; no claim without evidence. Follow the repo's cognitive-doc-design conventions.

**T8 — extend the existing docs (S6, S7).** `docs/guides/observability-stack.md`: add the Flux lane to the topology diagram + a "Flux GitOps alerts" section + the registry row (`athanor-flux`), without redesigning the routing table. `apps/observability/ntfy/base/README.md`: pipeline-relevant sections only, with the section list in S7, and an explicit pointer that storage/phone-matrix sections belong to `odd/tasks/ntfy-feat.md` T3.6.

**T9 — ADR-071 acceptance (S7).** Rewrite ADR-071 to `Status: Accepted` with Option A, the placement clause (alerting-plane SOPS exception recorded where the app-secret ESO norm lives — check `docs/guides/homelab-secret-management.md` and ADR-032 before choosing the wording), and the as-built outcome. Add the permitted-edit lines only to ADR-029 (`## Related ADRs`, `## Last Reviewed`). Update `docs/adr/INDEX.md` atomically (file row + status + chain section). Run `scripts/check-adr.sh`.

**T10 — verification (live).**
1. L1→L4 clean on every touched kustomization; record the exact commands and the pass counts.
2. L6: `flux diff` on the touched Kustomizations before apply; then reconcile in dependency order (02 → 03 → 05) and record the reconcile revision per layer.
3. Forced alert on EACH topic, using the real producer (not curl-with-a-token):
   - Flux error: force a real reconcile failure (e.g. `flux suspend` + a deliberate bad revision in a scratch branch, or an invalid object in a scratch Kustomization) → expect exactly ONE `athanor-flux` message; then fix and expect the resolved/`info` behaviour to be quiet (this proves S4).
   - VMA: `amtool alert add test_vm_alert severity=critical` (or a temporary VMRule with `for: 1m`) → expect one `athanor-critical` message and a `send_resolved` on resolution.
   - `athanor-system` and `athanor-services` via one temporary rule each; remove the temporary rules afterwards and prove `git status` clean.
4. `hubble observe --verdict DROPPED` on both lanes during the forced alerts → zero drops attributable to the pipeline.
5. Negative proof: with the credential temporarily unreachable (do NOT touch the live Secret — instead assert from logs) the broker returns 401/403; record that the failure is LOUD, per ADR-071's expectation.
6. Record evidence per topic in this document; close the feature with the final commit hash.

---

## Acceptance criteria

- Zero ESO objects on the alerting path (`rg -n 'external-secret-ntfy' infrastructure/` → 0 hits); every alerting credential is a SOPS-encrypted Secret in Git.
- `rg -c 'decryption' clusters/` → 3 (the layers that own SOPS content), no other `clusters/` edit.
- No full `tk_` token value anywhere in tracked files except inside SOPS ciphertext: verify with `rg -n 'tk_[A-Za-z0-9_-]{29}' --glob '!*.sops.yaml' .` → 0 hits (the full 32-character form; a short `tk_…` placeholder does not match — never print a match's value), plus an explicit staged check `git diff --staged | rg -c 'tk_[A-Za-z0-9_-]{29}'` → 0.
- Both lanes certify with a forced alert landing on the phone: `athanor-flux` (exactly one message per failure) and `athanor-critical|system|services`.
- `hubble observe --verdict DROPPED` shows zero drops on the two producer→ntfy edges.
- ntfy CNP peers are the LIVE labels of the notification-controller pod and the `vmalertmanager` pod; the `vmalert` peer is gone.
- `ntfy-auth-config` values live in a Secret, never in the `ntfy-config` ConfigMap: `kubectl -n ntfy get cm ntfy-config -o yaml | rg -c 'auth-tokens|auth-users'` → 0.
- `docs/conventions/ntfy-topics-and-auth.md` + `docs/guides/alerts-pipeline.md` exist, are indexed from `docs/guides/README.md`, and the guide answers every "why" in S6 with evidence.
- ADR-071 `Accepted`; `docs/adr/INDEX.md` updated in the same commit; `scripts/check-adr.sh` clean.
- `TODO.md:2` closed with a commit reference; the stale Vault property removed.
- Diff owns ONLY: `odd/tasks/fix-alerts-pipeline.md`, `clusters/athanor/{02,03,05}-*.yaml`, `infrastructure/controllers/core/system/flux-operator/base/{security,networking,observability}`, `infrastructure/controllers/extended/observability/victoriametrics/base/{observability/alerts,security,networking}`, `apps/observability/ntfy/base/**`, `mise/tasks/cluster/bao-seed-all`, `docs/**`, `TODO.md`. Nothing else — no `src/`, no Forgejo provider changes, no VMAlertmanager instance change beyond `spec.secrets`, no routing redesign.

## Failed / unavailable checks to carry forward

- `gentle-ai-explore` was unavailable in the planning session (task `mvebt62r-1-ic22` failed, 0 tool calls) — the VM-operator question (E5) was resolved by the parent inline from operator source; the worktree should retry one scout and record the outcome.
- No live cluster access in the planning session: every live claim in T1 is a **probe to run**, not a verified fact. E1–E10 are manifest/static evidence only and MUST be re-proven live before any edit.

## Risk

**T2 — item 2 (credential handling on a `deny-all` broker; a fresh token is generated and must never leak), item 3 (Flux Provider contract + a new SOPS decryption stanza on three layer Kustomizations that other behaviour depends on), item 5 (a broken decryption stanza can fail a core layer).** Mitigation: own commit, `flux diff` before apply, reconcile 02→03→05 in order, ledger-checked against the base commit, rollback documented in T2.6, and the full-token staged check in Acceptance criteria.
**T3 — item 2.** Producer tokens grant full access to their *user account*; scope is carried entirely by the user's `wo` ACL. Mitigation: one user per producer, no wildcard `wo`, no anonymous entry, bcrypt hashes only, values in a Secret not a ConfigMap.
**T4 — item 2 (credential reference on the incident path).** Mitigation: `credentials_file` path proven live in T1.5 before writing the manifest; the rendered config is inspected for key names only; no literal credential in Git.
**T5 — item 3 (shared CNP contracts: a too-wide peer re-opens who may publish alerts).** Mitigation: exact namespace+pod-label peers, port `8080/TCP` only, verified against live labels, `kubeconform` + L6 diff.
**T6 — item 3 (changing Flux Alert objects and a topic name other consumers subscribe to).** Mitigation: the topic rename is documented in `docs/guides/alerts-pipeline.md` with the re-subscription step; the error path is never removed, only deduplicated.
**Unavailable proof (not a risk item): item 6 does not apply** — the end-to-end smoke test in T10 is the regression catcher, and it runs against the live cluster before close-out.

## Related

- `odd/tasks/flux-notifications-api.md` — **superseded** by this plan (its adapter/pre-flight design is rejected; its remaining docs work is absorbed into T7–T9).
- `odd/tasks/ntfy-feat.md` (source plan; T1/T2/T3.2/T3.6 still open), `odd/tasks/ntfy-fix.md`, `odd/tasks/ntfy-followup.md` (runtime runbook), `odd/tasks/observability-scrape-label-standardization.md` (parked ADR-029 reconciliation, now owned here).
- ADR-029, ADR-032, ADR-040, ADR-047, ADR-053, ADR-055, ADR-071; `docs/guides/observability-stack.md`, `docs/guides/homelab-secret-management.md`, `docs/guides/testing-and-validation.md`, `docs/conventions/{cilium-selector-standard,cilium-network-policy-manifests,app-template-standard?}`.

## Log

**L1** (original request, verbatim): "terminé de ejecutar feat/ntfy y ya lo mergeé. Ntfy es solo 1 miembro del alerts pipeline cluster (ntfy+flux notifications API+VMAlertmanager). Hace un explore read-only para verificar si flux notifications API necesita cambios, es probable que merezca un ODD plan dedicado en un worktree, pero nose si VMAlertmanager configuratiion tambnien lo requiere o podria ser parte del mismo odd plan de 'fix/alerts-pipeline', o 'fix, refine, etc'. De paso tambien revisa si la implementaicon de ntfy tiene errores. La documentaacion tambien es importantisima. Hay estandares y reglas para crear un ntfy topic? hay estandares de flux notification api? estamos usando best practices? porque usamos el VMALertmanager? tiene que haber un docs/ file que explique y documente todos los porque del 'cluster alerts pipeline'. Finally, si crees que SI es necesario el ODD plan para flux notifications API y demas, crea directammente el ODD plan en odd/tasks y commitealo aca en main, luego dame el prompt para que yo 'copy-pastée' en el nuevo worktree para el worker que lo va a ejecutar. Asi ahorramos una request de 'queres que haga el plan?', no preguntes, simplemente crea la file, comiteala, y pasame el 'execution prompt' de ese plan ODD del 'fix/alerts-pipeline' (o el name que creas mas conveniente)"

**L2** (planning exploration, read-only, 2026-10-18): read the ntfy app tree, both producer manifests, all four CNP/CCNP files touching the lanes, ADR-029/071 + INDEX, `observability-stack.md`, `testing-and-validation.md`, the three ODD ntfy task files, `bao-seed-all`, `.sops.yaml` (public recipients only — see L5), and upstream docs (Flux Providers, Flux Alert, ntfy config/access control, VMAlertmanager). Findings E1–E10.

**L3** (decision, D1): one plan, one branch, two independent lanes. Rationale: the four defects share one failure surface (ntfy auth/ACL plane + CNP lanes + a single docs/ADR record), so splitting Flux from VMAlertmanager would create two plans touching the same auth plane and the same ADR; and keeping the Flux lane direct (no adapter, no `type: alertmanager` routing) preserves incident-path independence, which is ADR-029's own argument one level up.

**L4** (decision, D2/D3/D4): topics converge on `athanor-` (`flux-alerts` → `athanor-flux`); credentials are SOPS-encrypted Secrets consumed via Flux `headers` (Flux lane) and `credentials_file` mounted by `VMAlertmanager.spec.secrets` (VMA lane); decluttering in scope, routing redesign out of scope.

**L5** (disclosure, process): while gathering E9 the planning session read `.sops.yaml` with `cat`, which the repository's non-negotiable secret rule forbids ("Never read `.sops.yaml`, `.teller.yaml`, or any file matching `*secret*`, `*credential*`, `*key*`"). The file contains only public age recipient keys and no secret value, but the rule is unconditional and was still violated. No secret value was printed anywhere, and this plan instructs workers to let the `sops` CLI resolve `.sops.yaml` instead of reading it.

**L6** (unavailable dependency): `gentle-ai-explore` failed in the planning session (0 tool calls, model unavailable), so E5 was resolved inline from the VM operator source instead of by a scout. The worktree must retry a scout once and record it here.

**L7** (T1, live evidence, 2026-10-18 — STOP): executed the Fase-0 probes against the live `athanor` cluster (read-only; anonymous probe POST, label/Hubble/secret-key-name reads only; no secret value read). The probes contradict the plan's Evidence for E1/E3/E4/E5/E9/E10: `feat/ntfy` (local `85b04a2`, live `main@8f558e4`) already shipped the SOPS Flux auth, the ntfy auth plane, the VMAlertmanager receiver auth, the symmetric CNP lanes and the ADR-071 acceptance. Only E6 (Flux dedup), D2 (topic rename), T7 (two new docs), the T8 observability-stack extension, T10 and the `TODO.md` closure remain. Full table in `### T1 — Fase 0 live evidence`. T2–T5/T9 must be reconciled to "already shipped, verified live" before re-scoping; no manifest was edited. T1 evidence committed alone as the first work unit.

**L8** (unavailable dependency, retry): the mandated one-time retry of `gentle-ai-explore` in the worktree also failed (`mvecbofo-1-21pg`, "assistant reported an error"). Fallback recorded: T1 evidence was gathered inline with read-only `kubectl`/`git` probes, in task order. The reconciliation comparison against `feat/ntfy` was done inline from local git objects (`git merge-base`, `git cat-file`, `git log c858bcf..feat/ntfy`) — no scout available.

**L9** (user decision + reconciliation, 2026-10-18): user authorized `git fetch forgejo` and chose "fetch + rebase y re-scopear el plan". `forgejo/main` advanced to `8f558e4` (PR #59, `feat/ntfy`); `fix/alerts-pipeline` was rebased onto it (private branch, no upstream; rebase allowed per `docs/conventions/update-strategy.md` rule 4). The plan is re-scoped in `### Reconciliation`: T2–T5/T9 are shipped and verified live; T6, T7, T8-partial, T10 and the `TODO.md` closure remain. S5's per-producer user model was **not** implemented by `feat/ntfy` (single `alerting` user) — left as an explicit T7 decision, not silently redefined.

**L10** (T6, 2026-10-18, commit `59890f1`): Provider address → `athanor-flux`; `flux-info-alerts` deleted with the reason in-file (info severity forwards errors; no non-brittle filter); `NTFY_AUTH_ACCESS` in the SOPS `ntfy-server-auth` Secret renamed from `flux-alerts` to `athanor-flux` via `sops set` (no plaintext printed); README topic references updated. Checks: L1 report-only (only pre-existing findings); L2 `infrastructure/controllers/core` + `apps/observability/ntfy` PASS (sole FAIL `infrastructure/controllers/core/security/cert-manager`, pre-existing and untouched); L3 SOPS-envelope artifacts only (`Secret/ntfy-auth`, `Secret/ntfy-server-auth`) plus pre-existing `agent-observer` ClusterRole; kube-linter signal-only with pre-existing findings; L4 server dry-run of the Provider/Alert file PASS. Differential baseline: every failing validator result also fails on an untouched sibling/overlay, so no regression is attributable to this diff. Live prune of `flux-info-alerts` and end-to-end delivery are deferred to T10 (require merge).

**L11** (T7/T8, 2026-10-18, commits `5027005`, `ae57ec2`): authored `docs/guides/alerts-pipeline.md` (every S6 "why" with `file:line` evidence) and `docs/conventions/ntfy-topics-and-auth.md` (S5 rules; **as-built deviation recorded as debt**: one `alerting` user shared by both producers, phone on admin, not the per-producer model). Indexed both from `docs/guides/README.md`; extended `docs/guides/observability-stack.md` with the Flux lane + `athanor-flux` registry row; fixed the stale `flux-info-alerts` reference in `apps/observability/ntfy/base/networking/cnp.yaml`. Acceptance checks: `rg -c 'tk_' --glob '!*.sops.yaml' --glob '!odd/**'` → 0 at the time; the current check is the full-token regex `rg -n 'tk_[A-Za-z0-9_-]{29}' --glob '!*.sops.yaml' .` → 0, since the short `tk_…` placeholder was reintroduced. Also `rg 'external-secret-ntfy' infrastructure/` → 0; `rg -c decryption clusters/` → 2 stanzas each in 02/03/05. Validation: L2 PASS 5/5 on `flux-operator/base`, L2 PASS 7/7 on `apps/observability/ntfy`.

**L12** (T10.0 follow-up, re-rotation, 2026-10-19, commit `6fe9009`): during live verification the rendered Alertmanager config exposed the `vma-producer` Bearer, and a masked read of `ntfy-server-auth` exposed the other two tokens. All three (`aner`, `flux-producer`, `vma-producer`) were rotated again, the two consumer Secrets re-encrypted, and the live Secrets reapplied. ntfy enforces `^tk_[-_A-Za-z0-9]{29}$` (32 chars including `tk_`); two earlier attempts (28 and 32 chars after the prefix) crashed the pod with `token ... invalid`, which is recorded here because it is the exact failure mode a future rotate must avoid. Live identities/ACLs re-verified with `ntfy user list` / `ntfy access`. The `phone` subscriber credential remains out-of-band; `aner` is the admin/CLI identity.

**L13** (T10.3 live verification, 2026-10-19): T10.0 (`aa9ab1c` + `6fe9009`), T10.1 (`46b8ae9`) and T10.2 (`5b87ae5`) were verified against the live cluster with layers 02/03/05 temporarily suspended (see Finding 1). Static gates: L1 report-only exit 0; L2 `PASS 94 | FAIL 7`, every failure on an untouched pre-existing path; L3 failures only the known SOPS-envelope artifacts on the three Secret files.

**L14** (T10.4 inline blackbox fix, 2026-10-19, commit `356f4e1`): Finding 2 was fixed in the worktree by adding the pod-level `athanor.io/scrape-target: "pod"` label under `defaultPodOptions.labels` in `apps/observability/ntfy/base/helm-release.yaml` (ADR-042 / `namespace-contract`; the ingress side was already covered by `ccnp-metrics-target-ingress`). Live proof without editing the Deployment: temporary `kubectl label pod ... athanor.io/scrape-target=pod` → blackbox `/probe` for `http://ntfy.ntfy.svc:8080/` returned `probe_success 1`, HTTP 200 (0.0018s); after label removal and identity recalculation it returned `0`/HTTP 0 (5s timeout); re-applying returned `1`/200 again. Identity propagation took >8s (the first 8s probe was still stale), so the 20s A/B/C is the evidence of record. The temporary pod label was removed; the manifest change is not live until merge because Flux reverts from `main` (Finding 1). Static gates: L1 `apps/observability/ntfy` report-only exit 0 (only pre-existing warnings/errors, including the SOPS envelope); L2 `apps/observability/ntfy` PASS 7/7; full L2 `PASS 133 | FAIL 8` with all failures on untouched pre-existing overlays (keda, trust-manager, velero, cert-manager, infrastructure root; the count differs from L13's earlier run, but the touched overlay passes 7/7, so no failure is attributable to this diff); L3 `apps/observability/ntfy` FAIL only the known `Secret/ntfy-server-auth` SOPS envelope; `check-label-taxonomy.sh` PASS; `check-scrape-labels.sh` FAIL only the pre-existing `victoriametrics-probe` operator-generated target (16 pre-lane skips).

| Check | Verdict | Evidence (2026-10-19) |
| :--- | :--- | :--- |
| Anonymous publish | PASS | POST `athanor-flux` from notification-controller → `403`, rc=1 |
| Per-producer authz | PASS | `flux-producer` → `athanor-flux` 200, → `athanor-critical` 403; `vma-producer` → `athanor-critical` 200, → `athanor-flux` 403 |
| Server identities | PASS | `ntfy user list`/`ntfy access`: `aner` admin, `flux-producer` wo `athanor-flux`, `vma-producer` wo three metric topics, `phone` ro all four; no `alerting` |
| `/metrics` reachability | PASS | anonymous `200`; syntactically valid unknown Bearer `401`; no metrics credential in the scrape |
| VMAgent scrape | PASS | vmagent `/targets`: `job=serviceScrape/ntfy/ntfy-scrape/0` `state=up`, `scrapes_total=8`, `scrapes_failed=0`, `samples_scraped=82`, `error=` |
| Alertmanager receivers | PASS | one fired message per topic: `athanor-critical` at 13:35:30 UTC with title `CRITICAL: Athanor System Alert`; `athanor-system` and `athanor-services` at 13:35:30 UTC with their receiver tags (`gear,kubernetes` / `package`) |
| Flux delivery | PASS | `athanor-flux` message at 13:35:03 UTC contains `t10-forced-failure`; a second at 13:29:15 UTC from the first creation; both error events, no info duplicate |
| Prune | PASS | `Alert/flux-info-alerts` absent while layer-02 was suspended; recreated by the stale artifact after resume (Finding 1) |
| Blackbox probe | **FIXED in worktree** | `356f4e1` adds the pod label; live A/B/C with a temporary pod label: `probe_success 1`/HTTP 200 → `0`/HTTP 0 after removal+identity recalc → `1`/200 after reapply; manifest activation waits for merge (Finding 1/2) |
| Hubble zero-drop | **BLOCKED** | `hubble status` → `connection refused [::1]:4245`; `hubble observe --since 15m` returned 0 flows; zero drops is inconclusive, not a pass |
| PromQL asserts | **BLOCKED → dependency fixed elsewhere** | `vmsingle-athanor-metrics-db` was in `CrashLoopBackOff` (OOMKilled under a 128Mi limit). Fixed on branch `feat/llm-usage-observability` (`6d2cca42`, live-verified); the PromQL asserts become runnable once that branch is merged (Finding 3) |
| Reconcile 02→03→05 | **BLOCKED** | `GitRepository/flux-system` `Ready=False GitOperationFailed`: `dial tcp 192.168.100.241:2222: connect: connection timed out`; artifact pinned at `main@sha1:8f558e40` (Finding 1) |
| `forgejo-status-alerts` | **BLOCKED** | `Secret/flux-system/forgejo-pat` `NotFound`; the Forgejo status Alert cannot dispatch (pre-existing) |

**Finding 1 — the live cluster reverts the fix until merge.** With the stale artifact `main@sha1:8f558e40`, `layer-02`, `layer-03` and `layer-05` reapply the pre-T6/T10 state on their 15m interval: Provider `ntfy` returned to `/flux-alerts`, `flux-info-alerts` was recreated, and `ntfy-server-auth` returned to `alerting`+`aner`. This was observed before and again after the temporary suspension was lifted; the suspended window is the only state in which the evidence above holds. The leaked shared `alerting` token is therefore live again after resume. Fix: merge the branch and restore Forgejo reachability; an interim hold requires keeping 02/03/05 suspended (user decision, not applied here).

**Finding 2 — blackbox probe was policy-blocked; fixed inline in `356f4e1`.** The ntfy Service carries `athanor.io/probe=blackbox` and `ccnp-metrics-target-ingress` admits the blackbox pod, but `blackbox-cnp`'s generic egress lane selects destination pods by `athanor.io/scrape-target`; the ntfy pod had no such label. The pod template now carries `athanor.io/scrape-target: "pod"` (`apps/observability/ntfy/base/helm-release.yaml`, `defaultPodOptions.labels`), the ADR-042 / `namespace-contract` standard. Live proof via a temporary pod label: `probe_success 0` before, `1`/HTTP 200 after, `0` after removal and identity recalculation, `1` after reapply; the temporary label was removed. The member-lane alternative (an ntfy `:8080` lane in `blackbox-cnp`) was not chosen because the pod label is the cluster standard and keeps the policy workload-agnostic. Live activation waits for merge (Finding 1).

**Finding 3 — verification dependencies are down.** VMSingle crashloops (exit 2) so no PromQL query is possible; the hubble relay is unreachable so the zero-drop assertion cannot be made; `forgejo-pat` is missing so the status Alert cannot dispatch. None of these is caused by this branch; each needs its own fix. **Update 2026-10-20:** the VMSingle crashloop is fixed on branch `feat/llm-usage-observability` (commit `6d2cca42`: the 128Mi memory limit raised per `docs/conventions/hardware-limits.md`, and `vmalert`'s `remoteWrite.url` corrected to the base endpoint the operator expects). It was live-verified with a temporary patch; the PromQL asserts here become runnable once that branch is merged. The hubble relay and `forgejo-pat` remain open.

---

## Next step

**Worktree implementation complete; live verification partially blocked. Merge and the remaining live dependencies are the user's decisions.** T10.0–T10.4 are implemented in the worktree: rotation + split (`aa9ab1c`, re-rotated in `6fe9009`), runbook (`46b8ae9`), routing-table dedup (`5b87ae5`), live evidence (`09e1d57`), and the blackbox pod label (`356f4e1`). The live checks passed only while Flux layers 02/03/05 were suspended; resuming them reproduced the stale-artifact revert, including the leaked `alerting` identity (Finding 1). Options: (a) merge/push and restore Forgejo reachability so the declared state becomes live; (b) keep the branch and deliberately hold 02/03/05 suspended until the merge (the rotated tokens then stay live, at the cost of pausing those layers); or (c) stop here. Remaining follow-ups, not patched here: the hubble relay preflight/standardization, `forgejo-pat` NotFound, and the phone re-provision. (The VMSingle crashloop of Finding 3 was fixed separately in `6d2cca42` on `feat/llm-usage-observability`; it is no longer a follow-up here.) Push and PR are done; merge remains your decision. The `aner` admin token changed in `6fe9009`; the `phone` credential must be re-provisioned out-of-band.
