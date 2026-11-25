#!/usr/bin/env bash
# experiment-handoff-ab.sh — T2 follow-up #3: A/B the two candidates that could
# eat the TPROXY hand-off, inside the disposable node's netns.
#
# Measured facts this script starts from (raw/diag-handoff.log, raw/diag-trace.log):
#   * redirect programmed: `cilium-dns-egress <epid>:egress:UDP:53 -> 37591`
#     (BPF policy map PROXY PORT + `status --verbose` "2 redirects active")
#   * agent DNS proxy listening on 127.0.0.1:37591 (udp+tcp)
#   * iptables TPROXY rule: `-p udp -m mark --mark 0xd7920200 -j TPROXY
#     --on-port 37591 --on-ip 127.0.0.1 --tproxy-mark 0x200/0xffffffff`
#   * verdict = `action redirect`, `cilium_policy_missing_proxy_redirects=0`
#   * yet no `policy_l7` counter moves, cache stays empty, client times out
#   * node netns: `net.ipv4.conf.all.src_valid_mark=1`, `route_localnet=1`
#     (host also 1 — Tailscale, per docs/til/2026-11-06-transparent-socket-mark-clobber.md)
#
# Candidates, each applied alone and reverted:
#   A. src_valid_mark=1 makes fib_validate_source consult the packet mark
#      (documented Gateway-503 class in this repo).
#   B. route_localnet off on an endpoint device blocks delivery to 127.0.0.1.
#   C. narrow mangle guard from the same TIL.
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NS="fqdn-repro"
: "${KUBECONFIG:?KUBECONFIG must be the dedicated .k3d-pilot-fqdn-redirect-repro.kubeconfig}"
case "$KUBECONFIG" in
  *pilot-fqdn-redirect-repro*) ;;
  *) echo "REFUSING: KUBECONFIG=$KUBECONFIG is not the dedicated lane kubeconfig" >&2; exit 1 ;;
esac

CPOD="$(kubectl -n kube-system get pod -l k8s-app=cilium -o jsonpath='{.items[0].metadata.name}')"
cdbg() { kubectl -n kube-system exec "$CPOD" -c cilium-agent -- cilium-dbg "$@"; }
node() { kubectl -n kube-system exec "$CPOD" -c cilium-agent -- "$@"; }
COREDNS_IP="$(kubectl -n kube-system get pod -l k8s-app=kube-dns -o jsonpath='{.items[0].status.podIP}')"

echo "===== EXPERIMENT: hand-off A/B (cnp=with dns=endpoint) ====="
echo "timestamp_utc=$(date -u +%FT%TZ) cilium_pod=$CPOD coredns_endpoint_ip=$COREDNS_IP"

# --- scenario setup (same as stage 3) ----------------------------------------
kubectl delete cnp -n "$NS" --all --ignore-not-found >/dev/null 2>&1
kubectl delete pod -n "$NS" -l app=fqdn-probe --ignore-not-found --wait=true >/dev/null 2>&1
cdbg fqdn cache clean >/dev/null 2>&1
kubectl apply -f "$DIR/manifests/30-cnp-with-dns-rules.yaml" >/dev/null
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT
sed "s/__COREDNS_ENDPOINT_IP__/$COREDNS_IP/" "$DIR/manifests/20-probe-endpoint-dns.yaml" > "$SCRATCH/probe.yaml"
kubectl apply -f "$SCRATCH/probe.yaml" >/dev/null
kubectl -n "$NS" wait --for=condition=Ready pod/probe-endpoint-dns --timeout=180s
sleep 10
EPID="$(kubectl -n "$NS" get ciliumendpoint probe-endpoint-dns -o jsonpath='{.status.id}')"
echo "endpoint_id=$EPID"

echo "--- node_sysctls (before) ---"
node sysctl net.ipv4.conf.all.src_valid_mark net.ipv4.conf.all.route_localnet 2>&1
echo "--- per_device_route_localnet ---"
node sh -c 'for d in /proc/sys/net/ipv4/conf/*; do printf "%s=%s\n" "$(basename "$d")" "$(cat "$d/route_localnet")"; done' 2>&1 | grep -E '^(all|lo|cilium_host|lxc)' | head -12

# one measurement: does DNS work, does the proxy count, does the cache fill?
measure() { # $1=label
  local label="$1" out
  cdbg fqdn cache clean >/dev/null 2>&1
  echo "### MEASURE $label"
  kubectl -n "$NS" exec probe-endpoint-dns -- getent hosts example.com > "$SCRATCH/$label.getent" 2>&1
  echo "getent_exit=$?"
  cat "$SCRATCH/$label.getent"
  kubectl -n "$NS" exec probe-endpoint-dns -- curl -4 -sS -o /dev/null \
    -w 'curl_http_code=%{http_code} time_total=%{time_total}\n' --max-time 8 https://example.com 2>&1
  echo "curl_exit=$?"
  echo "fqdn_cache:"; cdbg fqdn cache list 2>&1
  echo "l7_counters:"; cdbg metrics list 2>/dev/null | grep -E 'cilium_policy_l7_total.*(fqdn|dns)|cilium_dns_' || echo "no_l7_counter"
}

measure base

echo "--- candidate A: src_valid_mark=0 ---"
node sh -c 'sysctl -w net.ipv4.conf.all.src_valid_mark=0' 2>&1
measure A-src-valid-mark-0
node sh -c 'sysctl -w net.ipv4.conf.all.src_valid_mark=1' 2>&1

echo "--- candidate C: narrow mangle guard (TIL 2026-11-06) ---"
node sh -c 'iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN && iptables -t mangle -S CILIUM_PRE_mangle | head -3' 2>&1
measure C-mangle-guard
node sh -c 'iptables -t mangle -D CILIUM_PRE_mangle -m mark --mark 0x0f00/0x0f00 -j RETURN' 2>&1

echo "--- candidate B: route_localnet=1 on every device ---"
node sh -c 'sysctl -w net.ipv4.conf.all.route_localnet=1 >/dev/null; for d in /proc/sys/net/ipv4/conf/*; do [ -w "$d/route_localnet" ] && echo 1 > "$d/route_localnet" 2>/dev/null; done; sysctl net.ipv4.conf.all.route_localnet' 2>&1
measure B-route-localnet
node sh -c 'for d in /proc/sys/net/ipv4/conf/*; do [ -w "$d/route_localnet" ] && echo 0 > "$d/route_localnet" 2>/dev/null; done; sysctl -w net.ipv4.conf.all.route_localnet=1' 2>&1

echo "--- state restored, final sanity ---"
node sysctl net.ipv4.conf.all.src_valid_mark net.ipv4.conf.all.route_localnet 2>&1
measure restored
echo "===== END EXPERIMENT: hand-off A/B ====="
