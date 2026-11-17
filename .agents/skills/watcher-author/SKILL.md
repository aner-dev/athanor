---
name: watcher-author
description: >
  Trigger: watcher, bash monitor, new check script, poll external state,
  --cron quiet, ntfy alert script. Rules for authoring report-only
  workstation watcher scripts: checklist, placement, test, sink choice.
license: Apache-2.0
metadata:
  author: gentle-ai
  version: "1.0.0"
---

# Watcher Author

Scope: new or edited workstation watcher scripts (`scripts/check-*.sh`
+ mise task + cron line). This skill owns the HOW; the normative rules
live in `docs/conventions/watcher-scripts.md` (referenced, never copied).
Reference implementation: `scripts/check-runner-path.sh`.

## Activation Contract

Invoke when the user asks for a watcher, a bash monitor, a scheduled
check script, or polling state the cluster cannot see (upstream issues,
expiries, outside endpoints). Do NOT invoke for CI gates, Flux alerts,
or jobs that mutate state — those route elsewhere (see Decision Gates).

## Decision Gates

- **Watcher** (this skill): poll external state, report-only, human
  decides. No mutation, no auto-remediation, ever.
- **Gate** (not a watcher): blocks a merge/deploy on a check result.
  Lives in CI or policy, never in `scripts/check-*.sh`.
- **Cron-job** (not a watcher): DOES things (backups, syncs). Shares
  the silent-green rule; wrap with `scripts/cron-notify.sh`. Never
  wrap a watcher in it (watchers already post; double push).
- **Split trigger** for `~/sysadmin`: 3+ watchers, a shared library,
  or a secret-store the cluster repo must not see. Until then the
  watcher lives here.

## Hard Rules

1. Report-only. Stdout report; the human decides. No revert/remediation.
2. `--cron` quiet: silent on steady state; loud only on a watched
   transition or when the source itself is unreachable.
3. State file for transitions: `${XDG_STATE_HOME:-~/.local/state}/<name>.state`
   (+ env override, e.g. `STATE_FILE=`, for tests). Alert once per
   transition, then quiet. Never committed.
4. `NTFY_URL` mandatory in `--cron`; exit 2 without it.
5. Exits: `0` = check completed (any verdict); `2` = state undetermined
   (unreachable, unparsable, misconfigured).
6. Alert-path independence: cluster-health watchers push to an
   EXTERNAL sink (ntfy.sh, unguessable topic), never in-cluster ntfy
   behind the Gateway. One topic per source (`homelab-upstream-*`, …).
7. Placement: workstation cron vs the long-lived checkout, never a
   worktree, never in-cluster. Weekly default (Monday 11:00 house slot);
   daily only while an event unfolds. `scripts/` + mise task.

## Execution Steps

1. Confirm watcher (not gate/cron-job) via Decision Gates above.
2. Copy the header comment shape from `scripts/check-runner-path.sh`:
   WHAT it watches (incident classes it distinguishes) / WHY it lives
   on the workstation / Usage (`--cron` line) / Automation (cron line).
3. Implement the checklist (Hard Rules 1–6): `--cron` flag, state-file
   + `STATE_FILE`-style override, `NTFY_URL` guard, exits 0/2, external
   sink for cluster-health.
4. Add mise task + cron line (long-lived checkout path, log to state dir).
5. Prove it with the stubbed test below before handing off.

## Output Contract

- Test requirement: stubbed-source test via state-file override
  (e.g. fake `kubectl`/curl on PATH, `STATE_FILE=$(mktemp)`): green→green
  silent in `--cron`, transition→loud once, unreachable→exit 2. No live
  dependency in the test.
- Handoff: script path, cron line, test evidence, topic name.
- Registry: the skill registry is a generated, machine-local cache (gitignored
  `.atl/`, refreshed by the human-run `/skill-registry:refresh`); never hand-edit
  it. The tracked inventory of house skills is the `.agents/skills/` tree itself.

## References

- `docs/conventions/watcher-scripts.md` — normative standard (SSOT).
- `scripts/check-runner-path.sh` — reference implementation.
- `scripts/cron-notify.sh` — wrapper for cron-jobs (not watchers).
