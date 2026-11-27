#!/usr/bin/env bash
# guard.sh <apply|revert|apply-g0|revert-g0|status> — the guard knobs of the DNS
# hand-off lane (ODD fix/dns-handoff-guard, T3).
#
# ALL knobs act on the disposable k3d node only (root uid 0 inside the node
# container), never on the live cluster. One knob per cycle; every apply has its
# measured revert.
#
# G1 (the candidate, DESIGNED FROM THE LADDER — see REPORT-GUARD.md §3):
#   ip rule add prio 8 iif lo fwmark 0x200/0xf00 lookup main
#   Measured chain: the DNS query reaches mangle PREROUTING with Cilium's proxy
#   magic 0x21a80200, CILIUM_PRE_mangle TPROXY matches it (counter +N), TPROXY
#   sets mark 0x200 and drops dst, the post-TPROXY route lookup sends the flow to
#   `ip rule 9 fwmark 0x200/0xf00 -> table 2004 (local default dev lo)`, and then
#   `fib_validate_source` re-resolves the SOURCE with the same mark; the source
#   resolves `local` and the packet dies with `IP_LOCAL_SOURCE` at
#   ip_rcv_finish_core. `fib_validate_source` performs its lookup with
#   `flowi4_iif = LOOPBACK_IFINDEX` while the destination lookup carries
#   `iif = <lxc>`, so a higher-priority rule matching `iif lo` splits the two:
#   the validation lookup goes to `main` (source = unicast via cilium_host) and
#   the destination lookup keeps table 2004 (local delivery to the proxy socket).
#
# G0 (REJECTED, kept for the record): the Gateway TIL guard
#   iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN
#   It targets a mark-rewrite INSIDE mangle; here the chain is terminated by
#   TPROXY and the drop happens after it, in the routing/validation step, so the
#   guard cannot see the packet. Measured: unchanged (still received=0).
set -uo pipefail

ACTION="${1:?usage: guard.sh <apply|revert|apply-g0|revert-g0|status>}"
NODE="k3d-fix-dns-handoff-guard-server-0"
PROXY_MAGIC="0x200/0xf00"

: "${CONTAINER_HOST:=unix:///run/podman-rootful/podman.sock}"
export CONTAINER_HOST
node() { podman exec "$NODE" sh -c "$*"; }

case "$ACTION" in
  apply)
    node "ip rule del prio 8 iif lo fwmark $PROXY_MAGIC lookup main 2>/dev/null; \
          ip rule add prio 8 iif lo fwmark $PROXY_MAGIC lookup main && \
          echo G1_APPLIED: ip rule add prio 8 iif lo fwmark $PROXY_MAGIC lookup main"
    ;;
  revert)
    node "ip rule del prio 8 iif lo fwmark $PROXY_MAGIC lookup main 2>/dev/null; \
          echo G1_REVERTED; ip rule show"
    ;;
  apply-g0)
    node "iptables -t mangle -D CILIUM_PRE_mangle -m mark --mark 0x0f00/0x0f00 -j RETURN 2>/dev/null; \
          iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN && \
          echo G0_APPLIED: iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN"
    ;;
  revert-g0)
    node "iptables -t mangle -D CILIUM_PRE_mangle -m mark --mark 0x0f00/0x0f00 -j RETURN 2>/dev/null; \
          echo G0_REVERTED"
    ;;
  status)
    node "sysctl net.ipv4.conf.all.src_valid_mark; ip rule show; iptables -t mangle -S CILIUM_PRE_mangle"
    ;;
  *) echo "unknown action '$ACTION'" >&2; exit 2 ;;
esac
