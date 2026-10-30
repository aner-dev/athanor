#!/bin/bash
#
# check-vmrules.sh — read-only mechanical checks for the alerting plane.
#
# Enforces the rule contract of docs/conventions/scrape-contract.md §5 and
# B5 (absence semantics):
#
#   C1 absence-arm      an alerting rule that tests `up{job="X"} == 0` must also carry
#                        an `absent(up{job="X"})` arm for the SAME job
#   C2 static-job-label an alerting rule's absent arm must be backed by a static
#                        `labels: {job: "X"}` on the rule
#   C3 alertgroup       an alerting rule's effective alertgroup must be in the closed enum
#   C4 unique-names     an alert name must be unique across all files
#   C5 inventory-cover  every required inventory job must have a down rule
#   C6 rule kind        a rule must carry `alert` or `record` (a typo'd key
#                        would otherwise be read as a recording rule)
#
# Baseline: the repo's CI doctrine is "absolute green not required on a
# known-red base, zero NEW failures vs baseline required" (see
# .forgejo/workflows/pr-gate.yaml). Findings recorded in
# tests/observability/rule-baseline.yaml are known and tracked; a finding
# that is NOT in the baseline FAILS, and so does a baseline entry whose
# finding is gone (that is what makes the baseline shrink instead of rot).
#
# Read-only: no network, no cluster access, no writes.
#
# Usage:
#   check-vmrules.sh [--rules-dir DIR]... [--inventory FILE] [--baseline FILE]
#   check-vmrules.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

usage() {
  cat <<'EOF'
Usage: check-vmrules.sh [--rules-dir DIR]... [--inventory FILE] [--baseline FILE]

  --rules-dir DIR   root to scan for VMRule objects (repeatable).
                    Default: apps infrastructure
  --inventory FILE  the scrape inventory SSOT.
                    Default: tests/observability/expected-targets.yaml
  --baseline FILE   the known-findings baseline.
                    Default: tests/observability/rule-baseline.yaml

Exits 0 when there are no NEW findings and no stale baseline entries,
non-zero otherwise. No network, no cluster, read-only.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

for cmd in python3 yq; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "Error: $cmd is not installed (the CI setup-mise step guarantees it)." >&2
    exit 2
  fi
done

exec python3 "$SCRIPT_DIR/vmrules.py" "$@"
