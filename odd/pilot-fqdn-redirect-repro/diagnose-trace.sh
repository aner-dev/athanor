#!/usr/bin/env bash
# diagnose-trace.sh — T2 follow-up #2: datapath trace of a redirected DNS flow.
#
# diag-handoff established: redirect entry present (PROXY PORT 37591), agent DNS
# proxy listening on 127.0.0.1:37591, `cilium_policy_missing_proxy_redirects=0`,
# verdict = `action redirect`, and yet the query never reaches the proxy (no
# policy_l7 counters, empty FQDN cache, client times out). This script follows
# the packet itself with a datapath trace + drop-reason counters.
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
COREDNS_IP="$(kubectl -n kube-system get pod -l k8s-app=kube-dns -o jsonpath='{.items[0].status.podIP}')"

echo "===== DIAG: datapath trace (cnp=with dns=endpoint) ====="
echo "timestamp_utc=$(date -u +%FT%TZ) cilium_pod=$CPOD coredns_endpoint_ip=$COREDNS_IP"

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

echo "--- drop_counters_before ---"
cdbg metrics list 2>/dev/null | grep -E 'cilium_drop_(count|bytes)_total' | grep -v ' 0.000000$' || echo "no_nonzero_drop_counters"

( timeout 20 kubectl -n kube-system exec "$CPOD" -c cilium-agent -- \
    cilium-dbg monitor --type trace --related-to "$EPID" > "$SCRATCH/trace.log" 2>&1 ) &
TRPID=$!
sleep 2
kubectl -n "$NS" exec probe-endpoint-dns -- getent hosts example.com 2>&1; echo "getent_exit=$?"
sleep 10
wait "$TRPID" 2>/dev/null

echo "--- trace_events_filtered ---"
grep -vE '^(Listening|Press|time=.*Initializing)' "$SCRATCH/trace.log" | grep -E '->|verdict|proxy|drop|Proxy' | head -50
echo "--- trace_event_count ---"
grep -c 'xx' "$SCRATCH/trace.log" 2>/dev/null

echo "--- drop_counters_after ---"
cdbg metrics list 2>/dev/null | grep -E 'cilium_drop_(count|bytes)_total' | grep -v ' 0.000000$' || echo "no_nonzero_drop_counters"
echo "--- l7_metrics_after ---"
cdbg metrics list 2>/dev/null | grep -E 'cilium_(policy_l7|fqdn_selectors|policy_missing_proxy_redirects)'
echo "--- fqdn_cache_after ---"
cdbg fqdn cache list 2>&1
echo "===== END DIAG: datapath trace ====="
