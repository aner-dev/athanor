---
name: forgejo-ci-self-healing
description: >
  Trigger: CI red, forgejo actions failure, flaky gate, rerun failed jobs.
  Controlled detect → read logs → diagnose → fix → re-trigger loop for Forgejo
  CI on the homelab repo (MAX_FIX_ATTEMPTS=2, flake vs real bug, STOP + ntfy
  athanor-ci alert + blocked report on 2nd identical failure). Primary tool
  fj-ex 0.1.12 (cookie auth, human-gated login); gt list-only fallback.
license: Apache-2.0
---

# Forgejo CI Self-Healing Loop

Scope: homelab repo only (S8). No secret values anywhere (names only).
`forgejo` remote is canonical. No push/PR/merge without an explicit order.

## The loop (S1)

Detect → read logs → diagnose → fix → re-trigger. Budget:
**`MAX_FIX_ATTEMPTS=2`**. After the 2nd identical failure: **STOP** — no 3rd
attempt ever — alert ntfy topic **`athanor-ci`** (never `athanor-critical`,
S3) and report blocked to the human with the run URL, the failing job/step,
and the log excerpt.

Per attempt:

1. **Detect.** `mise run ci:watch -- --latest` (or
   `./scripts/ci-watch.sh --repo <owner/repo> --latest`). Read-only.
2. **Read logs.** `mise run ci:logs -- --latest --job-index 0`
   (`fj-ex actions logs job --repo <owner/repo> --latest --job-index 0`).
3. **Diagnose: runner resources BEFORE assuming a bug (S5).** The runner's
   cAdvisor/kubelet metrics are already scraped — check runner CPU/memory
   pressure and eviction/OOM signals first. A red CI on a starved runner is
   an infra finding, not a code bug: fix capacity, then re-run.
   - **1s-death shortcut (measured 2026-11-27, runs 1700-1704).** If ALL
     jobs of a run die in ~1-2s without executing any step (`Failing after
     1s` on every row), skip code diagnosis entirely: no test ran, so no
     test can be red. Go straight to the runner-daemon ladder (S5b). Do NOT
     burn re-run attempts against the same daemon — prove daemon health
     first (one passing probe), then re-run.
4. **Classify: flake vs real bug.**
   - **Flake** (transient network, mirror timeout, runner hiccup, no code
     signal): re-run with NO code change and NO alert:
     `./scripts/ci-rerun-failed.sh --latest --attempt <1|2> --live`.
   - **Real bug** (failing test, lint, build, schema gate): apply the minimal
     fix, then re-run as the same attempt.
5. **Re-trigger.** Failed jobs only:
   `fj-ex actions rerun --repo <owner/repo> --latest --failed-only`.
   Never re-run the whole pipeline when `--failed-only` suffices.
   Ordering: re-run only AFTER the fix is live (config applied + runner
   pod restarted) or daemon health is proven by probe. Re-running against
   an unproven daemon burns attempts with zero information — run 1702
   spent both attempts this way (STOP with nothing learned).
6. **Budget check.** Identical failure twice → STOP + alert + blocked report.

## Tool priority (S2, measured T1/L6)

Primary: **`fj-ex` 0.1.12** (`cargo install --locked forgejo-cli-ex
--version 0.1.12`, binary `fj-ex`, pinned in `mise.toml`):

- `fj-ex actions runs --repo <owner/repo> --latest`
- `fj-ex actions logs job --repo <owner/repo> --latest --job-index 0`
- `fj-ex actions rerun --repo <owner/repo> --latest --failed-only`

Auth is cookie-based against the `:9443` bypass lane
(`https://forgejo.athanor.local:9443`). First step is **human-gated**:
`fj-ex auth login` — the agent never handles those credentials (S8).
Without login `fj-ex` fails clean (`No stored UI creds… Run fj-ex auth
login first`); treat that as auth-missing (exit 2), not as CI-red.

