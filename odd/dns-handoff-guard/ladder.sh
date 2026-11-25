#!/usr/bin/env bash
# ladder.sh <label> — instrument #1..N of the DNS hand-off lane (ODD
# fix/dns-handoff-guard, T3). Answers ONE question: where does the redirected
# DNS query die, and with which instrument can that be *measured*?
#
# Instruments, all inside the disposable k3d node (root uid 0 in the node
# container, host kernel):
#   I1  iptables LOG counters in mangle PREROUTING/INPUT
#         PRE1_MARKED   : position 1 (before cilium-feeder) with mark 0x200/0xf00
#         PRE1_UNMARKED : position 1, packets WITHOUT the proxy mark (control)
#         PREEND        : appended to PREROUTING (only reached if the chain returns)
#         INQ / INREPLY : mangle INPUT, query (dport 53) and reply (sport 53)
#       A LOG rule's packet counter is the measurement; the kernel message is a
#       bonus when netns logging is enabled. (CLASSIFY was tried first and the
#       kernel rejected it — see raw/ for the exact error.)
#   I2  kfree_skb tracepoint in an isolated tracefs instance, bracketed by
#       trace_marker writes, summarised by (location, reason).
#   I3  TPROXY rule counters in CILIUM_PRE_mangle (did the redirect rule match?).
#   I4  per-netns /proc/net/stat/rt_cache before/after (the pilot's instrument).
#   I5  sysctls + ip rule + table 2004 + the two route lookups the kernel makes.
#
# Read-only with respect to cluster state: the only writes are the transient LOG
# rules and the tracefs instance, both removed before the script exits.
set -uo pipefail

LABEL="${1:?usage: ladder.sh <label>}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NS="dns-handoff-guard"
NODE="k3d-fix-dns-handoff-guard-server-0"

: "${KUBECONFIG:?KUBECONFIG must be the dedicated lane kubeconfig (.k3d-fix-dns-handoff-guard.kubeconfig)}"
case "$KUBECONFIG" in
  *fix-dns-handoff-guard*) ;;
  *) echo "REFUSING: KUBECONFIG=$KUBECONFIG is not the dedicated lane kubeconfig" >&2; exit 1 ;;
esac
export CONTAINER_HOST="${CONTAINER_HOST:-unix:///run/podman-rootful/podman.sock}"

POD="probe-endpoint-dns"
CPOD="$(kubectl -n kube-system get pod -l k8s-app=cilium -o jsonpath='{.items[0].metadata.name}')"
cdbg() { kubectl -n kube-system exec "$CPOD" -c cilium-agent -- cilium-dbg "$@"; }
node() { podman exec "$NODE" sh -c "$*"; }
COREDNS_IP="$(kubectl -n kube-system get pod -l k8s-app=kube-dns -o jsonpath='{.items[0].status.podIP}')"
PROBE_IP="$(kubectl -n "$NS" get pod "$POD" -o jsonpath='{.status.podIP}')"
PROXY_MARK="$(node 'iptables -t mangle -S CILIUM_PRE_mangle | grep "TPROXY --on-port" | head -1' | sed -n 's/.*--mark \(0x[0-9a-f]*\).*/\1/p')"
PROXY_PORT="$(node 'iptables -t mangle -S CILIUM_PRE_mangle | grep "TPROXY --on-port" | head -1' | sed -n 's/.*--on-port \([0-9]*\).*/\1/p')"
# /proc/net/udp prints ports as 4 hex digits; the node container has no `ss`.
PROXY_HEX_PORT="$(printf '%04X' "$PROXY_PORT")"

uninstall_hooks() {
  node '
    for n in 1 2 3 4 5 6 7 8; do
      iptables -t mangle -D PREROUTING -p udp --dport 53 -j LOG --log-prefix "DHG_PRE1_MARKED " 2>/dev/null
      iptables -t mangle -D PREROUTING -p udp --dport 53 -m mark --mark 0x200/0xf00 -j LOG --log-prefix "DHG_PRE1_MARKED " 2>/dev/null
      iptables -t mangle -D PREROUTING -p udp --dport 53 -m mark ! --mark 0x200/0xf00 -j LOG --log-prefix "DHG_PRE1_UNMARKED " 2>/dev/null
      iptables -t mangle -D PREROUTING -p udp --dport 53 -j LOG --log-prefix "DHG_PREEND " 2>/dev/null
      iptables -t mangle -D INPUT -p udp --dport 53 -j LOG --log-prefix "DHG_INQ " 2>/dev/null
      iptables -t mangle -D INPUT -p udp --sport 53 -j LOG --log-prefix "DHG_INREPLY " 2>/dev/null
    done
    true'
}
trap uninstall_hooks EXIT

echo "===== LADDER: $LABEL ====="
echo "timestamp_utc=$(date -u +%FT%TZ)"
echo "kubeconfig=$KUBECONFIG cilium_pod=$CPOD coredns_endpoint_ip=$COREDNS_IP probe_ip=$PROBE_IP"
echo "proxy_redirect_mark=$PROXY_MARK proxy_port=$PROXY_PORT"

