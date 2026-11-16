#!/usr/bin/env bash
# tests/scripts/test-cilium-pre-mangle-guard.sh
#
# Regression probe for scripts/cilium-pre-mangle-guard.sh, run against a fake
# `iptables` on a scratch PATH so no root, node, or cluster is involved.
#
# This guard is the workaround for cilium/cilium#49784 (the transparent-socket
# mark clobber). It runs every minute on the node and its whole job is to notice
# that Cilium rebuilt its chain, so the properties that matter are the ones that
# decide whether it can be trusted to notice:
#
#   1. a chain that does not exist reports ABSENT and exits 20 - it must never
#      invent Cilium's chain
#   2. a REFUSED read reports UNREADABLE and exits 21 - an EPERM is not an
#      absence, and treating it as one would reproduce the false negative this
#      workaround exists to kill
#   3. a missing guard is inserted FIRST and exits 10 (repaired)
#   4. an already-converged chain exits 0 and changes nothing
#   5. a guard that survived but is no longer first is moved back to position 1
#      (existence is not enough: Cilium's rewrite runs before it)
#   6. duplicate guards collapse to exactly one, at position 1 (drift, not an
#      outage: the first copy still returns, but a pile must not survive)
#   7. a repair that keeps failing exits 21 and notifies ONCE, not once per tick
#   8. remove clears every copy and status then reports ABSENT
#   9. every run publishes itself as a textfile-collector artifact, because the
#      guard's health is otherwise invisible: if the cron dies the Gateway
#      degrades and no series anywhere notices (see
#      odd/tasks/host-plane-guard-observability.md). The artifact must be
#      world-readable (node-exporter reads it as uid 65534), atomic (a
#      half-written file breaks the whole scrape, not one series), and it must
#      carry the outcome as a number so `0` is a measurement, not an absence
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GUARD="$ROOT/scripts/cilium-pre-mangle-guard.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fails=0

# Fake iptables: the four invocations the guard uses, on a one-line-per-rule
# state file. `OTHER` is Cilium's own rule; `GUARD` is ours.
cat >"$WORK/iptables" <<'FAKE'
#!/usr/bin/env bash
set -u
mode="${FAKE_MODE:-$(cat "$FAKE_MODE_FILE" 2>/dev/null || echo ok)}"
state="$FAKE_STATE"
CHAIN=CILIUM_PRE_mangle
GUARD_LINE="-A $CHAIN -m mark --mark 0xf00/0xf00 -j RETURN"
OTHER_LINE="-A $CHAIN ! -o lo -m socket --transparent -j MARK --set-xmark 0x200/0xffffffff"

if printf '%s\n' "$@" | grep -qx -- '-S'; then
  case "$mode" in
    absent) echo "iptables: No chain/target/match by that name." >&2; exit 1 ;;
    eperm)  echo "iptables v1.8.13 (nf_tables): Could not fetch rule set generation id: Permission denied (you must be root)" >&2; exit 1 ;;
  esac
  echo "-N $CHAIN"
  while read -r r; do
    case "$r" in
      GUARD) echo "$GUARD_LINE" ;;
      OTHER) echo "$OTHER_LINE" ;;
    esac
  done <"$state"
  exit 0
fi
if printf '%s\n' "$@" | grep -qx -- '-C'; then
  grep -qx GUARD "$state" 2>/dev/null && exit 0 || exit 1
fi
if printf '%s\n' "$@" | grep -qx -- '-D'; then
  if grep -qx GUARD "$state" 2>/dev/null; then
    grep -vx GUARD "$state" >"$state.tmp" || true
    mv "$state.tmp" "$state"
    exit 0
  fi
  echo "iptables: Bad rule (does a matching rule exist in that chain?)." >&2
  exit 1
fi
if printf '%s\n' "$@" | grep -qx -- '-I'; then
  if [ "$mode" = insertfail ]; then
    echo "iptables: Resource temporarily unavailable." >&2; exit 1
  fi
  { echo GUARD; grep -vx GUARD "$state" 2>/dev/null || true; } >"$state.tmp"
  mv "$state.tmp" "$state"
  exit 0
fi
echo "fake iptables: unsupported invocation: $*" >&2
exit 99
FAKE
chmod +x "$WORK/iptables"
export PATH="$WORK:$PATH"
export FAKE_STATE="$WORK/state"
export FAKE_MODE_FILE="$WORK/mode"
echo ok >"$FAKE_MODE_FILE"
export STATE_DIRECTORY="$WORK/state-dir"
unset NTFY_URL || true

