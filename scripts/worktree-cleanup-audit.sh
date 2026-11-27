#!/usr/bin/env bash
# worktree-cleanup-audit — read-only diagnosis for worktree/branch cleanup.
#
# Prints one line per worktree: dirty files, ancestor status vs the base,
# UNIQ (non-merge commits since the fork: fork-depth signal, not unique
# work), TIP (tip subject), a merged-PR guess, and remote containment.
# This script NEVER deletes, moves, or edits anything (no wt remove,
# no branch -D, no push --delete). Deletion stays a human-pasted,
# per-branch decision after the content proof in
# docs/conventions/worktree-cleanup.md.
#
# Ground truth is the BASE ref (default forgejo/main), never the local
# main checkout and never remote-tracking counters: local main drifts
# and ahead/behind numbers lie on tangled histories.
#
# Usage: scripts/worktree-cleanup-audit.sh [--base REF]
# Exit: 0 table printed; 2 repo/base unusable.
set -uo pipefail

BASE="forgejo/main"
if [ "${1:-}" = "--base" ]; then
  BASE="${2:-}"
  [ -n "$BASE" ] || { echo "error: --base needs a ref" >&2; exit 2; }
fi

git rev-parse --verify --quiet "$BASE" >/dev/null \
  || { echo "error: base ref '$BASE' unknown (fetch first?)" >&2; exit 2; }

printf '%-38s %-5s %-8s %-6s %-24s %s\n' "BRANCH" "DIRTY" "ANCESTOR" "UNIQ" "TIP" "PR-GUESS / REMOTE"
while read -r w b; do
  [ "$b" = "main" ] && continue
  dirty="$(git -C "$w" status --porcelain=v1 2>/dev/null | wc -l | tr -d ' ')"
  if git merge-base --is-ancestor "$b" "$BASE" 2>/dev/null; then
    anc="yes"
  else
    anc="no"
  fi
  uniq="$(git log --format=%h "$BASE".."$b" --no-merges 2>/dev/null | wc -l | tr -d ' ')"
  guess="-"
  if git log --oneline "$BASE" --grep="from $b into" 2>/dev/null | grep -q .; then
    guess="$(git log --format=%h "$BASE" --grep="from $b into" 2>/dev/null | head -n 1)"
    guess="merged($guess)"
  fi
  rem=""
  if git rev-parse --verify --quiet "refs/remotes/forgejo/$b" >/dev/null; then
    if git merge-base --is-ancestor "refs/remotes/forgejo/$b" "$b" 2>/dev/null; then
      rem="remote(clear-to-delete)"
    else
      rem="remote(DIVERGED:do-not-touch)"
    fi
  fi
  tip="$(git log --format=%s -1 "$b" 2>/dev/null | cut -c1-24)"
  printf '%-38s %-5s %-8s %-6s %-24s %s %s\n' "$b" "$dirty" "$anc" "$uniq" "$tip" "$guess" "$rem"
done < <(git worktree list --porcelain | awk '/^worktree/{w=$2} /^branch/{b=$2; sub(/refs\/heads\//,"",b); print w" "b}')
