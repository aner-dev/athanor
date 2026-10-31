# Forgejo CI self-healing — human guide

The agent watches your Forgejo Actions run for you: when CI goes red it
reads the logs, diagnoses the cause, applies a fix, and re-runs — at most
**twice**. If the same error survives both attempts, the loop **stops** and
hands you a blocked report plus an `athanor-ci` ntfy alert.

Scope: homelab repo only. `forgejo` remote is canonical. No push, PR, or
merge happens without your explicit order (S8).

Agentic contract: `.agents/skills/forgejo-ci-self-healing/SKILL.md`.
Normative bounds: `docs/conventions/forgejo-ci-self-healing.md`.

## What the loop does

Five steps, in order, on every red run:

1. **Detect** — poll the latest run until it concludes (read-only).
2. **Read logs** — fetch the failed job's logs (read-only).
3. **Diagnose** — check runner resources (CPU/memory pressure, evictions,
   OOMKilled) **before** assuming a code bug, then classify flake vs bug.
4. **Fix** — flake: re-run with no code change. Bug: minimal fix, then re-run.
5. **Re-trigger** — failed jobs only (`--failed-only`), never the whole pipeline.

## When it engages

- A PR's Forgejo Actions run concludes red (failure or cancelled).
- You (or the agent) ask for a CI check on the latest run.
- It does **not** engage on green runs, and it never re-runs a passing pipeline.

## The 2-attempt budget

`MAX_FIX_ATTEMPTS=2`. Attempt 1 and attempt 2 each end in one `--failed-only`
re-run. An identical failure after attempt 2 means **STOP**: no third attempt
ever, even if you ask the agent to "just try once more" — that needs a new
human decision, not a loop extension.

## Flake vs bug

| Signal | Verdict | Action |
|--------|---------|--------|
| Transient network error, mirror timeout, runner hiccup; no failing test/lint/build line in the logs | **Flake** | Re-run, no code change, no alert |
| Runner CPU throttling, memory pressure, eviction, OOMKilled | **Infra** (not a code bug) | Fix runner capacity, then re-run, no code change |
| Failing test, lint error, build error, schema gate failure | **Real bug** | Minimal fix, then re-run as the same attempt |

Examples:

- Flake: `curl: (28) Connection timed out` fetching a mirror, passes on re-run.
- Infra: `OOMKilled` on the runner pod, or cAdvisor shows sustained CPU
  throttling during the job — fix capacity first.
- Bug: `yamllint: error ... kustomization.yaml:4`, or a failing `go test` —
  fix the file, then re-run.

## What you receive on STOP

Two things, both naming the run URL, the failing job/step, and a log excerpt:

1. **ntfy message on `athanor-ci`** (dedicated CI topic; `athanor-critical`
   is never used for CI paging).
2. **Blocked report** in the session: what failed, what both attempts tried,
   the log excerpt, and what decision is yours (fix direction, k3d validation,
   or abandon).

## Running each step manually

Repo root is `forgejo_admin/athanor` unless `--repo` says otherwise.
All examples are zsh-safe (quote every expansion).

Detect (read-only, polls until conclusion):

```zsh
./scripts/ci-watch.sh --repo "forgejo_admin/athanor" --latest
mise run ci:watch -- --latest
source ./scripts/ci-aliases.sh && ciwatch
```

Read logs (read-only, job 0 = first failed job):

```zsh
./scripts/ci-logs.sh --repo "forgejo_admin/athanor" --latest --job-index 0 | less
mise run ci:logs -- --latest --job-index 0
source ./scripts/ci-aliases.sh && cilogs
```

Re-run failed jobs — dry-run first (prints the command, touches nothing):

```zsh
./scripts/ci-rerun-failed.sh --repo "forgejo_admin/athanor" --latest --dry-run
source ./scripts/ci-aliases.sh && cirerun
```

Live re-runs (each mutates CI state; counts against the budget):

```zsh
./scripts/ci-rerun-failed.sh --repo "forgejo_admin/athanor" --latest --attempt 1 --live
./scripts/ci-rerun-failed.sh --repo "forgejo_admin/athanor" --latest --attempt 2 --live
source ./scripts/ci-aliases.sh && cirerun1   # attempt 1
source ./scripts/ci-aliases.sh && cirerun2   # attempt 2, last allowed
```

`--attempt 3` is refused (exit 2). `--live` without `--attempt` defaults to
attempt 1.

## Prerequisites: fj-ex auth (human-gated)

`fj-ex` 0.1.12 authenticates with **cookies** against the `:9443` bypass lane
(`https://forgejo.athanor.local:9443`). The login is yours, never the agent's:

```zsh
fj-ex auth login
```

No credentials live in the repo (S8) — the agent never handles your password
or session. Without a login, `fj-ex` fails cleanly
(`No stored UI creds… Run fj-ex auth login first`); the loop treats that as
"auth missing", not as "CI red".

Fallback: `gt api "repos/<owner>/<repo>/actions/runs?limit=20"` via `scripts/gt-forgejo.sh` lists runs only —
`runs view`/`logs` answer 404 on the jobs endpoint (measured T1/L6). If the
agent says it needs `fj-ex` logs, that is why.

## k3d validation (human-gated escalation, never automatic)

The loop **never** spins up k3d on its own. If diagnosis points at
"needs a cluster to validate", the agent proposes k3d and stops — you approve
per run. This cites the k3d track S4 (commit `835de85d`): human gate per run,
dedicated kubeconfig required (never prod-default), and "validate in k3d"
only when that track's T3.4 is green.
