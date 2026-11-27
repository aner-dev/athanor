#!/usr/bin/env bash
# test-arp-watchdog-boot-grace.sh — the ARP watchdog must not shout while the
# node is still booting, and must shout for real once it is up.
#
# Why this exists (odd/tasks/arp-watchdog-boot-grace.md, S1-S5): the CronJob
# runs every 5 minutes and the athanor node comes back from its daily safeoff
# reboot in ~6 minutes, so before the grace EVERY reboot manufactured 1-3 red
# Jobs and ~20 hours of `Error` pods in `kubectl get pods -n kube-system` for a
# VIP set that is dark only because nothing is listening yet. Measured
# 2026-11-27:
#     DARK: 192.168.100.247 — no TCP service port answered
#     RESULT: 4/8 VIP(s) dark or unverifiable
# and thirty seconds later the same CronJob reported `Complete 1/1`.
#
# Offline by construction: `curl`, `timeout`, `jq` and `arping` are stubs on a
# scratch PATH, no real socket is ever dialled, and the node's boot age comes
# from a fixture `uptime` under a PROC_ROOT override (the house idiom of
# scripts/check-gateway-martians.sh). The 8 VIPs are TEST-NET addresses in the
# production shape (one VIP, several service ports) so the summary line reads
# `RESULT: 1/8` exactly as it does on the node.
#
# Directions proven, each one an effect the specs name:
#   1. young node      -> exit 0, GRACE line with the grace AND the remaining
#                         seconds, no DARK:, no ALERT:, no VIP probed (S1, S3)
#   2. old node + dark -> exit 1, `DARK: <vip>` and `ALERT:` still printed,
#                         RESULT: 1/8 (S2: the grace never weakens a verdict)
#   3. probe unusable  -> WARN and the SAME normal verdict as (2): the boot-age
#                         probe fails loud, it never silently skips the sweep
#   4. old node, all serving -> exit 0, `RESULT: all 8 VIP(s) serving TCP`
#      (the pre-existing green path, untouched by the guard)
#
# Convention: `bash tests/scripts/test-arp-watchdog-boot-grace.sh`

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/infrastructure/controllers/core/networking/cilium/base/arp-watchdog.sh"
GRACE=900

PASS=0
FAIL=0
ok()  { printf 'PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf 'FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }
hasp() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }

[[ -f "$SCRIPT" ]] || { printf 'FAIL  script not found: %s\n' "$SCRIPT"; exit 2; }

