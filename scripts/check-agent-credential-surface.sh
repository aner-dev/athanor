#!/usr/bin/env bash
# check-agent-credential-surface.sh — read-only doctor for stale agent doctrine.
#
# A fix merged into forgejo/main does not change the AGENTS.md or skills a fresh
# agent session actually reads when it opens an old worktree. This script names
# those lanes so they can be rebased or retired instead of rediscovering the
# same bug. It never edits a worktree and never prints a credential value.
#
# Portability: CI images do not ship `rg`. This script deliberately uses only
# grep/coreutils so it can run as a gate, not just on a developer workstation.
#
# Usage:
#   scripts/check-agent-credential-surface.sh                 # current repo root
#   scripts/check-agent-credential-surface.sh <root> [<root>…]
#   scripts/check-agent-credential-surface.sh --all-worktrees  # every worktree of this clone
#
# Exit: 0 clean, 1 findings, 2 usage/tooling error.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

command -v grep >/dev/null || { printf 'doctor: grep is required\n' >&2; exit 2; }

mode="roots"
roots=()
if [[ "${1:-}" == "--all-worktrees" ]]; then
  mode="all"
  shift
  while IFS= read -r path; do
    [[ -n "$path" ]] && roots+=("$path")
  done < <(git -C "$ROOT" worktree list --porcelain 2>/dev/null | awk '/^worktree /{sub(/^worktree /, ""); print}')
  [[ ${#roots[@]} -gt 0 ]] || { printf 'doctor: no worktrees found\n' >&2; exit 2; }
else
  roots=("$@")
  [[ ${#roots[@]} -gt 0 ]] || roots+=("$ROOT")
fi

findings=0
clean=0
for root in "${roots[@]}"; do
  [[ -d "$root" ]] || { printf 'doctor: missing root %s\n' "$root" >&2; exit 2; }
  name="${root##*/}"
  lane_findings=0

  report() {
    printf '%s %s: %s\n' "$1" "$name" "$2"
    findings=$((findings + 1))
    lane_findings=$((lane_findings + 1))
  }

  if [[ ! -f "$root/AGENTS.md" ]] || ! grep -q '^## Gh CLI access' "$root/AGENTS.md" 2>/dev/null; then
    report STALE 'missing S12 (AGENTS.md Gh CLI access block)'
  fi

  skill_root="$root/.agents/skills"
  if [[ -d "$skill_root" ]]; then
    bare="$(grep -R -l -E --include='*.md' -- '^[[:space:]]*gh[[:space:]]' "$skill_root" 2>/dev/null || true)"
    if [[ -n "$bare" ]]; then
      n="$(printf '%s\n' "$bare" | wc -l | tr -d ' ')"
      report BYPASS "bare gh examples in ${n} skill file(s)"
    fi
    inline="$(grep -R -l -E --include='*.md' -- '(^[[:space:]]*secret-tool[[:space:]]+lookup|BAO_TOKEN=.*secret-tool)' "$skill_root" 2>/dev/null || true)"
    if [[ -n "$inline" ]]; then
      n="$(printf '%s\n' "$inline" | wc -l | tr -d ' ')"
      report BYPASS "inline secret-tool examples in ${n} skill file(s)"
    fi
  fi

  if [[ "$lane_findings" -eq 0 ]]; then
    printf 'CLEAN %s\n' "$name"
    clean=$((clean + 1))
  fi
done

printf 'credential-surface-doctor: mode=%s checked=%d clean=%d findings=%d\n' \
  "$mode" "${#roots[@]}" "$clean" "$findings"

[[ "$findings" -eq 0 ]]
