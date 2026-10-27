#!/bin/bash
#
# check-log-format-inventory.sh — REPORT-ONLY log-format inventory (S2 SIGNAL).
#
# For each workload under apps/ that ships containers, report whether its
# containers log JSON vs TEXT vs UNKNOWN. Plain-text logging is tolerated per
# S2 (JSON preferred, plain tolerated); UNKNOWN is an allowed verdict, never
# a failure. This script exits 0 ALWAYS with a table on stdout, unless the
# script itself errors (missing apps/ dir, no workloads found).
#
# Heuristics, in order (first match wins):
#   1. Explicit file evidence (case-insensitive, secret-named files excluded,
#      names only, never values):
#        JSON: log-format/log_format/LOG_FORMAT/LOG-FORMAT/format ... json,
#              GF_LOG_FORMAT=json, "structured ... json", jsonexporter
#        TEXT: same keys with text/plain/console, LOG_FORMAT=text
#   2. Known app defaults (upstream documented, no repo knob found):
#        otel-collector -> JSON (collector logs JSON by default)
#        forgejo/gitea  -> TEXT  (gitea default plain log, no json knob set)
#   3. Otherwise UNKNOWN (allowed verdict, never a failure).
#
# Scope: apps/ (top-level workloads; apps/observability/* expanded one level),
# *.yaml only, secret-named paths excluded. Read-only: no network, no cluster
# access, no writes. Only grep/find/sed/awk (CI image has no rg).
#
# Usage: check-log-format-inventory.sh [--help]
#
# --- PROMOTION CONDITION (SIGNAL -> blocking GATE) ---
# Promote ONLY when ALL hold (human decision, recorded in the ODD/PR):
#   (a) S2 flips from "JSON preferred, plain tolerated" to mandatory JSON
#       (convention doc + ADR updated), AND
#   (b) this inventory reports ZERO unknowns on TWO consecutive runs
#       (every workload has explicit file evidence, no known-default rows
#       left), AND
#   (c) the script gains FAIL semantics (exit 1 on TEXT/UNKNOWN) in the same
#       PR that wires it as a gate. Until then: report-only, exit 0.
#
# --- WIRING SNIPPET (for human approval — DO NOT create the file here) ---
# File: .forgejo/workflows/pr-signal.yaml  (new or existing signal workflow)
#   jobs:
#     log-format-inventory:
#       runs-on: debian-slim
#       continue-on-error: true   # <-- SIGNAL: advisory, never blocks merge
#       steps:
#         - name: Checkout
#           uses: actions/checkout@v4
#         - name: Log-format inventory (S2 signal)
#           run: |
#             export ATHANOR_CI_GATE=1
#             mise exec -- bash scripts/check-log-format-inventory.sh
# Wire ONLY after human approves the workflow file + continue-on-error: true.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

# Every path below is repo-relative: pin the working directory so the report
# means the same thing however the script is invoked.
cd "$REPO_ROOT"

