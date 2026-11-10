#!/usr/bin/env bash
# check-ci-job-cost.sh — report-only weekly watcher for Forgejo CI per-job cost.
#
# WHAT IT WATCHES
#   Week-over-week CPU-time per CI job (vehicle: odd/tasks/ci-job-metrics.md).
#   The sampler pushes forgejo_ci_job_cpu_cores labelled with container_name
#   FORGEJO-ACTIONS-TASK-<id>_WORKFLOW-<hash>_JOB-<name>; this script reads
#     topk(N, sum by (container_name) (integrate(...[7d])))
#   from vmui and distinguishes two incident classes, because the response
#   differs (ODD analysis vs nothing):
#     1. NEW-COSTLY-JOB: a JOB name in the current top-N absent from baseline.
#        Cause class: new workload (a GATE was added, a matrix widened).
#        Response: decide in ODD whether the cost is justified or the job
#        needs splitting/caching.
#     2. COST-SPIKE: a known JOB above SPIKE_FACTOR x its recorded baseline.
#        Cause class: workload drift (bigger inputs, colder cache, heavier
#        toolchain). Response: same ODD call, with the before/after numbers.
#   Plus one LIVENESS note: NO-DATA (baseline holds jobs but the window is
#   empty) reports once with a pointer at the sampler heartbeat — an idle
#   week with an EMPTY baseline is OK, not a transition.
#   Silence of the instrument itself is NOT watched here: VMRule
#   ForgejoCiSamplerSilent (absent heartbeat, 10m) already owns that.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation cron
#   against the long-lived checkout, never a worktree, never in-cluster. Reads
#   go through the vmui gateway (no token; vmauth disabled, network-gated),
#   pushes go to an EXTERNAL ntfy topic so the alert survives a gateway outage.
#
# Usage:
#   ./scripts/check-ci-job-cost.sh          # verbose human report
#   ./scripts/check-ci-job-cost.sh --cron   # quiet: output only on transition/error
#
# Automation (weekly workstation cron, Monday 11:00 house slot):
#   0 11 * * 1 aner NTFY_URL=https://ntfy.sh/homelab-ci-cost-REPLACE-WITH-MINTED-TOPIC /home/aner/workspaces/homelab/scripts/check-ci-job-cost.sh --cron >> /home/aner/.local/state/ci-job-cost.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it). Mint the real
# topic per docs/conventions/watcher-scripts.md (openssl rand -hex 16); the
# secret part of the URL lives only in the installed crontab, never in repo.
#
# Environment:
#   NTFY_URL                    REQUIRED in --cron mode (external topic URL).
#   VMUI_URL                    metrics query base (default https://vmui.athanor.local).
#   COST_WINDOW                 range window for integrate (default 7d; inside 3M retention).
#   COST_TOPN                   jobs compared (default 5).
#   COST_SPIKE_FACTOR           multiplier over baseline that trips COST-SPIKE (default 3).
#   CHECK_CI_JOB_COST_STATE_FILE  override the state file location (tests use a temp file).
# State file (line 1 is the verdict, then the digest of the top it fired on,
# then the baseline it was taken against):
#   <STATE>
#   digest=<sha256 of sorted job=seconds lines>
#   job=<JOB name> seconds=<cpu-seconds in window>
#   ...
#   First run records silently (no push): a baseline nobody earned must not
#   page. Baseline rolls on steady OK runs. An unchanged alert does NOT
#   re-push (digest match) and does NOT roll the baseline; recovery to OK
#   pushes once. A sustained new level therefore alerts exactly once, and a
#   worsening one re-alerts.
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (curl/python3 missing, API unreachable, output unparsable).

set -euo pipefail

VMUI_URL="${VMUI_URL:-https://vmui.athanor.local}"
WINDOW="${COST_WINDOW:-7d}"
TOPN="${COST_TOPN:-5}"
FACTOR="${COST_SPIKE_FACTOR:-3}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${CHECK_CI_JOB_COST_STATE_FILE:-$STATE_DIR/ci-job-cost.state}"
NTFY_URL="${NTFY_URL:-}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v curl >/dev/null 2>&1 || { echo "ERROR: curl missing."; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 missing."; exit 2; }
[[ "$TOPN" =~ ^[0-9]+$ ]] || { echo "ERROR: COST_TOPN must be an integer."; exit 2; }

log() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

QUERY="topk(${TOPN}, sum by (container_name) (integrate(forgejo_ci_job_cpu_cores[${WINDOW}])))"
resp="$(curl -sk --max-time 25 -G "${VMUI_URL}/api/v1/query" --data-urlencode "query=${QUERY}" 2>/dev/null)" \
  || { echo "ERROR: vmui unreachable."; exit 2; }
[[ -n "$resp" ]] || { echo "ERROR: vmui unreachable."; exit 2; }

if ! current="$(printf '%s' "$resp" | python3 -c '
import json,sys
d=json.load(sys.stdin)
if d.get("status")!="success": sys.exit(1)
for x in d["data"]["result"]:
    cn=x["metric"].get("container_name","")
    if "_JOB-" in cn:
        job=cn.split("_JOB-")[-1]
    else:
        job=cn
    print("%.1f %s" % (float(x["value"][1]), job))
')"; then
  echo "ERROR: vmui response unparsable."
  exit 2
fi

# --- current top, keyed by JOB name ---
declare -A cur=()
while read -r secs job; do
  [[ -n "${job:-}" ]] || continue
  cur["$job"]="$secs"
done <<<"$current"

