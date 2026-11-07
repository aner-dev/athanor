#!/bin/sh
# diag-gateway-synsack.sh — correlated PRE/POST mangle LOG for gateway upstream replies.
#
# Privilege model: root ONLY via a doas nopass exception on the INSTALLED path
# (/usr/local/sbin/athanor-gwdiag, root-owned 0755). This repo copy is SOURCE;
# a human promotes it after review (install -o root -g root -m 0755) and owns
# the single doas.d line. The agent NEVER edits the installed copy.
#
# What root CAN do through this wrapper: -j LOG inserts/deletes with the fixed
# GWDIAG- prefixes, ip/dmesg/ss reads, and READ-ONLY chain/counter/conntrack
# dumps (subcommands `filter` and `ct`). What it CANNOT do: any other iptables
# target, any ip mutation, anything outside the subcommands below.
# full-run always removes its LOG rules (trap EXIT/INT/TERM).
#
# Fixes the 2026-11-06 relay failure mode: waits for the SYN-SENT socket
# (retry loop) instead of sampling ss before curl connects.
set -u

# Pod IP is resolved live (pod churns across reboots); doas strips the
# environment so callers cannot inject it. Fallback is the incident-day IP.
POD_IP="${POD_IP:-$(kubectl get pod -n forgejo -l app=forgejo -o jsonpath='{.items[0].status.podIP}' 2>/dev/null)}"
POD_IP="${POD_IP:-10.42.253.29}"
PRE_PREFIX="GWDIAG-PRE: "
POST_PREFIX="GWDIAG-POST: "
FLT_PREFIX="GWDIAG-FLT: "
END_PREFIX="GWDIAG-END: "
POSTPRE_PREFIX="GWDIAG-PRE2: "

die() { echo "gwdiag: $*" >&2; exit 1; }

is_num() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

ss_sport() {
  # envoy upstream sport(s) to the pod currently SYN-SENT; empty when none.
  ss -tnp state syn-sent '( dport = :3000 )' 2>/dev/null \
    | awk '$4 ~ /:3000$/ { n = split($3, a, ":"); print a[n]; }' | head -1
}

wait_sport() {
  timeout="${1:-8}"; i=0
  while [ "$i" -lt "$timeout" ]; do
    sport="$(ss_sport)"
    if [ -n "$sport" ] && is_num "$sport"; then echo "$sport"; return 0; fi
    sleep 1; i=$((i + 1))
  done
  return 1
}

log_on() {
  sport="$1"; is_num "$sport" || die "sport no numerico"
  iptables -t mangle -I PREROUTING -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$PRE_PREFIX" --log-level 7
  iptables -t mangle -I INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$POST_PREFIX" --log-level 7
  # Third checkpoint: top of filter INPUT, i.e. BEFORE CILIUM_INPUT/ts-input.
  # PRE+POST+FLT = reached filter; PRE+POST sin FLT = dropped inside mangle
  # INPUT or between hooks; PRE sin POST = died before mangle INPUT.
  iptables -t filter -I INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$FLT_PREFIX" --log-level 7
  # Fourth checkpoint: APPENDED, so it is the last rule of filter INPUT. A packet
  # dropped by CILIUM_INPUT/ts-input/KUBE-FIREWALL never reaches it. FLT+END =
  # survived filter; FLT sin END = dropped inside filter INPUT.
  iptables -t filter -A INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$END_PREFIX" --log-level 7
  # Fifth checkpoint: APPENDED to mangle PREROUTING, so it runs AFTER
  # CILIUM_PRE_mangle and AFTER the CONNMARK restore. This is the first point
  # where a mark rewritten by Cilium's transparent-socket rule is visible.
  iptables -t mangle -A PREROUTING -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$POSTPRE_PREFIX" --log-level 7
  echo "log-on sport=$sport"
}

log_off() {
  sport="$1"; is_num "$sport" || die "sport no numerico"
  iptables -t mangle -D PREROUTING -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$PRE_PREFIX" --log-level 7 2>/dev/null || true
  iptables -t mangle -D INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$POST_PREFIX" --log-level 7 2>/dev/null || true
  iptables -t filter -D INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$FLT_PREFIX" --log-level 7 2>/dev/null || true
  iptables -t filter -D INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$END_PREFIX" --log-level 7 2>/dev/null || true
  iptables -t mangle -D PREROUTING -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$POSTPRE_PREFIX" --log-level 7 2>/dev/null || true
  echo "log-off sport=$sport"
}

