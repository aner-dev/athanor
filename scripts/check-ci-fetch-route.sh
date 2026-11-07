#!/usr/bin/env bash
# check-ci-fetch-route.sh — report-only watcher for the CI fetch route (LANE-C).
#
# WHAT IT WATCHES
#   The LANE-C workaround (odd/tasks/gateway-envoy-repair.md L43): server
#   DEFAULT_ACTIONS_URL + runner --url both pinned to the forgejo http
#   ClusterIP literal, plus the spec.clusterIP freeze. Three incident
#   classes share the symptom "CI cannot fetch code" and this script
#   distinguishes them, because the fixes differ:
#     1. PIN-DRIFT: the live ClusterIP no longer matches the pinned values
#        (Service recreated without the freeze, or freeze lost). Fix: re-pin
#        (or re-freeze) to the live IP, merge, re-run.
#     2. FETCH-FAILING: the runner daemon's `ls-remote` fails in-window
#        despite matching pins. Cause class: pod->ClusterIP leg or auth
#        regression (NOT the gateway — LANE-C bypasses it). Fix: read the
#        daemon log, compare against L43 evidence.
#     3. SCAN-STALLED: an ImageRepository stays NotReady with a dial/timeout
#        message (registry scan via gateway realm — the S3 leg LANE-C does
#        NOT cover). Fix: the staged second-dockerconfigjson-entry lane
#        (docs/til/2026-11-07-east-west-*.md), human-ordered.
#   Plus one EDGE-INFO probe: host-side gateway healthz. It classifies, it
#   does not accuse — EDGE-DOWN alone never blocks CI post-LANE-C, but a
#   revived edge means the LANE-C revert condition may hold.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation
#   cron against the long-lived checkout, never a worktree, never in-cluster.
#   The push goes to an EXTERNAL ntfy topic so the alert survives a gateway
#   or cluster outage.
#
# Usage:
#   ./scripts/check-ci-fetch-route.sh          # verbose human report
#   ./scripts/check-ci-fetch-route.sh --cron  # quiet: output only on transition/error
#
# Automation (daily while the LANE-C/gateway event unfolds; drop to the
# Monday 11:00 house slot once merged + edge fixed):
#   0 8 * * * NTFY_URL=https://ntfy.sh/homelab-ci-fetch-<unguessable> REPO_DIR=/home/aner/workspaces/homelab /home/aner/workspaces/homelab/scripts/check-ci-fetch-route.sh --cron >> /home/aner/.local/state/ci-fetch-route.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it).
#
# Environment:
#   NTFY_URL                 REQUIRED in --cron mode (external topic URL).
#   REPO_DIR                 checkout to read pinned values from
#                            (default /home/aner/workspaces/homelab — the
#                            long-lived checkout, never a worktree).
#   FORGEJO_NAMESPACE        Forgejo namespace (default forgejo).
#   RUNNER_NAMESPACE         runner namespace (default forgejo-runner).
#   FETCH_FAIL_THRESHOLD     `ls-remote failed` lines in the window that trip
#                            FETCH-FAILING (default 2).
#   LOG_WINDOW               kubectl --since window for the daemon log probe
#                            (default 15m).
#   CHECK_CIFETCH_STATE_FILE override the state file location (tests use temp).
# State file (line 1 is the verdict):
#   <STATE>
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (kubectl missing, API unreachable, output unparsable).

set -euo pipefail

REPO_DIR="${REPO_DIR:-/home/aner/workspaces/homelab}"
FORGEJO_NS="${FORGEJO_NAMESPACE:-forgejo}"
RUNNER_NS="${RUNNER_NAMESPACE:-forgejo-runner}"
THRESHOLD="${FETCH_FAIL_THRESHOLD:-2}"
WINDOW="${LOG_WINDOW:-15m}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${CHECK_CIFETCH_STATE_FILE:-$STATE_DIR/ci-fetch-route.state}"
NTFY_URL="${NTFY_URL:-}"
HEALTH_URL="${FORGEJO_HEALTH_URL:-https://forgejo.athanor.local/api/healthz}"
SVC="forgejo-forgejo-http"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v kubectl >/dev/null 2>&1 || { echo "ERROR: kubectl missing."; exit 2; }

log() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

# --- probe 1: pin vs live (pre-merge checkout has no pins -> SKIP, not fail) ---
pinned_freeze="$(grep -oE 'clusterIP:[[:space:]]*[0-9.]+' "$REPO_DIR/apps/forgejo/base/helm-release.yaml" 2>/dev/null | head -1 | grep -oE '[0-9.]+' || true)"
pinned_actions="$(grep -oE 'DEFAULT_ACTIONS_URL:[[:space:]]*"http://[0-9.:]+"' "$REPO_DIR/apps/forgejo/base/helm-release.yaml" 2>/dev/null | head -1 | grep -oE '[0-9.]+' | head -1 || true)"
pinned_url="$(grep -oE '\-\-url=http://[0-9.:]+/' "$REPO_DIR/apps/forgejo-runner/base/helm-release.yaml" 2>/dev/null | head -1 | grep -oE '[0-9.]+' | head -1 || true)"
live_ip="$(kubectl -n "$FORGEJO_NS" get svc "$SVC" -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)"

