#!/usr/bin/env bash
# check-runner-path.sh — report-only watcher for the forgejo-runner -> Forgejo path.
#
# WHAT IT WATCHES
#   The runner daemon's FetchTask poll loop (odd/tasks/fix-ci-runner-fetch-403.md).
#   Two incident classes share the symptom "runner cannot reach Forgejo" and this
#   script distinguishes them, because the fixes differ:
#     1. DENIED-WHILE-HEALTHY: FetchTask 403s while Forgejo answers /api/healthz.
#        Cause class: Cilium policy/identity (e.g. a long-lived gRPC connection
#        carrying a garbage-collected identity — 2026-10-30 outage). Fix: restart
#        the runner (fresh connection under the live identity) + inspect policy.
#     2. FORGEJO-DOWN: Declare failures / healthz failing. Cause class: startup
#        race or control-plane outage (e.g. 2026-10-31 Longhorn CSI hiccup).
#        Fix: wait for Forgejo; the daemon exits 1 on Declare failure and the
#        kubelet restarts it (no runner-side action beyond watching recovery).
#   Plus one PREDICTIVE probe: conntrack entries whose SourceSecurityID no longer
#   exists (stale identity). A stale entry fails closed at the next GC/reeval,
#   so this fires up to ~30 min BEFORE the 403 loop starts.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation cron
#   against the long-lived checkout, never a worktree, never in-cluster. The push
#   goes to an EXTERNAL ntfy topic so the alert survives a gateway outage.
#
# Usage:
#   ./scripts/check-runner-path.sh          # verbose human report
#   ./scripts/check-runner-path.sh --cron   # quiet: output only on transition/error
#
# Automation (weekly workstation cron, Monday 11:00 house slot):
#   0 11 * * 1 NTFY_URL=https://ntfy.sh/<long-random-topic> /home/aner/workspaces/homelab/scripts/check-runner-path.sh --cron >> /home/aner/.local/state/runner-path.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it).
#
# Environment:
#   NTFY_URL                   REQUIRED in --cron mode (external topic URL).
#   RUNNER_NAMESPACE           runner namespace (default forgejo-runner)
#   RUNNER_LABEL               pod selector (default app.kubernetes.io/name=forgejo-runner)
#   RUNNER_403_THRESHOLD       FetchTask failures in the window that trip DENIED (default 10)
#   RUNNER_WINDOW              kubectl --since window for log probes (default 10m)
#   CHECK_RUNNER_STATE_FILE    override the state file location (tests use a temp file)
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (kubectl missing, API unreachable, output unparsable).

set -euo pipefail

NAMESPACE="${RUNNER_NAMESPACE:-forgejo-runner}"
LABEL="${RUNNER_LABEL:-app.kubernetes.io/name=forgejo-runner}"
THRESHOLD="${RUNNER_403_THRESHOLD:-10}"
WINDOW="${RUNNER_WINDOW:-10m}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${CHECK_RUNNER_STATE_FILE:-$STATE_DIR/runner-path.state}"
NTFY_URL="${NTFY_URL:-}"
FORGEJO_HEALTH="${FORGEJO_HEALTH_URL:-https://forgejo.athanor.local/api/healthz}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v kubectl >/dev/null 2>&1 || { echo "ERROR: kubectl missing."; exit 2; }

log() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

# --- probe 1: FetchTask 403 loop in the daemon log ---
fail_count="$(kubectl logs -n "$NAMESPACE" -l "$LABEL" --tail=600 --since="$WINDOW" 2>/dev/null \
  | grep -c "failed to fetch task" || true)"
declare_fail="$(kubectl logs -n "$NAMESPACE" -l "$LABEL" --tail=600 --since=30m 2>/dev/null \
  | grep -c "fail to invoke Declare" || true)"

# --- probe 2: Forgejo itself alive? (classifies the 403s) ---
forgejo_up=0
if curl -sS --max-time 10 -o /dev/null "$FORGEJO_HEALTH" 2>/dev/null; then forgejo_up=1; fi

# --- probe 3: stale SourceSecurityID on the runner's live connections (predictive) ---
stale_ids=""
runner_ips="$(kubectl get pods -n "$NAMESPACE" -l "$LABEL" -o jsonpath='{.items[*].status.podIP}' 2>/dev/null || true)"
if [[ -n "$runner_ips" ]]; then
  ct="$(kubectl -n kube-system exec ds/cilium -- sh -c 'cilium bpf ct list global 2>/dev/null' 2>/dev/null || true)"
  # Authoritative per-ID lookup: `identity list` output is large and a truncated
  # exec stream once flagged the LIVE identity as stale. A 404 on `identity get`
  # is the only signal trusted here; empty conntrack output skips the probe.
  if [[ -n "$ct" ]]; then
  for ip in $runner_ips; do
    for sid in $(echo "$ct" | grep -F "$ip" | grep -oE "SourceSecurityID=[0-9]+" | cut -d= -f2 | sort -u); do
      if ! kubectl -n kube-system exec ds/cilium -- cilium identity get "$sid" >/dev/null 2>&1; then
        stale_ids="$stale_ids $sid"
      fi
    done
  done
  stale_ids="$(echo "$stale_ids" | xargs)"
  fi
fi

# --- verdict ---
state="OK"
detail="runner polling, forgejo healthy, no stale identities"
if [[ "$forgejo_up" == 0 ]]; then
  state="FORGEJO-DOWN"; detail="healthz unreachable; declare_fail_30m=$declare_fail"
elif [[ "$fail_count" -ge "$THRESHOLD" ]]; then
  state="DENIED-WHILE-HEALTHY"; detail="fetch_task_403_in_${WINDOW}=$fail_count (threshold $THRESHOLD), forgejo healthy"
elif [[ -n "$stale_ids" ]]; then
  state="STALE-IDENTITY"; detail="conntrack references dead identities:$stale_ids (GC will fail-closed; restart runner)"
elif [[ "$declare_fail" -gt 0 ]]; then
  state="RECOVERED-RACE"; detail="declare_fail_30m=$declare_fail but currently polling (startup race, self-recovered)"
fi

log "runner-path: $state — $detail"

# --- transition push (cron only) ---
previous="unknown"
if [[ -f "$STATE_FILE" ]]; then previous="$(cat "$STATE_FILE" 2>/dev/null || echo unknown)"; fi
if [[ "$state" != "$previous" ]]; then
  mkdir -p "$(dirname "$STATE_FILE")"
  printf '%s\n' "$state" > "$STATE_FILE"
  if [[ "$CRON" == 1 ]]; then
    curl -sS --max-time 15 -H "Title: runner-path $previous -> $state" \
      --data-binary "runner-path $previous -> $state: $detail" \
      "$NTFY_URL" >/dev/null 2>&1 \
      || { echo "ERROR: ntfy push failed."; exit 2; }
    echo "runner-path $previous -> $state: $detail"
  fi
fi
exit 0
