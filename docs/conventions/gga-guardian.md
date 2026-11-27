# GGA Guardian (commit-time standards enforcement)

GGA (`Gentleman-Programming/gentleman-guardian-angel`, MIT, pure Bash) is the
commit-time lane: `gga run` reviews staged files against `AGENTS.md` and blocks
`FAILED` commits before they leave the machine. It is not a PR reviewer and
does not replace the `ocr` pilot — see
`docs/audits/PR_REVIEW_FUNCTIONALITY_AUDIT_2026-11-26.md` for the split.

## Install (per workstation, per worktree)

```sh
brew install gentleman-programming/tap/gga   # pinned at audit time: 2.10.1
gga install                                   # writes <gitdir>/hooks/pre-commit
```

`.gga` at the repo root is the project config (`PROVIDER="opencode"`,
IaC-heavy `FILE_PATTERNS`, `RULES_FILE="AGENTS.md"`, `STRICT_MODE="false"`).
The hook lives in the shared git dir (`git rev-parse --git-path hooks`), so
one install covers the principal plus every worktree. It is untracked by
design — a fresh clone needs `gga install` once. Removal: `gga uninstall`.

## Heartbeat (the anti-rot rule)

Configured-but-unwired rots silently — that is exactly what happened to `.gga`.
After installing, prove it in the worktree:

```sh
mise run gga:check
```

`scripts/check-gga.sh` resolves the hooks dir the same way GGA does
(`git rev-parse --git-path hooks`, worktree-aware) and reports binary +
config + hook (exit 0 wired, 1 NOT-WIRED, 2 not-a-worktree). It is report-only, never a CI gate: CI cannot
see untracked hook files, so the heartbeat runs where the hook lives — locally.
