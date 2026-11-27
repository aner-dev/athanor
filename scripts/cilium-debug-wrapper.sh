#!/bin/sh
#
# cilium-debug-wrapper.sh — scoped read-only datapath inspection wrapper.
#
# Root-owned, invoked via a doas.d `permit nopass` for EXACTLY this path.
# Fixed subcommands with fixed argv only; NO argument interpolation.
# Anything not on the allowlist exits non-zero with a stderr denial.
#
# Usage: cilium-debug-wrapper.sh <subcommand>
#
# ADR: docs/adr/112-scoped-debug-capability.md (Proposed).
#
set -eu

deny() {
  printf 'cilium-debug-wrapper: denied: %s\n' "$*" >&2
  exit 1
}

case "${1:-}" in
  bpftool-net-show) exec bpftool net show ;;
  bpftool-net-list) exec bpftool net list ;;
  bpftool-map-dump-cilium) exec bpftool map dump name cilium_calls_00 ;;
  ss-tnp) exec ss -tnp ;;
  iptables-save-counters) exec iptables-save -c ;;
  ip6tables-save-counters) exec ip6tables-save -c ;;
  tc-show) exec tc -s qdisc show ;;
  ip-route-default) exec ip route show default ;;
  conntrack-list) exec conntrack -L ;;
  ptcpdump-version) exec ptcpdump --version ;;
  help|--help|-h) exec printf '%s\n' "allowlist: bpftool-net-show bpftool-net-list bpftool-map-dump-cilium ss-tnp iptables-save-counters ip6tables-save-counters tc-show ip-route-default conntrack-list ptcpdump-version" ;;
  *) deny "${1:-<empty>}" ;;
esac
