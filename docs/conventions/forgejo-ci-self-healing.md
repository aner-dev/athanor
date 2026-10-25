# Forgejo CI self-healing — normative bounds

Doctrine for the self-healing loop. The skill
(`.agents/skills/forgejo-ci-self-healing/SKILL.md`) implements it; the human
guide (`docs/guides/forgejo-ci-self-healing.md`) explains it. On conflict,
this file wins.

## 1. Attempt budget (S1)

- `MAX_FIX_ATTEMPTS=2`. Each attempt ends in at most one `--failed-only`
  re-run.
- After the 2nd **identical** failure: STOP — no 3rd attempt under any flag.
  `scripts/ci-rerun-failed.sh` refuses `--attempt` outside 1..2 (exit 2).
- "Identical" means same failing job/step with the same error signature in
  the logs. A *different* failure after a re-run is a new finding, not
  attempt 3 — but it still consumes the next attempt slot, so the loop can
  never exceed 2 live re-runs per engagement.
- Every live re-run is explicit: `--live` plus `--attempt <1|2>`. Default
  mode is `--dry-run`.

## 2. Flake-vs-bug decision table (S1)

Classify **after** the runner-resource check (§4). Exactly one verdict per
attempt.

| # | Signal in logs/metrics | Verdict | Code change | Alert |
|---|------------------------|---------|-------------|-------|
| F1 | Transient network error, mirror timeout, runner hiccup; no failing test/lint/build line | Flake | No | No |
| F2 | Runner CPU throttling, memory pressure, eviction, OOMKilled | Infra | No (fix capacity) | Only if it blocks after attempt 2 (STOP) |
| B1 | Failing test, lint error, build error, schema gate failure | Real bug | Yes, minimal | Only on STOP (2nd identical) |
| X1 | Ambiguous (flake-like error + suspicious code signal) | Treat as B1 | Yes, minimal | Only on STOP |

- Flake re-runs never alert, even repeatedly — the alert fires only on STOP.
- A successful recovery within budget never alerts retroactively.
- The diagnosis (verdict + evidence lines) is recorded before every re-run.

## 3. Topic rule (S3)

- STOP and blocking runner-infra findings alert to **`athanor-ci`**
  (dedicated CI topic).
- **`athanor-critical` is never touched** by this loop — no CI paging there.
  See `docs/conventions/ntfy-topics-and-auth.md` for the topic registry and
  auth model.
- Alert payload carries: run URL, failing job/step, log excerpt, attempts
  used (1 or 2), and the verdict trail (F1/F2/B1/X1 per attempt).

## 4. Runner-resource check (S5)

Before classifying B1, query the already-scraped runner cAdvisor/kubelet
series (`apps/forgejo-runner/base/observability/`). Pressure, throttling, or
OOMKilled routes to F2 (infra path). Clean signals route to F1/B1/X1. A red
CI on a starved runner is an infra finding, never a code bug.

## 5. Tool priority + tea fallback limits (S2)

- Primary: `fj-ex` 0.1.12 (`cargo:forgejo-cli-ex = 0.1.12` in `mise.toml`):
  `actions runs --repo <owner/repo> --latest`,
  `actions logs job --repo <owner/repo> --latest --job-index 0`,
  `actions rerun --repo <owner/repo> --latest --failed-only`.
- Fallback: `tea` via `scripts/tea-forgejo.sh`, **list-only**.
  `runs view`/`logs` answer 404 on `/api/v1/repos/…/actions/runs/{id}/jobs`
  (Gitea/Forgejo API divergence, measured T1/L6). Never assume `tea` can
  fetch job logs or re-run.
- Auth is cookie-based (`fj-ex auth login`, human-gated). Missing login is an
  auth error (exit 2), not CI-red.

## 6. Human-gated actions (S4, S8)

- **No push, PR, or merge without an explicit human order** (S8). The loop
  prepares fixes; it does not ship them.
- **k3d is never spun up from the loop** (S4, k3d track commit `835de85d`):
  human-gated escalation per run; kubeconfig-guard on any cluster-touching
  step (abort without a dedicated kubeconfig, never prod-default).
- **No secret values** anywhere in logs, alerts, or reports — names only
  (S8). `forgejo` remote is canonical.

## Checklist

- [ ] Re-run count for this engagement is ≤ 2, all `--failed-only`.
- [ ] Every re-run has a recorded verdict (F1/F2/B1/X1) with evidence lines.
- [ ] STOP went to `athanor-ci` with run URL + job/step + excerpt; `athanor-critical` untouched.
- [ ] No push/PR/merge, k3d, or credential handling without the human order.
