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

## 5. Tool priority + gt fallback limits (S2)

- Primary: `fj-ex` 0.1.12 (`cargo:forgejo-cli-ex = 0.1.12` in `mise.toml`):
  `actions runs --repo <owner/repo> --latest`,
  `actions logs job --repo <owner/repo> --latest --job-index 0`,
  `actions rerun --repo <owner/repo> --latest --failed-only`.
- Fallback: `gt api "repos/<owner>/<repo>/actions/runs?limit=20"` via
  `scripts/gt-forgejo.sh`, **list-only** (`gt run` NOT usable — upstream gap
  `gitea/cli#53`). `runs view`/`logs` answer 404 on
  `/api/v1/repos/…/actions/runs/{id}/jobs` (Gitea/Forgejo API divergence,
  measured T1/L6). Never assume `gt` can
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

## 6. Checkout retry (S4.1, ADR-101)

- Every `uses:` checkout in `.forgejo/workflows/` carries one verbatim
  retry step (`Checkout (retry on infra flake)`, `if: failure()`, same
  `with:` block as its job's checkout). One retry = 2 attempts: 25 %/job
  → ~6 %/job, green-full/round 4 % → ~50 %.
- The retry covers ONLY checkout-time infra death (DNS `Could not resolve
  host`, ~1 s). Content failures happen in later steps and never trigger
  it; a checkout that fails twice is classified by §2, not retried a third
  time in the workflow (escalation is `fj-ex --failed-only`, §5).
- Verbatim repetition is deliberate
  (`docs/conventions/ci-workflow-standard.md`): do NOT factor the stanza
  into a reusable workflow. The stanza lives in the standard; this file
  owns the procedure around it.
- If effect evidence (≥5 runs, same SHA) ever measures green-full/round
  below ~50 %, the documented escalation is a second retry step, decided
  by ADR amendment — not by improvising in the workflow.

## 7. Flake signature vs content failure (S1)

- **Infra flake:** job dies in ~1 s at Checkout with
  `Could not resolve host: forgejo.athanor.local`, and the SAME job flips
  to green at the SAME SHA in another round. Retry/rerun, never fix.
- **Content failure:** job runs >10 s and a gate step fails with an
  assertion (lint/test/schema finding). Fix in the branch as a new commit.
- **Total outage:** EVERY job dies in ~1 s two rounds in a row. PARA and
  report: it is the platform (runner DNS/gateway), not the PR. No third
  round, no code change.

## 8. Run recovery order (S2, S4.5)

1. Record the verdict per §2 (F1/F2/B1/X1 with evidence lines).
2. `fj-ex actions rerun --repo forgejo_admin/athanor --run-index <N>
   --failed-only` (dry-run first). Per-job POST exists on this Forgejo
   (`15.0.5+gitea-1.22.0`); `gt` list-only fallback never reruns (§5).
3. close+reopen ONLY as last resort (rerun unavailable or the run itself
   is corrupt): one PR at a time, never parallel across PRs — it re-runs
   all 11 jobs (maximum exposure) and spams history.
4. Attempt budget (§1) applies to the whole engagement: at most 2 live
   re-runs, then STOP + `athanor-ci` alert. A 2nd identical failure is
   never answered with a 3rd attempt under any flag.

## 9. Zombie runs and lying durations (S1)

- **Zombie run:** a run whose jobs never populate (run 294: 1 job, no
  result). It is a platform artifact of close+reopen racing, not a verdict
  on the PR. Ignore it, do not fix code against it, cite it in the trail.
- **Workflow-level `stopped`/`duration` lies** (1 s while jobs run for
  minutes). The authoritative signal is the combined status per context
  (the per-job `Successful in Xs` lines with no `Failing`); never read a
  glyph tally over the whole output — a watcher counting marks reports
  green while the failing job prints failure, and the PR description documenting the
  bug counts as a failure mark too.
- Load-bearing green: a GATE job with no `continue-on-error` passing in CI
  proves its checker exits 0 inside CI (vendored checkout resolved, setup
  installed every tool incl. `python3`). That green is evidence, not
  cosmetic.

## 10. Quad9-poison: why a Blocky blip is a ~1 s death (ci-dns-blocky-ha)

- Chain, corrected 2026-10-29 (ci-fetch-race L10–L17; supersedes the pasta story above): job resolv.conf = ONLY the aardvark gateway. The `--dns=` in runner container.options does NOT appear there — but aardvark USES it as its upstream, bypassing the host file entirely (A/B/C matrix: no-flag resolves, ClusterIP-flag resolves in 0.3 s, `.242`-flag times out). And `.242` itself refuses bridge sources (host-local /32 on eth0 misses Cilium eBPF LB translation; node/pod sources translate fine) while the Blocky ClusterIP (10.43.174.174) answers from host, pods and bridges alike. Node digs succeed while jobs die — test from a bridge container, never from the node.
- Durable fix (in-repo): runner `--dns` → Blocky ClusterIP (commit `cad38758` on `fix/ci-fetch-race`, PR pending); Blocky 2 replicas + PDB (ADR-102, Flux drift noted: live is 1, repo says 2 — separate thread).
- Operator action TAKEN 2026-10-29 (host file, NOT repo, human-executed): Quad9 line deleted from the static host `/etc/resolv.conf` (dhcpcd has `nohook resolv.conf`, so the file is hand-maintained; backup kept). Host verification green (internal → .241, externals resolve). Rollback: restore backup.
- Known limitation (ci-fetch-race S5b, owned by this loop — don't redesign): the in-workflow `if: failure()` checkout retry fires but cannot save the job (later steps skip); only an attempt rerun (`fj-ex actions rerun --failed-only`) recovers. Sanctioned verification bar: ≥5 consecutive runs with zero fetch deaths.
- Cold-reader (which layer?): fast NXDOMAIN = a poisoner answering (Quad9 era, pre-fix); slow timeout = nothing answering (bridge→LB path dead, post-fix parser); pre-step death (steps never run) = daemon/CoreDNS layer; checkout death = container/aardvark layer.

## Checklist

- [ ] Re-run count for this engagement is ≤ 2, all `--failed-only`.
- [ ] Every re-run has a recorded verdict (F1/F2/B1/X1) with evidence lines.
- [ ] STOP went to `athanor-ci` with run URL + job/step + excerpt; `athanor-critical` untouched.
- [ ] No push/PR/merge, k3d, or credential handling without the human order.
- [ ] No close+reopen while `fj-ex --failed-only` can reach the run.
- [ ] Flake-vs-content classified by §7 (1 s vs >10 s + assertion) before any fix.
- [ ] Layer-A death (pre-step fetch, steps never run) routed to §10, never to workflow edits.
