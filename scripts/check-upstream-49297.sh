#!/usr/bin/env bash
# check-upstream-49297.sh — report-only watcher for cilium/cilium#49297.
#
# Purpose: tell the human whether the upstream Gateway 403 bug (identity 8->2
# Denied) is resolved, so the standing revert order in
# odd/tasks/fix-gateway-403.md can run. This script never reverts anything.
#
# Usage:
#   ./scripts/check-upstream-49297.sh
#   mise run upstream:cilium-49297
#
# Rate limits: unauthenticated GitHub API allows 60 req/hr. A daily or weekly
# cron (or a manual run) is plenty. Set GH_TOKEN to raise the quota; the
# script works without it.
#
# Exit codes: 0 = check completed (whatever the verdict); 2 = GitHub API
# unreachable (could not determine state).

set -euo pipefail

ISSUE_API="https://api.github.com/repos/cilium/cilium/issues/49297"
ISSUE_URL="https://github.com/cilium/cilium/issues/49297"

curl_args=(-sS --max-time 20 -H "Accept: application/vnd.github+json")
if [[ -n "${GH_TOKEN:-}" ]]; then
  curl_args+=(-H "Authorization: Bearer ${GH_TOKEN}")
fi

echo "=== Upstream: cilium/cilium#49297 ==="
payload="$(curl "${curl_args[@]}" "$ISSUE_API" 2>/dev/null)" || {
  echo "ERROR: could not reach the GitHub API (network or rate limit?)."
  echo "No state determined — try again later, optionally with GH_TOKEN set."
  exit 2
}

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required (mise has it)."; exit 2; }

state="$(printf '%s' "$payload" | jq -r '.state // "unknown"')"
title="$(printf '%s' "$payload" | jq -r '.title // "unknown"')"
updated="$(printf '%s' "$payload" | jq -r '.updated_at // "unknown"')"
milestone="$(printf '%s' "$payload" | jq -r '.milestone.title // "none (closed state alone will NOT name the fix release)"')"

echo "title:     $title"
echo "state:     $state"
echo "updated:   $updated"
echo "milestone: $milestone"
echo "url:       $ISSUE_URL"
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
  exit 0
elif [[ "$state" == "closed" ]]; then
  echo "VERDICT: UPSTREAM CLOSED — run the standing revert order in"
  echo "odd/tasks/fix-gateway-403.md: confirm the fix release is the one"
  echo "running live AND staging curls stay green AFTER the revert."
  echo "Do NOT auto-revert."
  exit 0
else
  echo "VERDICT: UNKNOWN STATE ('$state') — check $ISSUE_URL manually."
  exit 2
fi
