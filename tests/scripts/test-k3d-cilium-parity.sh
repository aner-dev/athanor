#!/usr/bin/env bash
# test-k3d-cilium-parity — the k3d lane must install the Cilium production runs.
#
# WHAT it catches: `mise/tasks/k3d/up` drifting from the live GitOps pin in
# `repository-oci.yaml`. A lane that validates a different datapath than
# production proves the wrong thing, and nothing else in the repo notices:
# `CILIUM_VERSION` has exactly one consumer (the `cilium install` call in the
# same script), so a wrong pin is invisible until behaviour differs.
#
# WHY a test: it is the only mechanical guard on a value a human edits by hand,
# and it fails loudly if either parse disappears (a silent skip would be worse
# than no test).
#
# Usage: tests/scripts/test-k3d-cilium-parity.sh
# Exit: 0 parity holds, 1 drift, 2 cannot evaluate.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
UP="$ROOT/mise/tasks/k3d/up"
OCI="$ROOT/infrastructure/controllers/core/networking/cilium/base/repository-oci.yaml"

lane="$(sed -n 's/^CILIUM_VERSION="\([^"]*\)".*/\1/p' "$UP" | head -1)"
live="$(sed -n 's/^[[:space:]]*tag:[[:space:]]*"\([^"]*\)".*/\1/p' "$OCI" | head -1)"

if [ -z "$lane" ] || [ -z "$live" ]; then
  printf 'CANNOT EVALUATE: parsed lane=%q live=%q (did the pin shape change?)\n' "$lane" "$live" >&2
  exit 2
fi

if [ "$lane" = "$live" ]; then
  printf 'PASS cilium parity: lane k3d installs %s, live pin %s\n' "$lane" "$live"
  exit 0
fi

printf 'FAIL cilium drift: mise/tasks/k3d/up pins %s, repository-oci.yaml pins %s\n' "$lane" "$live" >&2
printf '     the k3d lane would validate a different datapath than production.\n' >&2
exit 1
