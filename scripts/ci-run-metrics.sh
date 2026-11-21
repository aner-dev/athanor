#!/usr/bin/env bash
# ci-run-metrics — report-only, run-level CI workload watcher (single sample).
#
# Usage:
#   ./scripts/ci-run-metrics.sh --once [--repo <owner/repo>]
#       [--state-file <path>] [--window-hours <n>]
#   ./scripts/ci-run-metrics.sh --help
#
# Defaults: repo=forgejo_admin/athanor,
#   state-file=${XDG_STATE_HOME:-$HOME/.local/state}/ci-run-metrics/summary.jsonl,
#   window-hours=72. CI_RUN_METRICS_NOW is the epoch-seconds test seam.
#
# Read-only: the only API call is `api repos/<repo>/actions/runs?limit=100`
# through CI_RUN_METRICS_GT (default: `mise run gt:agent`). Never triggers,
# reruns, cancels or dispatches a run; never prints payload contents.
#
# Absence is visible (T10): API failure, unparsable payload, absent required
# timestamp/status fields or no runs in the window exit 2 with INCOMPLETE and
# append no state row. `started` may be absent (created is used instead and
# counted in fallback_started_count); created/stopped/status are required.
#
# Capabilities (T10): every JSONL row carries a `capabilities` object for
# billed_minutes/cache_hit/step_failure, derived from the fields actually
# present in the fetched run/job data. Absent fields yield INCOMPLETE with
# their exact names, never 0/null/OK; one compact line is printed per
# capability, e.g. `capability billed_minutes=INCOMPLETE missing=duration,runner_id`.
#
# State: one JSONL row per successful invocation at $STATE_FILE.
# Exit codes: 0 success, 2 INCOMPLETE or usage error.
set -uo pipefail

REPO="forgejo_admin/athanor"
STATE_FILE="${XDG_STATE_HOME:-${HOME:-}/.local/state}/ci-run-metrics/summary.jsonl"
WINDOW_HOURS=72
ONCE=0
NOW="${CI_RUN_METRICS_NOW:-}"

