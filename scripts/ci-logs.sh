#!/usr/bin/env bash
# ci-logs — fetch logs for a Forgejo Actions job (read-only).
#
# Primary: fj-ex (scrapes UI; covers the jobs endpoint where tea 404s — T1/L6).
# Fallback (list-only): scripts/gt-forgejo.sh api "repos/$REPO/actions/runs?limit=..."
# (read-only runs list; gt run NOT usable — upstream gap gitea/cli#53).
#
# Usage:
#   ./scripts/ci-logs.sh [--repo owner/repo] [--latest | --run-index RUN_ID]
#                        [--job-index N] [--step NAME]
#
# NOTE (measured 2026-11-25): --run-index takes a RUN ID, not a 0-based index —
# it is forwarded verbatim to `fj-ex actions logs job --run-index`, which builds
# /actions/runs/<value>/. Passing 1 fetches run #1. Also, --latest 404s while the
# newest run is still in progress (its job logs do not exist yet), so pass an
# explicit finished run id when chasing a failure you just saw in the UI.
#   ./scripts/ci-logs.sh --dry-run [--repo owner/repo] [--latest]
#
# zsh-safe invocation:
#   ./scripts/ci-logs.sh --repo "forgejo_admin/athanor" --latest --job-index 0 | less
#
# Prints log text to stdout; names only, never secret values.
set -euo pipefail

REPO=""
RUN_INDEX=""
JOB_INDEX=0
STEP=""
DRY_RUN=0

usage() {
  sed -n '2,/^set /p' "$0" | sed 's/^# \{0,1\}//'
}

derive_repo() {
  if [ -n "${TEA_FORGEJO_REPO:-}" ]; then
    printf '%s\n' "$TEA_FORGEJO_REPO"
    return 0
  fi
  git config --get remote.forgejo.url 2>/dev/null | sed -E 's#.*[:/]([^/]+/[^/]+?)(\.git)?$#\1#' || true
}

while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO="${2:-}"; shift 2 ;;
    --run-index) RUN_INDEX="${2:-}"; shift 2 ;;
    --latest) shift ;; # default selector; accepted for symmetry with ci-watch
    --job-index) JOB_INDEX="${2:-0}"; shift 2 ;;
    --step) STEP="${2:-}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ci-logs: unknown flag: $1 (see --help)" >&2; exit 2 ;;
  esac
done

if [ -z "$REPO" ]; then
  REPO="$(derive_repo)"
fi
if [ -z "$REPO" ]; then
  echo "ci-logs: no repo: pass --repo owner/repo or set TEA_FORGEJO_REPO" >&2
  exit 2
fi

RUN_SELECTOR=()
if [ -n "$RUN_INDEX" ]; then
  RUN_SELECTOR=(--run-index "$RUN_INDEX")
else
  RUN_SELECTOR=(--latest)
fi

FJ_EX="${FJ_EX_BIN:-fj-ex}"
FORGEJO_URL="${FORGEJO_URL:-https://forgejo.athanor.local}"

logs_cmd=("$FJ_EX" actions logs job -H "$FORGEJO_URL" --repo "$REPO" "${RUN_SELECTOR[@]}" --job-index "$JOB_INDEX")
if [ -n "$STEP" ]; then
  logs_cmd+=(--step "$STEP")
fi

if [ "$DRY_RUN" -eq 1 ]; then
  printf 'FORGEJO_URL=%s ' "$FORGEJO_URL"
  printf '%q ' "${logs_cmd[@]}"
  printf '\n# fallback (list-only; gt run unusable — gitea/cli#53): ./scripts/gt-forgejo.sh api "repos/%s/actions/runs?limit=20"\n' "$REPO"
  exit 0
fi

if ! command -v "$FJ_EX" >/dev/null 2>&1; then
  echo "ci-logs: $FJ_EX not found (mise: cargo-install forgejo-cli-ex 0.1.12)" >&2
  echo "ci-logs: human-gated first step: fj-ex auth login -H $FORGEJO_URL" >&2
  exit 2
fi

if ! FORGEJO_URL="$FORGEJO_URL" "${logs_cmd[@]}"; then
  rc=$?
  echo "ci-logs: fj-ex failed (rc=$rc); list-only fallback: ./scripts/gt-forgejo.sh api \"repos/$REPO/actions/runs?limit=20\"" >&2
  exit "$rc"
fi
