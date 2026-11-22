Phase: implementation
Tasks: T2, T3, T4, T5
Specs: S1-S6
Verdict: complete.
Commit: ba2a765a2 — `refactor(security): add media RBAC baseline and fixture gate` (signed).
Files: `docs/adr/135-media-namespace-rbac-and-exec-contract.md`, `docs/adr/INDEX.md`, `docs/conventions/media-rbac-baseline.md`, `scripts/check-media-rbac.sh`, `tests/scripts/test-media-rbac.sh`. Renumbered from 134 to 135 after base moved (forgejo/main #797 allocated ADR-134 to Vaultwarden).
Evidence:
- `bash tests/scripts/test-media-rbac.sh` → RESULT: 0 failed, 6 passed; exit 0.
- `bash scripts/check-media-rbac.sh --self-test` → 2 case(s) passed; exit 0.
- `bash scripts/check-media-rbac.sh apps/media` → 166 manifest(s), 0 media role(s); PASS; exit 0.
- `bash scripts/check-adr.sh --base forgejo/main` → PASS 7 checks, 132 ADR files, 130 INDEX rows; exit 0.
- `bash scripts/check-odd-plan.sh odd/tasks/media-rbac-baseline.md` → PASS 1 | FAIL 0; exit 0.
- `git diff --check` → exit 0.
- `bash scripts/check-base-integrity.sh --base forgejo/main --all` → ancestry PASS, tree-drift PASS, 1 ahead/0 behind; exit 0.
RED evidence from worker: initial missing checker produced `FAIL: checker missing at scripts/check-media-rbac.sh`, exit 1; wildcard fixture initially passed, exit 0, then was fixed and pinned.
Follow-ups deliberately not implemented: ADR-117 C1-C5 and `scripts/check-media-namespace.sh`, ADR-120 per-workload ServiceAccounts, any Kubernetes manifest change, cluster-wide RBAC baseline, push/PR.
