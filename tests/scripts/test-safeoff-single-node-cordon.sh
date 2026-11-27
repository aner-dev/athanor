#!/usr/bin/env bash
# test-safeoff-single-node-cordon.sh — the safeoff rail must not cordon a
# single-node cluster.
#
# Why this exists: on 2026-11-26 a forgotten post-boot `kubectl uncordon` left
# the node unschedulable. `unschedulable` lives on the node object, so it
# survives a reboot, and with one node there is nowhere to schedule to: the
# cluster comes back with everything Pending. The cordon's stated purpose —
# "stops new scheduling while pods evacuate to another node" — has no meaning
# on a single node, and the script already skips eviction there for the same
# reason. So a single-node plan/execute must not cordon unless asked.
#
# Offline by construction: kubectl, doas and systemctl are stubs on PATH. The
# run is PLAN mode (no --execute), so `act` never executes a mutating command.
# A green run proves the decision, not the rail.
#
# Convention: `bash tests/scripts/test-safeoff-single-node-cordon.sh`

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/safe-poweroff.sh"

PASS=0
FAIL=0
ok()   { printf 'PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad()  { printf 'FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }

[[ -f "$SCRIPT" ]] || { printf 'FAIL  script not found: %s\n' "$SCRIPT"; exit 2; }

SB="$(mktemp -d)" || { echo "probe: mktemp sandbox unusable" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT

mkdir -p "$SB/bin"

# kubectl stub: answers the three reads the preflight performs, one node.
cat > "$SB/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == "get" && "$2" == "node" ]]; then
  echo "node/athanor-node-01"; exit 0
fi
if [[ "$1" == "get" && "$2" == "nodes" ]]; then
  if [[ "${3:-}" == "-o" ]]; then echo "node/athanor-node-01"; else echo "athanor-node-01   Ready   control-plane   60d   v1.34.5+k3s1"; fi
  exit 0
fi
exit 0
STUB
printf '#!/usr/bin/env bash\nexit 0\n' > "$SB/bin/doas"
printf '#!/usr/bin/env bash\nexit 0\n' > "$SB/bin/systemctl"
chmod +x "$SB/bin/kubectl" "$SB/bin/doas" "$SB/bin/systemctl"

run_plan() { # run_plan [extra args...]
  env PATH="$SB/bin:$PATH" bash "$SCRIPT" --drain --skip-etcd-snapshot "$@" 2>&1
}

# --- 1. default: no cordon on a single node -----------------------------------
out="$(run_plan)"
if printf '%s' "$out" | grep -Eq 'kubectl cordon'; then
  bad "single-node plan still issues 'kubectl cordon' (a cordon survives reboot; a forgotten uncordon leaves the cluster with nothing schedulable)"
  printf '%s\n' "$out" | grep -E 'cordon' | sed 's/^/      | /'
else
  ok "single-node plan does not cordon"
fi

if printf '%s' "$out" | grep -Eqi 'cordon skipped'; then
  ok "the skip is explained in the output"
else
  bad "cordon skip is silent — a rail that changes behaviour silently is worse than one that explains"
fi

# --- 2. the debt note only belongs to a real cordon ---------------------------
if printf '%s' "$out" | grep -qi 'a cordon survives a reboot'; then
  bad "prints the uncordon debt note while no cordon was issued (false alarm trains people to ignore it)"
else
  ok "no uncordon debt note when nothing was cordoned"
fi

# --- 3. --cordon stays available as an explicit opt-in ------------------------
out_opt="$(run_plan --cordon)"
if printf '%s' "$out_opt" | grep -Eq 'kubectl cordon'; then
  ok "--cordon still cordons on request"
else
  bad "--cordon no longer cordons: the escape hatch is gone"
fi

printf '\n%s: %d passed, %d failed\n' "$(basename "$0")" "$PASS" "$FAIL"
[[ "$FAIL" -eq 0 ]] || exit 1
