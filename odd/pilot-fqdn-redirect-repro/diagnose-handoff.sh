#!/usr/bin/env bash
# diagnose-handoff.sh — T2 follow-up: where does the redirected DNS flow die?
#
# Stage 3 (rules.dns + CoreDNS ENDPOINT IP) showed `action redirect` policy
# verdicts while `cilium_policy_l7_total{proxy_type="fqdn",rule="received"}` stayed
# at 0 and the FQDN cache stayed empty. This script asks the next question:
# is the DNS/FQDN proxy actually listening and reachable, or does the packet die
# between the datapath redirect and the proxy (the "hand-off")?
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

echo "===== DIAG: hand-off (cnp=with dns=endpoint) ====="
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

echo "--- status_verbose_proxy_dns ---"
cdbg status --verbose 2>&1 | grep -iE 'proxy|dns|fqdn|forwarding' || echo "no_match"
echo "--- proxy_subcommands ---"
cdbg proxy --help 2>&1 | sed -n '1,25p'
echo "--- proxy_list ---"
cdbg proxy list 2>&1 | head -40
echo "--- config_dns_proxy ---"
cdbg config get --all 2>&1 | grep -iE 'dns|proxy|l7' | head -30
echo "--- bpf_policy_get_${EPID} ---"
cdbg bpf policy get "$EPID" 2>&1
echo "--- l7_policy_get_${EPID} ---"
cdbg policy get "$EPID" 2>&1
echo "--- metrics_proxy_dns ---"
cdbg metrics list 2>/dev/null | grep -iE 'proxy|dns|fqdn' | grep -v '^$' | head -40

echo "--- traffic + drop monitor ---"
( timeout 25 kubectl -n kube-system exec "$CPOD" -c cilium-agent -- \
    cilium-dbg monitor --type drop > "$SCRATCH/drop.log" 2>&1 ) &
DROPPID=$!
( timeout 25 kubectl -n kube-system exec "$CPOD" -c cilium-agent -- \
    cilium-dbg monitor --type policy-verdict --related-to "$EPID" > "$SCRATCH/vd.log" 2>&1 ) &
VDPID=$!
sleep 2
kubectl -n "$NS" exec probe-endpoint-dns -- getent hosts example.com 2>&1; echo "getent_exit=$?"
sleep 12
wait "$DROPPID" 2>/dev/null; wait "$VDPID" 2>/dev/null
echo "--- drop_events ---"
head -40 "$SCRATCH/drop.log"
echo "--- verdict_events ---"
head -20 "$SCRATCH/vd.log"

echo "--- agent_log_proxy_dns (tail 400, filtered) ---"
kubectl -n kube-system logs "$CPOD" -c cilium-agent --tail=400 2>&1 \
  | grep -iE 'proxy|dns|fqdn|tproxy|listen' | tail -40
echo "--- fqdn_cache_after ---"
cdbg fqdn cache list 2>&1
echo "--- metrics_l7_after ---"
cdbg metrics list 2>/dev/null | grep -E 'cilium_(policy_l7|fqdn_selectors)'
echo "===== END DIAG: hand-off ====="
