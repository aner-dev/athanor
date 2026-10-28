#!/usr/bin/env bash
# ci-rerun-failed — re-run only the failed jobs of a Forgejo Actions run.
#
# MUTATES CI STATE (queues a re-run). Default mode is --dry-run (prints the
# command, touches nothing). A live re-run requires an explicit flag and counts
# as fix attempt N of MAX_FIX_ATTEMPTS=2 — the loop never runs a 3rd attempt.
#
# Usage:
#   ./scripts/ci-rerun-failed.sh [--repo owner/repo] [--latest | --run-index INDEX]
#                                [--workflow NAME] [--attempt N] [--dry-run] [--live]
#
# zsh-safe invocation:
#   ./scripts/ci-rerun-failed.sh --repo "forgejo_admin/athanor" --latest --dry-run
#   ./scripts/ci-rerun-failed.sh --repo "forgejo_admin/athanor" --latest --attempt 1 --live
#
# Exit codes: 0 queued, 1 fj-ex failure, 2 usage/auth/attempt-budget refusal.
set -euo pipefail

MAX_FIX_ATTEMPTS=2

REPO=""
RUN_INDEX=""
WORKFLOW=""
ATTEMPT=1
DRY_RUN=1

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
    --latest) shift ;;
    --workflow) WORKFLOW="${2:-}"; shift 2 ;;
    --attempt) ATTEMPT="${2:-1}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --live) DRY_RUN=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ci-rerun-failed: unknown flag: $1 (see --help)" >&2; exit 2 ;;
  esac
done

if [ -z "$REPO" ]; then
  REPO="$(derive_repo)"
fi
if [ -z "$REPO" ]; then
  echo "ci-rerun-failed: no repo: pass --repo owner/repo or set TEA_FORGEJO_REPO" >&2
  exit 2
fi

if ! printf '%s' "$ATTEMPT" | grep -qE '^[0-9]+$' || [ "$ATTEMPT" -lt 1 ] || [ "$ATTEMPT" -gt "$MAX_FIX_ATTEMPTS" ]; then
  echo "ci-rerun-failed: REFUSED — attempt $ATTEMPT outside 1..$MAX_FIX_ATTEMPTS (STOP + alert to ntfy athanor-ci, report blocked)" >&2
  exit 2
fi

RUN_SELECTOR=()
if [ -n "$RUN_INDEX" ]; then
  if [ -n "$WORKFLOW" ]; then
    echo "ci-rerun-failed: --workflow only filters --latest, not --run-index" >&2
    exit 2
  fi
  RUN_SELECTOR=(--run-index "$RUN_INDEX")
else
  RUN_SELECTOR=(--latest)
  if [ -n "$WORKFLOW" ]; then
    RUN_SELECTOR+=(--workflow "$WORKFLOW")
  fi
fi

FJ_EX="${FJ_EX_BIN:-fj-ex}"
FORGEJO_URL="${FORGEJO_URL:-https://forgejo.athanor.local}"

rerun_cmd=("$FJ_EX" actions rerun -H "$FORGEJO_URL" --repo "$REPO" "${RUN_SELECTOR[@]}" --failed-only)

if [ "$DRY_RUN" -eq 1 ]; then
  printf '# attempt %s of %s (dry-run: touches nothing)\n' "$ATTEMPT" "$MAX_FIX_ATTEMPTS"
  printf 'FORGEJO_URL=%s ' "$FORGEJO_URL"
  printf '%q ' "${rerun_cmd[@]}"
  printf '\n# live form requires --live: append --live --attempt %s\n' "$ATTEMPT"
  exit 0
fi

if ! command -v "$FJ_EX" >/dev/null 2>&1; then
  echo "ci-rerun-failed: $FJ_EX not found (mise: cargo-install forgejo-cli-ex 0.1.12)" >&2
  exit 2
fi

echo "ci-rerun-failed: attempt $ATTEMPT of $MAX_FIX_ATTEMPTS: re-running failed jobs of $REPO"
if ! FORGEJO_URL="$FORGEJO_URL" "${rerun_cmd[@]}"; then
  rc=$?
  echo "ci-rerun-failed: fj-ex rerun failed (rc=$rc)" >&2
  exit 1
fi
echo "ci-rerun-failed: re-run queued (attempt $ATTEMPT of $MAX_FIX_ATTEMPTS)"
