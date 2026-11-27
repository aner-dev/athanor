#!/usr/bin/env bash
# test-k3d-conformance-gate-posture.sh — regression for the k3d conformance lane.
#
# Proves the gate posture and honest stage declarations without creating a
# cluster: Stage 3 CNP validation stays the hard gate, connectivity is
# informational with visible rc/artifacts, up waits for Cilium and
# local-path-provisioner, loop does not execute Flux bootstrap, failure
# propagation and teardown remain intact, and README no longer lies.
#
# Offline by construction. A green run is static proof only: the live evidence
# is recorded in odd/tasks/k3d-conformance-lane.md L6.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
V="$ROOT/mise/tasks/k3d/validate"
U="$ROOT/mise/tasks/k3d/up"
L="$ROOT/mise/tasks/k3d/loop"
R="$ROOT/README.md"

fail=0
pass() { printf 'PASS  %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }
has() { grep -Fq -- "$1" "$2"; }
chk() { if has "$2" "$3"; then pass "$1"; else bad "$1"; fi; }

for f in "$V" "$U" "$L"; do
  if bash -n "$f"; then pass "syntax $f"; else bad "syntax $f"; fi
done

chk 'S5 set -e retained' 'set -euo pipefail' "$V"
chk 'S5 stage3 hard gate' 'run cilium-dbg preflight validate-cnp' "$V"
chk 'S5 connectivity flags' "--test '!/pod-to-world'" "$V"
chk 'S5 rc captured' '|| CONNECTIVITY_RC=$?' "$V"
chk 'S5 informational' 'NOT A GATE' "$V"
chk 'S6/S7 cilium wait' 'run cilium status --wait' "$U"
chk 'S6/S7 provisioner wait' 'run kubectl -n kube-system rollout status deploy/local-path-provisioner --timeout=180s' "$U"
chk 'S4 stage2 skipped' 'SKIPPED BY DESIGN' "$L"
chk 'S4 P7 signal' 'P7 remains a SIGNAL' "$L"

if grep -Eq '^[[:space:]]*(flux bootstrap git|flux reconcile)' "$L"; then
  bad 'no executed Flux command'
else
  pass 'no executed Flux command'
fi

chk 'README truth' 'does NOT run `flux bootstrap git`' "$R"
if has 'bootstraps Flux from the slice branch' "$R"; then
  bad 'no stale bootstrap claim'
else
  pass 'no stale bootstrap claim'
fi

d="$(mktemp -d)"
trap 'rm -rf "$d"' EXIT
cat > "$d/mise" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${TRACE:?}"
case "$2" in
  k3d:validate) exit 7 ;;
esac
exit 0
STUB
chmod +x "$d/mise"

set +e
TRACE="$d/trace" PATH="$d:$PATH" bash "$L" all > "$d/out" 2>&1
rc=$?
set -e

if [ "$rc" -eq 7 ]; then
  pass 'validate rc propagates'
else
  bad "validate rc propagates (got $rc, want 7)"
fi
if grep -Fq 'k3d:down' "$d/trace"; then
  pass 'down always runs'
else
  bad 'down always runs'
fi

printf '\n%s\n' '----------------------------------------------------------'
if [ "$fail" -eq 0 ]; then
  printf 'PASS: k3d conformance gate posture\n'
else
  printf 'FAIL: k3d conformance gate posture (%d failed)\n' "$fail"
fi
exit "$fail"
