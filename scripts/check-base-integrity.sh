#!/usr/bin/env bash
#
# check-base-integrity.sh — base-integrity gates for a pull-request branch (ADR-087).
#
# WHAT: answers three questions a branch must survive BEFORE review, using git only:
#
#   1. --ancestry   (GATE)   Does this branch share history with the base at all?
#                            An unrelated/orphan history is refused by git at merge time,
#                            so it fails here. Being merely BEHIND is NOT a gate failure —
#                            that is the --stale SIGNAL: forking from an older main is still
#                            mergeable, and gating distance would redden every long-lived
#                            branch the moment main moves.
#   2. --tree-drift (GATE)   Would the merge DELETE live files? Computed exactly with
#                            `git merge-tree --write-tree` (a real in-memory 3-way merge)
#                            minus the files this branch deleted on purpose relative to
#                            its own merge base.
#   3. --stale      (SIGNAL) How far behind is it, and which files did BOTH sides touch?
#                            Overlap — not distance — is the conflict predictor. Never fails.
#
# WHY merge-tree AND NOT A PLAIN DIFF: the naive formula ("files the base has that head
#   lacks") reports every file the base ADDED after the fork point as a merge deletion.
#   Measured on feat/desec-io (388 behind): 150 phantom deletions, when the real merge
#   drops none. A gate that cries wolf is a gate that gets switched off.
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
#   Default mode is --all. --base resolution order: explicit --base flag,
#   then $CI_BASE_REF (provider-agnostic hook, ADR-162), then the first
#   existing ref among forgejo/main, origin/main, main.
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

  --base <ref>    Base branch this PR targets (default: $CI_BASE_REF if set,
                  else the first existing ref among forgejo/main, origin/main, main)
  --ancestry      GATE: HEAD must share history with --base. An orphan/unrelated
                  history fails; being merely behind does not (it is the SIGNAL)
  --tree-drift    GATE: the in-memory merge must not delete files --base still has
                  that the branch did not delete itself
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

if [[ -z "$BASE_REF" && -n "${CI_BASE_REF:-}" ]]; then
  # Provider-agnostic hook (ADR-162): a public mirror has no forgejo/main, so
  # the workflow exports CI_BASE_REF (e.g. origin/main). Explicit --base wins.
  BASE_REF="$CI_BASE_REF"
fi
if [[ -z "$BASE_REF" ]]; then
  for candidate in forgejo/main origin/main main; do
    if git rev-parse --verify --quiet "${candidate}^{commit}" >/dev/null; then
      BASE_REF="$candidate"
      break
    fi
  done
fi
if [[ -z "$BASE_REF" ]]; then
  echo "check-base-integrity: no base ref found (tried \$CI_BASE_REF, forgejo/main, origin/main, main); pass --base <ref>" >&2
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

AHEAD="$(git rev-list --count "$FULL_BASE..$FULL_HEAD" 2>/dev/null || echo 0)"
BEHIND="$(git rev-list --count "$FULL_HEAD..$FULL_BASE" 2>/dev/null || echo 0)"

TMPDIR_RUN="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_RUN"' EXIT

sorted_unique() { grep -v '^$' | sort -u; }

# ---------------------------------------------------------------------------
# 1. --ancestry (GATE)
# ---------------------------------------------------------------------------
if [[ "$RUN_ANCESTRY" -eq 1 ]]; then
  if [[ -z "$MB" ]]; then
    HEAD_ROOT="$(git rev-list --max-parents=0 "$FULL_HEAD" 2>/dev/null | head -n 1 | cut -c1-7 || true)"
    BASE_ROOT="$(git rev-list --max-parents=0 "$FULL_BASE" 2>/dev/null | head -n 1 | cut -c1-7 || true)"
    fail "[ancestry] HEAD ($HEAD_SHA) shares NO history with $BASE_REF ($BASE_SHA): unrelated/orphan branch (head root ${HEAD_ROOT:-?}, base root ${BASE_ROOT:-?}). git refuses such a merge ('refusing to merge unrelated histories') — rebuild the branch on the base (cherry-pick or rebase --onto) instead of merging it."
  elif [[ "$FULL_BASE" == "$FULL_HEAD" ]]; then
    echo "[ancestry] PASS: HEAD is identical to $BASE_REF ($BASE_SHA)"
  elif [[ "$BEHIND" -eq 0 ]]; then
    echo "[ancestry] PASS: HEAD descends from $BASE_REF ($BASE_SHA; fork point $(git rev-parse --short "$MB"))"
  else
    echo "[ancestry] PASS: HEAD shares history with $BASE_REF (fork point $(git rev-parse --short "$MB"))"
    echo "[ancestry] note: HEAD is $BEHIND commit(s) behind $BASE_REF — rebase onto it (or merge it in) before the PR lands; --stale lists the overlapping files."
  fi
