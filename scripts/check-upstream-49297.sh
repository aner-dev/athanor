#!/usr/bin/env bash
# check-upstream-49297.sh — report-only watcher for cilium/cilium#49297.
#
# Purpose: tell the human whether the upstream Gateway 403 bug (identity 8->2
# Denied) is resolved, so the standing revert order in
# odd/tasks/fix-gateway-403.md can run. This script never reverts anything.
#
# Usage:
#   ./scripts/check-upstream-49297.sh          # verbose human report
#   ./scripts/check-upstream-49297.sh --cron   # quiet: output only on
#                                              # open->closed transition or error
#   mise run upstream:cilium-49297
#
# Automation (weekly workstation cron — see the guide):
#   0 11 * * 1 NTFY_URL=https://ntfy.sh/<long-random-topic> /home/aner/workspaces/homelab/scripts/check-upstream-49297.sh --cron >> /home/aner/.local/state/cilium-49297.log 2>&1
# NTFY_URL is mandatory for scheduled runs (the script exits 2 without it).
# Point cron at the long-lived checkout, never a worktree. Workstation cron,
# not in-cluster: the alert must survive the gateway being broken.
#
# Environment:
#   GH_TOKEN                optional, raises the GitHub API quota (works without it)
#   NTFY_URL                REQUIRED in --cron mode (e.g. https://ntfy.sh/<topic>):
#                           the transition alert is POSTed here. A silent cron
#                           without a push endpoint recreates the exact problem
#                           this watcher exists to solve, so cron refuses to run
#                           blind (loud exit 2). Optional for attended runs.
#   CHECK_49297_API_URL     override the API endpoint (tests use file:// fixtures)
#   CHECK_49297_STATE_FILE  override the state file location (tests use a temp file)
#
# Rate limits: unauthenticated GitHub API allows 60 req/hr. A weekly cron is plenty.
#
# Exit codes: 0 = check completed (whatever the verdict); 2 = GitHub API
# unreachable or response unparsable (cron will log the error output).

set -euo pipefail

ISSUE_API="${CHECK_49297_API_URL:-https://api.github.com/repos/cilium/cilium/issues/49297}"
ISSUE_URL="https://github.com/cilium/cilium/issues/49297"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${CHECK_49297_STATE_FILE:-$STATE_DIR/cilium-49297.state}"
NTFY_URL="${NTFY_URL:-}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then
  CRON=1
fi

if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  echo "A scheduled run with nowhere to push would fail silently — the exact"
  echo "failure this watcher exists to prevent. Export NTFY_URL (topic URL)"
  echo "in the crontab environment; the URL itself is runtime config and must"
  echo "never be committed to the repo."
  exit 2
fi

curl_args=(-sS --max-time 20 -H "Accept: application/vnd.github+json")
if [[ -n "${GH_TOKEN:-}" ]]; then
  curl_args+=(-H "Authorization: Bearer ${GH_TOKEN}")
fi

payload="$(curl "${curl_args[@]}" "$ISSUE_API" 2>/dev/null)" || {
  echo "ERROR: could not reach the issue API (network or rate limit?)."
  echo "No state determined — try again later, optionally with GH_TOKEN set."
  exit 2
}

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required (mise has it)."; exit 2; }

state="$(printf '%s' "$payload" | jq -r '.state // empty')" || {
  echo "ERROR: could not parse the API response as JSON."
  exit 2
}
if [[ -z "$state" ]]; then
  echo "ERROR: API response carries no .state field."
  exit 2
fi
title="$(printf '%s' "$payload" | jq -r '.title // "unknown"')"
updated="$(printf '%s' "$payload" | jq -r '.updated_at // "unknown"')"
milestone="$(printf '%s' "$payload" | jq -r '.milestone.title // "none (closed state alone will NOT name the fix release)"')"

previous="unknown"
if [[ -f "$STATE_FILE" ]]; then
  previous="$(cat "$STATE_FILE" 2>/dev/null || echo "unknown")"
fi

transition=0
if [[ "$previous" != "$state" ]]; then
  mkdir -p "$(dirname "$STATE_FILE")"
  printf '%s\n' "$state" > "$STATE_FILE"
  transition=1
fi

alert_closed() {
  cat <<EOF
ALERT: cilium/cilium#49297 is CLOSED.
  title:   $title
  updated: $updated
  url:     $ISSUE_URL
Run the standing revert order in odd/tasks/fix-gateway-403.md: confirm the
fix release is the one running live AND staging curls stay green AFTER the
revert. Do NOT auto-revert.
EOF
  if [[ -n "$NTFY_URL" ]]; then
    curl -sS --max-time 15 -d "cilium/cilium#49297 CLOSED — run the standing revert order (odd/tasks/fix-gateway-403.md)" \
      "$NTFY_URL" >/dev/null 2>&1 \
      && echo "(notification posted)" \
      || echo "WARNING: notification POST failed — this log line IS the alert."
  fi
}

if [[ "$state" == "closed" && "$transition" == 1 ]]; then
  alert_closed
  exit 0
fi

if [[ "$CRON" == 1 ]]; then
  # Quiet: steady-state open (or re-opened) prints nothing. Errors above
  # already printed and exited 2, so cron logs stay empty on green weeks.
  exit 0
fi

echo "=== Upstream: cilium/cilium#49297 ==="
echo "title:     $title"
echo "state:     $state"
echo "updated:   $updated"
echo "milestone: $milestone"
echo "url:       $ISSUE_URL"
echo "cached:    $previous -> $state"
echo

echo "=== Local Cilium version ==="
if command -v kubectl >/dev/null 2>&1 \
  && kubectl get ocirepository cilium-oci-chart -n flux-system >/dev/null 2>&1; then
  kubectl get ocirepository cilium-oci-chart -n flux-system \
    -o jsonpath='digested/ref: {.status.artifact.revision}{"\n"}' 2>/dev/null \
    || kubectl get ocirepository cilium-oci-chart -n flux-system
else
  echo "cluster unreachable (or chart object missing) — version unknown, investigate manually."
fi
echo

if [[ "$state" == "open" ]]; then
  echo "VERDICT: WORKAROUND STAYS — upstream issue still open."
else
  echo "VERDICT: UNKNOWN STATE ('$state') — check $ISSUE_URL manually."
  exit 2
fi