pin_state="SKIP"
pin_detail="pins absent in $REPO_DIR (pre-merge checkout)"
if [[ -n "$pinned_freeze" && -n "$pinned_actions" && -n "$pinned_url" && -n "$live_ip" ]]; then
  if [[ "$pinned_freeze" == "$live_ip" && "$pinned_actions" == "$live_ip" && "$pinned_url" == "$live_ip" ]]; then
    pin_state="OK"; pin_detail="pins=$live_ip live=$live_ip"
  else
    pin_state="DRIFT"
    pin_detail="freeze=$pinned_freeze actions=$pinned_actions url=$pinned_url live=$live_ip"
  fi
elif [[ -z "$live_ip" ]]; then
  pin_state="UNKNOWN"; pin_detail="live ClusterIP unreadable (API down?)"
fi

# --- probe 2: daemon fetch failures in-window ---
fail_count="$(kubectl logs -n "$RUNNER_NS" -l app.kubernetes.io/name=forgejo-runner --tail=600 --since="$WINDOW" 2>/dev/null \
  | grep -c "ls-remote failed" || true)"
if ! [[ "$fail_count" =~ ^[0-9]+$ ]]; then fail_count=0; fi

# --- probe 3: registry scans stalled (the S3 leg LANE-C does not cover) ---
stalled=""
imagerepos="$(kubectl get imagerepository -A -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name} {.status.conditions[?(@.type=="Ready")].status} {.status.conditions[?(@.type=="Ready")].message}{"\n"}{end}' 2>/dev/null || true)"
if [[ -n "$imagerepos" ]]; then
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    if grep -q "False" <<<"$line" && grep -qiE "timeout|dial|refused|i/o" <<<"$line"; then
      stalled="${stalled}${stalled:+, }$(awk '{print $1}' <<<"$line")"
    fi
  done <<<"$imagerepos"
fi

# --- probe 4: edge health (host-side; classifies, never accuses) ---
edge_up=0
if curl -sk --max-time 10 -o /dev/null "$HEALTH_URL" 2>/dev/null; then edge_up=1; fi

# --- verdict (worst wins) ---
state="OK"
detail="pins ${pin_state}, fetch_fail_${WINDOW}=${fail_count}, scans ok, edge_up=${edge_up}"
if [[ "$pin_state" == "DRIFT" ]]; then
  state="PIN-DRIFT"; detail="pinned/live ClusterIP mismatch: $pin_detail"
elif [[ "$fail_count" -ge "$THRESHOLD" ]]; then
  state="FETCH-FAILING"; detail="ls-remote failed x${fail_count} in ${WINDOW} (threshold $THRESHOLD); pins ${pin_state}"
elif [[ -n "$stalled" ]]; then
  state="SCAN-STALLED"; detail="ImageRepository not Ready (dial/timeout): $stalled"
elif [[ "$edge_up" == 0 ]]; then
  state="EDGE-DOWN"; detail="host-side gateway healthz unreachable; CI route pins ${pin_state}"
fi
if [[ "$pin_state" == "UNKNOWN" ]]; then
  # Live state unreadable: nothing below is trustworthy.
  state="UNKNOWN"; detail="$pin_detail"
fi

log "ci-fetch-route: $state — $detail"

# --- transition push (cron only) ---
previous="unknown"
if [[ -f "$STATE_FILE" ]]; then previous="$(head -n 1 "$STATE_FILE" 2>/dev/null || echo unknown)"; fi
if [[ -z "$previous" ]]; then previous="unknown"; fi

if [[ "$state" != "$previous" ]]; then
  mkdir -p "$(dirname "$STATE_FILE")"
  printf '%s\n' "$state" > "$STATE_FILE"
  if [[ "$CRON" == 1 ]]; then
    curl -sS --max-time 15 -H "Title: ci-fetch-route $previous -> $state" \
      --data-binary "ci-fetch-route $previous -> $state: $detail" \
      "$NTFY_URL" >/dev/null 2>&1 \
      || { echo "ERROR: ntfy push failed."; exit 2; }
    echo "ci-fetch-route $previous -> $state: $detail"
  fi
fi

# UNKNOWN with an unreachable API is exit 2 only when kubectl itself failed
# (contract: state undetermined). A parsed-but-empty API answer stays exit 0.
if [[ "$state" == "UNKNOWN" && -z "$live_ip" ]]; then
  if ! kubectl -n "$FORGEJO_NS" get svc "$SVC" >/dev/null 2>&1; then exit 2; fi
fi
exit 0
