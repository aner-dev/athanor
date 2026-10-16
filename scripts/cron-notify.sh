#!/usr/bin/env bash
# cron-notify.sh — generic host cron-job wrapper that pushes failures to ntfy.
#
# Wraps ANY command: silent on success (cron logs stay empty on green runs),
# loud on failure via a single ntfy topic shared by all host cron jobs
# (per-job Title/Tags keep them distinguishable — one topic, no subscription
# fatigue). Upstream documents the same idea as inline `&& curl || curl`
# chains or the `ntfy-run` helper; this wrapper exists so every job follows
# the house standard (docs/conventions/watcher-scripts.md) with zero new
# dependencies.
#
# Usage:
#   ./scripts/cron-notify.sh <job-name> -- <command> [args...]
#   ./scripts/cron-notify.sh --topic-url https://ntfy.sh/other <job-name> -- <command>
#
# Crontab pattern (job output still lands in the log file AND pushes on failure):
#   0 2 * * * /home/aner/workspaces/homelab/scripts/cron-notify.sh backup -- restic backup >> /home/aner/.local/state/cron-backup.log 2>&1
# With NTFY_URL exported once at the top of the crontab (runtime config,
# never committed):
#   NTFY_URL=https://ntfy.sh/<long-random-topic>
#
# Environment:
#   NTFY_URL    REQUIRED (or --topic-url per call): the homelab-cron topic.
#               Missing endpoint → loud exit 2, never silent blindness.
#
# Exit codes: the wrapped command's exit code on success-path completion;
#   0 = success (silent); original non-zero code on failure (after pushing);
#   2 = wrapper misuse (no NTFY_URL, no command).

set -euo pipefail

TOPIC_URL="${NTFY_URL:-}"
if [[ "${1:-}" == "--topic-url" ]]; then
  TOPIC_URL="${2:-}"
  shift 2
fi

JOB="${1:-}"
if [[ -z "$JOB" ]]; then
  echo "ERROR: usage: cron-notify.sh [--topic-url URL] <job-name> -- <command> [args...]"
  exit 2
fi
shift

if [[ "${1:-}" == "--" ]]; then
  shift
fi
if [[ $# -eq 0 ]]; then
  echo "ERROR: no command given to wrap for job '$JOB'."
  exit 2
fi
if [[ -z "$TOPIC_URL" ]]; then
  echo "ERROR: NTFY_URL is required (or --topic-url per call)."
  echo "A scheduled run with nowhere to push would fail silently."
  exit 2
fi

code=0
output="$("$@" 2>&1)" || code=$?

if [[ "$code" -eq 0 ]]; then
  # Green runs print their own output for the log file and nothing else.
  printf '%s' "$output"
  exit 0
fi

# shellcheck disable=SC2001
tail_out="$(printf '%s\n' "$output" | tail -25)"
if [[ -z "$(printf '%s' "$output" | tr -d '[:space:]')" ]]; then
  tail_out="(no output, exit code $code)"
fi

curl -sS --max-time 15 \
  -H "Title: cron FAILED: $JOB on $(hostname)" \
  -H "Priority: high" \
  -H "Tags: warning,rotating_light" \
  -d "exit=$code
$tail_out" \
  "$TOPIC_URL" >/dev/null 2>&1 \
  && echo "(failure posted to ntfy)" \
  || echo "WARNING: ntfy POST failed for job '$JOB' — this log output IS the alert."
printf '%s\n' "$output"
exit "$code"
