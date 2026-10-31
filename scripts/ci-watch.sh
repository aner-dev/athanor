#!/usr/bin/env bash
# ci-watch — poll a Forgejo Actions run until it concludes.
#
# Read-only: never triggers, reruns, or mutates CI state.
#
# Usage:
#   ./scripts/ci-watch.sh [--repo owner/repo] [--run-index INDEX_OR_ID | --latest]
#                          [--interval SECS] [--timeout SECS]
#   ./scripts/ci-watch.sh [--repo owner/repo] <SHA|INDEX_OR_ID> [--interval SECS]
#                          (SHA = full or 7+ hex prefix; resolved to the latest
#                          run with that commit_sha via the gt API)
#   ./scripts/ci-watch.sh --dry-run [--repo owner/repo] [--latest]
#
# Numeric selectors match the run id OR index_in_repo (the gt runs list
# carries both); an unmatched selector exits 2 naming repo + selector.
#
# zsh-safe invocation (quote the substitution, split explicitly):
#   repo="$(./scripts/ci-watch.sh --print-repo)"; ./scripts/ci-watch.sh --repo "$repo" --latest
#
# Exit codes: 0 success, 1 failure/cancelled/timed-out, 2 usage or auth error.
set -euo pipefail

REPO=""
RUN_INDEX=""
SHA=""
POSITIONAL=""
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
    -*) echo "ci-watch: unknown flag: $1 (see --help)" >&2; exit 2 ;;
    *) if [ -n "$POSITIONAL" ]; then echo "ci-watch: extra positional: $1" >&2; exit 2; fi
       POSITIONAL="$1"; shift ;;
  esac
done

# Positional <SHA|INDEX_OR_ID>: numeric -> run id or index_in_repo;
# hex (7-40 chars) -> commit SHA
# SHA resolved to the latest run carrying it (SHA->run via the gt API:
# /repos/{owner}/{repo}/actions/runs exposes commit_sha + id + index_in_repo;
# the fj-ex runs table carries no SHA, so gt api is the resolver here).
if [ -n "${POSITIONAL:-}" ]; then
  if printf '%s' "$POSITIONAL" | grep -qE '^[0-9]+$'; then
    RUN_INDEX="$POSITIONAL"
  elif printf '%s' "$POSITIONAL" | grep -qE '^[0-9a-f]{7,40}$'; then
    SHA="$POSITIONAL"
  else
    echo "ci-watch: positional must be a run index or a commit SHA: $POSITIONAL" >&2
    exit 2
  fi
fi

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

