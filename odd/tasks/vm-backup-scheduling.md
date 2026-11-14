# VictoriaMetrics backup: restore the schedule, then make the alert incapable of lying

The `vm-backup-athanor` CronJob has not scheduled a single Job since `2026-08-02T06:00:00Z` — 104 days of
metrics TSDB with no snapshot in RustFS — while `MetricsBackupStale` has been `critical` and red the entire
time, which is why nobody saw it. The credential defect that was fixed in October is a *different* defect
from the one still open.

Feature branch: `fix/vm-backup-scheduling` · base `forgejo/main@46ae1a4a` · delivery `single-pr`.

## Specs

- **S1 — one Job actually runs, from the schedule, not from a manual trigger.**
  The next `0 3 * * *` occurrence creates a Job that reaches `Complete`, observed as
  `kubectl -n victoriametrics get cronjob vm-backup-athanor -o jsonpath='{.status.lastScheduleTime}'`
  moving past `2026-08-02T06:00:00Z` and `.status.lastSuccessfulTime` becoming non-empty. A Job created by
  hand (`--from=cronjob/`) proves the container works and proves nothing about the schedule; it is a
  diagnostic, never the acceptance evidence.

- **S2 — the artifact exists in the bucket, and is fresh.** A snapshot prefix exists under
  `s3://athanor-backups/victoriametrics/` with a timestamp inside the current day, verified by listing the
  bucket (name and size only — never credentials). The `-snapshot.deleteURL` step also has to have run, so
  the local snapshot directory does not accumulate.

- **S3 — the alert distinguishes three states instead of collapsing them.** `MetricsBackupStale` must be
  able to say (a) *never succeeded since the CronJob's creation*, (b) *succeeded and is fresh*, (c)
  *was fresh and has now gone stale*. Today's expression collapses (a) into an `absent()` arm that fires
  forever, so a 104-day total outage is indistinguishable from a 26-hour hiccup, and the signal is trained
  into noise. The 25-hour window and the `for: 15m` tolerance are preserved: one missed daily run is not an
  alert.

- **S4 — the credential boundary is unchanged.** The S3 keys keep arriving as the mounted file read by
  `-s3.configFile=/etc/vmbackup/s3/config.yaml` from Secret `victoriametrics-backup` key `RUSTFS_S3_CONFIG`
  (`defaultMode: 0400`), per `secrets/contract.yaml` and ADR-088. No key reaches an env var, the command
  line, git, a log line, or this document. `VM_SNAPSHOT_AUTH_KEY` keeps coming from
  `victoriametrics-metrics`.

- **S5 — "backup exists" is upgraded to "backup restores", or explicitly scoped out.** Either a restore of
  the snapshot into a scratch directory is demonstrated (exit 0, expected series count/partition prefix
  present), or the document records why a drill is out of scope for this slice and names the follow-up. An
  unverified backup is a hope with a `Complete` status.

- **S6 — the documentation stops asserting a fixed state that is not true.** The manifest header says
  *"The metrics TSDB had NO backup for 80 days"* in the past tense and presents the credential fix as the
  resolution, while `lastScheduleTime` is still `2026-08-02T06:00:00Z`. The header, the guide and the
  conventions must describe the two distinct defects (credential shape vs. scheduling) and what the current
  alert can and cannot tell you.

## Tasks

| ID | Task | Specs | Route | Commit |
|----|------|-------|-------|--------|
| T1 | Diagnose why the controller skips the object: **blocked on the k3s host journal** (`journalctl -u k3s`, authorization needed) after the cluster-side measurements (L8–L11) came back clean-but-inconclusive; also decide whether `payload-audit` and the two `lidarr-*` CronJobs share the cause. | S1 | delegated — `gentle-ai-verify` + one authorized host read | pending |
| T2 | Fix the scheduling cause T1 establishes (a single field if that is what it is; nothing speculative). | S1 | inline if one field, else delegated writer | pending |
| T3 | Prove it by effect: one scheduled run reaching `Complete`, `.status.lastSuccessfulTime` set, snapshot present in RustFS, local snapshot cleaned. | S1, S2 | delegated — `gentle-ai-verify` | pending |
| T4 | Rework `MetricsBackupStale` so the three states of S3 are separately observable, keeping the 25h window and `for: 15m`; show the expression's behaviour on an absent series, a fresh series and an old series before shipping it. | S3 | inline + independent verifier — **Risk item 6**: no test in this repo catches a wrong alert expression | c57a287b |
| T5 | Restore drill, or a scoped-out record naming the follow-up. | S5 | delegated — `gentle-ai-verify` | pending |
| T6 | Fix the manifest header, the backup guide and the conventions; add a TIL if T1's cause was non-obvious (a CronJob that silently stops scheduling is exactly the class worth writing down). | S6 | inline | pending |