log_list() {
  iptables -t mangle -L PREROUTING --line-numbers -v -n 2>/dev/null | grep GWDIAG || true
  iptables -t mangle -L INPUT --line-numbers -v -n 2>/dev/null | grep GWDIAG || true
  iptables -t filter -L INPUT --line-numbers -v -n 2>/dev/null | grep GWDIAG || true
}

# Read-only chain dumps. Covers the two chains this incident never inspected:
# filter INPUT (DROP between mangle-INPUT and the socket) and the rule TEXT that
# makes the reply mark mutate (Cilium CONNMARK restore in mangle PREROUTING).
# Counters use -x (exact integers) so deltas are computable.
filter_dump() {
  echo "== filter INPUT (-x)"
  iptables -t filter -L INPUT --line-numbers -v -n -x 2>&1 | head -40
  echo "== mangle PREROUTING (-x)"
  iptables -t mangle -L PREROUTING --line-numbers -v -n -x 2>&1 | head -40
  echo "== raw PREROUTING"
  iptables -t raw -L PREROUTING --line-numbers -v -n -x 2>&1 | head -20
  echo "== mangle -S PREROUTING (rule text)"
  iptables -t mangle -S PREROUTING 2>&1 | head -40
  echo "== filter -S INPUT (rule text)"
  iptables -t filter -S INPUT 2>&1 | head -40
  for ch in CILIUM_INPUT ts-input KUBE-FIREWALL CILIUM_PRE_mangle; do
    case "$ch" in CILIUM_PRE_mangle) t=mangle ;; *) t=filter ;; esac
    echo "== $t -S $ch (rule text)"
    iptables -t "$t" -S "$ch" 2>&1 | head -25
  done
}

# The conntrack entry for the gateway upstream flow. [UNREPLIED] means the reply
# never passed the PREROUTING conntrack hook; ASSURED means it did. `mark=` is
# the ctmark Cilium saved (identity bits live in 0xff0000).
ct_lines() {
  echo "== nf_conntrack for $POD_IP:3000"
  if [ ! -r /proc/net/nf_conntrack ]; then
    echo "gwdiag: /proc/net/nf_conntrack no legible (correr via doas)"; return 0
  fi
  grep -F "$POD_IP" /proc/net/nf_conntrack | grep -F 'dport=3000' | head -10 || true
}

# Packet-counter delta between two `iptables-save -c` snapshots. Lines are
# "[pkts:bytes] -A CHAIN ...rest"; rules are matched by their text, so a DROP
# inside a sub-chain (CILIUM_INPUT, ts-input, KUBE-FIREWALL) is attributable.
counters_delta() {
  before="$1"; after="$2"
  awk '
    function pk(line,  c) { c = substr(line, 2, index(line, ":") - 2); return c }
    function rule(line) { return substr(line, match(line, /\] /) + 2) }
    FNR == NR {
      if ($0 ~ /^\[[0-9]+:[0-9]+\] /) { base[rule($0)] = pk($0) }
      next
    }
    $0 ~ /^\[[0-9]+:[0-9]+\] / {
      r = rule($0); now = pk($0)
      if ((r in base) && base[r] != now) printf "%6s -> %-6s %s\n", base[r], now, r
    }' "$before" "$after"
}

route_marks() {
  for m in 0x35550f01 0x35080f01 0x80a00 0xa00 0x80b00; do
    echo "== mark $m"; ip route get 10.42.61.59 mark "$m"
  done
}

full_run() {
  url="${1:-https://forgejo.athanor.local/}"
  sport=""
  snap_before=""; snap_after=""; ct_after=""
  cleanup() {
    [ -n "$sport" ] && log_off "$sport" >/dev/null 2>&1
    [ -n "$snap_before" ] && rm -f "$snap_before"
    [ -n "$snap_after" ] && rm -f "$snap_after"
    [ -n "$ct_after" ] && rm -f "$ct_after"
    return 0
  }
  trap cleanup EXIT INT TERM
  snap_before="$(mktemp)"; snap_after="$(mktemp)"; ct_after="$(mktemp)"
  iptables-save -c -t filter >"$snap_before" 2>&1 || true
  iptables-save -c -t mangle >>"$snap_before" 2>&1 || true
  curl -k -s -o /dev/null --max-time 10 "$url" &
  CURLPID=$!
  sport="$(wait_sport 6)" || {
    kill "$CURLPID" 2>/dev/null || true; wait 2>/dev/null || true
    die "sin SYN-SENT a :3000 en 6s"
  }
  log_on "$sport"
  wait "$CURLPID" 2>/dev/null || true
  # Capture the flow's conntrack entry while the socket may still exist.
  grep -E "(src|dst)=$POD_IP .*sport=$sport |sport=3000 dport=$sport " /proc/net/nf_conntrack \
    >"$ct_after" 2>/dev/null || true
  sleep 2
  log_off "$sport"
  iptables-save -c -t filter >"$snap_after" 2>&1 || true
  iptables-save -c -t mangle >>"$snap_after" 2>&1 || true
  trap - EXIT INT TERM
  echo "--- GWDIAG sport=$sport"
  dmesg | grep -E "GWDIAG-(PRE|PRE2|POST|FLT|END): " | grep "DPT=$sport" | tail -24
  echo "--- filter+mangle packet-counter deltas (only rules that moved)"
  [ -s "$snap_before" ] || echo "gwdiag: WARN snapshot vacio (¿sin permiso?)"
  counters_delta "$snap_before" "$snap_after" | head -20
  echo "--- conntrack (gateway upstream flow)"
  [ -s "$ct_after" ] && head -6 "$ct_after" || echo "(SIN entry conntrack para sport=$sport)"
  rm -f "$snap_before" "$snap_after" "$ct_after"
}

