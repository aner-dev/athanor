# ODD: VictoriaMetrics foundation — collection, discovery, alerting, data lifecycle

Branch `feat/victoriametrics` from `forgejo/main` — the feature branch is the record; every slice is cut from the tip of `main` after the previous slice merges.

**Route:** delegated-direct for blocks that touch 2+ non-trivial files; direct-inline for
single-file edits. **Delegation precondition:** both subagent types failed with
`Model unavailable: opencode/muse-spark-1.3-contributor-free` on 2026-10-20. Re-test once at
T0.1; if still broken, work direct-inline and record the routing defect under Progress. Do not
silently skip the writer trigger.

**Authorized by:** user 2026-10-20. Decisions B1–B11 and B5 accepted (register below is
CLOSED — do not re-litigate). Worktree `~/workspaces/homelab.feat-victoriametrics`, branch
`feat/victoriametrics`, base `forgejo/main`.

**Launch gate:** L1–L4 static green per touched overlay + the live proof named in each block.
A live proof is a pasted command result, not an assertion. If kubeconfig is unavailable in the
executing session, stop and hand the command to the user; never claim a live result unseen.

**TDD:** disabled. This is manifests, shell and docs; there is no test runner that gives a
meaningful RED. Verification = static gates + live assertions. Do not invent RED evidence.

**Delivery strategy:** `feature-branch-chain`, **re-cut in R2 of the round-fix plan**
(`odd/tasks/victoriametrics-round-fix.md`). Every commit in `ddb1293b..HEAD` is assigned to exactly one
slice or to bookkeeping; review commits landed out of band, so ranges are gone and the table names commits.
The slice order is **strictly sequential** `1a → 1b → 1c → 1d → 2 → 3 → 4 → 5`; each row's dependency is the
S-2 provenance edge (the next slice modifies files the previous one added — e.g. `PR-1c` rewrites
`scripts/expected_targets.py` added by `PR-1b`; `PR-1d` rewrites `scripts/check-scrape-labels.sh` rewritten
by `PR-1c`; `PR-2` edits `tests/observability/expected-targets.yaml` added by `PR-1b`; `PR-3` edits
`tests/observability/rule-baseline.yaml` added by `PR-1d`). Only `PR-1a` is independently mergeable.

**Slice-cut rule (R2.2):** a slice branch is cut from **the tip of `forgejo/main` after the previous slice
merged** — never from `feat/victoriametrics`, and no slice is ever synced into the feature branch. The
feature branch is the record; `main` is the target. This rule retires the "sync the feature branch with
`main`" work item: the 48-behind blocker is resolved per slice at cut time, not by syncing `feat/victoriametrics`.

| Slice | Commits | Authored | Content | Depends on |
|---|---|---|---|---|
| `PR-1a` | `6ec4577f` `f56ca339` `2795c35a` `8282dd8e` `ae98eb95` `158e0541` `0806589c` | 281 (+ doc) | plane restore: vmsingle sizing, vmalert write path, priority classes, the reviewed corrections | — |
| `PR-1b` | `3dce4737` `1e50bb7a` `b72f8827` `8b0a1282` | 792 | inventory SSOT + parser, scrape contract, verifier registry | 1a |
| `PR-1c` | `605572ff` | 694 | inner-binding check + UNKNOWN allowlist | 1b |
| `PR-1d` | `4ca72192` `9520cdb0` | 569 | rule-contract checker + baseline + CI gate | 1c |
| `PR-2` | `d0fca2f1` `9a52ae28` `25d91664` `0e0b590b` `b0539f7e` `f506965d` `7cd28e96` `b55c70db` `34cdf9f5` | 831 | single collector, discovery repair, kube-state-metrics, probes | 1b |
| `PR-3` | `badbe87d` `f31dd04d` `7eb1f9df` | 1221 | absence semantics, watchdog + witness, explicit selection | 1d |
| `PR-4` | `4fa55cdc` `9c9aae4c` | 909 | data lifecycle, backup, ADR-091/092/093/094, zone correction | 1d |
| `PR-5` | `7c223892` | 180 | agent skill + registry + ADR-076 amendment | 1d |
| bookkeeping | `b0c949a0` `0dac16e4` `debe8850` `a31ba372` `ab063c36` `fd36761d` `352b0702` `3a9979c7` `ffa676bc` `daaaf33a` | — | doc trail, the two sync merges, the loose docs edit (G-2) | never cherry-picked |

Authored lines are measured (R2.3). Slices `PR-3` (1221) and `PR-2`/`PR-4` (~831/909) exceed the ~400-line
advisory heuristic deliberately: each slice is one coherent behavior, and splitting it would ship a
non-rendering intermediate — accepted, recorded here as a decision, not split to fit the budget.


**No push.** The user pushes and opens Forgejo PRs, in slice order.
`PR-1a` is independently mergeable and is the one that brings the metrics
plane back up.

**Scope:** `infrastructure/controllers/extended/observability/victoriametrics/**`,
`infrastructure/controllers/extended/observability/kube-state-metrics/**` (new),
`infrastructure/controllers/core/networking/cilium/**` (one egress port),
`scripts/check-*.sh`, `.forgejo/workflows/pr-gate.yaml`, `tests/observability/**`,
`docs/adr/**`, `docs/conventions/**`, `docs/guides/**`, `docs/til/**`,
`.opencode/skills/victoriametrics-ops/**`.

**Explicitly OUT:** Grafana/Loki (ADR-062 stays gated), `secrets/contract.yaml` and the
payload-contract files (they live in `feat/secrets-payload-contract`; see T8), node-exporter
PSS changes, Gateway/ReferenceGrant debt, alert content redesign beyond absence semantics,
secret values, any `kubectl apply` of hand-edited manifests (Flux reconciles `main`).

**Reference:** read-only audit 2026-10-20 (Engram obs #947, topic
`observability/victoriametrics-plane-audit`) and the decision register below.

---


## Problem

