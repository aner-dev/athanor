Phase: docs-and-privacy
Tasks: T2, T3
Specs: S1, S2, S4, S6
Verdict: complete.
Commit scope: ADR governance and L1/L2 public-tree cleanup. No applications, contracts, scripts, tests or git history were changed.
Private copy: 23 originals copied by parent to `~/pkm/private/arr-stack-games` before public stubbing. The public stubs do not reveal that path.
Evidence:
- `docs/adr/139-games-leg-retirement.md` Proposed, `Supersedes: ADR-129`; ADR-129 status flipped; ADR-133 stays Accepted with a §7 partial-supersede note; INDEX updated atomically.
- `bash scripts/check-adr.sh --base forgejo/main` → exit 0, 7 checks, 137 ADR files / 135 INDEX rows.
- `bash scripts/check-odd-plan.sh` → PASS for both `odd/tasks/romm-retirement.md` and `odd/tasks/media-rbac-baseline.md`; stubbed plans PASS 28 total.
- `git diff --check` → exit 0.
- `git grep` residual hits: two `romm.athanor.local` rows in `docs/conventions/identity-plane-coverage.md` belong to T4 route removal; feature doc lines are the plan itself; `witcher` hits in `odd/tasks/website-foundation.md` are the substring in `switcher`.
- `git status` showed no changes under `apps/`, `contracts/`, `scripts/` or `tests/`.
Follow-ups: restore drill (T1) remains owner-shell and unexecuted; manifest/contract retirement (T4) stays blocked until restore evidence exists; history rewrite (L3) is out of scope.
