#!/usr/bin/env bash
# cilium-proxy-return-rule — deliver L7/Gateway proxy-return replies locally.
#
# WHY THIS EXISTS
# cilium-envoy stamps upstream connections from the Gateway/Ingress L7 listener
# with MARK_MAGIC_PROXY_EGRESS (0x0b00) plus the reserved `ingress` identity
# (8 << 16), so the socket carries fwmark 0x80b00. Cilium installs the matching
# `ip rule` for the egress-proxy magic ONLY when IPsec or WireGuard encryption is
# enabled (`requireFromProxyRoutes` in pkg/proxy/routes.go). Without encryption,
# the proxy-return replies (marked 0xa00) fall through to Cilium's
# `0xa00/0xf00 -> table 2005` rule, whose only route is
# `default via <cilium_host> dev cilium_host`: the reply is forwarded instead of
# delivered, and every upstream connect dies at the 5s connect timeout with
# `upstream_cx_connect_fail` growing.
#
# The failure is silent: no `cilium-dbg monitor --type drop` event, no NAT entry,
# no netfilter counter, and kernel TCP counters do not move. That silence is why
# the incident looked unexplainable.
#
# This rule shadows Cilium's table-2005 hop for proxy-return traffic and sends it
# to the local table instead, which is where the waiting socket lives.
#
# Upstream: cilium/cilium#46422 (same mark, same signature) and #49784 (ours).
# Scope: this cluster has zero L7-egress policies, so no legitimate flow depends
# on the egress-proxy route being taken. Re-check that before keeping this rule
# anywhere a `toPorts.rules.http` egress policy exists.
#
# Usage: cilium-proxy-return-rule.sh [status|add|remove]
# add/remove need root. Boot persistence lives in
# /etc/local.d/cilium-proxy-return-rule.start (OpenRC `local` service).

set -euo pipefail

PRIORITY=9
SPEC='fwmark 0x0a00/0xfff000 lookup local'
# `ip rule show` prints the same mask without the leading zero, so match both.
SPEC_RE='fwmark 0x0?a00/0xfff000 lookup local'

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
    if ip rule show | grep -qE "$SPEC_RE"; then
      echo "PRESENT: $SPEC"
    else
      echo "ABSENT: $SPEC (gateway upstream connects will time out)"
      exit 1
    fi
    ;;
  add)
    require_root add
    if ip rule show | grep -qE "$SPEC_RE"; then
      echo "already present: $SPEC"
      exit 0
    fi
    ip rule add priority "$PRIORITY" "$SPEC"
    echo "added: priority $PRIORITY $SPEC"
    ;;
  remove)
    require_root remove
    ip rule del priority "$PRIORITY" "$SPEC" 2>/dev/null || true
    if ip rule show | grep -qE "$SPEC_RE"; then
      echo "error: rule still present" >&2
      exit 1
    fi
    echo "removed: $SPEC"
    ;;
  *)
    usage
    ;;
esac