TDD: not enabled by project configuration — no project/session switch is set, and presence of `scripts/check-*`
is not a switch. Checks are the repo's ordinary ones: L1–L4 pre-reconcile, `kubeconform` on changed manifests,
`scripts/check-base-integrity.sh --base forgejo/main --all`, and proof-by-effect for every claim about the live
cluster. Forecast: ~150 authored changed lines (one CronJob field, one rule, docs, one TIL) → `single-pr`.

## Log

- **L1** (human, verbatim): *"no, es normal, hay otro worktree fixeando eso de cilium. Asi que, fuera de eso,
  que es de otro worktree, algo mas aca? o ciero esta session y te toca limpiar?"*
- **L2** (human, verbatim): *"si, abrí ese ODD ahora."*
- **L3** (evidence, 2026-11-14): live `kubectl -n victoriametrics get cronjob vm-backup-athanor -o jsonpath='{.status}'`
  → `lastScheduleTime=2026-08-02T06:00:00Z`, no `lastSuccessfulTime`, `suspend=false`; Job list for the CronJob
  is empty although `successfulJobsHistoryLimit: 3` and `failedJobsHistoryLimit: 3` would retain up to six.
- **L4** (evidence): the manifest's own header already records the *first* defect —
  `CreateContainerConfigError: couldn't find key S3_ACCESS_KEY in Secret vm-auth-credentials` — and states
  *"The metrics TSDB had NO backup for 80 days."* 80 days before the fix lands ≈ 2026-10-21, i.e. the credential
  fix was written while `lastScheduleTime` was already frozen. Two defects, one of them never diagnosed.
- **L5** (evidence): the alert is not blind, it is saturated. `kube_cronjob_status_last_successful_time` is
  emitted only after a first success, so with zero Jobs the `absent()` arm fires permanently; a permanent
  `critical` is indistinguishable from noise, and that is why 104 days went by.
- **L6** (evidence): schedule mismatch to explain in T1 — manifest `0 3 * * *`, `lastScheduleTime` `06:00:00Z`.
  Also confirm the `:8429` port in `-snapshot.createURL` against the live VMSingle service before blaming the
  schedule alone: a wrong snapshot port would make every future run fail at step 1.
- **L7** (evidence): VMSingle's PVC is `local-path`, not `longhorn-strict-local` — the "slow Longhorn disk"
  framing from the earlier triage note is wrong for this workload and must not be inherited by the fix.