Fallback: **`gt` via `scripts/gt-forgejo.sh`, read-only.** On gt 1.2.0+
`gt run list` DOES list runs (it warns on stderr and exits 0 — see the
re-probe below), and `gt pr checks <n>` lists head-commit checks (the hole
`tea` left). Never assume `gt` can fetch job logs or rerun: `gt run view`,
`gt run logs` and `gt workflow list` still fail.

**History — why the old error lied (measured 2026-11-13, gt 0.2.0, Forgejo
15).** The message said `repository <o>/<r> not found`; the repository
existed. `gt run list --debug` showed it calling
`GET /api/v1/repos/{o}/{r}/actions/workflows`, which this Forgejo does not
implement (a bare `404 page not found`, not an API error), and gt 0.2.0 mapped
**any** 404 to `repository <o>/<r> not found`. It was never a token scope
either: the same run answered `200` on `/actions/runs` and
`.../runs/{id}/jobs` with the standard `forgejo_admin` credential, and
`repo view` reports `actions_enabled: true`.

**Re-probed 2026-11-13 on gt 1.2.0 (Forgejo 17.0.1+gitea-1.22.0) — the
listing half is fixed, the log half is not.** `gt run list -R <o>/<r> -L 2`
exits **0**, prints the run table on stdout, and warns on **stderr**:
`! workflow listing is unsupported: the server does not provide
GET /repos/{owner}/{repo}/actions/workflows`. `gt workflow list` now fails
with that same explicit message (exit 1 — no phantom repo error).
`gt run view <id>` and `gt run logs <id>` still exit 1, now as
`Gitea returned an invalid JSON response`: a different and equally
non-actionable failure, so job logs still come from `fj-ex`.

**Working read paths (verified, no `fj-ex` needed):**

- `gt run list -R <o>/<r> -L <n>` — run table on stdout, the workflow-listing
  warning on stderr, exit 0 (gt 1.2.0). Prefer the `gt api` form below when
  that stderr warning would be parsed as data.
- `mise run ci:watch -- --latest` — repo-native; polls `/actions/runs` via
  `gt api` and prints `<run> <status> <pr>`.
- `gt api "repos/<o>/<r>/actions/runs?limit=100"` — run list, and each entry
  carries `id`, `index_in_repo`, `status`, `commit_sha`.
- `gt api "repos/<o>/<r>/actions/runs/<id>/jobs"` — **job list with per-job
  `name` + `status`**, returned as a bare array (no `.jobs` wrapper). This is
  what corrects the older note that the jobs route 404s: it does not; only
  `/actions/workflows` does. Per-job durations are not in this payload — use
  `html_url` or `ci:watch`'s `fj-ex` job probe for timings.

**Fix path closed on 2026-11-13.** `gt` is pinned at **1.2.0** in `mise.toml`
(bumped from 0.2.0 in the `chore/gt-1-0-0-bump` lane with `mise.lock`
refreshed), which is the client change that stops the abort — the listing
result above is the measurement on the pinned binary. The 1.x contract also
changed for consumers: `GITEA_TOKEN` now requires `GITEA_CLI_HOST` (or
`GITEA_INSTANCE_URL`), which `scripts/gt-harness.sh` already exports; a raw
`gt` invocation without that env fail-fasts instead of resolving an instance
(`Error: GITEA_TOKEN requires GITEA_CLI_HOST or GITEA_INSTANCE_URL naming its
instance`, exit 2 — measured 2026-11-13 on gt 1.2.0).

## Capacity: a queue is not a defect (measured 2026-11-13)

`pr-gate.yaml` fans out **13-14 jobs per PR** against **one serial runner**.
Five PRs in fifteen minutes is ~65 queued jobs, over 40 minutes of wall time per
PR. A push does not jump the queue, it lengthens it for everyone.

So: `pending` with **zero red jobs** and `mergeable: yes` is normally **queue
position, not failure**. Read the per-job result lines (`.../jobs/<n>` and the
`N × Successful in Xs` durations), never a glyph tally, and never conclude red
from a run-level status that lags its jobs.