check() { # name, expected-exit, expected-substring, then a probe command
  local name="$1" want="$2" needle="$3"; shift 3
  local out code=0
  out="$("$@" 2>&1)" || code=$?
  if [ "$code" -ne "$want" ]; then
    echo "FAIL [$name]: exit $code, expected $want"; printf '  out: %s\n' "$out"; fails=$((fails + 1)); return
  fi
  case "$out" in
    *"$needle"*) ;;
    *) echo "FAIL [$name]: output missing '$needle'"; printf '  out: %s\n' "$out"; fails=$((fails + 1)); return ;;
  esac
  echo "ok   [$name]"
}

# 1. absent chain: report it, never invent it
: >"$FAKE_STATE"
check "absent chain -> 20" 20 "absent" env FAKE_MODE=absent "$GUARD" converge
[ ! -s "$FAKE_STATE" ] || { echo "FAIL [absent chain]: state was invented"; fails=$((fails + 1)); }

# 2. refused read is not an absence
check "refused read -> 21 UNREADABLE" 21 "cannot read" env FAKE_MODE=eperm "$GUARD" converge
check "refused read status -> UNREADABLE" 1 "UNREADABLE" env FAKE_MODE=eperm "$GUARD" status

# 3. guard missing: inserted first, exit 10
printf 'OTHER\n' >"$FAKE_STATE"
check "missing guard -> 10 repaired" 10 "repaired" env FAKE_MODE=ok "$GUARD" converge
[ "$(head -n1 "$FAKE_STATE")" = GUARD ] || { echo "FAIL [repair position]: guard is not first"; fails=$((fails + 1)); }

# 4. already converged: exit 0, no change
before="$(cat "$FAKE_STATE")"
check "converged -> 0" 0 "ok: guard present and first" env FAKE_MODE=ok "$GUARD" converge
[ "$(cat "$FAKE_STATE")" = "$before" ] || { echo "FAIL [converged]: state changed"; fails=$((fails + 1)); }

# 5. present but no longer first
printf 'OTHER\nGUARD\n' >"$FAKE_STATE"
check "misordered -> 10 repaired" 10 "repaired" env FAKE_MODE=ok "$GUARD" converge
[ "$(head -n1 "$FAKE_STATE")" = GUARD ] || { echo "FAIL [misordered]: guard still not first"; fails=$((fails + 1)); }

# 6. duplicates collapse to one at position 1
printf 'GUARD\nOTHER\nGUARD\nGUARD\n' >"$FAKE_STATE"
env FAKE_MODE=ok "$GUARD" converge >/dev/null 2>&1 || true
[ "$(grep -cx GUARD "$FAKE_STATE")" = 1 ] || { echo "FAIL [duplicates]: $(grep -cx GUARD "$FAKE_STATE") copies left"; fails=$((fails + 1)); }
[ "$(head -n1 "$FAKE_STATE")" = GUARD ] || { echo "FAIL [duplicates]: guard is not first"; fails=$((fails + 1)); }

# 7. repair that keeps failing: exit 21, ONE notification across two runs
printf 'OTHER\n' >"$FAKE_STATE"; rm -rf "$STATE_DIRECTORY"
out1="$(FAKE_MODE=insertfail "$GUARD" converge 2>&1 || true)"
out2="$(FAKE_MODE=insertfail "$GUARD" converge 2>&1 || true)"
n1="$(printf '%s' "$out1" | grep -c 'NOTIFY\[' || true)"
n2="$(printf '%s' "$out2" | grep -c 'NOTIFY\[' || true)"
[ "$n1" = 1 ] || { echo "FAIL [notify first]: $n1 notifications, expected 1"; fails=$((fails + 1)); }
[ "$n2" = 0 ] || { echo "FAIL [notify dedupe]: $n2 notifications on the second identical run, expected 0"; fails=$((fails + 1)); }
[ "$n1$n2" = "10" ] && echo "ok   [failing repair notifies once, exit $(FAKE_MODE=insertfail "$GUARD" converge >/dev/null 2>&1; echo $?)]"