- **L8** (T1, refutes L6's schedule-mismatch clue): the node's local time is UTC-3, so `0 3 * * *` *is*
  `06:00:00Z`. Every sibling `0 3 * * *` CronJob in the cluster reports `lastScheduleTime=06:00:00Z`
  (`authelia-daily-snapshot`, `forgejo-daily-snapshot`, `grafana-daily-snapshot`, `victorialogs-daily-snapshot`, …)
  and the `0 4 * * 0` weeklies report `07:00:00Z`. No schedule change happened; the single 08-02 run was an
  ordinary `03:00` local run. **Dropped as a lead.**
- **L9** (T1, live object): `creationTimestamp=2026-08-01T17:24:13Z`, `generation=6`, `suspend=false`,
  `timeZone` empty, `startingDeadlineSeconds=3600`, `concurrencyPolicy=Replace`,
  `successfulJobsHistoryLimit=3`, `failedJobsHistoryLimit=3`, no `ttlSecondsAfterFinished`,
  `status.observedGeneration` **absent**, `status.active` empty, and **zero Jobs owned by it in the whole
  namespace** — the only Jobs present are the canary's. Events selected by `involvedObject.name=vm-backup-athanor`:
  none. So the retained history cannot explain the gap; nothing was ever created that could have been pruned.
- **L10** (T1, scope of the blast): the object is Flux-managed
  (`kustomize.toolkit.fluxcd.io/name=layer-03-controllers-extended`), and the CronJob controller demonstrably
  works — `fqdn-egress-canary` and `renovate` create Jobs on schedule in the same cluster. The failure is
  object-specific, but **not unique**: `external-secrets/payload-audit`, `longhorn-system/lidarr-daily-snapshot`
  and `longhorn-system/lidarr-weekly-backup` also have no `lastScheduleTime` at all. T1 must say whether one
  cause explains all four or whether `vm-backup-athanor` needs its own fix.
- **L11** (T1, what remains unmeasured): why the controller skips the object. `k3s` runs kube-controller-manager
  inside the server process, so the relevant log lines (`Not starting job because prior execution is still
  running`, `Cannot determine if job needs to be started`, invalid-schedule errors) live in `journalctl -u k3s`
  on the host — a host-layer step that needs explicit authorization and is **not** reachable from the cluster.
  Until it is read, the cause stays a hypothesis, and T2 must not be written against a hypothesis.
- **L12** (human correction, verbatim): *"no uso systemd, estamos en openrc."* → L11's evidence path is wrong: under OpenRC the k3s server does not log to `journalctl -u k3s`. The exact logfile must be named before the read (candidates: `/var/log/k3s.log`, `/var/log/messages`, or the console output of `rc-service k3s status`). Privileged service commands stay human-executed.
- **L13** (T1, host log, decisive): `rg -i 'vm-backup|not starting job|cannot determine if job' /var/log/k3s.log | tail -40` (human-run) returns **kubelet** retries only, `E1108 15:39:53`→`15:44:05`, for pod `vm-backup-athanor-29760840-dzr6s`. Two facts:\n  (a) the Job name suffix `29760840` is the cron minute timestamp `1785650400` = **2026-08-02T06:00:00Z**, so the CronJob **did** create its Job on schedule and the frozen `lastScheduleTime` is the *last successful scheduling action*, not a controller that never saw the object;\n  (b) the production error is `CreateContainerConfigError: secret "vm-auth-credentials" not found` — **the whole Secret was absent**, not a missing `S3_ACCESS_KEY` key. The manifest header (and therefore L4) misstates the real production failure; S6/T6 must correct it with this string.
- **L14** (T1): that pod was retried for ~3 months (Job created 2026-08-02, kubelet still retrying on 2026-11-08 15:44Z). While a prior Job is active, `Forbid` neither creates a new Job nor advances `lastScheduleTime` — consistent with the header's "Forbid blocked the CronJob for 82 days". The Job no longer exists (`status.active` empty, no owned Jobs), so it was removed at/after 2026-11-08T15:44Z. **Still unexplained: why no Job has been created since that removal** — the next `06:00:00Z` tick (2026-11-09) should have fired.
- **L15** (T1, credential layer verified): `kubectl -n victoriametrics get secret vm-auth-credentials` → `NotFound` (it never existed / was never restored), while `victoriametrics-metrics` carries exactly `BLACKBOX_AUTH_TOKEN VMAGENT_RELOAD_AUTH_KEY VM_SNAPSHOT_AUTH_KEY` and `victoriametrics-backup` carries exactly `RUSTFS_S3_CONFIG`. The two Secrets the current manifest references are wired; key **names** only were read, never values.
- **L16** (T1, evidence gap): Kubernetes Events expire (~1h), so "no events on the CronJob" is uninformative about a 104-day gap — do not read that absence as evidence. The remaining discriminator is controller-side: whether `/var/log/k3s.log` still reaches back to 2026-08-02 (rotation) and whether the cronjob controller logged `Too many missed start time`, `FailedCreate` or `Not starting job` for this object after 2026-11-08.
- **L17** (constraint): **no live-cluster mutation from this lane until the Cilium lane closes** — the cluster is post-merge single-writer and another worktree is actively changing the datapath. A manual `--from=cronjob` run would be the next diagnostic (it both proves the container and yields the first snapshot) and it waits for that writer to finish.
- **L18** (T1, log scope measured — the human authorized running host reads directly): rotation keeps five files, `/var/log/k3s.log` (2026-11-08 → 11-14) plus `.1`–`.4` back to 2026-10-11 only, so August is **unrecoverable from logs**. Mentions of `vm-backup-athanor` per file: `k3s.log` 3620 (all `E1108`), `.1` 43148, `.2` 42848 (last `E1101 09:46`), `.3` 40984 (last `E1025 08:25`), `.4` 38572 (last `E1018 09:06`). Every single one is a **kubelet** retry of the same pod; not one is a controller complaint. `rg -i 'too many missed|cannot determine if job|not starting job|FailedCreate'` filtered to `victoriametric`: **zero matches, ever**.
- **L19** (T1, decisive): `managedFields` on the CronJob has exactly two entries — `kustomize-controller op=Apply at=2026-10-29T18:06:19Z` (the credential fix) and `k3s op=Update at=2026-08-02T11:22:51Z`. **The cronjob controller has not written this object since 2026-08-02T11:22:51Z — not even after Flux updated it on 2026-10-29.** A real spec update did reach the apiserver and still produced no scheduling, which kills the "it just needs a touch/resync" theory: the object is not being processed by the scheduling loop at all.
- **L20** (T1, conclusion + the fix it implies): the frozen `lastScheduleTime`, the empty `active`/`lastSuccessfulTime`, the empty Job list and L19 all agree on one reading — the object is **inert to the cronjob controller**, while the controller itself is healthy (`fqdn-egress-canary`, `renovate` schedule normally) and the workload itself is now correctly wired (L15). Because a plain update does not revive it, the candidate fix for T2 is **delete-and-let-Flux-recreate** (the object holds no state: history empty, no active Job), which gives the controller a fresh informer entry; it must then be verified by effect at the next `06:00:00Z`, not by readiness. `startingDeadlineSeconds: 3600` rules out the `>100 missed schedules` guard (that guard is bypassed when the field is set), so the guard is not the cause.
- **L21** (T1, closed state): the pod retries stop dead at `2026-11-08T15:44:05Z` with nothing after it in any file — the stuck Job was deleted at that moment, and 104 days later nothing has replaced it. Kubernetes Events expire (~1h) and audit logging is off, so **who** deleted it is unrecoverable; the remaining question is not "why did it break" but "why does a healthy controller never pick this object up again", which T2 answers by effect.
- **L22** (T4, delivered, commit `c57a287b`): the lifecycle group now carries three alerts instead of one — `MetricsBackupNeverSucceeded` (`time() - kube_cronjob_created > 90000` **unless** a `last_successful_time` series exists, so a freshly created schedule is not paged), `MetricsBackupStale` (no `absent()` arm at all — absence belongs to the first rule), and `MetricsBackupCronJobMissing` (`absent(kube_cronjob_created)`), because otherwise deleting the object would mute every backup alert. 25h window and `for: 15m` preserved. Live check before writing: `kube_cronjob_created` **is** exported by kube-state-metrics with `cronjob`/`namespace` labels, and `kube_cronjob_status_last_successful_time{cronjob="vm-backup-athanor"}` returns **0 series** — the `absent()` arm was the thing firing.
- **L23** (T4, the repo now has alert-rule tests): `tests/observability/run-rule-tests.sh` extracts `.spec.groups` from the VMRule with `yq` and runs `vmalert-tool unittest` in `podman`, so no binary is installed. Five cases pin the three states plus the grace window and the missing-object case. **RED observed first** against the old rule (the harness printed the old `MetricsBackupStale` firing in the missing-CronJob case and `MetricsBackupNeverSucceeded` absent), then **GREEN** after the rewrite, `EXIT=0`.\n  Two harness facts learned the hard way, both recorded in the test file: vmalert-tool prefixes the rule group's own labels, so `alertgroup` arrives as `exported_alertgroup`; and `time()` is the **real wall clock** (`eval_time` only positions the input series), so "recent" is expressed as a far-future timestamp instead of a calendar date. Also: `yq ".spec.groups"` emits a bare sequence the tool rejects — it needs `{"groups": ...}`.
- **L24** (delivery, cut here): this slice closes T4 and ships as **PR #512**. It is deliberately narrow — the alert is what turns a silent outage into something visible, and it is provable offline. **Deferred to a second slice**: T1's operational step (delete the CronJob so Flux recreates it; needs the live writer free), T2/T3 (prove a scheduled run by effect at the next `06:00:00Z`), T5 (restore drill, which needs a first snapshot), and T6. T6 now has its exact strings: the manifest header claims a missing `S3_ACCESS_KEY` key while production said `secret "vm-auth-credentials" not found`, `docs/adr/093-metrics-data-lifecycle.md:61` still describes the old single-rule shape (an accepted ADR is amended deliberately, never silently), and the TIL for "a CronJob can be inert to a healthy controller".
- **L25** (evidence at the cut): `scripts/validate-kustomize.sh` PASS 219 / FAIL 0; `scripts/validate-kubeconform.sh` 1928 valid / 0 invalid / 207 skipped; `scripts/check-adr.sh` n/a (no `docs/adr/**` change); `tests/observability/run-rule-tests.sh` RED before the rule change and GREEN after, `EXIT=0`.