fi

# ---------------------------------------------------------------------------
# 2. --tree-drift (GATE)
# ---------------------------------------------------------------------------
if [[ "$RUN_DRIFT" -eq 1 ]]; then
  if [[ -z "$MB" ]]; then
    # Unrelated histories: git refuses the merge outright (ancestry reports the
    # same fact); list what the base has and the head lacks as evidence.
    git diff --diff-filter=D --name-only "$FULL_BASE" "$FULL_HEAD" | sorted_unique > "$TMPDIR_RUN/missing" || true
    MISSING_COUNT="$(grep -c . "$TMPDIR_RUN/missing" || true)"
    echo "[tree-drift] $MISSING_COUNT file(s) that $BASE_REF has are simply absent from HEAD (no merge base to compare against):"
    sed 's/^/    - /' "$TMPDIR_RUN/missing" | head -10
    if [[ "$MISSING_COUNT" -gt 10 ]]; then
      echo "    … $((MISSING_COUNT - 10)) more"
    fi
    fail "[tree-drift] cannot measure what the merge would remove: $BASE_REF and HEAD are unrelated histories and git refuses that merge. Rebuild the branch on top of the base."
  else
    # Exact answer: perform the merge in memory (git merge-tree — no worktree, no
    # index, no network) and read what it removes relative to the base. A non-zero
    # exit means the merge conflicts, which is still a real tree worth inspecting.
    MERGE_RC=0
    MERGE_OUT="$(git merge-tree --write-tree "$FULL_BASE" "$FULL_HEAD" 2>/dev/null)" || MERGE_RC=$?
    MERGE_TREE="$(printf '%s\n' "$MERGE_OUT" | head -n 1)"
    if [[ -z "$MERGE_TREE" ]] || ! git cat-file -e "${MERGE_TREE}^{tree}" 2>/dev/null; then
      fail "[tree-drift] git merge-tree could not compute the merge result (git $(git --version 2>/dev/null | awk '{print $3}'); --write-tree needs git 2.38+). Verify by hand: git merge-tree --write-tree $BASE_SHA $HEAD_SHA"
    else
      git diff --diff-filter=D --name-only "$FULL_BASE" "$MERGE_TREE" | sorted_unique > "$TMPDIR_RUN/merge_deleted" || true
      git diff --diff-filter=D --name-only "$MB" "$FULL_HEAD" | sorted_unique > "$TMPDIR_RUN/owned" || true
      comm -23 "$TMPDIR_RUN/merge_deleted" "$TMPDIR_RUN/owned" > "$TMPDIR_RUN/drift" || true
      DRIFT_COUNT="$(grep -c . "$TMPDIR_RUN/drift" || true)"
      OWNED_COUNT="$(grep -c . "$TMPDIR_RUN/owned" || true)"
      if [[ "$MERGE_RC" -ne 0 ]]; then
        echo "[tree-drift] note: the in-memory merge conflicts (exit $MERGE_RC); the deletion verdict below still holds for paths outside the conflict."
      fi
      if [[ "$DRIFT_COUNT" -eq 0 ]]; then
        echo "[tree-drift] PASS: the merge removes no file $BASE_REF still has (${OWNED_COUNT} intentional deletion(s) by this branch excluded)"
      else
        echo "[tree-drift] $DRIFT_COUNT file(s) would be deleted by the merge and were NOT deleted on purpose by this branch:"
        sed 's/^/    - /' "$TMPDIR_RUN/drift" | head -40
        if [[ "$DRIFT_COUNT" -gt 40 ]]; then
          echo "    … $((DRIFT_COUNT - 40)) more"
        fi
        fail "[tree-drift] merging HEAD into $BASE_REF would delete $DRIFT_COUNT file(s) this branch never deleted (compared against its own fork point $(git rev-parse --short "$MB")) — base work reverted. Rebase onto $BASE_REF and re-check."
      fi
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 3. --stale (SIGNAL — never changes the exit code)
# ---------------------------------------------------------------------------
if [[ "$RUN_STALE" -eq 1 ]]; then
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