usage() {
  echo "uso: $0 {sport [timeout]|log-on <sport>|log-off <sport>|log-list|route-marks|filter|ct|mark-probe|probe-trace [transparent|plain] [sport]|full-run [url]}" >&2
  exit 2
}

# Controlled A/B on the mark alone: a plain TCP connect to the pod, once per mark,
# with SO_MARK set. Same route, same source IP, same destination as Envoy; the
# ONLY variable is the mark. Bisects an observed mark-dependent loss.
mark_probe() {
  python3 - "$POD_IP" <<'PYEOF'
import socket, sys
pod, port, SO_MARK = sys.argv[1], 3000, 36
marks = [("0x0", 0x0), ("0x80b00 envoy-SYN", 0x80b00), ("0xa00 rule9-proxy-egress", 0xa00),
         ("0x200 rule-2004", 0x200), ("0x80000 tailscale-mask", 0x80000),
         ("0x35550f01 reply-PRE", 0x35550f01), ("0x35080f01 reply-POST", 0x35080f01)]
def attempt(mark, timeout=1.5):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        if mark:
            s.setsockopt(socket.SOL_SOCKET, SO_MARK, mark)
        s.settimeout(timeout)
        s.connect((pod, port))
        return "OK"
    except PermissionError:
        return "EPERM (SO_MARK needs root)"
    except socket.timeout:
        return "TIMEOUT"
    except OSError as e:
        return "ERR %s %s" % (e.errno, e.strerror)
    finally:
        s.close()
for label, mark in marks:
    print("mark=%-24s -> %s" % (label, attempt(mark)))
PYEOF
}

# Same TCP connect as mark-probe, but with a FIXED source port so the reply is
# covered by the GWDIAG checkpoints, and with the socket attribute Envoy actually
# has: IP_TRANSPARENT. Compares a transparent socket against a plain one on the
# identical route/mark, and shows whether the reply still reaches mangle INPUT.
probe_trace() {
  mode="${1:-transparent}"
  sport="${2:-45600}"
  is_num "$sport" || die "sport no numerico"
  log_on "$sport"
  python3 - "$POD_IP" "$sport" "$mode" <<'PYEOF'
import socket, sys
pod, sport, mode = sys.argv[1], int(sys.argv[2]), sys.argv[3]
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
try:
    if mode == "transparent":
        s.setsockopt(socket.IPPROTO_IP, 19, 1)          # IP_TRANSPARENT
    s.setsockopt(socket.SOL_SOCKET, 36, 0x80b00)        # SO_MARK (Envoy's SYN mark)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("", sport))
    s.settimeout(3)
    s.connect((pod, 3000))
    print("probe mode=%s sport=%s -> OK (established)" % (mode, sport))
except Exception as e:
    print("probe mode=%s sport=%s -> FAIL %s" % (mode, sport, e))
finally:
    s.close()
PYEOF
  sleep 2
  log_off "$sport"
  echo "--- GWDIAG para sport=$sport (mode=$mode)"
  dmesg | grep -E "GWDIAG-(PRE|PRE2|POST|FLT|END): " | grep "DPT=$sport" | tail -12
}

cmd="${1:-}"; case "$cmd" in
  sport) wait_sport "${2:-8}" ;;
  log-on) log_on "${2:-}" ;;
  log-off) log_off "${2:-}" ;;
  log-list) log_list ;;
  route-marks) route_marks ;;
  full-run) full_run "${2:-}" ;;
  filter) filter_dump ;;
  ct) ct_lines ;;
  mark-probe) mark_probe ;;
  probe-trace) probe_trace "${2:-transparent}" "${3:-45600}" ;;
  *) usage ;;
esac
