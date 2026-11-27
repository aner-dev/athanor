#!/usr/bin/env bash
# measure-row.sh <label> — one scenario row of the DNS hand-off guard lane (ODD
# fix/dns-handoff-guard, T3).
#
# Assumes the scenario's CNP + probe are already applied (see run-ladder.sh for
# the driver). Prints a self-labelled evidence block on stdout; the caller
# redirects it into raw/<label>.log.
#
# Trustworthiness guard for this lane (k3d-local-dev Hard Rules): the probe
# resolves through the CoreDNS **endpoint IP**, never the kube-dns ClusterIP.
# A ClusterIP destination is not translated before the L3 policy check in a k3d
# node, so any verdict measured against it is an artifact.
set -uo pipefail

LABEL="${1:?usage: measure-row.sh <label>}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NS="dns-handoff-guard"
NODE="k3d-fix-dns-handoff-guard-server-0"

: "${KUBECONFIG:?KUBECONFIG must be the dedicated lane kubeconfig (.k3d-fix-dns-handoff-guard.kubeconfig)}"
case "$KUBECONFIG" in
  *fix-dns-handoff-guard*) ;;
  *) echo "REFUSING: KUBECONFIG=$KUBECONFIG is not the dedicated lane kubeconfig" >&2; exit 1 ;;
esac
export CONTAINER_HOST="${CONTAINER_HOST:-unix:///run/podman-rootful/podman.sock}"

CPOD="$(kubectl -n kube-system get pod -l k8s-app=cilium -o jsonpath='{.items[0].metadata.name}')"
cdbg() { kubectl -n kube-system exec "$CPOD" -c cilium-agent -- cilium-dbg "$@"; }
node() { podman exec "$NODE" sh -c "$*"; }
l7() {
  cdbg metrics list 2>/dev/null \
    | grep -E 'cilium_policy_l7_total|cilium_fqdn_selectors|cilium_policy_missing_proxy_redirects' \
    | grep -vE 'proxy_type="envoy"' \
    | sed 's/[[:space:]]\+/ /g'
}

echo "===== ROW: $LABEL ====="
echo "timestamp_utc=$(date -u +%FT%TZ)"
echo "kubeconfig=$KUBECONFIG cilium_pod=$CPOD"

POD="probe-endpoint-dns"
EPID="$(kubectl -n "$NS" get ciliumendpoint "$POD" -o jsonpath='{.status.id}' 2>/dev/null)"
echo "endpoint_id=$EPID"

echo "--- node_state ---"
node 'sysctl net.ipv4.conf.all.src_valid_mark 2>/dev/null' || true
node 'ip rule show'
node 'ip route show table 2004'
echo "guard_rules_present:"
node 'iptables -t mangle -S PREROUTING 2>/dev/null | grep -E "DHG|guard" || echo "none"'

echo "--- redirect_state ---"
[ -n "$EPID" ] && cdbg bpf policy get "$EPID" 2>&1 | grep -E 'POLICY|PROXY|53/' | head -8
cdbg status --verbose 2>&1 | grep -E 'Proxy Status|cilium-dns-egress' | head -6

echo "--- l7_before ---"
l7
echo "--- fqdn_cache_before ---"
cdbg fqdn cache list 2>&1

echo "--- client: getent example.com ---"
kubectl -n "$NS" exec "$POD" -- sh -c 'command -v getent >/dev/null && getent hosts example.com; echo "getent_exit=$?"' 2>&1
echo "--- client: curl -4 https://example.com ---"
kubectl -n "$NS" exec "$POD" -- curl -4 -sS -o /dev/null \
  -w 'curl_http_code=%{http_code} time_total=%{time_total}\n' --max-time 8 https://example.com 2>&1
echo "curl_exit=$?"

echo "--- l7_after ---"
l7
echo "--- fqdn_cache_after ---"
cdbg fqdn cache list 2>&1
echo "--- rt_cache_in_martian_src (node netns, per-CPU col 8) ---"
node 'awk "NR==1{next} {print \$8}" /proc/net/stat/rt_cache' 2>&1 | tr '\n' ' '; echo
echo "===== END ROW: $LABEL ====="
