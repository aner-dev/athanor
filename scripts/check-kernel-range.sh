#!/usr/bin/env bash
#
# check-kernel-range.sh — SIGNAL version-check for host-kernel CVE ranges.
#
# WHAT: reports whether the measured kernel falls inside a known-vulnerable
#   range recorded in --baseline (default tests/security/kernel-range.yaml).
#   Pilot range: CVE-2026-98432 (`6.19 <= v < 7.2.10`).
#
# WHY SIGNAL-only: in CI this measures the runner kernel, not the node — it
#   is a proxy by construction (see docs/testing/security-cadence.md §Wire).
#   Promotion to GATE needs a node-kernel measurement path plus its own
#   baseline file, as a separate change.
#
# BASELINE: ranges under `ranges:` plus grandfathered `accepted:` entries
#   (exact `kernel:` match). NEW = in-range minus accepted. A baseline that
#   still lists an accepted entry while the measured kernel is out of range
#   is STALE (prune it). With no baseline, any in-range kernel is NEW.
#
# TOOLING: grep/sed/awk/sort only — never rg (CI image rule, see
#   scripts/check-vocabulary.sh). No network, no cluster, no kubeconfig.
#
# Exit codes: 0 clean (out of range, or in-range but accepted), 1 NEW or
#   STALE finding, 2 usage error.
#
set -euo pipefail

BASELINE="tests/security/kernel-range.yaml"
SARIF=""
KERNEL=""

usage() {
  echo "usage: check-kernel-range.sh [--baseline FILE] [--kernel VER] [--sarif FILE]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --baseline) BASELINE="${2:?}"; shift 2 ;;
    --kernel) KERNEL="${2:?}"; shift 2 ;;
    --sarif) SARIF="${2:?}"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "unknown arg: $1" >&2; usage ;;
  esac
done

if [ ! -f "$BASELINE" ]; then
  echo "baseline not found: $BASELINE" >&2
  exit 2
fi

MEASURED="${KERNEL:-$(uname -r)}"
# Numeric prefix only: 7.1.9-artix1-2 -> 7.1.9
NUM="${MEASURED%%-*}"

verle() { # $1 <= $2  (sort -V)
  [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n 1)" = "$1" ]
}
verlt() { # $1 < $2
  [ "$1" != "$2" ] && verle "$1" "$2"
}

IN_RANGE=0
MATCHED_CVE=""
while read -r cve introduced fixed; do
  [ -n "$cve" ] || continue
  if verle "$introduced" "$NUM" && verlt "$NUM" "$fixed"; then
    IN_RANGE=1
    MATCHED_CVE="$cve"
  fi
done < <(awk '
  /^[[:space:]]*- cve:/ { cve=$3 }
  /^[[:space:]]*introduced:/ { introduced=$2 }
  /^[[:space:]]*fixed:/ { fixed=$2; print cve, introduced, fixed }
' "$BASELINE" | tr -d '"')

ACCEPTED=0
# Exact string match only: $MEASURED is never interpolated as regex
# (a '.' in the kernel would otherwise match any char in the baseline).
while IFS= read -r _accepted_kernel; do
  if [ "${_accepted_kernel}" = "${MEASURED}" ]; then
    ACCEPTED=1
    break
  fi
done < <(sed -n 's/^[[:space:]]*- kernel:[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$BASELINE")
HAS_ACCEPTED=0
if grep -q "^[[:space:]]*- kernel:" "$BASELINE"; then
  HAS_ACCEPTED=1
fi

VERDICT="CLEAN"
if [ "$IN_RANGE" -eq 1 ]; then
  if [ "$ACCEPTED" -eq 1 ]; then
    VERDICT="ACCEPTED"
  else
    VERDICT="NEW"
  fi
elif [ "$HAS_ACCEPTED" -eq 1 ]; then
  VERDICT="STALE"
fi

if [ -n "$SARIF" ]; then
  if [ "$VERDICT" = "CLEAN" ] || [ "$VERDICT" = "ACCEPTED" ]; then
    RESULTS="[]"
  else
    RESULTS="[{\"ruleId\":\"kernel-cve-range\",\"level\":\"error\",\"message\":{\"text\":\"kernel $MEASURED in range ($MATCHED_CVE); verdict $VERDICT vs $BASELINE\"}}]"
  fi
  # shellcheck disable=SC2016 # literal $schema key in SARIF JSON
  printf '{"version":"2.1.0","$schema":"https://json.schemastore.org/sarif-2.1.0.json","runs":[{"tool":{"driver":{"name":"check-kernel-range","rules":[{"id":"kernel-cve-range","name":"KernelCVEExposure"}]}},"results":%s}]}\n' "$RESULTS" > "$SARIF"
fi

case "$VERDICT" in
  CLEAN) echo "CLEAN: kernel $MEASURED outside recorded ranges ($BASELINE)" ;;
  ACCEPTED) echo "ACCEPTED: kernel $MEASURED in range ($MATCHED_CVE), grandfathered in $BASELINE" ;;
  NEW) echo "NEW: kernel $MEASURED in range ($MATCHED_CVE), not in $BASELINE" >&2; exit 1 ;;
  STALE) echo "STALE: kernel $MEASURED outside recorded ranges but $BASELINE still lists accepted entries (prune it)" >&2; exit 1 ;;
esac
