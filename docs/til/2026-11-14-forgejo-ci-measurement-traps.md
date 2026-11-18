# This Forgejo's CI cannot be measured the obvious way: four probes that lie

## Context

Two PRs (#457, #462) were open while the canonical Forgejo went down on
2026-11-13 (`forgejo-forgejo-*` stuck in `Init:CrashLoopBackOff` because the
`configure-gitea` init container could not install the Authelia OIDC provider —
`Non-success code for Discovery URL: 400`), and came back to a herd of ~10 PRs
opened within the hour by every lane the outage had blocked. Measuring those two
PRs produced **four separate false readings** before one produced evidence.

## Surprise

**1. Empty output reads as "settled", not as "failed".** A watcher that greps
`pending` out of `mise run gt:agent -- pr checks` sees zero matches when `gt`
itself dies (`Error: Gitea API returned HTTP 503 for GET /api/v1/user`, exit
non-zero, message on stderr). The loop then reports success. Require *both*
conditions: at least the expected number of check lines **and** zero `pending`.

**2. The run id in the check URL is not the API's run id.** `pr checks` prints
`.../actions/runs/818/jobs/5`, and
`GET /repos/forgejo_admin/athanor/actions/runs/818` answers with a *scheduled*
run from the previous day on `main` (`commit_sha=cd275308`,
`trigger_event=schedule`), while `/runs/818/jobs` returns jobs whose `html_url`
points at run **706**. Consequences: `gt run rerun 818` refuses with
`run 818 is still waiting; cancel it first` (it is somebody else's queued run),
and `gt run logs` cannot be trusted either. `gt run list` fails outright with
`repository forgejo_admin/athanor not found` — the same defect another lane
later filed as PR #474 (`gt run list` targets `/actions/workflows`, not the
repo).

**3. Anonymous `/api/v1/version` is 403 here**, so "wait until the API answers
200" is a condition that can never become true. A probe that cannot succeed
looks exactly like a backend that never recovers — the watcher sat out its full
budget against a healthy Forgejo.

**4. `pending` with a stale timestamp means *never claimed*, which is not the
same as *running*.** Every commit status carries `updated_at`. When all thirteen
still equal the moment the run was created, no job has started: the run is in the
queue. When some are `pending` with recent timestamps, jobs are executing.
Measured on 2026-11-13: thirteen statuses frozen at `18:47:31 -03:00` while the
runner log showed `task 91xx repo is forgejo_admin/athanor` lines for **another**
run — a live runner serving someone else while ours waited.

Two more shapes worth recognising: an outage leaves **ghost `pending` statuses**
forever (the head had 26 of them alongside 11 success and 2 failure), and a job
that dies with the infrastructure reports a duration that belongs to nothing —
13m12s for an `ADR lint` that runs in 43s, while `scripts/check-adr.sh --base
forgejo/main` passed 7/7 locally the whole time.

## What to do next time

- Read CI with `mise run gt:agent -- pr checks <pr> -R forgejo_admin/athanor`
  only. Everything else on this install is either anonymous-403 or mismapped.
- Treat a timeout as **unmeasured**, and make the timeout branch print the
  diagnosis (statuses by state + newest `updated_at`), not just "no".
- Budget for the queue before concluding anything: one runner, serial, 13 jobs
  per PR, ~5 minutes per PR once claimed, and post-outage herds of ten PRs at
  once. A 15-minute watch is too short for that backlog; 30 minutes of patience
  is cheaper than a wrong "stuck" report.
- Blame content only after reproducing the checker locally against the CI's own
  base ref (`scripts/check-adr.sh --base forgejo/main`).
- A red run that needs a fresh attempt gets a **push** — that is the only
  re-trigger this install offers. Do not spend it on an empty commit if a real
  improvement is available; PR #462's second head carried one.

Completion shape of a healthy run, for calibration: fastest job 18s, slowest GATE
(`Scrape contract`) 2m38s, thirteen checks green in ~5 minutes once claimed.
