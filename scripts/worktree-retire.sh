#!/bin/bash
set -euo pipefail

# Pre-remove guard, run BLOCKING by the `wt pre-remove` hook before a worktree
# and its branch are deleted. This is the repo's real post-merge event: closure
# goes through a gt PR, not `wt merge`, so `pre-merge`/`post-merge` never fire
# in the standard flow and the retirement step is where the work actually ends.
#
# Two jobs:
#
# 1. Never lose unmerged work silently. If the branch is not reachable from the
#    integration target, create a backup ref first. A MERGED branch needs no
#    backup: its commits are already reachable from main. This is rule #6 of
#    the git-hardening ledger (Engram #903): "Preserve, don't block: no commit
#    becomes unreachable without a backup ref."
# 2. Warn about a dirty worktree, because `wt remove` refuses one unless -f is
#    passed and -f DISCARDS the changes. Better to hear it from the guard than
#    to discover it afterwards.
#
# It never aborts the removal: preservation happens here, and the branch stays
# put anyway when it is unmerged (`wt remove` only deletes merged branches).
#
# Usage: scripts/worktree-retire.sh [branch] [worktree-path]
#   The wt hook passes `{{ branch }}` and `{{ worktree_path }}`; with no
#   arguments it falls back to the current worktree.

TARGET="${TARGET:-forgejo/main}"
BRANCH="${1:-}"
WT_PATH="${2:-$(git rev-parse --show-toplevel)}"

if ! git rev-parse --verify --quiet "${TARGET}^{commit}" >/dev/null; then
  echo "worktree-retire: '${TARGET}' does not resolve to a commit; run 'git fetch forgejo' first." >&2
  exit 2
fi

# Only the current worktree's own branch is implicit. Resolve the given ref as
# a revision, never as `refs/heads/<name>` alone: `wt remove` can be pointed at
# a remote-tracking ref or a tag, and falling back to HEAD in that case reports
# a false "NOT merged" and mints a backup for the wrong commit (caught by
# testing the merged path with `forgejo/main`).
if [ -z "$BRANCH" ]; then
  BRANCH="$(git rev-parse --abbrev-ref HEAD)"
fi
if ! TIP="$(git rev-parse --verify --quiet "${BRANCH}^{commit}")"; then
  echo "worktree-retire: '${BRANCH}' does not resolve to a commit; nothing to preserve." >&2
  exit 2
fi

if git merge-base --is-ancestor "$TIP" "$TARGET"; then
  echo "worktree-retire: '${BRANCH}' is merged into ${TARGET} — commits reachable, no backup needed."
else
  SAFE="$(printf '%s' "$BRANCH" | tr '/' '-')"
  TAG="backup/${SAFE}-$(git rev-parse --short "$TIP")"
  if git rev-parse --verify --quiet "refs/tags/${TAG}" >/dev/null; then
    echo "worktree-retire: '${BRANCH}' NOT merged; backup ref ${TAG} already exists — work preserved." >&2
  else
    git tag -m "backup of '${BRANCH}' at ${TIP} (unmerged work preservation)" "$TAG" "$TIP"
    echo "worktree-retire: '${BRANCH}' NOT merged into ${TARGET}. Created ${TAG} so the work cannot become unreachable." >&2
  fi
fi

if [ -d "$WT_PATH" ] && [ -n "$(git -C "$WT_PATH" status --porcelain)" ]; then
  echo "worktree-retire: '${WT_PATH}' has uncommitted changes. 'wt remove' refuses it unless -f is passed, and -f DISCARDS them. Commit, stash, or pass -f deliberately." >&2
fi

echo "worktree-retire: after removal, clear the branch marker with: wt config state marker clear '${BRANCH}'"
exit 0
