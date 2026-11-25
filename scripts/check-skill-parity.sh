#!/bin/bash
#
# check-skill-parity.sh — one skill tree: `.agents/skills/`.
#
# The repo used to keep two agent-skill trees. `.agents/skills/` is canonical:
# every `docs/conventions/*.md` links into it, it holds the newer doctrine, and
# the harness registry resolves skill names from it. `.opencode/skills/` was the
# legacy tree; it drifted (four of six shared names diverged, one by 349 lines),
# which is why `odd/tasks/agentic-harness-standard.md` **S15** requires "All house
# skills live in `.agents/skills/`" and a check that prevents a house skill from
# landing outside it.
#
# History: the first version of this checker *compared* the two trees, after
# PR #908 converted the six shared names to symlinks. That kept duplication alive
# and merely policed it. The tree is now retired (odd/tasks/retire-opencode-skills.md),
# so this checker enforces the end state instead of the compromise.
#
# Rules:
#
#   1. `.opencode/skills/` must not exist — not as a directory, not as a symlink,
#      not even empty. A reintroduced entry point is a FAIL, whatever it contains.
#   2. `.agents/skills/` must exist and hold at least one `<skill>/SKILL.md`.
#      A missing tree is a FAIL, never a vacuous green.
#
# Read-only: no network, no cluster access, no writes.
#
# Rollback: `git revert <commit>` restores the `.opencode` tree from history.
# Nothing is lost here — every skill body was moved, not rewritten.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

usage() {
  sed -n '3,32p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
}

case "${1:-}" in
  -h|--help) usage ;;
  "") ;;
  *) printf 'unknown argument: %s (see --help)\n' "$1" >&2; exit 2 ;;
esac

fails=0

# [1] the retired tree must stay retired
if [[ -e .opencode/skills || -L .opencode/skills ]]; then
  printf 'FAIL  .opencode/skills/ exists — house skills live in .agents/skills/ only (S15)\n' >&2
  fails=$((fails + 1))
fi

# [2] the canonical tree must be present and populated
if [[ ! -d .agents/skills ]]; then
  printf 'FAIL  .agents/skills/ is missing — that is a broken checkout, not a pass\n' >&2
  fails=$((fails + 1))
else
  count=$(find .agents/skills -mindepth 2 -maxdepth 2 -name SKILL.md -type f | wc -l | tr -d ' ')
  if [[ "$count" -eq 0 ]]; then
    printf 'FAIL  .agents/skills/ holds no <skill>/SKILL.md\n' >&2
    fails=$((fails + 1))
  else
    printf 'PASS  %s skills live under .agents/skills/\n' "$count"
  fi
fi

if [[ "$fails" -ne 0 ]]; then
  printf 'FAIL: %s problem(s); one skill tree only — see --help\n' "$fails" >&2
  exit 1
fi

printf 'PASS: single skill tree (.agents/skills/)\n'