## k3d gate row (S4 — cites k3d track S4, commit `835de85d`)

| Rule | Meaning for this loop |
|------|------------------------|
| Never spin k3d from the loop | k3d is a **human-gated escalation per run**; the loop proposes it and stops |
| kubeconfig-guard on any cluster-touching step | Abort without a dedicated kubeconfig; **never prod-default** |
| "Validate in k3d" conditional | Only when k3d **T3.4 is green** |
| Hook point | The **T3.5 slice flow** of the k3d track |

## Runner-resource diagnostic (S5)

Before classifying as a code bug, query the already-scraped cAdvisor/kubelet
series for the runner pods (`apps/forgejo-runner/base/observability/`:
`service-scrape.yaml`, `rule.yaml`, `probe.yaml`). Pressure, throttling, or
OOMKilled → infra path (capacity/fix runner, re-run, no code change). Clean
signals → code path (fix + re-run).

## Runner-daemon diagnosis ladder (S5b — measured 2026-11-27)

Pod `Running` does NOT mean the daemon can start containers. The runner
pod (`forgejo-runner`, containers `main` + `sampler`) talks to rootless
podman on the host via the `podman-socket` hostPath volume
(`/run/user/1000/podman`). Diagnose over that socket from the `sampler`
pod (python stdlib over the unix socket — no binaries needed, no host
shell). Full playbook with verbatim transcripts:
`docs/til/2026-11-27-runner-conmon-without-journald.md`.

1. **Daemon alive?** `GET /v1.40/system/df` — answers + layer counts.
2. **Binary-search the start failure** (`POST create` + `POST start` with
   the CI image): default driver first; then `--log-driver=none`, then
   `--network=none`, then `seccomp=unconfined`, then `Runtime: runc`.
   `--log-driver=none` green while default red = log-driver plane (the
   2026-11-27 outage: conmon 2.2.1 built without journald support +
   journald default → every default-driver start exits 1).
3. **Full error chain** (the API swallows it): run one start as the daemon
   user (`runuser -u aner -- podman run ...`) — libpod prints the cause.
   The telling line was `[conmon:e]: Include journald in compilation
   path to log to systemd journal`.
4. **Stale daemon?** `/proc/<pid>/maps` showing `(deleted)` lib mappings
   proves the daemon predates a library upgrade — restart it before any
   other conclusion. (2026-11-27: disproven this way; the fresh daemon
   failed identically, which pointed at conmon itself.)
5. **Host reads** need `kubectl debug node/<n> --profile=sysadmin`
   (the default profile is userns-mapped; sysadmin gives real uid 0).
   Debug pods land in `kube-system` — delete them afterwards. Read-only
   first: `pacman.log` (upgrades), `/var/log/messages`, `podman info
   --format '{{.Host.LogDriver}}'`, and the surviving containers'
   `HostConfig.LogConfig.Type` (splits driver plane from runtime plane:
   explicit-driver survivors + default-driver victims = driver bug).
6. **Restart rule.** Killing + relaunching `podman system service` as the
   daemon user does NOT kill running containers (conmon-supervised) — safe
   to do once staleness is suspected. But a restart that changes nothing
   is evidence, not a fix: keep diagnosing (S5b.2).

## Alerts (S3)

- Topic: **`athanor-ci`** (dedicated). `athanor-critical` stays untouched.
- Alert on: 2nd identical failure (STOP), runner-infra finding blocking CI.
- Never on: flake re-runs, successful recovery within budget.

## Helpers

- `mise run ci:watch` / `ci:logs` / `ci:rerun-failed` (wire `scripts/ci-*.sh`).
- `source scripts/ci-aliases.sh` → `ciwatch`, `cilogs`, `cirerun`,
  `cirerun1`, `cirerun2` (live aliases mutate state; `cirerun` is dry-run).
- `./scripts/ci-rerun-failed.sh` defaults to `--dry-run` and refuses
  `--attempt` outside 1..2.