# --- recorded baseline ---
first_run=0
declare -A base=()
if [[ ! -f "$STATE_FILE" ]]; then
  first_run=1
else
  while IFS= read -r line; do
    if [[ "$line" =~ ^job=(.*)\ seconds=([0-9.]+)$ ]]; then
      base["${BASH_REMATCH[1]}"]="${BASH_REMATCH[2]}"
    fi
  done <"$STATE_FILE"
fi

# --- verdict ---
state="OK"
detail=""
if [[ "$first_run" == 1 ]]; then
  state="OK"
  detail="first run: recorded ${#cur[@]} job(s), baseline established silently"
elif [[ "${#cur[@]}" -eq 0 ]]; then
  if [[ "${#base[@]}" -gt 0 ]]; then
    state="NO-DATA"
    detail="no job series in window ${WINDOW} but baseline holds ${#base[@]} job(s); check sampler heartbeat (VMRule ForgejoCiSamplerSilent) and retention"
  else
    detail="idle week: no job series in ${WINDOW}, baseline empty"
  fi
else
  new_jobs=()
  spikes=()
  for job in "${!cur[@]}"; do
    if [[ -z "${base[$job]:-}" ]]; then
      new_jobs+=("$job (${cur[$job]}s)")
    elif awk "BEGIN{exit !( ${cur[$job]} > ${base[$job]} * ${FACTOR} )}"; then
      spikes+=("$job (${base[$job]}s -> ${cur[$job]}s, x${FACTOR})")
    fi
  done
  if [[ "${#spikes[@]}" -gt 0 ]]; then
    state="COST-SPIKE"
    detail="over baseline x${FACTOR} in ${WINDOW}: ${spikes[*]}"
    if [[ "${#new_jobs[@]}" -gt 0 ]]; then detail+="; plus new: ${new_jobs[*]}"; fi
  elif [[ "${#new_jobs[@]}" -gt 0 ]]; then
    state="NEW-COSTLY-JOB"
    detail="new in top-${TOPN} over ${WINDOW}: ${new_jobs[*]}"
  else
    detail="steady: top-${TOPN} within x${FACTOR} of baseline over ${WINDOW}"
  fi
fi

# --- human report (verbose only) ---
if [[ "$CRON" == 0 ]]; then
  log "ci-job-cost: $state — $detail"
  if [[ "${#cur[@]}" -gt 0 ]]; then
    log "current top-${TOPN} (cpu-seconds in ${WINDOW}):"
    while read -r secs job; do
      [[ -n "${job:-}" ]] || continue
      log "  ${secs}s  JOB-${job}"
    done < <(for job in "${!cur[@]}"; do printf '%s %s\n' "${cur[$job]}" "$job"; done | sort -rn)
  fi
  log "reproduce: ${VMUI_URL}/ (query: ${QUERY})"
  log "mechanics: docs/guides/ci-job-metrics-mechanics.md"
fi

# --- transition push (cron only) + state ---
previous="unknown"
prev_digest=""
if [[ -f "$STATE_FILE" ]]; then
  previous="$(head -n 1 "$STATE_FILE" 2>/dev/null || echo unknown)"
  prev_digest="$(grep -E '^digest=' "$STATE_FILE" 2>/dev/null | cut -d= -f2- || true)"
fi
[[ -n "$previous" ]] || previous="unknown"

norm_top="$(for job in "${!cur[@]}"; do printf '%s=%s\n' "$job" "${cur[$job]}"; done | sort | sha256sum | cut -d' ' -f1)"

write_state() {  # $1 = verdict; persists digest + current top as the new baseline
  mkdir -p "$(dirname "$STATE_FILE")"
  {
    printf '%s\n' "$1"
    printf 'digest=%s\n' "$norm_top"
    for job in "${!cur[@]}"; do printf 'job=%s seconds=%s\n' "$job" "${cur[$job]}"; done
  } > "$STATE_FILE"
}

write_alert_state() {  # $1 = verdict; records digest but KEEPS the old baseline
  mkdir -p "$(dirname "$STATE_FILE")"
  {
    printf '%s\n' "$1"
    printf 'digest=%s\n' "$norm_top"
    for job in "${!base[@]}"; do printf 'job=%s seconds=%s\n' "$job" "${base[$job]}"; done
  } > "$STATE_FILE"
}

push_alert() {  # cron-only push; echoes the transition line for the log
  body="ci-job-cost $previous -> $state: $detail | reproduce: ${QUERY} | docs/guides/ci-job-metrics-mechanics.md"
  curl -sS --max-time 15 -H "Title: ci-job-cost $previous -> $state" \
    --data-binary "$body" \
    "$NTFY_URL" >/dev/null 2>&1 \
    || { echo "ERROR: ntfy push failed."; exit 2; }
  echo "ci-job-cost $previous -> $state: $detail"
}

if [[ "$first_run" == 1 ]]; then
  write_state "$state"  # silent baseline; never pages on unearned history
elif [[ "$state" == "OK" ]]; then
  if [[ "$previous" != "OK" ]]; then
    write_state "$state"
    if [[ "$CRON" == 1 ]]; then push_alert; fi
  else
    write_state "$state"  # rolling baseline refresh: silent, no push
  fi
else
  if [[ "$previous" == "$state" && "$prev_digest" == "$norm_top" ]]; then
    log "ci-job-cost: $state unchanged, suppressed (same digest)"
  else
    write_alert_state "$state"
    if [[ "$CRON" == 1 ]]; then push_alert; fi
  fi
fi
exit 0