Measured 2026-10-20 (read-only audit, Engram obs #947, topic `observability/victoriametrics-plane-audit`): the
metrics plane was blind for about ten days. VMSingle was OOM-killed at a 128Mi limit (144 restarts), vmalert
posted to `/api/v1/write/api/v1/write` and dropped every alert result, 15 of 24 scrape jobs had `0/0` targets,
the backup failed on a missing secret key, and no rule could fire on an absent job. This feature fixes the plane
and makes its blind spots mechanically visible.

## Specs

- **S1** The plane is observable again: VMSingle sized above its working set with a priority class, vmalert writing to the base endpoint, and resources on every component. Check: live pod spec shows `requests.memory: 1Gi` / `limits.memory: 2Gi`, `priorityClassName: infra-operations` on all four components, and `grep -c 'unsupported path requested'` stays at 0.
- **S2** One collector writes: vmagent only, no second collector introduced (B1). Check: the rendered overlay carries a single write path.
- **S3** One self-monitoring lane per component, with operator self-service scrapes disabled (B2). Check: each component's self-scrape carries a `job` label and `disableSelfServiceScrape: true`.
- **S4** A three-layer target contract with chart-owned port names (B3), encoded as the SSOT `tests/observability/expected-targets.yaml`. Check: `scripts/expected_targets.py --check` exits 0.
- **S5** The expected-targets inventory is mandatory and includes kube-state-metrics (B4); a target that must exist but does not is a defect, not a silence. Check: the inventory lists the required jobs and the verifier reports UNKNOWN rather than OK when it cannot decide.
- **S6** Absence semantics: no rule may rely on `up{job=X} == 0` alone; every absence rule carries an `absent()` arm plus a `labels.job` guard, and a dead-man switch exists (B5, ADR-092). Check: `check-vmrules.sh` reports no bare `up == 0`, and the watchdog rule fires on `vector(1)`.
- **S7** Explicit label-scoped rule and config selection instead of `selectAllByDefault` (B6). Check: `selectAllByDefault: false` in the vmalert and alertmanager releases.
- **S8** Sizing, priority and cardinality budget recorded (B7): ADR-093 plus `docs/conventions/metrics-cardinality.md`. Check: the ADR is accepted and the convention exists.
- **S9** Backup with RPO 24h and a restore drill (B8), verified by effect — never by reading a secret value. Check: the CronJob renders with `-s3.configFile`, a last-success alert exists, and the drill is pasted.
- **S10** Grafana stays gated behind a green plane (B9, ADR-062 unchanged). Check: no Grafana workload is added by this feature.
- **S11** ADR housekeeping (B10, B11): 091 supersedes 016, 094 supersedes 024, 060/063 accepted after verification, 062 stays gated. Check: `scripts/check-adr.sh` PASS over all files and INDEX rows.
- **S12** Acceptance per block: L1–L4 static green for every touched overlay, plus the live proof the block names, pasted as a command result. A live proof that cannot run is recorded PENDING, never claimed. Check: every Log entry carries its output.
- **S13** Execution constraints: TDD disabled (manifests, shell and docs — no runner gives a meaningful RED); delivery `feature-branch-chain`, re-cut in R2 of the round-fix plan; no push and no PR without a user order; no `kubectl apply` of hand-edited manifests; secret values are never read or printed. Check: the routing-defect log and the commit list record it.

### Decisions (CLOSED — verbatim)


| ID | Decision | Anchor |
|---|---|---|
| B1 | `vmagent` is the only collector. VMSingle stops scraping. | `metrics-db-vmsingle.yaml`, live `-promscrape.config` arg |
| B2 | One self-monitoring lane: service lane only; operator self-service scrapes disabled. | 6 scrape objects for 4 components |
| B3 | Four-layer scrape contract: workload → Service → selector → **port name**. Chart-owned port names win; never rename a chart port. | today's reloader/cilium misses |
| B4 | Mandatory inventory `tests/observability/expected-targets.yaml`; absent job = FAIL. KSM is mandatory and in scope. | 15/24 jobs at `0/0` |
| B5 | Absence semantics `up{job=X} == 0 or absent(up{job=X})` + always-firing watchdog + out-of-cluster heartbeat check. | 10 days of silence |
| B6 | Label-scoped selection, `selectAllByDefault: false` for VMAlert rules and Alertmanager configs. | ambiguous selector semantics |
| B7 | Sizing/priority/cardinality budget (table in T0.3, T5.1). **Amended 2026-10-21 (R10):** the class is `infra-operations`, not `infra-foundation` - the original choice was never a separate decision (B7 decided that the plane gets sizing and priority, not which class), no ADR governs PriorityClasses, and `infra-operations`' own description already names VictoriaMetrics. `infra-foundation` stays for the plane's engine (the operator's HelmRelease). | vmalert without explicit resources, no priority anywhere |
| B8 | Backup daily, RPO 24h, S3 config file, last-success alert, restore drill. | backup failing on missing key |
| B9 | Grafana stays gated behind a green plane. | `apps/kustomization.yaml:31` |
| B10 | ADR-024 is **refined by supersession**, not rewritten: three namespaces stay (engine, blackbox, node-exporter privileged), zones corrected. **No workload moves.** | ns zone `infra` vs pod zone `observability` |
| B11 | ADR governance: 091 supersedes 016; 094 supersedes 024; 060/063 accepted after verification; 062 gated. | ADR-053/055 |

**Corrections folded in on 2026-10-20 (do not resurrect the wrong version):**
- `stakater-reloader` **exists** (`deployment/kube-system-stakater-reloader-hr-reloader`,
  Service port name `http`, 9090). Its defect is the scrape's `port: http-metrics`. **Fix the
  port, never delete the scrape.**
- `cilium-agent` **exists** as a hostNetwork DaemonSet with container port `prometheus` (9962)
  and **no Service**. Fix with a `VMPodScrape`, not a static config.

---


### Acceptance criteria (verbatim)


1. `vmagent /targets`: zero inventory jobs at `0/0`; every remaining `DOWN` explained.
2. One collector proven: VMSingle has no `-promscrape.config`; one series per self-monitoring job.
3. VMSingle `Running`, no OOMKilled over 30 min; vmalert write errors zero; queue not growing.
4. `check-scrape-labels.sh` and `check-vmrules.sh` exit 0 and run in `pr-gate`.
5. Every rule survives `absent()`; the watchdog fires and the out-of-cluster check is documented.
6. Backup completes once, last-success alert wired, restore drill documented with RTO.
7. ADR-091/092/093/094 exist as Proposed; 016/024 superseded with bidirectional links;
   `check-adr.sh` green; INDEX updated atomically.
8. `observability-stack.md` matches the live plane; the two TILs are indexed.
9. `victoriametrics-ops` skill registered; `workload-decision-review` carries the inventory line.


### Out of scope (verbatim)


- Grafana, dashboards, VMUser wiring (B9).
- Loki/traces.
- `forgejo-scrape` missing `forgejo-metrics-token` (separate ESO ceremony) — fix only if T3.7
  proves it is the same defect; otherwise report.
- `local-path-provisioner` object metrics (KSM covers what it can).
- Gateway routes without ReferenceGrant.
- Secrets-payload-contract consumer validation (report, do not implement).


## Tasks

- T1 [x] S12 — Step 0: re-verify the preconditions before the first write (including "has the secrets branch merged"). Route: inline.
- T2 [x] S1 — T0: stabilize the plane — sizing, vmalert write path, resources and priority classes — then assert live. Route: delegated.
- T3 [x] S4 — T1: contract SSOT and verifiers — inventory, scrape contract, verifier registry, extended `check-scrape-labels.sh`, new `check-vmrules.sh`, CI wiring. Route: delegated.
- T4 [x] S3 — T2: single writer and a single self-monitoring lane. Route: delegated.
- T5 [ ] S5 — T3: discovery repair. T3.1–T3.7 static green; T3.8's behavioral `/targets` diff is PENDING and needs PR-1b plus PR-2 on `main`. Route: delegated.
- T6 [x] S6 — T4: alerting semantics — ADR-092, `absent()` arms, watchdog plus out-of-cluster witness, label-scoped selection. Route: delegated.
- T7 [x] S8 — T5: data lifecycle — ADR-093, cardinality convention, backup via `-s3.configFile`, restore drill. Route: delegated.
- T8 [x] S11 — T6: topology and ADR governance — 091, 094, the zone correction, 060/063/062. Route: delegated.
- T9 [x] S10 — T7: agent integration — the `victoriametrics-ops` skill, its registry entry, the workload-decision-review line and the ADR-076 amendment. Route: delegated.
- T10 [x] S13 — T8 (conditional): align with the secrets payload contract — triggered 2026-10-21 and applied. Route: inline.

## Log

- L1 (user, verbatim unavailable — reconstructed from the authorization record in this plan, 2026-10-20): the user accepted the closed decision register "Decisions B1–B11 and B5" and asked for an executable ODD document plus an execution prompt. The exact wording was not preserved; no quote is invented here.
- L2 (process, 2026-10-20): authored from the read-only audit (Engram obs #947) after the plane had been blind for about ten days. The decision register below is CLOSED — the executor implements it and does not reopen it.
- L3 (evidence, 2026-10-20): the blocks T0–T8 were executed across commits `f31dd04d`, `7eb1f9df`, `4fa55cdc`, `9c9aae4c`, `7c223892` and `debe8850` — handoff envelope `odd/victoriametrics-foundation/handoff/worker` (Engram) covers T1 T2 T3 T4 T6 T7 T8 T9 T10. Static gates green; the live proofs were blocked because Flux reconciles `main` only (Blocker L).
- L4 (open, 2026-10-22): T5 stays open. T3.8's acceptance is "zero inventory jobs at `0/0`", which cannot be measured before the inventory and the discovery repair reach `main`. Recorded as PENDING, never ticked.
- L5 (review, 2026-10-22): the review log below records the rounds and their verdicts — handoff envelope `odd/victoriametrics-foundation/handoff/review` (Engram) covers the review rounds and T5's deferral.
- L6 (evidence, 2026-10-22): after #112 merged, the live proofs that Blocker L had deferred were executed and T0 was closed with measured output — handoff envelope `odd/victoriametrics-foundation/handoff/close` (Engram) covers T2. Evidence R5 below.

### Preserved record — the original sections, verbatim

The body below is the plan's own record, kept byte-for-byte under the Log as the shape requires. Its headings
are demoted one level so the four parts stay the only top-level sections.
### Step 0 — re-verify (do NOT skip)

1. `git log --oneline -1` and `git rev-list --count forgejo/main..HEAD` — confirm base.
2. `git log --oneline -3 --all --grep='payload contract'` and `git ls-tree forgejo/main secrets/`
   — is `feat/secrets-payload-contract` merged yet? If yes, go to T8 and re-base the secret
   names **before** writing anything in `security/` or `storage/`.
3. Live plane: `kubectl -n victoriametrics get pods`, `kubectl -n victoriametrics get
   vmsingle,vmagent,vmalert -o wide`. Record: restarts, OOMKilled, CR status.
4. `kubectl get vmservicescrape,vmpodscrape,vmprobe,vmnodescrape,vmscrapeconfig -A` — census the
   scrape objects that actually exist. The repo is not the source of truth for chart-owned
   Service ports; the cluster is.
5. `kubectl -n victoriametrics get sts vmagent-vmagent -o jsonpath='{.spec.template.spec.containers[0].args}'`
   — confirm `-promscrape.config` is absent/present as expected (VMSingle vs vmagent).
6. Re-run `scripts/check-scrape-labels.sh`; record the exact exit code and findings as baseline.

**STOP and report instead of proceeding if:** the plane is already fixed on `forgejo/main`; the
scrape object census contradicts the table in T3; or the secrets branch has merged (T8 changes
the file set).

---

### T0 — Stabilize the plane (P0)

- [x] **T0.1** The P0 fix landed as `f56ca339` ("restore the metrics DB and the
  vmalert write path", 2 files: vmsingle sizing + vmalert base URL). Verify
  the diff touches only those 2 files.
  **Checks:** `git show --stat HEAD`; `kustomize build` on the victoriametrics overlay.
  **Done:** commit present; no other file changed. Re-test subagents here and record the result.
  **Closed (R5, 2026-10-22):** the commit is now on `main` — PR #112 merged as `72bb0c1f`, an ancestor of
  the `main` Flux reconciled. Live proof under Evidence (R5).
  **NOTE (review 2026-10-21):** the plan originally said "cherry-pick
  `6d2cca42`". That commit exists in the repo but is NOT an ancestor of this
  branch; `f56ca339` carries a byte-identical manifest diff
  (`git diff 6d2cca42 f56ca339 -- '*.yaml'` is empty). The lineages differ in
  **five** files, not one
  (`git diff --name-status 6d2cca42 f56ca339`: `M AGENTS.md`,
  `M docs/conventions/llm-usage-tracking.md`, `D odd/tasks/llm-usage-observability.md`,
  `A odd/tasks/victoriametrics-foundation.md`, `D odd/tasks/worktree-remote-hygiene.md`).
  Direction check: `6d2cca42` **has** `odd/tasks/worktree-remote-hygiene.md`
  and this branch does **not** (`git cat-file -e HEAD:...` fails) - an earlier
  revision of this note stated it backwards (R8).

- [x] **T0.2** Fix the vmalert write path — confirm `remoteWrite.url` is the base URL without
  `/api/v1/write` (**vmalert** appends `/api/v1/write` itself; the operator passes
  `spec.remoteWrite.url` verbatim, which is why the same field keeps its full path on
  VMAgent). Evidence for the defect: live log
  `requestURI: /api/v1/write/api/v1/write; unsupported path requested`.
  **Done:** live vmalert logs show no 4xx on write for 10 min after reconcile.
  **Closed (R5, 2026-10-22):** live CR `remoteWrite.url` is the base endpoint; `grep -c 'unsupported path
  requested'` over the last 15 min returned `0`. Output under Evidence (R5).

- [x] **T0.3** Right-size and prioritize the plane (B7):
  `vmsingle` req 500m/512Mi lim 1000m/2Gi (T0.1 already sets it — verify);
  `vmagent` req 300m/384Mi lim 1000m/1Gi;
  `vmalert` req 100m/**256Mi** lim 500m/512Mi;
  `vmalertmanager` — inspect live, then set requests/limits.
  `priorityClassName` on all four (the class itself is amended in B7 below; round 2
  moved it from `infra-foundation` to `infra-operations`, see R10).
  **Checks:** kustomize + kubeconform; live pods show `Burstable`/`Guaranteed` and the priority.
  **Done:** no BestEffort pod **among the four plane components**; VMSingle not OOMKilled for 30 min.
  **Closed (R5, 2026-10-22):** all four pods `2/2 Running` with `0` restarts and
  `priorityClassName: infra-operations` in the POD spec; VMSingle pod carries `requests.memory: 1Gi` /
  `limits.memory: 2Gi`. Output under Evidence (R5).
  (`vm-backup-athanor` is BestEffort and stays so until T5.2's slice lands its own
  resources - it is outside this criterion, see R13.)
  **NOTE (review 2026-10-21):** `spec.priorityClassName` is NOT visible to
  `kubectl explain` on these CRDs - the installed CRD declares
  `spec` as `x-kubernetes-preserve-unknown-fields` (schemaless), so `explain`
  answers "field does not exist" for a field the operator DOES read
  (`CommonAppsParams.PriorityClassName`, operator v0.73.1 - re-verified on the
  deployed image, and `VMAlertmanagerSpec` embeds `CommonAppsParams`, so all four
  kinds read it). The priority is therefore not statically provable from the CR:
  the acceptance proof is the POD spec after the merge -
  `kubectl -n victoriametrics get pod -l app.kubernetes.io/name=vmsingle -o jsonpath='{.items[0].spec.priorityClassName}'`
  must return the configured class.
  **NOTE 2 (round 2):** the CR declaring no `resources` does NOT mean the pod has none.
  The operator injects defaults: the live vmalert pod already ran
  `50m/200Mi -> 200m/500Mi` at QoS `Burstable`, not `BestEffort`. Audit sizing on the
  POD, never on the CR (R6).

- [x] **T0.4** Live assertion gate for T0: VMSingle `Running`, restart count stable, `up{job=~"vmsingle.*"} == 1`,
  `vm_persistentqueue_bytes_pending` not growing over 10 min.
  **Done (R5, 2026-10-22):** all four outputs pasted under Evidence (R5). The live plane closed T0 after
  PR #112 merged as `72bb0c1f` and Flux reconciled `main@sha1:8a3a268e`.

---

### T1 — Contract SSOT + verifiers (foundational; do this before fixing jobs)

- [ ] **T1.1** `tests/observability/expected-targets.yaml` — the inventory (B4). Schema:
  `version`, `jobs[]` with `job`, `kind` (`service|pod|node|probe|static`), `namespace`,
  `source` (file path or `chart:<release>`), `tier` (`platform|controller|app|synthetic`),
  `required: true`, and `notes`. Seed from the live census + what MUST exist (node, kubelet ×4,
  ksm, apiserver, coredns, metrics-server, each tier-1 controller, every external endpoint).
  Parser: `python3` **stdlib only** for the inventory (precedent:
  `scripts/check-schema-coverage.sh:37-38`); `yq` only for single-document field extraction,
  never `eval-all` (`check-schema-coverage.sh:12-16`).
  **Done:** file parses; every live job is either listed or explicitly marked `not-required`
  with a reason.

- [ ] **T1.2** `docs/conventions/scrape-contract.md` — normative four layers (workload / Service /
  selector / port name), the "chart port name wins" rule, verdict vocabulary
  `OK | FAIL | UNKNOWN | N/A`, and the UNKNOWN allowlist rule (owner + expiry, expired = FAIL).
  Reference `tests/observability/expected-targets.yaml` as the SSOT.
  **Done:** doc exists; `docs/guides/labels-taxonomy.md` points to it for the inner layer.

- [ ] **T1.3** `docs/conventions/verifier-registry.md` — one row per contract: contract doc →
  script → evidence class (`static | static-with-unknowns | behavioral`) → gate/signal → **what
  it cannot prove**. Include the existing five checkers plus the new ones.
  **Done:** every checker in `scripts/` appears exactly once.

- [ ] **T1.4** Extend `scripts/check-scrape-labels.sh`: add the inner binding
  (`spec.selector` + `endpoints[].port` vs the referenced Service) **for in-repo Services only**;
  chart-owned Services emit `UNKNOWN (chart:<release>)` and must be allowlisted in
  `tests/observability/unknown-allowlist.yaml` (`reason`, `owner`, `expires`). Remove silent
  `SKIP`-as-pass. Keep the script name.
  **Checks:** exit 1 on a deliberately broken fixture; exit 0 when the allowlist is complete;
  an expired entry fails.
  **Done:** baseline findings documented; no `SKIP` counted as OK.

- [ ] **T1.5** New `scripts/check-vmrules.sh`: reject `up{job=...} == 0` without an `absent(...)`
  arm; require `labels.job` on absence rules (so the absent branch keeps its identity); require
  `labels.alertgroup` inside the closed enum; require unique alert names across files; require
  every inventory job to have a down rule.
  **Checks:** fixture with a bare `up == 0` fails; fixed fixture passes.
  **Done:** script runs offline, python3 stdlib only.

- [ ] **T1.6** Wire both scripts into `.forgejo/workflows/pr-gate.yaml` as hard gates; add the L6
  behavioral row to `docs/guides/testing-and-validation.md` (status `planned` until T3.8 proves
  it).
  **Done:** `pr-gate` references both; `check-adr.sh` still passes.

---

### T2 — Single writer, single lane (B1, B2)

- [ ] **T2.1** VMSingle stops scraping: `selectAllByDefault: false` and no scrape selectors.
  **Checks:** after reconcile, the vmsingle pod has **no** `-promscrape.config` arg; no
  `cannot scrape target` / `no route to host` lines in its log.
  **Done:** one collector proven by args + logs.

- [ ] **T2.2** Dedupe self-monitoring: map the six objects (`victoriametrics`,
  `victoriametrics-self-scrape`, `victoriametrics-self-monitoring` (VMPodScrape),
  `vmagent-vmagent`, `vmalert-central-vmalert`, `vmalertmanager-vmalertmanager`,
  `vmsingle-athanor-metrics-db`) and keep **one lane per component**. Set
  `disableSelfServiceScrape: true` on vmagent/vmalert/vmalertmanager. For VMSingle, verify the
  field exists (`kubectl explain vmsingle.spec.disableSelfServiceScrape`); if absent, keep the
  operator-generated object and delete the hand-written duplicate instead.
  **Done:** `count by (job) (up{job=~".*vmsingle.*|.*vmagent.*|.*vmalert.*"})` returns exactly
  one series per component.

---

### T3 — Discovery repair (B3, B4)

- [ ] **T3.1** Fix port-name bindings. **For each, read the live Service port name first; never
  guess.** Known candidates (verify each):
  `reloader` `http-metrics`→`http` (verified) · `cilium-operator` `prometheus`→Service name ·
  `cert-manager` `metrics`↔`http-metrics` · `rustfs` `s3-api`↔`api` · `openbao-transit`.
  **Done:** each job leaves `0/0`; the change cites `kubectl get svc -o jsonpath` evidence.

- [ ] **T3.2** Fix selector/label mismatches: `external-secrets`, `flux-operator`, `hubble`
  (relay/ui). Prefer fixing the scrape selector to match the chart's labels; never patch a
  chart-owned Service or Pod label.
  **Done:** jobs resolve; no chart values patched.

- [ ] **T3.3** `cilium-agent`: replace the Service scrape with a `VMPodScrape`
  (`k8s-app: cilium`, port `prometheus`) and open **9962** in the vmagent egress lane of the
  CCNP that owns `9965`. Locate it with `rg -n "9965" infrastructure/controllers/core/networking/cilium/`.
  **Done:** target UP; `hubble observe --verdict DROPPED` clean for the scrape flow.

- [ ] **T3.4** Wire the dormant files into
  `.../victoriametrics/base/observability/kustomization.yaml`: four kubelet `VMNodeScrape`s +
  control-plane (apiserver, coredns, ksm, metrics-server). Add ADR-063 labels to each.
  **Done:** the objects exist live; the inventory lists them.

- [ ] **T3.5** Deploy **kube-state-metrics** (new workload). Read the `workload-decision-review`,
  `helmrelease-baseline` and `namespace-contract` skills first. Namespace
  `infrastructure/controllers/extended/observability/kube-state-metrics/`, HelmRelease +
  overlay, namespace labels (`network-zone`, `athanor.io/metrics-scrape`), CNP, priority
  `infra-operations`. No schema exists → `check-schema-coverage.sh` must record the gap, not
  fail.
  **Done:** `kube_pod_container_status_restarts_total` and
  `kube_cronjob_status_last_successful_time` are queryable.

- [ ] **T3.6** Probes: give every `VMProbe` `athanor.io/probe: blackbox` (5/15 today), make each
  resolve ≥1 target (2/15 today), and remove probes whose target does not exist. Fix the
  blackbox DNS target if it still resolves to NXDOMAIN (verify the Service name and namespace
  before editing).
  **Done:** 0 probes with `0/0`; probe jobs appear in the inventory.

- [ ] **T3.7** Fix the two wrong scrapes: forgejo scheme (`400 Client sent an HTTP request to an
  HTTPS server` → `scheme: https` + the internal TLS config the chart expects) and longhorn path
  (`/v1/metrics` 404 → `/metrics`, verify against the live endpoint before changing).
  **Done:** both targets UP.

- [ ] **T3.8** Behavioral proof: diff `vmagent /targets` against the inventory. Zero inventory
  jobs at `0/0`; every unexpected `DOWN` listed with a reason.
  **Done:** paste the diff under Evidence; promote the L6 row in `testing-and-validation.md`
  from `planned` to `signal`.

---

### T4 — Alerting semantics (B5, B6)

- [ ] **T4.1** `docs/adr/092-absence-semantics-and-deadman-switch.md` (Proposed). Include the
  three-layer rule (target absent / job absent / pipeline absent), the watchdog, and why
  `up == 0` alone is insufficient.
- [ ] **T4.2** Rewrite the absence rules: every job rule becomes
  `up{job="X"} == 0 or absent(up{job="X"})` **and** carries a static `labels: {job: "X"}` so the
  absent arm keeps identity. Cover the inventory. Add restart/crashloop/OOM rules on KSM
  metrics (T3.5 dependency).
  **Done:** `check-vmrules.sh` passes; no bare `up == 0` left.
- [ ] **T4.3** Watchdog: always-firing rule (`vector(1)`) routed to a dedicated
  `athanor-heartbeat` receiver/topic. **Out-of-cluster heartbeat check:** a host systemd timer
  that asserts the heartbeat is fresh and notifies through a channel that does not live in the
  cluster (host SMTP per `docs/guides/email-strategy.md`). If no out-of-cluster channel exists,
  ship the in-cluster half and record the residual risk explicitly — do not claim a dead-man
  switch that dies with the cluster.
  **Done:** rule firing live; heartbeat script + timer documented in `alerts-pipeline.md`.
- [ ] **T4.4** Scope selection (B6): `selectAllByDefault: false` on VMAlert and on the
  Alertmanager config selection; label every rule/config that must be loaded. Verify the loaded
  group count before/after (`/api/v1/rules`).
  **Done:** same loaded set (or an explained delta); a stray unlabeled rule is not evaluated.
- [ ] **T4.5** (conditional) `vmalert-tool unittest` wired in `mise.toml` + `tests/observability/rules/`
  for the three highest-value rules. Skip only if the binary cannot be pinned hermetically;
  record why.
- [ ] **T4.6** Update `docs/guides/alerts-pipeline.md` with the absence model and the watchdog
  path.

---

### T5 — Data lifecycle (B7, B8)

- [ ] **T5.1** `docs/adr/093-metrics-data-lifecycle.md` + `docs/conventions/metrics-cardinality.md`:
  retention 3M, cardinality ceiling 50k active series, `metricRelabel` drop procedure, who
  approves, storage alert thresholds.
- [ ] **T5.2** Backup: mount the S3 config as a file and use `-s3.configFile`, removing the
  `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY` env refs that do not exist in the Secret. Use the
  object that exists on this base (`vmbackup-s3-credentials` / `RUSTFS_S3_CONFIG`). **Never print
  the Secret or the config content** — verify by effect (a snapshot lands in
  `s3://athanor-backups/victoriametrics/`).
  **Done:** CronJob completes once; no `CreateContainerConfigError`.
- [ ] **T5.3** Backup freshness alert on `time() - kube_cronjob_status_last_successful_time >
  90000` (25h) with the T4.2 shape.
- [ ] **T5.4** Restore drill: run `vmrestore` from the latest snapshot into a scratch path,
  document the steps and the measured RTO in `docs/guides/observability-stack.md`. Do not touch
  the live data dir.
- [ ] **T5.5** Storage + cardinality alerts wired and firing in a dry test.

---

### T6 — Topology and ADR governance (B10, B11)

- [ ] **T6.1** `docs/adr/094-observability-namespace-topology.md` (Proposed, **supersedes 024**):
  three namespaces stay (engine / blackbox / node-exporter privileged), zone labels corrected
  (`victoriametrics` ns → `observability`), PSS rationale recorded. Flip 024's status line and
  add the bidirectional link. **No workload moves.**
- [ ] **T6.2** `docs/adr/091-single-writer-collection-and-target-resolution.md` (Proposed,
  **supersedes 016**). Read 016 in full first; restate in 091 whatever still holds, then flip
  016.
- [ ] **T6.3** Read 060 and 063 end-to-end and confirm they describe what actually runs; only
  then flip `Proposed → Accepted`. Add the gate sentence to 062 (Grafana not before the plane is
  green). Update `docs/adr/INDEX.md` atomically in the same commit.
- [ ] **T6.4** Rewrite `docs/guides/observability-stack.md` against reality (it currently claims
  kubelet, control-plane and backup are live). Add the verification commands. Fix the stale line
  in `docs/guides/labels-taxonomy.md`. Add two TILs and update `docs/til/README.md` index:
  `0/0` reads as healthy, and VMSingle scrapes by default.
- [ ] **T6.5** `scripts/check-adr.sh` green; links resolve; no Accepted body rewritten.

---

### T7 — Agent integration (approved as its own block)

- [ ] **T7.1** `.opencode/skills/victoriametrics-ops/SKILL.md` via the `skill-creator` skill:
  plane map, read-only probes (`/targets`, `/api/v1/rules`, `/api/v1/status/tsdb`,
  `vm_persistentqueue_bytes_pending`), the inventory contract, the `0/0` vs `down` distinction,
  and the four-layer diagnosis. Use the `VM_CURL_CONFIG`-style secret handling. Max ~150 lines.
  Write it **after** the plane is green so it documents a working system.
- [ ] **T7.2** Register it with the `skill-registry` skill; add one line to
  `workload-decision-review`: every new workload registers its job in
  `tests/observability/expected-targets.yaml`.
- [ ] **T7.3** Dated amendment to ADR-076 recording the verdict on `mcp-victoriametrics`:
  deferred (no vmagent API tools, no auth, needs a healthy VMSingle) with a concrete revisit
  trigger. Do not create a new ADR for this.

---

### T8 — Conditional follow-up (only if the secrets branch merged)

If `feat/secrets-payload-contract` is on `forgejo/main`:
1. Rename consumer refs to `victoriametrics-metrics` / `victoriametrics-backup`.
2. Drop the `secret/data/` prefix from `remoteRef.key`.
3. Keep the T5.2 backup shape (`-s3.configFile`), now sourced from
   `victoriametrics-backup` / `RUSTFS_S3_CONFIG`.
4. Note (out of scope, report to the secrets owner): the payload-contract gate validates
   producers, not consumer `secretKeyRef` keys — the exact mode that broke this backup.

---

### T8 (conditional follow-up) — TRIGGERED and APPLIED on 2026-10-21

The original condition (`feat/secrets-payload-contract` being an ancestor of
`forgejo/main`) is still FALSE, but the substance changed: the payload
contract LANDED on `forgejo/main` through a reland, so the branch was
carrying a shape that no longer exists upstream.

Evidence (2026-10-21):

```
git ls-tree forgejo/main secrets/
  secrets/contract-allowlist.yaml
  secrets/contract.yaml
  secrets/kustomization.yaml
git show forgejo/main:.../victoriametrics/base/security/external-secret.yaml
  name: victoriametrics-metrics   key: k8s/victoriametrics/victoriametrics
  name: victoriametrics-backup    key: k8s/victoriametrics/rustfs
```

The branch, before this session:

```
  name: victoriametrics-auth      key: "secret/data/k8s/victoriametrics/victoriametrics"
  name: vmbackup-s3                key: "secret/data/k8s/victoriametrics/rustfs"
```

Applied:

1. The consumer Secret names are now `victoriametrics-metrics` and
   `victoriametrics-backup` (the VMSingle and the backup CronJob included).
2. The `secret/data/` prefix is dropped: the contract's `path` IS the mount
   path.
3. The T5.2 backup shape (`-s3.configFile`) is kept, now sourced from
   `victoriametrics-backup` / `RUSTFS_S3_CONFIG`.
4. The live Secret `vmbackup-s3-credentials` is a RETAINED leftover (the
   ExternalSecret was removed from `main` with `deletionPolicy: Retain`),
   which is why the live cluster still has the key the repo no longer
   delivers.

Still out of scope, reported to the secrets owner: the payload-contract gate
validates PRODUCERS, not consumer `secretKeyRef` keys - the exact mode that
broke this backup. The consumer side of the contract is unchecked.

### Review log

### PR-1a — 2026-10-21

**Method:** INLINE, single reviewer, NOT blind. The dual blind review
(`jd-judge-a` + `jd-judge-b`) could not run: the subagent runtime fails
every task with "assistant reported an error" and 0 tool calls (3 of 3
attempts, including a trivial probe of `gentle-ai-verify`). This is the
same routing defect recorded on 2026-10-20, still open on 2026-10-21 - the
independence the plan wanted is NOT available, and the canonical path (a
fresh session, human review, per the repo rule) still stands.
`receipt-driven development` is OFF for this clone (`clone-local: off`),
so there is no native receipt review either: the delivery of this branch
is `disabled/unmanaged`, not approved.

**Verdict round 1: 0 CRITICAL, 0 MAJOR, 2 MINOR (both fixed in `ae98eb95`), 1 SUGGESTION (open).**

Round 2 (2026-10-21, second pass over the same slice after the sync with
`forgejo/main`) added **R5-R13** below. Net verdict for the slice:
**0 CRITICAL, 0 MAJOR, 5 MINOR, 4 SUGGESTION**.

| # | Severity | Finding | Disposition |
|---|---|---|---|
| R1 | MINOR | the vmsingle sizing comments cited CPU percentages computed against 8 cores (6.25% / 12.5%); the node has 12 (real: 4.17% / 8.33%). The VALUES were always right (the Mediano/Grande tiers of `docs/conventions/hardware-limits.md`). | FIXED `ae98eb95` - **SUPERSEDED by R5**: the premise was wrong and the replacement citation is inexact |
| R2 | MINOR | the plan said "cherry-pick `6d2cca42`"; that commit is not an ancestor of the branch and the real fix is `f56ca339` (byte-identical manifest diff). The divergence (`odd/tasks/worktree-remote-hygiene.md`) was invisible. | FIXED `ae98eb95` for the commit identity; the divergence paragraph was inexact and is fixed by R8 |
| R3 | SUGGESTION | cluster CPU LIMITS are already at 168% (20250m of 12000m); `iptables`-level overcommit is normal, but the plane is the thing that must not be evicted, so a future reader should know where its protection actually comes from. | FIXED by R11 (measured numbers) |
| R4 | (info) | `spec.priorityClassName` answers "field does not exist" on `kubectl explain` for all four CRDs - the installed CRD is SCHEMALESS (`spec` is `x-kubernetes-preserve-unknown-fields`). The field IS supported: operator v0.73.1's `CommonAppsParams` declares `PriorityClassName` (VictoriaMetrics/operator v0.73.1, `api/operator/v1beta1/vmextra_types.go`), and `VMAlertmanagerSpec` embeds `CommonAppsParams`. So the slice is right, and the acceptance proof must be the POD spec, not the CR. | recorded in T0.3; version corrected by R12 |

**What the review PROVED (evidence, not assertion):**

- The T0.2 fix is CORRECT, and the asymmetry with VMAgent is real. The
  previous vmalert container's log (still readable):
  `attempt 1 to send request failed: unexpected response code 400 for
  http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/write/api/v1/write.
  Response body "unsupported path requested: \"/api/v1/write/api/v1/write\""`
  - vmalert APPENDS `/api/v1/write` to whatever URL it is given, so the
  base URL is right. The operator passes `spec.remoteWrite.url` VERBATIM
  (live: the CR had `.../api/v1/write` and the pod arg was
  `-remoteWrite.url=.../api/v1/write`).
- VMAgent keeps the FULL path, which is right for vmagent (verbatim
  semantics): live arg
  `-remoteWrite.url=http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/write`.
  The slice's comment says exactly this asymmetry. No other URL in the
  slice repeats the bug; the datasource and notifier URLs are untouched
  and correct.
- The sizing values match the repo's own tier table exactly
  (`docs/conventions/hardware-limits.md`: Mediano = 500m/512Mi requests,
  1000m/1024Mi limits; Grande = 1000m/1024Mi requests, 2000m/2048Mi
  limits) - the TSDB takes Mediano requests and Grande limits.
- Rendering and gates: `kustomize build .../victoriametrics/production`
  OK (30 objects); `check-scrape-labels.sh` PASS; `check-adr.sh` PASS.
  The kubeconform failures in these overlays are the PRE-EXISTING SOPS
  Secret (`ntfy-webhook-auth`, byte-identical on `main`).

**NOT PROVEN (needs the merge, Blocker L):**

- that 2Gi is enough for a 3M-retention TSDB index on a 20Gi PVC;
- that the four pods actually get `priorityClassName: infra-foundation`
  (proof: the pod spec, R4);
- that the vmalert write path is clean for 10 minutes (the MECHANISM is
  proven by the log; the OUTCOME is not);
- the repo-wide `validate-kustomize.sh` / `validate-kubeconform.sh` red
  overlays (keda `config.yaml`, Flux CRs carrying `spec:`, SOPS secrets)
  are pre-existing on `main` and untouched by this slice.

### PR-1a — review round 2 (2026-10-21, after the sync with `forgejo/main`)

**Method:** same limitation as round 1 - single reviewer, inline, NOT blind
(the subagent runtime is still down; a re-test at T0.1 is recorded in the
routing-defect section). RDD remains OFF: delivery is `disabled/unmanaged`.
The difference from round 1 is that this pass ran against the real `main`
(`400f284b`) and used the live cluster for the pod-level facts.

**Verdict round 2: 0 CRITICAL, 0 MAJOR, 5 MINOR, 4 SUGGESTION.**

| # | Severity | Finding (with the evidence that proves it) | Disposition |
|---|---|---|---|
| R5 | MINOR | The vmsingle comment claims `limits = "Grande" (1000m / 2048Mi)`. `docs/conventions/hardware-limits.md:46` says Grande limits are **2000m** / 2048Mi; 1000m is Mediano's limit CPU (`:45`). The real pair is "Mediano CPU limit + Grande memory limit". **And R1's premise was wrong:** the doc computes percentages against **8000m / 28GB**, not against the node's 12 threads (`:29` "≤ 8 hilos (equivalente a 8000m)", template at `:77`), so the deleted comment (6.25% / 12.5% / <2% / <8%) reproduced the doc's own base exactly. R1 replaced a correct citation with an incorrect one. | FIXED `158e0541` - the comment names the tier per field, no summary label |
| R6 | MINOR | "vmalert had NO resources at all - the pod ran BestEffort" is FALSE. The CR declared none, but the operator injects defaults: live pod `vmalert` container `req=50m/200Mi lim=200m/500Mi`, `config-reloader req=10m/25Mi`, pod QoS **Burstable** (`kubectl get pods -o custom-columns=Q:.status.qosClass`). Control: the vmsingle pod matches its CR exactly (250m/64Mi -> 128Mi), so the operator only fills when the CR is silent. Consequence: as written the change **lowered** the effective memory request 200Mi -> 128Mi. | FIXED `158e0541` - comment rewritten and memory request raised 128Mi -> 256Mi (above the 200Mi the pod already had) |
| R7 | MINOR | The plan (and round 1's verdict) cited `204a98d6` as the fix commit. It is **unreachable from every ref** (`git branch -a --contains 204a98d6` is empty); it is an orphan twin of `ae98eb95` (same parent `debe8850`, same message and timestamp). Same stale-SHA class as R2, reintroduced by the R2 fix. | FIXED this commit - all references name `ae98eb95` |
| R8 | MINOR | The T0.1 note said `6d2cca42` *deleted* `odd/tasks/worktree-remote-hygiene.md` and that *this branch still carries it*. Reality is inverted (`HEAD` does not have it, `6d2cca42` does) and the lineages differ in five files, not two. | FIXED this commit |
| R9 | MINOR | Priority does not protect the plane from **node memory-pressure eviction** while a pod's usage exceeds its request. Kubernetes ranks eviction by (1) usage exceeding requests, (2) Pod Priority, (3) usage relative to requests; "BestEffort or Burstable pods where the usage exceeds requests ... are evicted based on their Priority" and "Guaranteed pods and Burstable pods where the usage is less than requests are evicted last" (kubernetes.io/docs/concepts/scheduling-eviction/node-pressure-eviction). vmsingle had request 512Mi against a 2Gi limit, i.e. permanently in bucket 1. | FIXED `158e0541` - the comment no longer promises eviction protection and the memory request is 1Gi (limit stays 2Gi) |
| R10 | SUGGESTION | `infrastructure/crds/system/priority-classes.yaml:22-23` names "VictoriaMetrics" under `infra-operations` (750M), while the slice put all four CRs in `infra-foundation` (1e9, described as Cilium/CoreDNS). No ADR governs PriorityClasses (`rg` over `docs/` returns nothing) and B7 never decided the class, so this completes a decision rather than reopening one. The repo pattern is consistent: `infra-foundation` = the plane's engine (cilium agent/operator/envoy, ESO controller, the VM operator), `infra-operations` = satellite components (node-exporter, blackbox-exporter, kube-state-metrics, hubble-ui) - a rule the branch itself wrote at `kube-state-metrics/base/helm-release.yaml:54-57`. | FIXED in the priority commit of this round (see `## Commits`) + dated B7 amendment + deviation D8 |
| R11 | SUGGESTION | R3's arithmetic is not reproducible. Measured on `athanor-node-01` (12 CPU, 28618924Ki): baseline requests `4450m (37%)` / limits `20250m (168%)`; after the slice requests `4900m (41%)`, limits `22050m (184%)`. Limits delta is **+1800m**, not "+3000m" (3000m is the plane's new limit total); memory requests `4160Mi -> 4928Mi`; memory limits `17618Mi -> 20946Mi`. All inside the convention's absolute guardrails (total CPU requests <= 7000m, memory <= 24GB). | FIXED this commit |
| R12 | SUGGESTION | The plan cited operator v0.73.0; the deployed image is `victoriametrics/operator:v0.73.1`. The substance was re-verified against v0.73.1. | FIXED this commit |
| R13 | SUGGESTION | The T0.3 "Done" line ("no BestEffort pod left in the plane") cannot pass with this slice alone: `vm-backup-athanor` is `BestEffort` and its fix is T5.2 (its own slice). | FIXED this commit - the criterion is scoped to the four components |

**Upstream defect found while resolving the merge (not this slice's).**
Attribution corrected on 2026-10-21 after checking the commit instead of the
symptom: this paragraph first said `main` "re-added" the S3 env vars, which
is **false**.

What is actually true:

- `metrics-backup.yaml` already carried `AWS_ACCESS_KEY_ID` /
  `AWS_SECRET_ACCESS_KEY` -> `S3_ACCESS_KEY` / `S3_SECRET_KEY` against
  `vm-auth-credentials` (`git show 280ed69a^:.../metrics-backup.yaml`).
- `280ed69a` (PR #81, branch `feat/payload-contract-enforce`) only **renamed**
  that Secret to `victoriametrics-metrics`. Mechanical rename, no new refs.
- The broken key is older than the rename: the live cluster already failed
  with `couldn't find key S3_ACCESS_KEY in Secret vm-auth-credentials`
  (audit 2026-10-20). The rename changed the Secret name in the error
  message, not the outcome.
- `secrets/contract.yaml:270-279` declares `victoriametrics-metrics` with
  `snapshot_key`, `reload_key`, `blackbox_token` **only**, and the
  `ExternalSecret` produces exactly those three plus `RUSTFS_S3_CONFIG` ->
  nothing in the plane ever produces `S3_ACCESS_KEY`.

**The standard did not get violated - that is the finding.**
`docs/conventions/external-secrets-contract.md` (commit `b20f2b0a`, an ancestor
of the rename) declares the blind spot in §9 ("consumer-side key coverage is
out of scope", "the audit stays silent") and repeats it in §11 ("Consumer-side
key coverage is not proven either"). So the rename was inside the letter of
the standard, and the standard's own documented limit is where this bug lives.
The debt is *not* recorded in `odd/tasks/secrets-payload-contract-reland.md`
(no mention of consumers or `secretKeyRef`); it exists only in the convention's
limits section.

Largest proof available today: the CronJob's pod is still
`CreateContainerConfigError` live.

The merge resolution keeps this branch's `-s3.configFile` shape (the opaque
`s3_config_file` from `victoriametrics-backup` / `RUSTFS_S3_CONFIG`), which is
exactly the `consumers:` entry `secrets/contract.yaml:311-312` declares for it,
and `scripts/validate-secrets-contract.sh` passes on this tree. Reported to the
secrets owner: the gate that would catch this class needs the one step it now
skips - resolving a consumer's `secretKeyRef` against the target Secret's keys.
Note this fix travels in the **merge commit**, not in the `PR-1a` range: the
file belongs to T5.2 / PR-4.

### Deviations (recorded, with the reason)

| ID | Deviation | Why |
|---|---|---|
| D1 | `headscale` keeps a known C5 finding in `tests/observability/rule-baseline.yaml` (the only entry left) | the workload is NOT deployed. A down rule for it would be an always-firing critical alert - the absent arm fires precisely because the target never existed. The contract violation stays recorded instead. |
| D2 | the two inert copies of blocky's observability files (in `keda/` and `blocky-ui/`) were DELETED | they were byte-copies of blocky's: the same alert names (C4) and the same `VMServiceScrape` (`blocky-scrape` in ns `blocky`) that would fight blocky if ever wired. Neither component has a scrape lane; neither is deployed. |
| D3 | the heartbeat posts to the `athanor-system` topic, not to a dedicated `athanor-heartbeat` topic | a new ntfy topic needs an ACL entry in the SOPS-encrypted `ntfy-server-auth` Secret (`NTFY_AUTH_ACCESS`) - a secret edit this repository cannot make. The receiver and the route ARE dedicated. The upgrade is one ACL line plus one URL. |
| D4 | **T4.5 SKIPPED**: `vmalert-tool unittest` is not wired | the binary cannot be pinned hermetically here: no `vmalert-tool` entry in the mise registry, no aqua package for it, and the consolidated `victoria-metrics` release asset (the only one aqua ships) contains a single binary with no `unittest` subcommand. The alternative (promtool fixtures) would duplicate the rules in a second dialect and drift. |
| D5 | the `victoriametrics-ops` skill was written against the TARGET state, not a green plane | T7.1 asked for it to be written after the plane is green. The plane is not green (Blocker L), so the skill documents the contract the branch lands and the probes that prove it - and the live proof of the probes stays pending with everything else. |
| D6 | ADR-060 and ADR-063 were flipped `Proposed -> Accepted` | T6.3 asked for a full re-read and a confirmation that they describe what actually runs. Done: the kind lane is on every scrape object, the probe selector is the probe lane, the ghost keys have zero live hits, the verifier is a PR gate. The `Accepted` date line records the re-verification. |
| D7 | the namespace zone correction OPENS Cilium lanes that were silently closed | `victoriametrics`, `blackbox-exporter` and `node-exporter` carried `network-zone: infra` while their pods carried `observability`, so every rule that selects the plane by NAMESPACE zone matched nothing. ADR-094 moves them; the Grafana ingress and the linkding/headscale scrape lanes become effective. Grafana itself stays gated by ADR-062. |
| D8 | the plane's PriorityClass is `infra-operations` (750M), reversing T0.3's original `infra-foundation` (1e9) | Round 2 (R10). `infra-foundation` is described as "Absolute core cluster services (Cilium, CoreDNS)" and is what the operator itself uses; `infra-operations`' description already names VictoriaMetrics and is what every other observability satellite uses (node-exporter, blackbox-exporter, kube-state-metrics, hubble-ui) - a rule this branch wrote itself at `kube-state-metrics/base/helm-release.yaml:54-57`. Behaviourally it also keeps the plane BELOW Longhorn (`infra-storage`, 950M) so a metrics DB cannot preempt the storage data path. Nothing was gained by 1e9: the protection that matters is the memory request being above the working set (R9). |

### Progress

- [x] Step 0 re-verified
- [x] T0 — **CLOSED 2026-10-22 (session R5) with live proof** — was "static green verified; live proof
      PENDING (branch not on `main`)". PR #112 merged as `72bb0c1f`, Flux reconciled `main@sha1:8a3a268e`,
      and T0.1–T0.4 now carry measured output under Evidence (R5).
      **Review round 2 done (2026-10-21):** 0 CRITICAL, 0 MAJOR, 5 MINOR,
      4 SUGGESTION, all fixed in the round. The branch is synced with
      `forgejo/main` by merge, deliberately not by rebase, because the slice
      table and the commit table are keyed by SHA. Two syncs were needed
      because `main` moved mid-round: `400f284b` (48 commits, PRs #77/#78 and
      the payload-contract reland) and then `ddb1293b` (+7, PR #84), which
      merged clean with zero conflicts. `check-base-integrity.sh` passes
      against the second tip.
      `main` STILL carries both P0 defects at `ddb1293b` (vmsingle
      `memory: 128Mi`, vmalert `remoteWrite.url` ending in `/api/v1/write`),
      re-verified after each sync - Blocker L is unchanged. Sync is a moving
      target: the definitive one belongs at push time.
- [x] T1 — static green; live proof PENDING (see Blocker L)
- [x] T2 — static green; live proof PENDING (see Blocker L)
- [ ] T3 — static green (T3.1-T3.7); T3.8 behavioral diff PENDING (see Blocker L)
- [x] T4 — static green. T4.1 ADR-092 (already committed), T4.2 absence
      semantics + inventory coverage (43 findings -> 1 known), T4.3 the
      watchdog + the out-of-cluster witness, T4.4 explicit selection,
      T4.6 the alerts-pipeline guide. **T4.5 SKIPPED with reason** (see
      Deviations D4). Live proof PENDING (see Blocker L).
- [x] T5 — static green. T5.1 ADR-093 + the cardinality convention, T5.2
      the backup reads a config FILE, T5.3 the freshness rule, T5.4 the
      restore drill PROCEDURE (the RTO measurement is PENDING - see
      Blocker L), T5.5 the storage and cardinality rules. Live proof
      PENDING (see Blocker L).
- [x] T6 — static green. T6.1 ADR-094 + the zone correction, T6.2 ADR-091,
      T6.3 ADR-060/063 accepted + the ADR-062 gate sentence + the atomic
      INDEX update, T6.4 the guide rewritten against reality + the stale
      taxonomy line + two TILs, T6.5 `check-adr.sh` green.
- [x] T7 — static green. T7.1 the `victoriametrics-ops` skill, T7.2 the
      registry + the `workload-decision-review` inventory line, T7.3 the
      ADR-076 amendment (`mcp-victoriametrics` deferred, with the revisit
      trigger). **Written against the TARGET state, not a green plane** -
      the plane is not green yet (see Deviations D5).
- [x] T8 (conditional) — **TRIGGERED on 2026-10-21** and APPLIED. The
      original condition (the branch `feat/secrets-payload-contract` being
      an ancestor of `forgejo/main`) is still false, but the SUBSTANCE
      changed: `secrets/contract.yaml` now EXISTS on `forgejo/main` and the
      consumer Secret names are already renamed there
      (`victoriametrics-metrics` / `victoriametrics-backup`, OpenBao paths
      without the `secret/data/` prefix). The branch was still carrying the
      pre-contract shape, so the three VM files were moved to the contract
      shape in T5.2. Evidence in the T8 section below.
- [x] R1/R2 (round fix, 2026-10-22) — the loose `docs/conventions/llm-usage-tracking.md`
      edit committed as `daaaf33a` on `feat/victoriametrics` (bookkeeping per G-2:
      never cherry-picked into a slice; it travels with PR #83's rework, G-1=A).
      The slice table above is re-cut onto real commits (round-fix plan
      `odd/tasks/victoriametrics-round-fix.md`); slice branches are cut from the
      `forgejo/main` tip after the previous slice merged.
- [x] R3 — PR-1a built on `forgejo/main`: plane fix verified (priorityClassName:
  infra-operations, memory requests above working set, vmalert write path without
  `/api/v1/write`), all gates green (check-base-integrity, check-adr, check-scrape-labels,
  check-vmrules), and server-side dry-run proof available (SOPS-encrypted Secrets
  filtered as documented; all non-secret objects accepted by API server).
- [x] R4 — PR opened: #110 (fix(observability): restore the metrics plane with the reviewed sizing). Branch feat/observability-plane-restore pushed to forgejo. CI gates running.
- [x] R6 — remaining chain planned: detailed task blocks for PR-1b through PR-5 with gates, dependencies (S-2 edges), and cut rules documented in `odd/tasks/victoriametrics-round-fix.md`.


### Blocker L — post-reconcile live proofs require the branch on `main`

Recorded 2026-10-20 during T0. **Not a failed gate: an unexecutable one.**

Flux reconciles `main` only:

```
kubectl get gitrepository -A
  flux-system/flux-system   ssh://git@forgejo.athanor.local:2222/.../athanor.git
                           stored artifact for revision 'main@sha1:d96f66c9...'
kubectl get kustomization -A
  layer-01..layer-05   Applied revision: main@sha1:d96f66c9...
```

`forgejo/main` still carries BOTH defects this task fixes (verified by reading the
remote tree, not the branch): `metrics-db-vmsingle.yaml` has `limits.memory: 128Mi`,
and `alerts-engine-vmalert.yaml` has `remoteWrite.url: ...:8428/api/v1/write`. Live CRs
match. Therefore every live proof that depends on a reconcile (T0.2, T0.4, T2.x, T3.8,
T4.x, T5.x) is unexecutable until this branch lands on `main`.

Why no shortcut is taken:

- `kubectl apply` is OUT of scope by this document, and by the repo invariant
  "Tofu provisions, GitOps reconciles. Never manage the same resource from both" —
  an out-of-band apply is drift that Flux reverts on the next reconcile, and it would
  also make the live cluster disagree with `main`.
- `flux diff` (the repo's L6 tool) compares the **cluster** against the **Flux
  artifact of `main`**. It cannot see branch content.
- `scripts/validate-server-diff.sh` / `odd/tasks/server-diff-l6-pilot.md` establish
  that L6 is report-only and "NEVER pipes to apply".
- Repo precedent: `odd/tasks/fix-alerts-pipeline.md` closed its own T10 the same way —
  "All of it requires this branch on `main` and a live apply; push, PR and merge are
  your order to give."

**Strongest proof available pre-merge, used in place of the live proof:**
`kubectl apply --dry-run=server` of the rendered overlay — the API server accepts every
rendered object, which is the server-side half of L6 and catches admission failures.
Secrets are filtered out of the dry-run (the SOPS-encrypted `ntfy-webhook-auth` Secret
is not a valid API object and would otherwise dump ciphertext into the transcript).

**Decision needed from the user:** the merge order for this branch. Until then the live
proofs stay PENDING and are listed per task below.

### Blocker L — RESOLVED for T0 (2026-10-22, session R5)

PR #112 merged as `72bb0c1f`; Flux reconciled `main@sha1:8a3a268e` (which contains that merge).
The two P0 defects are gone from the live CRs and **T0.1–T0.4 are closed with live output** — see
Evidence (R5) below.

Still pending, and why: **T3.8** needs `tests/observability/expected-targets.yaml`, the T1.1 inventory,
which is added by `3dce4737` (**PR-1b**) and is not on `main` yet — the behavioral diff has no baseline to
compare against until PR-1b merges. T2.x, T4.x and T5.x remain pending with their own slices.

Observed while proving this, outside this document's scope: the layer cascade stalls at
`layer-03-controllers-extended` on `HelmRelease/blocky/blocky status: 'Failed'` — PR #113 changed the
blocky Deployment's immutable `spec.selector`, so the Helm upgrade is rejected. That is a #113 regression,
not this plane's: every VictoriaMetrics component reconciled and is healthy.

### Routing defect (2026-10-20)

Both subagent types failed at T0.1, exactly as this document predicted:

- `gentle-ai-explore` (task `mvh5cf43-1-3zjh`): "Subagent failed: assistant reported
  an error".
- `gentle-ai-worker` (task `mvh5csxz-2-6nqb`, availability probe): "Subagent failed:
  assistant reported an error".

Per the delegation precondition at the top of this document, the whole feature is
executed direct-inline and the writer trigger is discharged here rather than skipped
silently. Every file list this document names was read inline instead.

### Commits (no push, no attribution)

<!-- one work-unit commit per task; record sha + conventional message here as they land -->

| Task | Commit | Lines | Message |
|---|---|---|---|
| `34cdf9f5` | T3.6 | 306 | fix(observability): make the probes real - discoverable, resolvable, runnable |
| `b55c70db` | T3.5 | 231 | feat(observability): deploy kube-state-metrics, the object-state exporter |
| `7cd28e96` | T3.7 | 18 | fix(observability): fix the two endpoints that answered with an error |
| `f506965d` | T3.4 | 45 | fix(observability): wire the substrate scrapes the repo already had |
| `b0539f7e` | T3.3 | 41 | fix(observability): scrape the cilium agent as a pod, and open what it needs |
| `0e0b590b` | T3.2 | 71 | fix(observability): make the scrape selectors match the live Services |
| `25d91664` | T3.1 | 19 | fix(observability): bind the scrapes to the port names the charts publish |
| `9a52ae28` | T2.2 | 86 | fix(observability): one self-monitoring lane per component |
| `d0fca2f1` | T2.1 | 14 | fix(observability): stop VMSingle from scraping |
| `b0c949a0` | doc | 32 | docs(odd): record the T0-T1 commits and the real line counts |
| `9520cdb0` | T1.6 | 69 | ci(observability): gate the scrape and rule contracts on every PR |
| `4ca72192` | T1.5 | 500 | feat(observability): check the alerting contract, not just the YAML |
| `605572ff` | T1.4 | 694 | feat(observability): verify the inner binding of every scrape |
| `8b0a1282` | T1.3 fix | 2 | docs(conventions): fix the ADR-053 link filename |
| `b72f8827` | T1.3 | 73 | docs(conventions): register every verifier with its blind spot |
| `1e50bb7a` | T1.2 | 160 | docs(conventions): define the four-layer scrape contract |
| `3dce4737` | T1.1 | 557 | feat(observability): add the scrape-plane inventory SSOT and its parser |
| `8282dd8e` | T0 record | 70 | docs(odd): record T0 outcome, routing defect and the live-proof blocker |
| `2795c35a` | T0.3 | 44 | fix(observability): size and prioritize the whole VictoriaMetrics plane |
| `f56ca339` | T0.1 + T0.2 | 21 | fix(observability): restore the metrics DB and the vmalert write path |
| `6ec4577f` | ? | 388 | docs(odd): add the VictoriaMetrics foundation task plan |
| `badbe87d` | T4.1 | 130 | docs(adr): record the absence semantics and the dead-man switch |
| `f31dd04d` | T4.2 | 488 | fix(observability): make every down rule see an absent target |
| `7eb1f9df` | T4.3-T4.4 + T4.6 | 300 | feat(observability): the watchdog, and the witness that watches it |
| `4fa55cdc` | T5.1-T5.3 + T5.5 + T8 | 330 | fix(observability): back up the metrics plane, and prove it is fresh |
| `9c9aae4c` | T6.1-T6.5 | 480 | docs(adr): decide the collection model and the topology, and fix the zone |
| `7c223892` | T7.1-T7.3 | 165 | feat(skills): teach the agents how to read the metrics plane |
| `a31ba372` | sync | 0 (merge) | merge(main): sync forgejo/main 400f284b into the VictoriaMetrics chain |
| `ab063c36` | sync | 0 (merge) | merge(main): follow forgejo/main to ddb1293b (PR #84 landed mid-round) |
| `fd36761d` | review r2 | 94 | docs(odd): record the PR-1a review round 2 and correct the false claims (R5-R13) |
| `158e0541` | review r2 | 35 | fix(observability): put the TSDB's memory request above its working set (R5, R6, R9) |
| `0806589c` | review r2 | 53 | fix(observability): put the metrics plane on infra-operations, not infra-foundation |

Branch total so far: **add 2847 / del 3888 = 6735** lines changed over 11
commits. The proposal at the top of this document forecast ~2.9k authored
lines for the WHOLE feature; T0+T1 alone already account for 2578 of them.
The slice boundaries below are therefore re-cut, not the ones originally
proposed — confirmed with the user at T1 close.


### Evidence (R5 — 2026-10-22, post-merge live proofs)

Session R5, reviewer-role, read-only on the cluster. PR #112 merged as `72bb0c1f`; `forgejo/main` had
moved on to `8a3a268e` (PR #113) by the time Flux polled. Every number below is a pasted command result.

### R5.1 — reconciliation

```
kubectl get gitrepository -n flux-system flux-system -o jsonpath='{.status.artifact.revision}'
  main@sha1:8a3a268ed19514e900ba3a5dfc849a0a156d69af

git merge-base --is-ancestor 72bb0c1f forgejo/main   -> #112's merge IS an ancestor of main
kubectl get kustomization -n flux-system -o wide
  flux-system                   True   Applied revision: main@sha1:8a3a268e...
  layer-01-crds                 True   Applied revision: main@sha1:8a3a268e...
  layer-02-controllers-core     True   Applied revision: main@sha1:8a3a268e...
  layer-03-controllers-extended False  health check -> HelmRelease/blocky/blocky 'Failed'  (#113, not this plane)
  layer-04-configs              False  dependency 'flux-system/layer-03-controllers-extended' is not ready
  layer-05-apps                 False  dependency 'flux-system/layer-04-configs' is not ready
```

The observability manifests live in `layer-03-controllers-extended`; they DID apply (the CRs below
changed and the pods rolled) — the layer only reports `False` because its health check is gated on an
unrelated, broken app.

### R5.2 — plane health and priority

```
kubectl -n victoriametrics get pods
  vmagent-vmagent-0                              2/2   Running   0   5m14s   (was 176 restarts)
  vmalert-central-vmalert-7f97888b64-fjpc9       2/2   Running   0   5m35s   (was 6 restarts)
  vmalertmanager-vmalertmanager-0                2/2   Running   0   5m29s   (was 179 restarts)
  vmsingle-athanor-metrics-db-85d769d6b5-s8p25   2/2   Running   0   4m45s   (was 1/2 CrashLoopBackOff, 144 restarts)

pod spec, all four:
  vmsingle        priorityClassName=infra-operations  vmsingle={limits:{cpu:1,memory:2Gi}, requests:{cpu:500m,memory:1Gi}}
  vmagent         priorityClassName=infra-operations  vmagent={limits:{cpu:1,memory:1Gi}, requests:{cpu:300m,memory:384Mi}}
  vmalert         priorityClassName=infra-operations  vmalert={limits:{cpu:500m,memory:512Mi}, requests:{cpu:100m,memory:256Mi}}
  vmalertmanager  priorityClassName=infra-operations  alertmanager={limits:{cpu:500m,memory:512Mi}, requests:{cpu:100m,memory:128Mi}}
```

`requests.memory: 1Gi` / `limits.memory: 2Gi` (= 2048Mi) are on the VMSingle **pod**, which is the
acceptance proof T0.3's note demands (the CR is schemaless, so `explain` proves nothing).

### R5.3 — write path

```
kubectl -n victoriametrics get vmalert central-vmalert -o jsonpath='{.spec.remoteWrite.url}'
  http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428        (no /api/v1/write)

kubectl -n victoriametrics logs deploy/vmalert-central-vmalert --since=15m | grep -c 'unsupported path requested'
  0

kubectl -n victoriametrics logs deploy/vmalert-central-vmalert --since=3m | grep -ci 'error|connection refused'
  0
```

Before the reconcile, the same grep over the previous 30 min returned **20** hits, against a live CR whose
`remoteWrite.url` still ended in `/api/v1/write` — that is the differential that closes T0.2.

### R5.4 — target coverage: NOT EXECUTABLE

`git cat-file -e forgejo/main:tests/observability/expected-targets.yaml` fails: the inventory is added by
`3dce4737` (PR-1b) and is not on `main`. T3.8's diff has no baseline until PR-1b merges, so R5.4 is
**deferred to the PR-1b round**, not skipped.

### T0.4 — the four assertions

```
1. VMSingle Running          -> 2/2 Running, 0 restarts (see R5.2)
2. restart count stable      -> 0,0 on both containers
3. up{job=~"vmsingle.*"}     -> {"metric":{"job":"vmsingle-athanor-metrics-db",...},"value":[...,"1"]}
4. vm_persistentqueue_bytes_pending over 10 min:
     SAMPLE A (t0)      at 20:07:37Z  series=2 sum=0
     SAMPLE B (t+10m)   at 20:17:37Z  series=2 sum=0
```

### Evidence (2026-10-21 — session close, live plane still on `main`)

The live plane has NOT changed: it is still `main`'s tree, so the defects
this branch fixes are still visible live. What follows is the state as
measured, not a claim that the branch is deployed.

```
kubectl -n victoriametrics get pods
  victoriametrics-6d79d6b884-mcv27                1/1   Running   88 (39m ago)   51d
  vm-backup-athanor-29760840-dzr6s                0/1   CreateContainerConfigError  0  80d
  vmagent-vmagent-0                               2/2   Running   172 (39m ago)  54d
  vmalert-central-vmalert-67987c4bd-svx9z         2/2   Running   2 (39m ago)    18h
  vmalertmanager-vmalertmanager-0                 2/2   Running   175 (39m ago)  55d
  vmsingle-athanor-metrics-db-75c5574f54-2mm85    1/2   CrashLoopBackOff  67 (5m2s ago)  18h
```

The VMSingle is still in `CrashLoopBackOff` and the backup CronJob still
fails with `CreateContainerConfigError` - both are `main`'s tree, and both
are fixed in this branch (T0.3 sizing, T5.2 the config file). Neither can
be observed working until the branch lands on `main` (Blocker L).

The live scrape census (vmagent `/targets` on `main`) shows 8 jobs, of
which 3 are `down` (forgejo over HTTP, longhorn on `/v1/metrics`, and the
probe job). The branch adds the substrate, the probes and the KSM lane
(T3.1-T3.6) and repairs those two endpoints (T3.7).

Static gates, all run on this branch:

```
./scripts/check-adr.sh            PASS: all 6 checks hold over 90 ADR files
./scripts/check-vmrules.sh        PASS: 0 NEW, 0 stale, 1 known (headscale)
./scripts/check-scrape-labels.sh  PASS (14 UNKNOWN, not counted as OK)
kustomize build .../victoriametrics/production      OK (30 objects)
kustomize build .../blackbox-exporter/production    OK
kustomize build .../node-exporter/production        OK
./scripts/check-vm-heartbeat.sh    heartbeat: lost  (the rule does not exist yet - it lands with this branch)
```

`check-vm-heartbeat.sh` reporting `lost` is the CORRECT verdict today: the
watchdog rule is not deployed, so the plane is not asserting itself. When
the branch lands, the same command must report `fresh` - that is the
acceptance proof for T4.3.

Repo-wide gates that fail for reasons OUTSIDE this branch (pre-existing on
`main`, verified by reading the base tree): `validate-kustomize.sh` fails
on `keda/base` (references a `config.yaml` that does not exist),
`trust-manager` and `cert-manager` (a `kustomization.yaml` with a Flux
`spec:` field), `velero` (missing kustomization) and `infrastructure/`
(root `sources/`). `validate-kubeconform.sh` fails 18 overlays, all of them
for the same two reasons: the SOPS-encrypted Secret `ntfy-webhook-auth`
(`additional properties 'sops' not allowed` - kubeconform validates the
SOPS envelope, which is not a Kubernetes field) and Flux CRs (a ClusterRole
carrying a Flux `spec:`). The `ntfy-webhook-auth.yaml` file is byte-identical
on `main` and untouched by this branch (`git diff forgejo/main..HEAD --
.../base/security/` lists only `external-secret.yaml`), so the VictoriaMetrics
overlays fail for the pre-existing SOPS reason and for nothing this branch
introduced.

### Evidence (2026-10-20 audit — pre-execution snapshot)

- VMSingle `athanor-metrics-db`: CrashLoopBackOff, OOMKilled exit 137 at `limits.memory: 128Mi`,
  9 restarts, CR `STATUS=failed`. Node at 13.5/28 GB → not node pressure.
- `requestURI: /api/v1/write/api/v1/write; unsupported path requested` from the vmalert IP.
- vmagent: 912 remote-write errors; `vm_persistentqueue_bytes_pending` ≈ 5.6 MB and growing.
- Backup CronJob: `couldn't find key S3_ACCESS_KEY in Secret vm-auth-credentials`.
- `/targets`: 24 jobs, 15 at `0/0`, 2 failing (forgejo HTTPS, longhorn `/v1/metrics`).
- Probes: 15 objects, 5 labeled `athanor.io/probe: blackbox`, 2 resolve.
- No kube-state-metrics; no restart/crashloop/OOM rules; 40/42 rules use bare `up == 0`.
- kubelet (4) and control-plane scrapes exist in the repo but are not wired into
  `observability/kustomization.yaml`.
- Six self-monitoring scrape objects for four components.
- Live resources: vmsingle 250m/64Mi → 128Mi; vmagent 200m/256Mi → 1/512Mi; vmalert CR
  declares **no `resources`** (the pod runs the operator's defaults, 50m/200Mi →
  200m/500Mi at QoS `Burstable` - see R6); no `priorityClassName` on any VM component.
  vmsingle PVC 20Gi (sufficient).
- `reloader-scrape` endpoint `http-metrics` vs Service port `http` (verified); `cilium-agent`
  has no Service, DaemonSet is hostNetwork with container port `prometheus` 9962 (verified).
- ADR numbering: 087/088/089/090 taken by in-flight branches → next free is **091**.
- `secrets/contract.yaml` is NOT on this base; `feat/secrets-payload-contract` is unmerged and
  touches the same three VM files → see T8 and Step 0.2.