# 8. remove clears every copy; status then reports ABSENT
printf 'GUARD\nOTHER\nGUARD\n' >"$FAKE_STATE"
env FAKE_MODE=ok "$GUARD" remove >/dev/null 2>&1
[ "$(grep -cx GUARD "$FAKE_STATE")" = 0 ] || { echo "FAIL [remove]: copies left"; fails=$((fails + 1)); }
check "status after remove -> ABSENT" 1 "ABSENT" env FAKE_MODE=ok "$GUARD" status

# 9. health published as a textfile-collector artifact, in its OWN subdirectory:
# a textfile dir is a shared namespace, and one foreign .prom with a conflicting
# HELP makes client_golang reject the whole gather (see
# docs/til/2026-11-16-textfile-dir-is-a-shared-namespace.md).
PROM="$STATE_DIRECTORY/textfile/metrics.prom"
printf 'OTHER\n' >"$FAKE_STATE"; rm -rf "$STATE_DIRECTORY"
env FAKE_MODE=ok "$GUARD" converge >/dev/null 2>&1 || true
if [ ! -f "$PROM" ]; then
  echo "FAIL [metrics]: no metrics.prom after a converged run"; fails=$((fails + 1))
else
  grep -qE '^cilium_pre_mangle_guard_last_run_timestamp_seconds [0-9]{10}$' "$PROM" \
    || { echo "FAIL [metrics]: timestamp series missing or not an epoch"; fails=$((fails + 1)); }
  # the first run REPAIRED, and a successful repair leaves the guard in place:
  # reporting 0 there would page on every legitimate repair
  grep -qE '^cilium_pre_mangle_guard_in_place 1$' "$PROM" \
    || { echo "FAIL [metrics]: a successful repair did not export in_place 1"; fails=$((fails + 1)); }
  want_rt="$(cat "$STATE_DIRECTORY/repaired-total" 2>/dev/null || echo 0)"
  have_rt="$(awk '/^cilium_pre_mangle_guard_repaired_total /{print $2}' "$PROM")"
  [ "$want_rt" = "$have_rt" ] \
    || { echo "FAIL [metrics]: repaired_total $have_rt, state says $want_rt"; fails=$((fails + 1)); }
  mode="$(stat -c '%a' "$PROM")"
  [ "$mode" = "644" ] \
    || { echo "FAIL [metrics]: mode $mode, must be 644 or node-exporter (65534) cannot read it"; fails=$((fails + 1)); }
  dirmode="$(stat -c '%a' "$STATE_DIRECTORY/textfile" 2>/dev/null)"
  [ "$dirmode" = "755" ] \
    || { echo "FAIL [metrics]: dir mode ${dirmode:-ausente}, must be 755 or node-exporter (65534) cannot traverse it"; fails=$((fails + 1)); }
  if ls "$STATE_DIRECTORY/textfile"/metrics.prom.tmp >/dev/null 2>&1; then
    echo "FAIL [metrics]: temp file left behind (write is not atomic)"; fails=$((fails + 1))
  fi
  # the timestamp is a clock, not a constant: a run advances it, and that
  # advance is the whole signal the staleness alert rides on
  t1="$(awk '/^cilium_pre_mangle_guard_last_run_timestamp_seconds /{print $2}' "$PROM")"
  sleep 1
  env FAKE_MODE=ok "$GUARD" converge >/dev/null 2>&1 || true
  t2="$(awk '/^cilium_pre_mangle_guard_last_run_timestamp_seconds /{print $2}' "$PROM")"
  [ "$t2" -gt "$t1" ] \
    || { echo "FAIL [metrics]: timestamp did not advance ($t1 -> $t2)"; fails=$((fails + 1)); }
  # an unreadable/failed run must publish 0: the alert distinguishes "guard
  # says it is broken" from "nothing is publishing at all"
  printf 'OTHER\n' >"$FAKE_STATE"
  env FAKE_MODE=insertfail "$GUARD" converge >/dev/null 2>&1 || true
  grep -qE '^cilium_pre_mangle_guard_in_place 0$' "$PROM" \
    || { echo "FAIL [metrics]: a failed run still claims the guard is in place"; fails=$((fails + 1)); }
  [ "$fails" -eq 0 ] && echo "ok   [metrics artifact: epoch, counter, in_place, mode 644, atomic, advancing]"
fi

echo
if [ "$fails" -eq 0 ]; then echo "PASS: all cilium-pre-mangle-guard properties hold"; else echo "FAIL: $fails assertion(s)"; exit 1; fi
