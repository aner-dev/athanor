#!/usr/bin/env bash
# ci-watch — poll a Forgejo Actions run until it concludes.
#
# Read-only: never triggers, reruns, or mutates CI state.
#
# Usage:
#   ./scripts/ci-watch.sh [--repo owner/repo] [--run-index INDEX | --latest]
#                          [--interval SECS] [--timeout SECS]
#   ./scripts/ci-watch.sh --dry-run [--repo owner/repo] [--latest]
#
# zsh-safe invocation (quote the substitution, split explicitly):
#   repo="$(./scripts/ci-watch.sh --print-repo)"; ./scripts/ci-watch.sh --repo "$repo" --latest
#
# Exit codes: 0 success, 1 failure/cancelled/timed-out, 2 usage or auth error.
set -euo pipefail

REPO=""
RUN_INDEX=""
LATEST=0
INTERVAL=30
TIMEOUT=1800
DRY_RUN=0
PRINT_REPO=0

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
    --latest) LATEST=1; shift ;;
    --interval) INTERVAL="${2:-30}"; shift 2 ;;
    --timeout) TIMEOUT="${2:-1800}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --print-repo) PRINT_REPO=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ci-watch: unknown flag: $1 (see --help)" >&2; exit 2 ;;
  esac
done

if [ "$PRINT_REPO" -eq 1 ]; then
  derive_repo
  exit 0
fi

if [ -z "$REPO" ]; then
  REPO="$(derive_repo)"
fi
if [ -z "$REPO" ]; then
  echo "ci-watch: no repo: pass --repo owner/repo or set TEA_FORGEJO_REPO" >&2
  exit 2
fi

TEA_WRAPPER="${TEA_WRAPPER:-$(dirname "$0")/tea-forgejo.sh}"
USE_TEA_VIEW=0
RUN_SELECTOR=()
if [ -n "$RUN_INDEX" ]; then
  # fj-ex `actions runs` has no run selector: poll an indexed run through
  # tea, whose view endpoint resolves a run id (proven against run 283).
  USE_TEA_VIEW=1
elif [ "$LATEST" -eq 1 ]; then
  RUN_SELECTOR=(--latest)
else
  echo "ci-watch: pass --latest or --run-index INDEX" >&2
  exit 2
fi

FJ_EX="${FJ_EX_BIN:-fj-ex}"
FORGEJO_URL="${FORGEJO_URL:-https://forgejo.athanor.local}"

if [ "$USE_TEA_VIEW" -eq 1 ]; then
  runs_cmd=("$TEA_WRAPPER" actions runs view "$RUN_INDEX" --repo "$REPO")
else
  runs_cmd=("$FJ_EX" actions runs -H "$FORGEJO_URL" --repo "$REPO" "${RUN_SELECTOR[@]}")
fi

if [ "$DRY_RUN" -eq 1 ]; then
  printf 'FORGEJO_URL=%s ' "$FORGEJO_URL"
  printf '%q ' "${runs_cmd[@]}"
  printf '\n# poll every %ss, deadline %ss; concludes -> exit 0/1; read-only, no rerun\n' "$INTERVAL" "$TIMEOUT"
  exit 0
fi

if ! command -v "$FJ_EX" >/dev/null 2>&1; then
  echo "ci-watch: $FJ_EX not found (mise: cargo-install forgejo-cli-ex 0.1.12)" >&2
  echo "ci-watch: human-gated first step: fj-ex auth login -H $FORGEJO_URL" >&2
  exit 2
fi

elapsed=0
while :; do
  out="$(FORGEJO_URL="$FORGEJO_URL" "${runs_cmd[@]}" 2>&1)" || {
    echo "$out" >&2
    if printf '%s' "$out" | grep -qiE 'no stored.*cred|auth login|unauthori[sz]ed|cookie'; then
      echo "ci-watch: not authenticated — human-gated: fj-ex auth login -H $FORGEJO_URL" >&2
      exit 2
    fi
    exit 2
  }
  printf '%s\n' "$out"
  # NOTE: grep finds nothing on table output (no `status:` key) -> `|| true`
  # keeps `set -euo pipefail` from killing the poll loop (fix L13).
  # Conclusion is matched against the full output so both table and
  # key/value formats conclude; state words are the only match source here.
  status="$(printf '%s' "$out" | grep -oiE '"?(status|conclusion)"?[[:space:]]*[:=][[:space:]]*"?[a-z_]+"?' | head -5 | tr '\n' ' '; true)"
  if printf '%s' "$status $out" | grep -qiE '\bsuccess\b|\bconclusion[^\n]*success'; then
    echo "ci-watch: run concluded: success"
    exit 0
  fi
  if printf '%s' "$status $out" | grep -qiE '\bfailure\b|\bcancelled\b|\btimed_out\b|\baction_required\b|\bstale\b'; then
    echo "ci-watch: run concluded: failure (see ci-logs.sh)" >&2
    exit 1
  fi
  elapsed=$((elapsed + INTERVAL))
  if [ "$elapsed" -ge "$TIMEOUT" ]; then
    echo "ci-watch: timeout after ${TIMEOUT}s waiting for $REPO run" >&2
    exit 1
  fi
  sleep "$INTERVAL"
done