# --- I5: routing/sysctl state the packet meets -------------------------------
echo "--- I5 sysctls_and_rules ---"
node 'sysctl net.ipv4.conf.all.src_valid_mark net.ipv4.conf.all.route_localnet'
node 'ip rule show'
node 'ip route show table 2004'
echo "route_get_dest_lookup (iif=<node iface>, mark=proxy):"
node "ip route get $COREDNS_IP mark $PROXY_MARK 2>&1"
echo "route_get_source_validation_lookup (iif=lo, mark=proxy, daddr=probe ip):"
node "ip route get $PROBE_IP iif lo mark $PROXY_MARK 2>&1"
node "ip route get $PROBE_IP mark $PROXY_MARK 2>&1"
echo "cilium_pre_mangle:"
node 'iptables -t mangle -S CILIUM_PRE_mangle'

# --- I2: fresh kfree_skb instance -------------------------------------------
node 'cd /sys/kernel/tracing && (mkdir instances/dhg 2>/dev/null || true) && cd instances/dhg && echo 0 > tracing_on && echo > trace && echo 1 > events/skb/kfree_skb/enable && echo 4096 > buffer_size_kb 2>/dev/null; true'

# --- I1/I3: install hooks and snapshot counters ------------------------------
node '
  iptables -t mangle -I PREROUTING 1 -p udp --dport 53 -m mark --mark 0x200/0xf00 -j LOG --log-prefix "DHG_PRE1_MARKED " &&
  iptables -t mangle -I PREROUTING 2 -p udp --dport 53 -m mark ! --mark 0x200/0xf00 -j LOG --log-prefix "DHG_PRE1_UNMARKED " &&
  iptables -t mangle -A PREROUTING -p udp --dport 53 -j LOG --log-prefix "DHG_PREEND " &&
  iptables -t mangle -I INPUT 1 -p udp --dport 53 -j LOG --log-prefix "DHG_INQ " &&
  iptables -t mangle -I INPUT 2 -p udp --sport 53 -j LOG --log-prefix "DHG_INREPLY " &&
  echo hooks_installed'
echo "--- I1 hooks_chain ---"
node 'iptables -t mangle -S PREROUTING; iptables -t mangle -S INPUT'
echo "--- I1_I3 counters_before ---"
node 'iptables -t mangle -vnL PREROUTING; iptables -t mangle -vnL INPUT; iptables -t mangle -vnL CILIUM_PRE_mangle'
echo "--- I4 rt_cache_before ---"
node 'awk "NR==1{print \$1,\$8,\$9} NR>1{s+=\$8; t+=\$9} END{print \"sum_in_martian_src=\"s\" sum_in_brd=\"t}" /proc/net/stat/rt_cache'

# --- the query, with the proxy socket sampled while it is in flight ----------
( node 'cd /sys/kernel/tracing/instances/dhg && echo 1 > tracing_on && echo "DHG_START" > trace_marker; sleep 9; echo "DHG_END" > trace_marker; echo 0 > tracing_on' ) &
TRACEPID=$!
# sample the proxy socket's receive queue 40x/4s (host netns, /proc/net/udp; no ss in the node)
( for _ in $(seq 1 40); do
    node "grep -i ':$PROXY_HEX_PORT ' /proc/net/udp || echo 'port-row-absent'"
    sleep 0.1
  done > /tmp/dhg-ss-$LABEL.txt 2>&1 ) &
SSPID=$!
sleep 2
echo "--- client_query ---"
kubectl -n "$NS" exec "$POD" -- sh -c 'command -v getent >/dev/null && getent hosts example.com; echo "getent_exit=$?"' 2>&1
wait $TRACEPID 2>/dev/null
wait $SSPID 2>/dev/null

echo "--- I3_I1 counters_after ---"
node 'iptables -t mangle -vnL PREROUTING; iptables -t mangle -vnL INPUT; iptables -t mangle -vnL CILIUM_PRE_mangle'
echo "--- I4 rt_cache_after ---"
node 'awk "NR==1{print \$1,\$8,\$9} NR>1{s+=\$8; t+=\$9} END{print \"sum_in_martian_src=\"s\" sum_in_brd=\"t}" /proc/net/stat/rt_cache'
echo "--- I5 proxy_socket_sampled (host netns: /proc/net/udp row for the proxy port) ---"
sort -u /tmp/dhg-ss-$LABEL.txt 2>/dev/null | head -6
echo "--- I2 kfree_skb_window (location+reason counts) ---"
node 'cd /sys/kernel/tracing/instances/dhg && awk "/DHG_START/{f=1;next} /DHG_END/{f=0} f" trace > /tmp/window.txt; wc -l < /tmp/window.txt; grep -oE "location=[^ ]+ reason: [A-Z_]+" /tmp/window.txt | sort | uniq -c | sort -rn | head -12; echo "--- drops mentioning ip/udp/local/martian/tproxy ---"; grep -E "ip_rcv|fib_|tproxy|udp_|ip_local|martian|IP_LOCAL|IP_INADDR|IP_INVALID|NO_SOCKET" /tmp/window.txt | head -12'
echo "--- I2 kernel LOG lines (if netns logging enabled) ---"
node 'timeout 2 cat /dev/kmsg 2>/dev/null | grep -E "DHG_PRE1|DHG_PREEND|DHG_INQ|DHG_INREPLY" | head -10 || echo "no kmsg LOG lines (netns logging) — counters are the instrument"'

echo "===== END LADDER: $LABEL ====="
