#!/usr/bin/env bash
#
# check-base-integrity.sh — base-integrity gates for a pull-request branch (ADR-087).
#
# WHAT: answers three questions a branch must survive BEFORE review, using git only:
#
#   1. --ancestry   (GATE)   Does this branch descend from the base it targets?
#                            An orphan history is not mergeable by construction, so it fails.
#   2. --tree-drift (GATE)   Would merging it DELETE files the base added or changed?
#                            Compares the files the merge would drop against the files the
#                            branch deleted on purpose relative to its own merge base.
#   3. --stale      (SIGNAL) How far behind is it, and which files did BOTH sides touch?
#                            Overlap — not distance — is the conflict predictor. Never fails.
#
# WHY THIS EXISTS: the rules were prose and nothing enforced them (ADR-087 evidence table).
#   A branch with no merge base against main (feat/secrets-payload-contract, 2026-10-19) reached
#   PR review and produced 13 PRs of 53-127 files each, every merge attempt deleting ~3,000 lines.
#   ADR numbers collided with the base twice in one day (085, 086) because scripts/check-adr.sh
#   check 5 scans the worktree tree only. Nine worktrees drifted, two of them past 350 commits.
#
# WHY NOT L1-L4: those layers prove manifests are correct (yamllint / kustomize build /
#   kubeconform). This one proves the BRANCH is integrable with its base. Different question,
#   same gate ladder (docs/guides/testing-and-validation.md).
#
# The 2026-10-14 lesson (Engram obs #555) is why ancestry alone is not enough:
#   "verify TREE-level diff per PR (ancestry lies after tangles)". A tangle can leave plausible
#   parents and a wrong tree, so --tree-drift reads the tree, not the graph.
#
# Usage:
#   scripts/check-base-integrity.sh [--base <ref>] [--ancestry] [--tree-drift] [--stale] [--all]
#
#   Default mode is --all. --base defaults to the first existing ref among
#   forgejo/main, origin/main, main.
#
# Exit codes:
#   0  all requested GATE checks passed (SIGNAL warnings never change the code)
#   1  at least one GATE check failed
#   2  usage error
#
# Read-only: no network, no cluster access, no writes outside mktemp.

set -euo pipefail

BASE_REF=""
RUN_ANCESTRY=0
RUN_DRIFT=0
RUN_STALE=0

usage() {
  cat <<'EOF'
Usage: check-base-integrity.sh [--base <ref>] [--ancestry] [--tree-drift] [--stale] [--all]

  --base <ref>    Base branch this PR targets (default: forgejo/main, origin/main or main,
                  whichever exists)
  --ancestry      GATE: HEAD must descend from --base
  --tree-drift    GATE: merging HEAD must not delete files the base added or changed
  --stale         SIGNAL: report how far behind HEAD is and which files both sides touched
  --all           Run every check (ancestry + tree-drift as GATE, stale as SIGNAL)
  --help          This text

Exit: 0 pass, 1 gate failure, 2 usage error. SIGNAL warnings never change the exit code.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)
      [[ $# -ge 2 ]] || { echo "check-base-integrity: --base needs a ref" >&2; usage >&2; exit 2; }
      BASE_REF="$2"
      shift 2
      ;;
    --ancestry) RUN_ANCESTRY=1; shift ;;
    --tree-drift) RUN_DRIFT=1; shift ;;
    --stale) RUN_STALE=1; shift ;;
    --all) RUN_ANCESTRY=1; RUN_DRIFT=1; RUN_STALE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "check-base-integrity: unknown argument '$1'" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ $((RUN_ANCESTRY + RUN_DRIFT + RUN_STALE)) -eq 0 ]]; then
  RUN_ANCESTRY=1
  RUN_DRIFT=1
  RUN_STALE=1
fi

command -v git >/dev/null 2>&1 || { echo "check-base-integrity: git not found" >&2; exit 2; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "check-base-integrity: not a git repository" >&2; exit 2; }

if [[ -z "$BASE_REF" ]]; then
  for candidate in forgejo/main origin/main main; do
    if git rev-parse --verify --quiet "${candidate}^{commit}" >/dev/null; then
      BASE_REF="$candidate"
      break
    fi
  done
fi
if [[ -z "$BASE_REF" ]]; then
  echo "check-base-integrity: no base ref found (tried forgejo/main, origin/main, main); pass --base <ref>" >&2
  exit 2
fi
if ! git rev-parse --verify --quiet "${BASE_REF}^{commit}" >/dev/null; then
  echo "check-base-integrity: base ref '$BASE_REF' does not resolve; fetch it first (e.g. git fetch forgejo)" >&2
  exit 2
fi

HEAD_SHA="$(git rev-parse --short HEAD)"
BASE_SHA="$(git rev-parse --short "$BASE_REF")"
FULL_BASE="$(git rev-parse "$BASE_REF")"
FULL_HEAD="$(git rev-parse HEAD)"
MB="$(git merge-base "$BASE_REF" HEAD 2>/dev/null || true)"

FAILURES=0
fail() { echo "::error::base-integrity: $1"; FAILURES=$((FAILURES + 1)); }

echo "check-base-integrity: base=$BASE_REF ($BASE_SHA) head=$HEAD_SHA"
if [[ -z "$MB" ]]; then
  echo "  merge-base: NONE (unrelated histories)"
else
  echo "  merge-base: $(git rev-parse --short "$MB")"
fi

