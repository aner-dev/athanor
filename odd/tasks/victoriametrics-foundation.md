# ODD: VictoriaMetrics foundation — collection, discovery, alerting, data lifecycle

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

**Delivery strategy:** `feature-branch-chain` (forecast ~2.9k authored lines, above the ~400
advisory). Proposed slices, confirm at T1 close:
`PR-1` T0–T1 · `PR-2` T2–T3 · `PR-3` T4 · `PR-4` T5–T6 · `PR-5` T7.
Record slice boundaries and commit ids here. **No push.** The user pushes and opens Forgejo PRs.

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

## Decisions (CLOSED — the executor implements, does not reopen)

| ID | Decision | Anchor |
|---|---|---|
| B1 | `vmagent` is the only collector. VMSingle stops scraping. | `metrics-db-vmsingle.yaml`, live `-promscrape.config` arg |
| B2 | One self-monitoring lane: service lane only; operator self-service scrapes disabled. | 6 scrape objects for 4 components |
| B3 | Four-layer scrape contract: workload → Service → selector → **port name**. Chart-owned port names win; never rename a chart port. | today's reloader/cilium misses |
| B4 | Mandatory inventory `tests/observability/expected-targets.yaml`; absent job = FAIL. KSM is mandatory and in scope. | 15/24 jobs at `0/0` |
| B5 | Absence semantics `up{job=X} == 0 or absent(up{job=X})` + always-firing watchdog + out-of-cluster heartbeat check. | 10 days of silence |
| B6 | Label-scoped selection, `selectAllByDefault: false` for VMAlert rules and Alertmanager configs. | ambiguous selector semantics |
| B7 | Sizing/priority/cardinality budget (table in T0.3, T5.1). | vmalert BestEffort, no priority anywhere |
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

## Step 0 — re-verify (do NOT skip)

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

## T0 — Stabilize the plane (P0)

- [ ] **T0.1** Cherry-pick the existing P0 fix `6d2cca42`
  (`fix(observability): restore the metrics DB and the vmalert write path`, 2 files: vmsingle
  sizing + vmalert base URL). Verify the diff touches only those 2 files.
  **Checks:** `git show --stat HEAD`; `kustomize build` on the victoriametrics overlay.
  **Done:** commit present; no other file changed. Re-test subagents here and record the result.

- [ ] **T0.2** Fix the vmalert write path — confirm `remoteWrite.url` is the base URL without
  `/api/v1/write` (the operator appends it). Evidence for the defect: live log
  `requestURI: /api/v1/write/api/v1/write; unsupported path requested`.
  **Done:** live vmalert logs show no 4xx on write for 10 min after reconcile.

- [ ] **T0.3** Right-size and prioritize the plane (B7):
  `vmsingle` req 500m/512Mi lim 1000m/2Gi (T0.1 already sets it — verify);
  `vmagent` req 300m/384Mi lim 1000m/1Gi;
  `vmalert` req 100m/128Mi lim 500m/512Mi (today it has NO resources — BestEffort);
  `vmalertmanager` — inspect live, then set requests/limits.
  `priorityClassName: infra-foundation` on all four.
  **Checks:** kustomize + kubeconform; live pods show `Burstable`/`Guaranteed` and the priority.
  **Done:** no BestEffort pod left in the plane; VMSingle not OOMKilled for 30 min.

- [ ] **T0.4** Live assertion gate for T0: VMSingle `Running`, restart count stable, `up{job=~"vmsingle.*"} == 1`,
  `vm_persistentqueue_bytes_pending` not growing over 10 min.
  **Done:** paste the four command outputs under Evidence.

---

## T1 — Contract SSOT + verifiers (foundational; do this before fixing jobs)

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

## T2 — Single writer, single lane (B1, B2)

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

## T3 — Discovery repair (B3, B4)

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

## T4 — Alerting semantics (B5, B6)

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

## T5 — Data lifecycle (B7, B8)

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

## T6 — Topology and ADR governance (B10, B11)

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

## T7 — Agent integration (approved as its own block)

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

## T8 — Conditional follow-up (only if the secrets branch merged)

If `feat/secrets-payload-contract` is on `forgejo/main`:
1. Rename consumer refs to `victoriametrics-metrics` / `victoriametrics-backup`.
2. Drop the `secret/data/` prefix from `remoteRef.key`.
3. Keep the T5.2 backup shape (`-s3.configFile`), now sourced from
   `victoriametrics-backup` / `RUSTFS_S3_CONFIG`.
4. Note (out of scope, report to the secrets owner): the payload-contract gate validates
   producers, not consumer `secretKeyRef` keys — the exact mode that broke this backup.

---

## Acceptance criteria (feature-level)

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

## Out of scope / known issues (do not fix here)

- Grafana, dashboards, VMUser wiring (B9).
- Loki/traces.
- `forgejo-scrape` missing `forgejo-metrics-token` (separate ESO ceremony) — fix only if T3.7
  proves it is the same defect; otherwise report.
- `local-path-provisioner` object metrics (KSM covers what it can).
- Gateway routes without ReferenceGrant.
- Secrets-payload-contract consumer validation (report, do not implement).

## Progress

- [x] Step 0 re-verified
- [ ] T0 — static green, live proof PENDING (branch not on `main`; see Blocker L)
- [ ] T1
- [ ] T2
- [ ] T3
- [ ] T4
- [ ] T5
- [ ] T6
- [ ] T7
- [x] T8 (conditional) — NOT TRIGGERED: `feat/secrets-payload-contract` is not an
      ancestor of `forgejo/main` (`git merge-base --is-ancestor` → false); `secrets/`
      does not exist on `forgejo/main`.

## Blocker L — post-reconcile live proofs require the branch on `main`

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

## Routing defect (2026-10-20)

Both subagent types failed at T0.1, exactly as this document predicted:

- `gentle-ai-explore` (task `mvh5cf43-1-3zjh`): "Subagent failed: assistant reported
  an error".
- `gentle-ai-worker` (task `mvh5csxz-2-6nqb`, availability probe): "Subagent failed:
  assistant reported an error".

Per the delegation precondition at the top of this document, the whole feature is
executed direct-inline and the writer trigger is discharged here rather than skipped
silently. Every file list this document names was read inline instead.

## Commits (no push, no attribution)

<!-- one work-unit commit per task; record sha + conventional message here as they land -->

| Task | Commit | Message |
|---|---|---|
| T0.1 + T0.2 | `f56ca339` | `fix(observability): restore the metrics DB and the vmalert write path` (cherry-pick of `6d2cca42`, 2 files, clean) |
| T0.3 | `2795c35a` | `fix(observability): size and prioritize the whole VictoriaMetrics plane` (4 files) |


## Evidence (2026-10-20 audit — pre-execution snapshot)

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
- Live resources: vmsingle 250m/64Mi → 128Mi; vmagent 200m/256Mi → 1/512Mi; vmalert **no
  resources**; no `priorityClassName` on any VM component. vmsingle PVC 20Gi (sufficient).
- `reloader-scrape` endpoint `http-metrics` vs Service port `http` (verified); `cilium-agent`
  has no Service, DaemonSet is hostNetwork with container port `prometheus` 9962 (verified).
- ADR numbering: 087/088/089/090 taken by in-flight branches → next free is **091**.
- `secrets/contract.yaml` is NOT on this base; `feat/secrets-payload-contract` is unmerged and
  touches the same three VM files → see T8 and Step 0.2.
