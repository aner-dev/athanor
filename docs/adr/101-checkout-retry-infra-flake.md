# ADR-101: Checkout Retry on Runner DNS Flake (`if: failure()`, One Attempt)

## Status

**Proposed**

- **Date:** 2026-10-28
- **Deciders:** Aner
- **Technical Domain:** CI / Forgejo Actions (also GitOps conventions)

## Context

After the declarative DNS fix (`odd/tasks/ci-checkout-declarative.md`, merged
#92/#94/#95/#97/#100/#101/#102/#103) jobs reach the runner and resolve
`forgejo.athanor.local` — but the runner DNS still flaps. Measured 2026-10-28
(saga victoriametrics, PRs #183–186, runs 289→309):

- Each job that survives checkout goes green; each round kills a random subset
  in 1–2 s with `Could not resolve host: forgejo.athanor.local`.
- Per-job flake ≈ 25 %. P(11/11 green) ≈ 4 % per round. Rounds to green per PR:
  #183: 8, #184: 1, #185: 1, #186: 5.
- Recovery so far is close+reopen per PR: it re-runs all 11 jobs (maximum
  exposure), spams history, and produces zombie runs (run 294 never populated
  its jobs). Workflow-level `stopped`/`duration` lies (1 s while jobs run for
  minutes); the authoritative signal is the combined status per context.

With one verbatim checkout retry per job (`if: failure()`, 2 attempts total)
the per-job flake drops 25 % → ~6 %, and green-full per round rises 4 % →
~50 %. The residual is covered by failed-only rerun via `fj-ex`
(proven on this Forgejo `15.0.5+gitea-1.22.0`: per-job
`POST .../actions/runs/{id}/jobs/{N}/rerun` exists; the 404 measured earlier
was `tea`'s `/api/v1/repos/…/actions/runs/{id}/jobs` path, a Gitea/Forgejo API
divergence — see `odd/tasks/ci-checkout-declarative.md` L11).

## Decision

Every `uses:` checkout step in `.forgejo/workflows/pr-gate.yaml` (11) and
`publish-crds.yaml` (1) is followed by one verbatim retry step:

```yaml
- name: Checkout (retry on infra flake)
  if: failure()
  uses: forgejo_admin/athanor/.forgejo/actions/checkout@main # vendored v4.4.0 (11d5960a...)
  with:
    <same with-block as the checkout above>
```

- `if: failure()` is documented step-level gating (Forgejo Actions reference,
  `jobs.<job_id>.steps.if`); `failure()` is the standard status-check
  function, in wild use on Gitea/Forgejo.
- The `with:` block is replicated exactly per job (`ref: base_ref`,
  `fetch-depth: 0`, or plain) — the retry must check out the same ref with
  the same depth, or the gate it guards measures the wrong tree.
- Verbatim repetition is deliberate (`docs/conventions/ci-workflow-standard.md`:
  the Setup block repeats on purpose). The retry is NOT factored into a
  reusable workflow: a shared indirection would hide per-job `with:` drift,
  which is exactly the class of defect the base-integrity gate exists to catch.
- One retry, not two: the second retry buys 6 % → 1.5 % per job but doubles
  the stanza cost and the workflow's visual noise; the remaining 6 % is
  cheaper to absorb with `fj-ex --failed-only` rerun (already the runbook's
  vehicle) than with a third checkout copy in every job. Revisit with effect
  evidence if T3 measures green-full/round below ~50 %.

## Alternatives Considered (and Discarded)

1. **Pre-step DNS warmup loop** (`getent hosts` before checkout). Discarded:
   race — it warms seconds before, the flap happens at fetch time. A green
   warmup proves nothing about the fetch 2 s later.
2. **Patch the vendored checkout mirror** (add retry inputs). Discarded: the
   mirror is a copy of upstream v4.4.0; a local patch rots on the next vendor
   and upstream has no retry inputs (`action.yml` exposes only
   repository/ref/token/ssh-*/persist-credentials/path/clean/filter/
   sparse-checkout/fetch-*/lfs/submodules/safe-directory/server-url).
   Upstream `actions/checkout#2048` (retry mechanism) is still open.
3. **Runner-level fix** (DNS, scheduling, capacity). Discarded: runner infra
   is the operator's platform, explicitly out of scope for this repo.
4. **close+reopen as the permanent loop.** Discarded: maximum exposure per
   round (11 jobs re-run), history spam, zombie runs, and 8 rounds for #183.
   Kept only as the last-resort procedure in the runbook.
5. **Two retries (3 attempts, ~85 % green-full).** Discarded for now, kept as
   the documented escalation if T3 evidence demands it (see Decision).

## Consequences

- Workflows gain ~143 lines (12 stanzas). No new tools, no new secrets, no
  cluster access, no behavior change for green checkouts (the retry step
  never runs when the first checkout succeeds).
- A retry that also fails (>10 s + assertion in the log, or every job red
  twice in a row) is NOT a flake: the runbook classifies it as content
  failure (fix in the branch) or total outage (STOP, platform) — the retry
  must never mask those, and `if: failure()` on checkout alone cannot
  (content fails in later steps, never in checkout).
- Verification is by effect only (durations + status per job over ≥5 runs of
  the same SHA): green-full/round ≥ ~50 % without close+reopen.
- Related: `docs/conventions/forgejo-ci-self-healing.md` (runbook),
  `docs/conventions/ci-workflow-standard.md` (retry stanza),
  `odd/tasks/ci-flake-hardening.md` (execution, T1–T8).

## Verification

- `bash scripts/validate-yaml.sh` exit 0 (SIGNAL, structural).
- Structural diff review: 12 retry steps, each `with:` identical to its job's
  checkout, each gated `if: failure()`.
- Effect (T3, blocked on operator push at merge time): before/after
  flake-rate table in `odd/tasks/ci-flake-hardening.md` Log.