TMPDIR_RUN="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_RUN"' EXIT

sorted_unique() { grep -v '^$' | sort -u; }

# ---------------------------------------------------------------------------
# 1. --ancestry (GATE)
# ---------------------------------------------------------------------------
if [[ "$RUN_ANCESTRY" -eq 1 ]]; then
  if [[ "$FULL_BASE" == "$FULL_HEAD" ]]; then
    echo "[ancestry] PASS: head is identical to $BASE_REF (nothing to merge)"
  elif git merge-base --is-ancestor "$FULL_BASE" "$FULL_HEAD" 2>/dev/null; then
    echo "[ancestry] PASS: $BASE_REF ($BASE_SHA) is an ancestor of HEAD ($HEAD_SHA)"
  else
    if [[ -z "$MB" ]]; then
      fail "[ancestry] HEAD ($HEAD_SHA) shares no history with $BASE_REF ($BASE_SHA) — orphan/unrelated branch, cannot be merged. Rebuild it on top of the base (cherry-pick or rebase --onto) instead of merging it."
    else
      fail "[ancestry] HEAD ($HEAD_SHA) does not descend from $BASE_REF ($BASE_SHA); they diverged at $(git rev-parse --short "$MB"). Rebase onto the base before opening the PR."
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 2. --tree-drift (GATE)
# ---------------------------------------------------------------------------
if [[ "$RUN_DRIFT" -eq 1 ]]; then
  # Files the merge would drop: present in base, absent in head.
  git diff --diff-filter=D --name-only "$FULL_BASE" "$FULL_HEAD" | sorted_unique > "$TMPDIR_RUN/total" || true
  # Files this branch deletes on purpose, relative to its own merge base.
  if [[ -n "$MB" ]]; then
    git diff --diff-filter=D --name-only "$MB" "$FULL_HEAD" | sorted_unique > "$TMPDIR_RUN/owned" || true
  else
    : > "$TMPDIR_RUN/owned"
  fi
  comm -23 "$TMPDIR_RUN/total" "$TMPDIR_RUN/owned" > "$TMPDIR_RUN/drift" || true
  DRIFT_COUNT="$(grep -c . "$TMPDIR_RUN/drift" || true)"

  if [[ "$DRIFT_COUNT" -eq 0 ]]; then
    echo "[tree-drift] PASS: merging HEAD deletes no file that $BASE_REF has and this branch did not delete itself"
  else
    echo "[tree-drift] $DRIFT_COUNT file(s) would be deleted by the merge:"
    sed 's/^/    - /' "$TMPDIR_RUN/drift" | head -40
    if [[ "$DRIFT_COUNT" -gt 40 ]]; then
      echo "    … $((DRIFT_COUNT - 40)) more"
    fi
    if [[ -z "$MB" ]]; then
      fail "[tree-drift] $DRIFT_COUNT file(s) that $BASE_REF has are absent from HEAD; with no merge base the merge cannot tell deletions from missing history. Rebuild the branch on top of the base."
    else
      fail "[tree-drift] $DRIFT_COUNT file(s) present in $BASE_REF are absent from HEAD without a corresponding deletion on this branch — merging would revert base work. Rebase onto $BASE_REF and re-check."
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 3. --stale (SIGNAL — never changes the exit code)
# ---------------------------------------------------------------------------
if [[ "$RUN_STALE" -eq 1 ]]; then
  BEHIND="$(git rev-list --count "$FULL_HEAD..$FULL_BASE" 2>/dev/null || echo '?')"
  AHEAD="$(git rev-list --count "$FULL_BASE..$FULL_HEAD" 2>/dev/null || echo '?')"
  echo "[stale] head is $AHEAD commit(s) ahead of $BASE_REF and $BEHIND behind"

  if [[ -n "$MB" ]]; then
    # Files changed on the base since the fork point: the branch never saw them.
    git diff --name-only "$MB" "$FULL_BASE" | sorted_unique > "$TMPDIR_RUN/base_changed" || true
    # Files changed by this branch since the fork point.
    git diff --name-only "$MB" "$FULL_HEAD" | sorted_unique > "$TMPDIR_RUN/head_changed" || true
    comm -12 "$TMPDIR_RUN/base_changed" "$TMPDIR_RUN/head_changed" > "$TMPDIR_RUN/overlap" || true
    OVERLAP="$(grep -c . "$TMPDIR_RUN/overlap" || true)"

    if [[ "$OVERLAP" -eq 0 ]]; then
      echo "[stale] SIGNAL: no file overlap with base changes since the fork point (low conflict risk)"
    else
      echo "::warning::base-integrity: $OVERLAP file(s) changed on BOTH this branch and $BASE_REF since $(git rev-parse --short "$MB") — conflict candidates, resolve by rebasing now:"
      sed 's/^/    * /' "$TMPDIR_RUN/overlap" | head -40
      if [[ "$OVERLAP" -gt 40 ]]; then
        echo "    … $((OVERLAP - 40)) more"
      fi
    fi
  else
    echo "::warning::base-integrity: no merge base, so overlap cannot be computed; the branch is built on unrelated history."
  fi
fi

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
if [[ "$FAILURES" -eq 0 ]]; then
  echo "PASS: base integrity holds against $BASE_REF ($BASE_SHA)"
  exit 0
fi
echo "FAIL: $FAILURES base-integrity problem(s) against $BASE_REF ($BASE_SHA)"
exit 1