usage() {
  sed -n '2,/^set /p' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
  case "$1" in
    --once) ONCE=1; shift ;;
    --repo) [ $# -ge 2 ] || { echo "ci-run-metrics: --repo needs a value" >&2; exit 2; }; REPO="$2"; shift 2 ;;
    --state-file) [ $# -ge 2 ] || { echo "ci-run-metrics: --state-file needs a value" >&2; exit 2; }; STATE_FILE="$2"; shift 2 ;;
    --window-hours) [ $# -ge 2 ] || { echo "ci-run-metrics: --window-hours needs a value" >&2; exit 2; }; WINDOW_HOURS="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ci-run-metrics: unknown argument: $1 (see --help)" >&2; exit 2 ;;
  esac
done

[ "$ONCE" -eq 1 ] || { echo "ci-run-metrics: --once is required (single report-only sample)" >&2; exit 2; }
[[ "$REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || { echo "ci-run-metrics: --repo must be owner/repo: $REPO" >&2; exit 2; }
[[ "$WINDOW_HOURS" =~ ^[0-9]+([.][0-9]+)?$ ]] && [ "$(awk -v w="$WINDOW_HOURS" 'BEGIN { print (w > 0) }')" = "1" ] || {
  echo "ci-run-metrics: --window-hours must be a positive number: $WINDOW_HOURS" >&2; exit 2;
}
[ -n "$STATE_FILE" ] || { echo "ci-run-metrics: --state-file must not be empty" >&2; exit 2; }
[ -n "$NOW" ] || NOW="$(date +%s)"
[[ "$NOW" =~ ^[0-9]+$ ]] || { echo "ci-run-metrics: CI_RUN_METRICS_NOW must be epoch seconds: $NOW" >&2; exit 2; }

GT_CMD_STR="${CI_RUN_METRICS_GT:-mise run gt:agent}"
read -r -a GT_CMD <<<"$GT_CMD_STR"
[ "${#GT_CMD[@]}" -gt 0 ] || { echo "ci-run-metrics: INCOMPLETE: empty CI_RUN_METRICS_GT" >&2; exit 2; }

if ! payload="$("${GT_CMD[@]}" api "repos/$REPO/actions/runs?limit=100" 2>/dev/null)"; then
  echo "ci-run-metrics: INCOMPLETE: gt api call failed for $REPO" >&2
  exit 2
fi

# Tolerant parsing: the runs payload carries raw control chars and invalid
# escapes in event_payload. Sanitize only those syntax defects before json.loads,
# then project just the nine documented run fields. Payload values are never
# printed; diagnostics name the failing condition, not the payload contents.
if ! analysis="$(printf '%s' "$payload" | python3 -c '
import datetime, json, math, sys

now = int(sys.argv[1])
window_hours = float(sys.argv[2])
repo = sys.argv[3]
raw = sys.stdin.read()


def sanitize(text):
    allowed = set("\"\\/bfnrtu")
    out = []
    i = 0
    while i < len(text):
        ch = text[i]
        if ord(ch) < 32:
            out.append(" ")
            i += 1
        elif ch == "\\":
            nxt = text[i + 1] if i + 1 < len(text) else ""
            if nxt in allowed:
                out.append(ch + nxt)
                i += 2
            else:
                out.append("\\\\")
                i += 1
        else:
            out.append(ch)
            i += 1
    return "".join(out)


try:
    doc = json.loads(sanitize(raw))
except Exception:
    sys.stderr.write("payload unparsable after control-char/escape sanitization\n")
    sys.exit(3)
if not isinstance(doc, dict) or not isinstance(doc.get("workflow_runs"), list):
    sys.stderr.write("workflow_runs absent or not a list\n")
    sys.exit(4)


# T10: verdicts follow the keys exposed by the fetched payload, including
# nested job objects when a payload carries them; nothing is permanent.
capability_fields = {
    "billed_minutes": ("duration", "runner_id"),
    "cache_hit": ("cache", "cache_hit"),
    "step_failure": ("steps",),
}
exposed_fields = set()


def note_fields(obj):
    if isinstance(obj, dict):
        exposed_fields.update(k for k, v in obj.items() if v is not None)


def note_jobs(jobs):
    if isinstance(jobs, list):
        for job in jobs:
            note_fields(job)


for item in doc["workflow_runs"]:
    note_fields(item)
    if isinstance(item, dict):
        note_jobs(item.get("jobs"))
note_jobs(doc.get("jobs"))
capabilities = {}
for name, fields in capability_fields.items():
    missing_fields = [field for field in fields if field not in exposed_fields]
    capabilities[name] = {
        "status": "MEASURABLE" if not missing_fields else "INCOMPLETE",
        "missing_fields": missing_fields,
    }


def epoch(value):
    if isinstance(value, bool):
        raise ValueError("boolean timestamp")
    if isinstance(value, (int, float)):
        return float(value)
    if isinstance(value, str):
        text = value.strip()
        if text.endswith("Z"):
            text = text[:-1] + "+00:00"
        parsed = datetime.datetime.fromisoformat(text)
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=datetime.timezone.utc)
        return parsed.timestamp()
    raise ValueError("unsupported timestamp")


window_s = window_hours * 3600.0
selected = []
missing = 0
fallback = 0
for item in doc["workflow_runs"]:
    if not isinstance(item, dict) or any(item.get(k) in (None, "") for k in ("created", "stopped", "status")):
        missing += 1
        continue
    try:
        created = epoch(item["created"])
        stopped = epoch(item["stopped"])
        started = epoch(item["started"]) if item.get("started") not in (None, "") else None
    except Exception:
        missing += 1
        continue
    if not ((now - window_s <= created <= now) or (now - window_s <= stopped <= now)):
        continue
    if started is None:
        started = created
        fallback += 1
    selected.append({"start": started, "stop": stopped, "status": str(item["status"]).lower(), "created": created})

if missing:
    sys.stderr.write("required timestamp/status fields absent in %d run(s)\n" % missing)
    sys.exit(5)
if not selected:
    sys.stderr.write("no runs in window (absent data, not zero)\n")
    sys.exit(6)


def as_minutes(seconds):
    return round(seconds / 60.0, 3)


count = len(selected)
durations = sorted(max(0.0, run["stop"] - run["start"]) for run in selected)
p95 = durations[math.ceil(0.95 * count) - 1]
events = []
for run in selected:
    events.append((run["start"], 1))
    events.append((run["stop"], -1))
events.sort()
depth = peak = 0
for _, delta in events:
    depth += delta
    peak = max(peak, depth)

counts = {"status_success": 0, "status_failure": 0, "status_cancelled": 0, "other_status": 0}
for run in selected:
    status = run["status"]
    if status in ("success", "successful", "succeeded"):
        counts["status_success"] += 1
    elif status in ("failure", "failed", "error"):
        counts["status_failure"] += 1
    elif status in ("cancelled", "canceled"):
        counts["status_cancelled"] += 1
    else:
        counts["other_status"] += 1


def iso(value):
    return datetime.datetime.fromtimestamp(value, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


row = {
    "ts": now,
    "window_hours": window_hours,
    "runs": count,
    "runs_per_day": round(count / (window_hours / 24.0), 3),
    "total_run_minutes": as_minutes(sum(durations)),
    "mean_minutes": as_minutes(sum(durations) / count),
    "p95_minutes": as_minutes(p95),
    "max_minutes": as_minutes(durations[-1]),
    "max_concurrent_runs": peak,
    "status_success": counts["status_success"],
    "status_failure": counts["status_failure"],
    "status_cancelled": counts["status_cancelled"],
    "other_status": counts["other_status"],
    "fallback_started_count": fallback,
    "missing_timestamps": missing,
    "capabilities": capabilities,
}
window_label = int(window_hours) if window_hours.is_integer() else window_hours
print(json.dumps(row, separators=(",", ":")))
print("ci-run-metrics: repo=%s window=%sh runs=%d runs_per_day=%.3f" % (repo, window_label, count, row["runs_per_day"]))
print("  total_run_minutes=%s mean_minutes=%s p95_minutes=%s max_minutes=%s" % (row["total_run_minutes"], row["mean_minutes"], row["p95_minutes"], row["max_minutes"]))
print("  max_concurrent_runs=%d status_success=%d status_failure=%d status_cancelled=%d other_status=%d" % (peak, counts["status_success"], counts["status_failure"], counts["status_cancelled"], counts["other_status"]))
print("  fallback_started_count=%d missing_timestamps=%d earliest=%s latest=%s" % (fallback, missing, iso(min(run["created"] for run in selected)), iso(max(run["stop"] for run in selected))))
for name, verdict in capabilities.items():
    print("capability %s=%s missing=%s" % (name, verdict["status"], ",".join(verdict["missing_fields"])))
' "$NOW" "$WINDOW_HOURS" "$REPO")"; then
  echo "ci-run-metrics: INCOMPLETE: metrics unavailable (see reason above)" >&2
  exit 2
fi

row="${analysis%%$'\n'*}"
summary="${analysis#*$'\n'}"
if ! mkdir -p "$(dirname "$STATE_FILE")" || ! printf '%s\n' "$row" >>"$STATE_FILE"; then
  echo "ci-run-metrics: INCOMPLETE: cannot append state file: $STATE_FILE" >&2
  exit 2
fi
printf '%s\n' "$summary"
echo "  state=$STATE_FILE (1 row appended)"