GT_WRAPPER="${GT_WRAPPER:-$(dirname "$0")/gt-forgejo.sh}"
USE_GT_API_VIEW=0
RUN_SELECTOR=()
# SHA resolution (read-only, gt API): latest run whose commit_sha starts
# with the prefix. Prints index or fails with a listed-candidates message.
if [ -n "$SHA" ]; then
  if [ -n "$RUN_INDEX" ] || [ "$LATEST" -eq 1 ]; then
    echo "ci-watch: pass either a SHA or --run-index/--latest, not both" >&2
    exit 2
  fi
  if ! command -v jq >/dev/null 2>&1; then
    echo "ci-watch: jq not found (SHA resolution needs gt api + jq)" >&2
    exit 2
  fi
  runs_json="$("$GT_WRAPPER" api "repos/$REPO/actions/runs?limit=100" 2>/dev/null)" || {
    echo "ci-watch: SHA resolution failed (gt API unreachable)" >&2
    exit 2
  }
  RUN_INDEX="$(printf '%s' "$runs_json" | jq -r --arg sha "$SHA" '
    [.workflow_runs[] | select((.commit_sha // "") | startswith($sha))]
    | if length == 0 then empty else (max_by(.index_in_repo) | .index_in_repo) end
  ' 2>/dev/null)" || true
  if [ -z "$RUN_INDEX" ]; then
    echo "ci-watch: no run found for SHA prefix $SHA in $REPO" >&2
    exit 2
  fi
  echo "ci-watch: SHA $SHA -> run index $RUN_INDEX"
fi
if [ -n "$RUN_INDEX" ]; then
  # fj-ex `actions runs` has no run selector: poll an indexed run through
  # the gt API runs list filtered to that index (read-only). Per-job truth
  # still comes from fj-ex (staleness guard below); per-job logs need fj-ex
  # regardless of client.
  if ! command -v jq >/dev/null 2>&1; then
    echo "ci-watch: jq not found (indexed-run view needs gt api + jq)" >&2
    exit 2
  fi
  USE_GT_API_VIEW=1
elif [ "$LATEST" -eq 1 ]; then
  RUN_SELECTOR=(--latest)
else
  echo "ci-watch: pass --latest or --run-index INDEX" >&2
  exit 2
fi

# Single-run view over the gt API runs list (read-only). Emits the one
# workflow_runs entry whose index_in_repo OR id matches; empty object when
# the selector is absent from the fetched page.
view_indexed_run() {
  "$GT_WRAPPER" api "repos/$REPO/actions/runs?limit=100" 2>/dev/null \
    | jq --argjson index "$RUN_INDEX" \
      '.workflow_runs | map(select(.index_in_repo == $index or .id == $index)) | .[0] // {}'
}

# Fail fast on an unresolvable numeric selector (read-only, one gt API
# fetch): exit 2 naming repo + selector instead of polling a ghost index
# and exiting 0 as "inconclusive". Skipped for --dry-run (no fetch).
if [ "$USE_GT_API_VIEW" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
  if ! command -v jq >/dev/null 2>&1; then
    echo "ci-watch: jq not found (selector check needs gt api + jq)" >&2
    exit 2
  fi
  _runs_json="$("$GT_WRAPPER" api "repos/$REPO/actions/runs?limit=100" 2>/dev/null)" || {
    echo "ci-watch: selector check failed (gt API unreachable) for selector $RUN_INDEX in $REPO" >&2
    exit 2
  }
  _match_index="$(printf '%s' "$_runs_json" | jq -r --argjson index "$RUN_INDEX" \
    '[.workflow_runs[] | select(.index_in_repo == $index or .id == $index)] | if length == 0 then empty else .[0].index_in_repo end' 2>/dev/null)" || true
  if [ -z "${_match_index:-}" ]; then
    echo "ci-watch: no run found for selector $RUN_INDEX in $REPO (not in the fetched page)" >&2
    exit 2
  fi
  RESOLVED_INDEX="$_match_index"
fi

FJ_EX="${FJ_EX_BIN:-fj-ex}"
FORGEJO_URL="${FORGEJO_URL:-https://forgejo.athanor.local}"

if [ "$USE_GT_API_VIEW" -eq 1 ]; then
  runs_cmd=(view_indexed_run)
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
  # The gt API view emits the selected run entry as JSON; conclusion
  # words are matched against it below, while live per-job truth comes
  # from the fj-ex staleness guard (the run-level status can lag the jobs).
  out=""; rc=0
  out="$(FORGEJO_URL="$FORGEJO_URL" "${runs_cmd[@]}" 2>&1)" || rc=$?
  if printf '%s' "$out" | grep -qiE 'no stored.*cred|auth login|unauthori[sz]ed|cookie'; then
    echo "$out" >&2
    echo "ci-watch: not authenticated — human-gated: fj-ex auth login -H $FORGEJO_URL" >&2
    exit 2
  fi
  printf '%s\n' "$out"
  # NOTE: grep finds nothing on table output (no `status:` key) -> `|| true`
  # keeps `set -euo pipefail` from killing the poll loop (fix L13).
  # Conclusion is matched against the full output so both table and
  # key/value formats conclude; state words are the only match source here.
  status="$(printf '%s' "$out" | grep -oiE '"?(status|conclusion)"?[[:space:]]*[:=][[:space:]]*"?[a-z_]+"?' | head -5 | tr '\n' ' '; true)"
  # Staleness guard: the run-level status can lag the jobs (it reported
  # run 310 `failure` while jobs were still running). Before concluding,
  # ask fj-ex for the live per-job table; any running/waiting job means
  # the run is in flight and the run-level verdict is stale.
  WATCH_INDEX_GUARD="${RESOLVED_INDEX:-$RUN_INDEX}"
  if [ -z "$WATCH_INDEX_GUARD" ]; then
    WATCH_INDEX_GUARD="$(FORGEJO_URL="$FORGEJO_URL" "$FJ_EX" actions runs -H "$FORGEJO_URL" --repo "$REPO" --latest --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["runs"][0]["runIndex"])' 2>/dev/null)" || true
  fi
  if [ -n "${WATCH_INDEX_GUARD:-}" ] && command -v "$FJ_EX" >/dev/null 2>&1; then
    if FORGEJO_URL="$FORGEJO_URL" "$FJ_EX" actions jobs -H "$FORGEJO_URL" --repo "$REPO" --run-index "$WATCH_INDEX_GUARD" 2>/dev/null | grep -qiE 'running|waiting'; then
      elapsed=$((elapsed + INTERVAL))
      if [ "$elapsed" -ge "$TIMEOUT" ]; then
        echo "ci-watch: timeout after ${TIMEOUT}s waiting for $REPO run" >&2
        exit 1
      fi
      sleep "$INTERVAL"
      continue
    fi
  fi
  if printf '%s' "$status $out" | grep -qiE '\bsuccess\b|\bconclusion[^\n]*success'; then
    echo "ci-watch: run concluded: success"
    exit 0
  fi
  if printf '%s' "$status $out" | grep -qiE '\bfailure\b|\bcancelled\b|\btimed_out\b|\baction_required\b|\bstale\b'; then
    echo "ci-watch: run concluded: failure" >&2
    # Corte (runbook forgejo-ci-self-healing §7-§9): the API exposes no
    # per-job durations, so the script prints the jobs table and the
    # classification procedure instead of inventing a verdict. Authority is
    # the per-job table, never the workflow-level duration (it lies).
    WATCH_INDEX="${RESOLVED_INDEX:-$RUN_INDEX}"
    if [ -z "$WATCH_INDEX" ]; then
      WATCH_INDEX="$(FORGEJO_URL="$FORGEJO_URL" "$FJ_EX" actions runs -H "$FORGEJO_URL" --repo "$REPO" --latest --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["runs"][0]["runIndex"])' 2>/dev/null)" || true
    fi
    if [ -n "${WATCH_INDEX:-}" ]; then
      FORGEJO_URL="$FORGEJO_URL" "$FJ_EX" actions jobs -H "$FORGEJO_URL" --repo "$REPO" --run-index "$WATCH_INDEX" 2>/dev/null || true
    fi
    cat >&2 <<'EOF'
ci-watch corte: open each failed job's log (ci-logs.sh --run-index N --job-index J):
  failed ~1s at Checkout, SAME job green at SAME SHA before/after -> INFRA FLAKE:
    ./scripts/ci-rerun-failed.sh --repo REPO --run-index N --attempt 1   (dry-run default; --live queues)
  failed >10s on a gate assertion -> CONTENT: fix in the branch, new commit.
  EVERY job ~1s two rounds in a row -> OUTAGE: STOP, platform, report.
EOF
    exit 1
  fi
  if [ "$rc" -ne 0 ]; then
    printf '%s\n' "$out" >&2
    echo "ci-watch: run query failed without a conclusive status (see above)" >&2
    exit 2
  fi
  elapsed=$((elapsed + INTERVAL))
  if [ "$elapsed" -ge "$TIMEOUT" ]; then
    echo "ci-watch: timeout after ${TIMEOUT}s waiting for $REPO run" >&2
    exit 1
  fi
  sleep "$INTERVAL"
done
