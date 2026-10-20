#!/bin/bash
set -euo pipefail

# __
# Values-subset guard (odd/tasks/app-template-5x-migration.md M8, decision S4):
# the repo's Cilium track (ADR-081, per-workload cnp.yaml files) is the single
# network-policy authority. app-template >= 5.3.0 can render
# CiliumNetworkPolicy objects from HelmRelease values (`networkpolicies` key).
# Letting the chart render them would create a second, competing policy
# mechanism, and a silent chart bump could start doing it invisibly. This gate
# makes it impossible to land:
#
#   - any `networkpolicies` key inside the HelmRelease values of an
#     app-template workload (any chart version);
#   - any installed-but-orphaned app-template OCIRepository rendered artifact.
#
# Doctrine: docs/conventions/app-template-values-subset.md
#
# Read-only stdlib scan (same discipline as check-schema-coverage.sh: python3
# stdlib only, no pyyaml, no yq). False positives (a comment containing the
# key) fail closed and are visible — remove the key, don't soften the gate.

if ! command -v python3 &>/dev/null; then
  echo "Error: python3 is not installed (the CI setup-mise step guarantees it)."
  exit 2
fi

# The three roots that can declare app-template workloads. Adding a chart
# consumer elsewhere must extend this list (see the doctrine doc).
python3 - "$@" <<'PYEOF'
import re
import sys
from pathlib import Path

roots = [Path(x) for x in (sys.argv[1:] or ["apps", "clusters", "infrastructure"])]

# Matches the never key at any indent depth: too shallow a match would let
# future nested chart shapes sneak past a 4-space-only regex.
NEVER_TREE = re.compile(r"^\s*networkpolicies:\s*(\S.*)?$")
# ChartRef block that binds a HelmRelease to the app-template OCIRepository.
CHARTREF = re.compile(
    r"chartRef:\s*\n\s*kind:\s*OCIRepository\s*\n\s*name:\s*app-template\b"
)

violations = []
scanned = 0
for root in roots:
    if not root.is_dir():
        continue
    for path in sorted(root.rglob("*.yaml")):
        text = path.read_text()
        hit = CHARTREF.search(text)
        for lineno, line in enumerate(text.splitlines(), 1):
            if NEVER_TREE.match(line):
                violations.append(f"{path}:{lineno}: networkpolicies key present (NEVER — Cilium track owns policy)")
        if hit:
            scanned += 1

if not scanned:
    print(
        "Error: no HelmRelease bound to the app-template OCIRepository was found. "
        "If app-template consumers moved to new roots, extend "
        "scripts/check-values-subset.sh ROOTS and docs/conventions/"
        "app-template-values-subset.md."
    )
    sys.exit(2)

if violations:
    for v in violations:
        print(f"FAIL {v}")
    print(
        "Values-subset guard: app-template must never render"
        " CiliumNetworkPolicy objects (decision S4, docs/conventions/"
        "app-template-values-subset.md). Remove the key; the Cilium track"
        " (cnp.yaml) is the single network-policy authority."
    )
    sys.exit(1)

print(f"values-subset guard: OK ({scanned} app-template HelmReleases scanned, 0 NEVER-key hits)")
PYEOF
