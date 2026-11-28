#!/usr/bin/env bash
# check-pod-restarts.sh — report-only watcher for pod restart transitions.
#
# WHAT IT WATCHES
#   `kubectl get pods -A -o json`, classified into three incident classes:
#     1. NEW-CRASHLOOP — a pod currently in CrashLoopBackOff waiting state.
#        A new entry (or re-entry after recovery) alerts once.
#     2. HIGH-CHURN — a pod's total restartCount grew by >= DELTA_THRESHOLD
#        since the last recorded run.
#     3. HIGH-ABSOLUTE — a pod at >= ABSOLUTE_THRESHOLD total restarts seen
#        for the first time (first sighting, or first crossing).
#   One push per newly-alerting pod; quiet otherwise (no push, no cron log).
#   WHAT IT NEVER DOES: restart, delete or patch a pod; read pod logs, env or
#   Secret data; remediate anything. The human decides.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation
#   cron against the long-lived checkout, never a worktree, never in-cluster.
#   The push goes to an EXTERNAL ntfy topic so it survives the very cluster
#   failure it reports (Kube API / Gateway), not an in-cluster sink.
#
# Usage:
#   ./scripts/check-pod-restarts.sh          # verbose human report, never publishes
#   ./scripts/check-pod-restarts.sh --cron   # quiet: publish only on transitions/errors
#
# Automation (weekly workstation cron, Monday 11:00 house slot):
#   see scripts/cron/pod-restart-watch.cron (endpoint from a 0600 env file,
#   installed against /home/aner/workspaces/homelab, never this worktree).
# NTFY_URL is mandatory for scheduled runs (exits 2 without it).
#
# Severity → ntfy routing (severity is a message property, never a topic):
#   NEW-CRASHLOOP → priority 4; HIGH-CHURN / HIGH-ABSOLUTE → priority 3.
#   Body is metadata only: namespace/pod, restart counts, and the last
#   terminated reason/exit — never a log body or Secret-adjacent data.
#
# Environment:
#   NTFY_URL                   REQUIRED in --cron mode (external topic URL).
#   POD_RESTARTS_STATE_FILE    override the state file location (tests use a temp file).
#   POD_RESTARTS_KUBECTL       kubectl command (default kubectl).
#   POD_RESTARTS_JQ            jq command (default jq).
#   POD_RESTARTS_CURL          curl command (default curl).
#   DELTA_THRESHOLD            churn threshold (default 3).
#   ABSOLUTE_THRESHOLD         absolute threshold (default 30).
# State file (runtime data, never committed): one pod per line,
#   <namespace>/<pod> <restarts> <alerted-absolute:0|1>.
#   A companion <state>.crashloop file holds keys currently in CrashLoopBackOff,
#   so an entry/re-entry alerts once and a recovery clears the alert.
#   Concurrent runs serialize on a lock file next to the state file
#   (non-blocking: an overlapped run skips loudly).
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (kubectl missing/unreachable, output unparsable,
# no NTFY_URL in --cron).

set -euo pipefail

KUBECTL_BIN="${POD_RESTARTS_KUBECTL:-kubectl}"
JQ_BIN="${POD_RESTARTS_JQ:-jq}"
CURL_BIN="${POD_RESTARTS_CURL:-curl}"
DELTA_THRESHOLD="${DELTA_THRESHOLD:-3}"
ABSOLUTE_THRESHOLD="${ABSOLUTE_THRESHOLD:-30}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${POD_RESTARTS_STATE_FILE:-$STATE_DIR/pod-restarts.state}"
CRASH_FILE="${STATE_FILE}.crashloop"
NTFY_URL="${NTFY_URL:-}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode." >&2
  exit 2
fi
command -v "$JQ_BIN" >/dev/null 2>&1 || { echo "ERROR: jq missing." >&2; exit 2; }
command -v "$KUBECTL_BIN" >/dev/null 2>&1 || { echo "ERROR: kubectl missing." >&2; exit 2; }
if [[ ! "$DELTA_THRESHOLD" =~ ^[0-9]+$ || ! "$ABSOLUTE_THRESHOLD" =~ ^[0-9]+$ ]]; then
  echo "ERROR: thresholds must be non-negative integers." >&2
  exit 2
fi

mkdir -p "$(dirname "$STATE_FILE")"
if ! : > "$STATE_FILE.lock"; then
  echo "ERROR: state lock is not writable: $STATE_FILE.lock" >&2
  exit 2
fi
exec 9>"$STATE_FILE.lock"
if ! flock -n 9; then
  echo "pod-restarts: another run holds the lock, skipping." >&2
  exit 0
fi

# --- kubectl read (undetermined, never quiet, on any failure) ---
# Empty `.items` is a valid reading; only a non-zero kubectl status or a
# non-PodList payload means the state could not be determined.
if ! RAW="$( "$KUBECTL_BIN" get pods -A -o json 2>/dev/null )"; then
  echo "ERROR: kubectl unreachable (get pods -A -o json)." >&2
  exit 2
fi
if ! printf '%s\n' "$RAW" | "$JQ_BIN" -e 'type == "object" and (.items | type == "array")' >/dev/null 2>&1; then
  echo "ERROR: kubectl output is not a PodList with an items array." >&2
  exit 2
fi

# One TSV row per pod: key, total restarts, crashloop flag, last terminated
# reason, exit code. @tsv escapes any tab/newline in the metadata fields.
# shellcheck disable=SC2016 # jq program is single-quoted on purpose
POD_JQ='
  [ .items[]
    | (.metadata.namespace // "?") as $ns
    | (.metadata.name // "?") as $name
    | ([.status.containerStatuses[]?, .status.initContainerStatuses[]?]) as $containers
    | ($containers | map(.restartCount // 0) | add // 0) as $restarts
    | (any($containers[]?; .state.waiting.reason == "CrashLoopBackOff")) as $crash
    | ($containers | map(select(.lastState.terminated != null)) | max_by(.restartCount // 0) // {}) as $term
    | [ $ns + "/" + $name,
        ($restarts | tostring),
        (if $crash then "1" else "0" end),
        (($term.lastState.terminated.reason // "unknown") | tostring),
        (($term.lastState.terminated.exitCode // 0) | tostring)
      ] | @tsv
  ] | .[]
'
if ! ROWS="$(printf '%s\n' "$RAW" | "$JQ_BIN" -r "$POD_JQ")"; then
  echo "ERROR: kubectl output unparsable." >&2
  exit 2
fi

# --- prior state (only the three-field state file; no pod content) ---
declare -A prev_restarts=() prev_abs=() prev_crash=()
if [[ -f "$STATE_FILE" ]]; then
  while read -r key restarts abs _rest; do
    [[ -n "${key:-}" && "${restarts:-}" =~ ^[0-9]+$ ]] || continue
    prev_restarts["$key"]="$restarts"
    if [[ "${abs:-0}" == "1" ]]; then prev_abs["$key"]=1; else prev_abs["$key"]=0; fi
  done < "$STATE_FILE"
fi
if [[ -f "$CRASH_FILE" ]]; then
  while read -r key _rest; do
    [[ -n "${key:-}" ]] || continue
    prev_crash["$key"]=1
  done < "$CRASH_FILE"
fi

TMP_STATE="$(mktemp)"; TMP_CRASH="$(mktemp)"
trap 'rm -f "$TMP_STATE" "$TMP_CRASH"' EXIT

# --- transitions: one push per newly-alerting pod ---
processed=0
crash_lines=0
pushed=0
while IFS=$'\t' read -r key restarts crash reason exit_code; do
  [[ -n "${key:-}" ]] || continue
  processed=$((processed + 1))
  [[ "$restarts" =~ ^[0-9]+$ ]] || { echo "ERROR: unparsable restartCount for $key." >&2; exit 2; }

  classes=""
  tags=""
  prio=0
  if [[ "$crash" == "1" && -z "${prev_crash[$key]:-}" ]]; then
    classes="NEW-CRASHLOOP"; tags="crashloop"; prio=4
  fi
  prev="${prev_restarts[$key]:-}"
  if [[ -n "$prev" ]] && (( restarts - prev >= DELTA_THRESHOLD )); then
    if [[ -n "$classes" ]]; then classes="$classes+HIGH-CHURN"; else classes="HIGH-CHURN"; fi
    if [[ -n "$tags" ]]; then tags="$tags,churn"; else tags="churn"; fi
    if (( prio < 3 )); then prio=3; fi
  fi
  abs=0
  if (( restarts >= ABSOLUTE_THRESHOLD )); then abs=1; fi
  if [[ "$abs" == "1" && "${prev_abs[$key]:-0}" != "1" ]]; then
    if [[ -n "$classes" ]]; then classes="$classes+HIGH-ABSOLUTE"; else classes="HIGH-ABSOLUTE"; fi
    if [[ -n "$tags" ]]; then tags="$tags,absolute"; else tags="absolute"; fi
    if (( prio < 3 )); then prio=3; fi
  fi

  printf '%s %s %s\n' "$key" "$restarts" "$abs" >> "$TMP_STATE"
  if [[ "$crash" == "1" ]]; then
    printf '%s\n' "$key" >> "$TMP_CRASH"
    crash_lines=$((crash_lines + 1))
  fi

  if [[ -n "$classes" ]]; then
    prev_show="${prev:-?}"
    body="$(printf '%s\nclasses=%s\nrestarts %s -> %s\nlast terminated reason=%s exit=%s' \
      "$key" "$classes" "$prev_show" "$restarts" "$reason" "$exit_code")"
    if [[ "$CRON" == 1 ]]; then
      "$CURL_BIN" -sS --max-time 15 \
        -H "Title: pod-restarts $classes: $key" -H "Priority: $prio" -H "Tags: pod-restarts,$tags" \
        --data-binary "$body" "$NTFY_URL" >/dev/null 2>&1 \
        || { echo "ERROR: ntfy push failed for $key." >&2; exit 2; }
    fi
    printf 'pod-restarts %s: %s (restarts %s -> %s, reason=%s exit=%s)\n' \
      "$classes" "$key" "$prev_show" "$restarts" "$reason" "$exit_code"
    pushed=$((pushed + 1))
    # Crash-safe checkpoint: a later push failure must not re-page this pod.
    head -n "$processed" "$TMP_STATE" > "$STATE_FILE"
    head -n "$crash_lines" "$TMP_CRASH" > "$CRASH_FILE"
  fi
done <<< "$ROWS"

# Full rebuild: pods that disappeared age out of both state files.
cp "$TMP_STATE" "$STATE_FILE"
cp "$TMP_CRASH" "$CRASH_FILE"
if [[ "$CRON" == 0 ]]; then
  echo "pod-restarts: $pushed new pod alert(s); $(wc -l < "$STATE_FILE" | tr -d ' ') pod(s) tracked."
fi
exit 0
