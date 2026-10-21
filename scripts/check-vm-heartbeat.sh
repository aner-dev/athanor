#!/bin/bash
#
# check-vm-heartbeat.sh — the out-of-cluster witness of the metrics pipeline.
#
# WHAT IT WATCHES
#   The always-firing watchdog rule `VictoriaMetricsHeartbeat`
#   (infrastructure/controllers/extended/observability/victoriametrics/base/
#   observability/rules/heartbeat-watchdog-rule.yaml). The rule fires by
#   design; its SILENCE is the signal.
#
# WHY IT LIVES OUTSIDE THE CLUSTER
#   ADR-092 §5: a watchdog that dies with the cluster it monitors is not a
#   watchdog - it is a rule that looks like one. This script runs on the
#   host (cron), reads the plane's state through the Kubernetes API, and
#   pushes to an EXTERNAL topic (ntfy.sh), so the alert path does not share
#   a failure domain with the thing being watched
#   (docs/conventions/watcher-scripts.md, "Alert-path independence").
#
# WHAT IT PROVES
#   Two independent facts, both required:
#     1. the rule engine evaluated the watchdog recently
#        (vmalert /api/v1/rules: state=firing, lastEvaluationTime fresh),
#        which means the rule engine AND the datasource are alive;
#     2. the dispatcher holds the heartbeat as an active alert
#        (Alertmanager /api/v2/alerts), which means the alert path from the
#        rule to the notification engine is alive.
#   It does NOT prove that the phone received anything - that is the
#   internal ntfy's business, and it is out of the blast radius this
#   witness is meant to cover.
#
# CONTRACT (docs/conventions/watcher-scripts.md)
#   report-only | --cron quiet | transition state file | NTFY_URL mandatory
#   in --cron mode | no secrets in the repo.
#
# EXIT CODES (one documented deviation from the watcher standard)
#   0  heartbeat fresh, or a recovery/loss transition was pushed
#   1  heartbeat LOST (rule not firing, stale, or the plane unreachable) and
#      the loss was pushed to the external topic
#   2  misconfigured (no NTFY_URL in --cron mode, or kubectl missing)
#   DEVIATION: the standard maps an unreachable source to exit 2 ("state
#   could not be determined"). Here the unreachable source IS the failure
#   being watched - a cluster that cannot be reached cannot be asserting
#   anything - so an unreachable plane is exit 1 (lost), not exit 2.
#
# USAGE
#   check-vm-heartbeat.sh            # human-readable report, always prints
#   check-vm-heartbeat.sh --cron     # quiet unless the state changed
#
# ENVIRONMENT
#   NTFY_URL                     external topic URL (mandatory with --cron)
#   VM_HEARTBEAT_MAX_AGE_SECONDS freshness window for the rule evaluation
#                                (default 600 = 10 minutes, 20x the 30s
#                                evaluation interval)
#   VM_HEARTBEAT_NAMESPACE       namespace of the plane (default
#                                victoriametrics)

set -uo pipefail

ALERTNAME="VictoriaMetricsHeartbeat"
NAMESPACE="${VM_HEARTBEAT_NAMESPACE:-victoriametrics}"
VMALERT_SVC="vmalert-central-vmalert:8080"
ALERTMANAGER_SVC="vmalertmanager-vmalertmanager:9093"
MAX_AGE_SECONDS="${VM_HEARTBEAT_MAX_AGE_SECONDS:-600}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="$STATE_DIR/vm-heartbeat.state"

CRON=0
[[ "${1:-}" == "--cron" ]] && CRON=1

log() { [[ $CRON -eq 1 ]] || printf '%s\n' "$*"; }

fail_usage() {
  printf 'check-vm-heartbeat.sh: %s\n' "$*" >&2
  exit 2
}

command -v kubectl >/dev/null 2>&1 || fail_usage "kubectl not found"
if [[ $CRON -eq 1 && -z "${NTFY_URL:-}" ]]; then
  fail_usage "NTFY_URL is mandatory in --cron mode (a scheduled run with nowhere to push fails silently)"
fi

# ---------------------------------------------------------------------------
# 1. the rule engine: is the watchdog firing, and did it fire recently?
# ---------------------------------------------------------------------------
RULES_RAW="$(kubectl get --raw \
  "/api/v1/namespaces/$NAMESPACE/services/$VMALERT_SVC/proxy/api/v1/rules" 2>/dev/null)" || RULES_RAW=""