usage() {
  cat <<'EOF'
Usage: check-log-format-inventory.sh [--help]

Report-only inventory (S2 SIGNAL): for each workload under apps/, report
whether its containers log JSON vs TEXT vs UNKNOWN.

Exits 0 ALWAYS with a table on stdout, unless the script itself errors
(missing apps/ dir, no workloads found). UNKNOWN is an allowed verdict,
never a failure. No network, no cluster, read-only.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi
if [[ $# -gt 0 ]]; then
  echo "Unknown argument: $1" >&2
  usage >&2
  exit 2
fi

if [[ ! -d "apps" ]]; then
  echo "ERROR: apps/ directory not found (run from repo root)" >&2
  exit 1
fi

# workload_yaml <dir> — manifest set for one workload: *.yaml, secret-named
# paths excluded (names only, never values), vendored charts excluded.
workload_yaml() {
  find "$1" -type f -name '*.yaml' \
    -not -path '*/charts/*' \
    -not -path '*secret*' -not -path '*credential*' -not -path '*key*' \
    | sort
}

# Discover workloads: top-level apps/* dirs containing YAML; the
# apps/observability umbrella expands one level (grafana, ntfy, ...).
WORKLOADS=()
for d in apps/*/; do
  [[ -d "$d" ]] || continue
  base="$(basename "$d")"
  if [[ "$base" == "observability" ]]; then
    for sub in "$d"*/; do
      [[ -d "$sub" ]] || continue
      if find "$sub" -type f -name '*.yaml' | grep -q .; then
        WORKLOADS+=("${sub%/}")
      fi
    done
  else
    if find "$d" -type f -name '*.yaml' | grep -q .; then
      WORKLOADS+=("${d%/}")
    fi
  fi
done

if [[ ${#WORKLOADS[@]} -eq 0 ]]; then
  echo "ERROR: no workloads with YAML found under apps/" >&2
  exit 1
fi

classify() {
  local dir="$1" files blob hit
  files="$(workload_yaml "$dir")"
  [[ -n "$files" ]] || { printf 'UNKNOWN\t(no manifests after exclusions)\n'; return; }
  blob="$(printf '%s\n' "$files" | xargs grep -hiE -- 'log[-_ ]?format|log[-_ ]?level|logging|GF_LOG_FORMAT|jsonexporter|structured' 2>/dev/null || true)"

  # 1a. Explicit JSON evidence.
  hit="$(printf '%s' "$blob" | grep -iE -- 'log[-_ ]?format["'\'']?[[:space:]]*:[[:space:]]*["'\'']?json|LOG[_-]?FORMAT[=[:space:]]["'\'']?json|GF_LOG_FORMAT.*json|format.*json|structured.*json|json.*structured|jsonexporter' | head -n 1 || true)"
  if [[ -n "$hit" ]]; then
    printf 'JSON\t(explicit: %s)\n' "$(printf '%s' "$hit" | sed -e 's/^[[:space:]]*//' | cut -c1-80)"
    return
  fi
  # 1b. Explicit TEXT evidence.
  hit="$(printf '%s' "$blob" | grep -iE -- 'log[-_ ]?format["'\'']?[[:space:]]*:[[:space:]]*["'\'']?(text|plain|console)|LOG[_-]?FORMAT[=[:space:]]["'\'']?(text|plain|console)' | head -n 1 || true)"
  if [[ -n "$hit" ]]; then
    printf 'TEXT\t(explicit: %s)\n' "$(printf '%s' "$hit" | sed -e 's/^[[:space:]]*//' | cut -c1-80)"
    return
  fi
  # 2. Known app defaults (no repo knob found).
  case "$dir" in
    *otel-collector*) printf 'JSON\t(known default: OTel collector logs JSON)\n'; return ;;
    *forgejo*)        printf 'TEXT\t(known default: gitea plain log, no json knob set)\n'; return ;;
  esac
  # 3. Unknown is allowed, never a failure.
  if [[ -n "$blob" ]]; then
    hit="$(printf '%s' "$blob" | head -n 1 | sed -e 's/^[[:space:]]*//' | cut -c1-80)"
    printf 'UNKNOWN\t(log keys present but format-neutral, e.g: %s)\n' "$hit"
  else
    printf 'UNKNOWN\t(no log-format keys or known default)\n'
  fi
}

printf '%-32s %-8s %s\n' "WORKLOAD" "VERDICT" "EVIDENCE"
printf '%-32s %-8s %s\n' "--------------------------------" "--------" "--------"
N_JSON=0; N_TEXT=0; N_UNKNOWN=0
for w in "${WORKLOADS[@]}"; do
  result="$(classify "$w")"
  verdict="${result%%$'\t'*}"; evidence="${result#*$'\t'}"
  printf '%-32s %-8s %s\n' "$w" "$verdict" "$evidence"
  case "$verdict" in
    JSON) N_JSON=$((N_JSON + 1)) ;;
    TEXT) N_TEXT=$((N_TEXT + 1)) ;;
    *)    N_UNKNOWN=$((N_UNKNOWN + 1)) ;;
  esac
done
echo
echo "SIGNAL (S2, report-only): ${#WORKLOADS[@]} workloads inventoried — $N_JSON JSON, $N_TEXT TEXT, $N_UNKNOWN UNKNOWN. Plain tolerated, unknown allowed; no block."
exit 0