SB="$(mktemp -d)" || { echo "probe: mktemp sandbox unusable" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT

mkdir -p "$SB/bin" "$SB/proc-young" "$SB/proc-old" "$SB/proc-missing" "$SB/cooldown"

# Boot-age fixtures. /proc/uptime's first field is seconds since boot; the
# second (idle) field is present so the fixture has the real shape.
printf '%s\n' '120.42 300.00' > "$SB/proc-young/uptime"
printf '%s\n' '3600.00 1200.00' > "$SB/proc-old/uptime"
# "$SB/proc-missing" deliberately has no uptime file: the probe-failure direction.

# --- PATH stubs: no cluster, no socket, no real timeout ----------------------
# Only the nominated dark VIP refuses the handshake. The `/dev/tcp` payload is
# never executed, so this is a decision about the verdict, not a probe.
cat > "$SB/bin/timeout" <<'STUB'
#!/usr/bin/env bash
target=""
for arg in "$@"; do
  case "$arg" in
    */dev/tcp/*) target="${arg#*/dev/tcp/}"; target="${target%%/*}" ;;
  esac
done
if [[ -n "$target" && "$target" == "${FAKE_DARK_VIP:-}" ]]; then
  exit 124
fi
exit 0
STUB

# Discovery is skipped (--no-discover), so this stands in for the L7 diagnostic
# and the ntfy push. Code 000 is "no HTTP answer", which the script already
# treats as healthy context for an opaque TCP front.
cat > "$SB/bin/curl" <<'STUB'
#!/usr/bin/env bash
printf '%s' 000
exit 0
STUB

printf '#!/usr/bin/env bash\nexit 0\n' > "$SB/bin/jq"
printf '#!/usr/bin/env bash\nexit 0\n' > "$SB/bin/arping"
chmod +x "$SB/bin/timeout" "$SB/bin/curl" "$SB/bin/jq" "$SB/bin/arping"

# 8 VIPs in production shape (one VIP, its real service ports). TEST-NET
# addresses: if a stub ever failed to intercept, the dial would go nowhere
# instead of hitting the live LAN VIP set.
# shellcheck disable=SC2054  # the commas are inside each --vip IP:port,port value
VIP_ARGS=(
  --vip 192.0.2.1:80,443
  --vip 192.0.2.2:80,443,2222,9444
  --vip 192.0.2.3:53
  --vip 192.0.2.4:2222
  --vip 192.0.2.5:80
  --vip 192.0.2.6:443
  --vip 192.0.2.7:443
  --vip 192.0.2.8:80
)
DARK_VIP=192.0.2.7
# An address outside the list: the "everything serves" direction.
NONE_DARK=203.0.113.254

run_watchdog() { # run_watchdog <proc_root> <dark_vip>
  env PATH="$SB/bin:$PATH" \
      PROC_ROOT="$1" \
      BOOT_GRACE="$GRACE" \
      FAKE_DARK_VIP="$2" \
      bash "$SCRIPT" --no-discover --timeout 1 --cooldown 0 \
        --cooldown-dir "$SB/cooldown" "${VIP_ARGS[@]}" 2>&1
}

# --- 1. inside the boot window: quiet, explicit, exit 0 (S1, S3) -------------
out="$(run_watchdog "$SB/proc-young" "$DARK_VIP")"
rc=$?
if [[ "$rc" -eq 0 ]]; then
  ok "young node: exit 0 (a booting node must not manufacture a red Job)"
else
  bad "young node: exit $rc, expected 0 — the boot window is not suppressing the verdict"
fi
if hasp "$out" 'GRACE:'; then
  ok "young node: the run explains itself with a GRACE line"
else
  bad "young node: no GRACE line — a silent skip is not evidence"
fi
if hasp "$out" '120s into boot' && hasp "$out" '780s of grace remaining'; then
  ok "young node: names the boot age (120s) and the remaining grace (780s)"
else
  bad "young node: GRACE line does not name the boot age and the remaining seconds"
  printf '%s\n' "$out" | sed 's/^/      | /'
fi
if hasp "$out" "grace ${GRACE}s"; then
  ok "young node: names the grace value (${GRACE}s)"
else
  bad "young node: GRACE line does not name the ${GRACE}s grace"
fi
if hasp "$out" 'DARK:'; then
  bad "young node: printed DARK: inside the boot window (S1)"
else
  ok "young node: no DARK: verdict"
fi
if hasp "$out" 'ALERT:'; then
  bad "young node: printed ALERT: inside the boot window (S1) — a page per reboot gets muted"
else
  ok "young node: no ALERT: push"
fi
if hasp "$out" 'OK:'; then
  bad "young node: probed anyway (an OK: line means the sweep ran) — the window must not probe into noise"
else
  ok "young node: no VIP was probed (sweep deferred, not judged)"
fi

# --- 2. past the window, a genuinely dark VIP still fails (S2) --------------
out="$(run_watchdog "$SB/proc-old" "$DARK_VIP")"
rc=$?
if [[ "$rc" -eq 1 ]]; then
  ok "old node + dark VIP: exit 1"
else
  bad "old node + dark VIP: exit $rc, expected 1 — the grace must never soften a real verdict"
fi
if hasp "$out" "DARK: $DARK_VIP — no TCP service port answered"; then
  ok "old node + dark VIP: DARK verdict printed verbatim"
else
  bad "old node + dark VIP: missing 'DARK: $DARK_VIP — no TCP service port answered'"
  printf '%s\n' "$out" | sed 's/^/      | /'
fi
if hasp "$out" "ALERT: Cilium L2 datapath dark: $DARK_VIP"; then
  ok "old node + dark VIP: ALERT line still printed"
else
  bad "old node + dark VIP: ALERT line missing"
fi
if hasp "$out" 'RESULT: 1/8 VIP(s) dark or unverifiable'; then
  ok "old node + dark VIP: RESULT: 1/8 summary intact"
else
  bad "old node + dark VIP: RESULT summary wrong or missing"
  printf '%s\n' "$out" | sed 's/^/      | /'
fi
if hasp "$out" 'GRACE:'; then
  bad "old node: printed a GRACE line past the window — the bound is not being evaluated"
else
  ok "old node: no GRACE line past the window"
fi

# --- 3. unusable boot-age probe: warn loudly, keep the normal verdict ---------
out="$(run_watchdog "$SB/proc-missing" "$DARK_VIP")"
rc=$?
if hasp "$out" 'WARN:'; then
  ok "probe failure: warns instead of skipping silently"
else
  bad "probe failure: silent — a guard that cannot measure must say so"
fi
if [[ "$rc" -eq 1 ]] && hasp "$out" 'DARK:' && hasp "$out" 'RESULT: 1/8'; then
  ok "probe failure: falls through to the normal verdict (exit 1, DARK:, RESULT: 1/8)"
else
  bad "probe failure: did not fall through to the normal verdict (exit $rc)"
  printf '%s\n' "$out" | sed 's/^/      | /'
fi
if hasp "$out" 'GRACE:'; then
  bad "probe failure: claimed a grace it could not measure"
else
  ok "probe failure: claims no grace"
fi

# --- 4. past the window, everything serving: the old green path holds --------
out="$(run_watchdog "$SB/proc-old" "$NONE_DARK")"
rc=$?
if [[ "$rc" -eq 0 ]] && hasp "$out" 'RESULT: all 8 VIP(s) serving TCP'; then
  ok "old node, all serving: exit 0 and 'RESULT: all 8 VIP(s) serving TCP' preserved"
else
  bad "old node, all serving: green path regressed (exit $rc)"
  printf '%s\n' "$out" | sed 's/^/      | /'
fi

printf '\n%s: %d passed, %d failed\n' "$(basename "$0")" "$PASS" "$FAIL"
[[ "$FAIL" -eq 0 ]] || exit 1