RULE_STATE=""
RULE_AGE=""
if [[ -n "$RULES_RAW" ]]; then
  RULE_STATE="$(printf '%s' "$RULES_RAW" | jq -r \
    --arg n "$ALERTNAME" \
    '[.data.groups[]?.rules[]? | select(.name == $n) | .state] | first // ""' 2>/dev/null)"
  RULE_EVAL="$(printf '%s' "$RULES_RAW" | jq -r \
    --arg n "$ALERTNAME" \
    '[.data.groups[]?.rules[]? | select(.name == $n) | .lastEvaluationTime] | first // ""' 2>/dev/null)"
  if [[ -n "$RULE_EVAL" && "$RULE_EVAL" != "null" ]]; then
    RULE_AGE=$(( $(date +%s) - $(date -d "$RULE_EVAL" +%s 2>/dev/null || echo 0) ))
  fi
fi

# ---------------------------------------------------------------------------
# 2. the dispatcher: does Alertmanager hold the heartbeat as active?
# ---------------------------------------------------------------------------
ALERTS_RAW="$(kubectl get --raw \
  "/api/v1/namespaces/$NAMESPACE/services/$ALERTMANAGER_SVC/proxy/api/v2/alerts" 2>/dev/null)" || ALERTS_RAW=""

AM_ACTIVE="false"
if [[ -n "$ALERTS_RAW" ]]; then
  AM_ACTIVE="$(printf '%s' "$ALERTS_RAW" | jq -r \
    --arg n "$ALERTNAME" \
    '[.[]? | select(.labels.alertname == $n) | select(.status.state == "active")] | length > 0' 2>/dev/null || echo false)"
fi

# ---------------------------------------------------------------------------
# verdict
# ---------------------------------------------------------------------------
VERDICT="fresh"
REASON=""
if [[ -z "$RULES_RAW" ]]; then
  VERDICT="lost"
  REASON="the rule engine is unreachable (kubectl get --raw failed or returned nothing)"
elif [[ "$RULE_STATE" != "firing" ]]; then
  VERDICT="lost"
  REASON="the watchdog rule '$ALERTNAME' is not firing (state=${RULE_STATE:-unknown})"
elif [[ -z "$RULE_AGE" || "$RULE_AGE" -gt "$MAX_AGE_SECONDS" ]]; then
  VERDICT="lost"
  REASON="the watchdog rule has not been evaluated for ${RULE_AGE:-unknown}s (limit ${MAX_AGE_SECONDS}s)"
elif [[ "$AM_ACTIVE" != "true" ]]; then
  VERDICT="lost"
  REASON="the dispatcher does not hold '$ALERTNAME' as an active alert"
fi

# ---------------------------------------------------------------------------
# transition push (once per transition, then quiet)
# ---------------------------------------------------------------------------
mkdir -p "$STATE_DIR" 2>/dev/null || true
PREV=""
[[ -f "$STATE_FILE" ]] && PREV="$(cat "$STATE_FILE" 2>/dev/null)"

push() {
  local title="$1" body="$2"
  if [[ -z "${NTFY_URL:-}" ]]; then
    printf '%s\n' "$body" >&2
    return 0
  fi
  curl -fsS -m 20 \
    -H "Title: $title" \
    -H "Tags: heartbeat" \
    -H "Priority: 4" \
    -d "$body" \
    "$NTFY_URL" >/dev/null 2>&1 || return 1
}

if [[ "$VERDICT" != "$PREV" ]]; then
  if [[ "$VERDICT" == "lost" ]]; then
    push "HEARTBEAT LOST: metrics pipeline" "The metrics watchdog is silent: $REASON. The plane can no longer report anything." \
      || printf 'check-vm-heartbeat.sh: failed to push the heartbeat loss to NTFY_URL\n' >&2
  else
    push "HEARTBEAT RECOVERED: metrics pipeline" "The metrics watchdog is firing again (rule evaluated ${RULE_AGE}s ago, alert active in the dispatcher)." \
      || printf 'check-vm-heartbeat.sh: failed to push the heartbeat recovery to NTFY_URL\n' >&2
  fi
  printf '%s' "$VERDICT" > "$STATE_FILE" 2>/dev/null || true
  log "transition: $PREV -> $VERDICT ($REASON)"
fi

if [[ $CRON -eq 1 ]]; then
  exit "$([[ "$VERDICT" == "lost" ]] && echo 1 || echo 0)"
fi

printf 'heartbeat: %s\n' "$VERDICT"
printf '  rule state      : %s\n' "${RULE_STATE:-unknown}"
printf '  last evaluation : %ss ago (limit %ss)\n' "${RULE_AGE:-unknown}" "$MAX_AGE_SECONDS"
printf '  dispatcher      : %s\n' "$([[ "$AM_ACTIVE" == "true" ]] && echo "alert active" || echo "no active alert")"
[[ -n "$REASON" ]] && printf '  reason          : %s\n' "$REASON"
exit "$([[ "$VERDICT" == "lost" ]] && echo 1 || echo 0)"
