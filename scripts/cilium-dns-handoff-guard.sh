#!/usr/bin/env bash
# cilium-dns-handoff-guard — deliver the DNS-proxy hand-off past source validation.
#
# WHY THIS EXISTS
# With a `toPorts[].rules.dns` CNP, Cilium redirects pod DNS to its DNS proxy
# via TPROXY (`CILIUM_PRE_mangle ... -j TPROXY --on-ip 127.0.0.1 --tproxy-mark
# 0x200`), which drops dst and leaves the skb marked 0x200. The post-TPROXY
# route-input sends the flow to `ip rule 9 fwmark 0x200/0xf00 -> table 2004`
# (local delivery to the proxy socket), but `fib_validate_source` re-resolves
# the SOURCE with the same mark; with `net.ipv4.conf.all.src_valid_mark = 1`
# the source resolves `local` too, and the packet dies silent with
# `kfree_skb reason IP_LOCAL_SOURCE` in `ip_rcv_finish_core` — measured, not
# inferred (ODD fix/dns-handoff-guard, kfree_skb task correlation + LOG-hook
# counters; the Gateway-TIL `0x0f00` mangle guard was measured and does NOT
# apply here: the chain is terminated by TPROXY before any mangle fix-up).
#
# This rule splits the two lookups the kernel fuses: it matches only the
# validation lookup (`flowi4_iif = LOOPBACK_IFINDEX`) and sends it to `main`
# (source resolves unicast via cilium_host), while the destination lookup
# keeps table 2004 (local delivery to 127.0.0.1:<proxy-port>). Cilium's mark
# and `src_valid_mark` are left untouched.
#
# SCOPE (read before applying anywhere else):
# - Measured ONLY for the DNS-proxy path in Cilium 1.20.4 / k3d. The rule also
#   matches other `iif lo` proxy-marked lookups (e.g. the 0x80200 gateway
#   hairpin family) whose behavior with this rule is UNMEASURED. Pod→VIP
#   hairpin is already unreliable without it; external ingress (iif eth0) is
#   unaffected by construction.
# - Acceptance is the canary: `fqdn-egress-canary` Completed with log proof
#   (name resolved AND connect OK). If the canary stays red, remove the rule.
#
# Usage: cilium-dns-handoff-guard.sh [status|add|remove]
# add/remove need root. Boot persistence lives in
# /etc/local.d/cilium-dns-handoff-guard.start (OpenRC `local` service).

set -euo pipefail

PRIORITY=8
SPEC='iif lo fwmark 0x200/0xf00 lookup main'
SPEC_RE='iif lo fwmark 0x200/0xf00 lookup main'

usage() {
  echo "usage: ${0##*/} [status|add|remove]" >&2
  exit 2
}

require_root() {
  if [ "$(id -u)" -ne 0 ]; then
    echo "error: '$1' needs root (try: doas ${0##*/} $1)" >&2
    exit 1
  fi
}

case "${1:-status}" in
  status)
    if ip rule show | grep -qF "$SPEC_RE"; then
      echo "PRESENT: $SPEC"
    else
      echo "ABSENT: $SPEC (toFQDNs DNS hand-off dies at source validation)"
      exit 1
    fi
    ;;
  add)
    require_root add
    if ip rule show | grep -qF "$SPEC_RE"; then
      echo "already present: $SPEC"
      exit 0
    fi
    # shellcheck disable=SC2086
    ip rule add priority "$PRIORITY" $SPEC
    echo "added: priority $PRIORITY $SPEC"
    ;;
  remove)
    require_root remove
    # shellcheck disable=SC2086
    ip rule del priority "$PRIORITY" $SPEC 2>/dev/null || true
    if ip rule show | grep -qF "$SPEC_RE"; then
      echo "error: rule still present" >&2
      exit 1
    fi
    echo "removed: $SPEC"
    ;;
  *)
    usage
    ;;
esac
