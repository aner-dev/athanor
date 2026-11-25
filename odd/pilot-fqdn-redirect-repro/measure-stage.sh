#!/usr/bin/env bash
# measure-stage.sh — one scenario of the FQDN-redirect repro (pilot/fqdn-redirect-repro T2).
#
# Usage: measure-stage.sh <label> <cnp:none|with|without> <dns:clusterip|endpoint>
#   cnp=with     -> manifests/30-cnp-with-dns-rules.yaml    (toFQDNs + rules.dns)
#   cnp=without  -> manifests/40-cnp-without-dns-rules.yaml (toFQDNs, no rules.dns)
#   dns=endpoint -> probe with dnsPolicy:None pointed at the CoreDNS ENDPOINT IP
#                   (the k3d-local-dev-sanctioned form for ClusterIP-peered rules)
#
# Prints a raw, self-labelled evidence block on stdout; the caller redirects it
# into raw/<label>.log. Nothing here writes into the cluster except the synthetic
# namespace/probe/CNP and (transiently) the FQDN cache.
set -uo pipefail

LABEL="${1:?label}"
CNP="${2:?cnp:none|with|without}"
DNS="${3:?dns:clusterip|endpoint}"

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MAN="$DIR/manifests"
NS="fqdn-repro"
IMAGE="curlimages/curl:8.11.0"

# --- prod guard: the only valid target is this lane's dedicated kubeconfig -----
: "${KUBECONFIG:?KUBECONFIG must be the dedicated .k3d-pilot-fqdn-redirect-repro.kubeconfig}"
case "$KUBECONFIG" in
  *pilot-fqdn-redirect-repro*) ;;
  *) echo "REFUSING: KUBECONFIG=$KUBECONFIG is not the dedicated lane kubeconfig" >&2; exit 1 ;;
esac

CPOD="$(kubectl -n kube-system get pod -l k8s-app=cilium -o jsonpath='{.items[0].metadata.name}')"
cdbg() { kubectl -n kube-system exec "$CPOD" -c cilium-agent -- cilium-dbg "$@"; }

COREDNS_IP="$(kubectl -n kube-system get pod -l k8s-app=kube-dns -o jsonpath='{.items[0].status.podIP}')"

echo "===== STAGE: $LABEL (cnp=$CNP dns=$DNS) ====="
echo "timestamp_utc=$(date -u +%FT%TZ)"
echo "kubeconfig=$KUBECONFIG"
echo "cilium_pod=$CPOD coredns_endpoint_ip=$COREDNS_IP"

# --- reset: drop synthetic CNPs + probes, clean the FQDN cache ----------------
kubectl delete cnp -n "$NS" --all --ignore-not-found >/dev/null 2>&1
kubectl delete pod -n "$NS" -l app=fqdn-probe --ignore-not-found --wait=true >/dev/null 2>&1
cdbg fqdn cache clean >/dev/null 2>&1

# --- apply the scenario -------------------------------------------------------
if [ "$CNP" = "with" ]; then
  kubectl apply -f "$MAN/30-cnp-with-dns-rules.yaml"
elif [ "$CNP" = "without" ]; then
  kubectl apply -f "$MAN/40-cnp-without-dns-rules.yaml"
fi

SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

if [ "$DNS" = "endpoint" ]; then
  sed "s/__COREDNS_ENDPOINT_IP__/$COREDNS_IP/" "$MAN/20-probe-endpoint-dns.yaml" > "$SCRATCH/probe.yaml"
  POD=probe-endpoint-dns
else
  cp "$MAN/10-probe-clusterip-dns.yaml" "$SCRATCH/probe.yaml"
  POD=probe-clusterip-dns
fi
kubectl apply -f "$SCRATCH/probe.yaml"
echo "--- applied_probe ---"
cat "$SCRATCH/probe.yaml"
kubectl -n "$NS" wait --for=condition=Ready "pod/$POD" --timeout=180s
# Cilium programs the endpoint policy asynchronously; capture its realized state.
sleep 10
EPID="$(kubectl -n "$NS" get ciliumendpoint "$POD" -o jsonpath='{.status.id}' 2>/dev/null)"
echo "endpoint_id=$EPID"
echo "--- ciliumendpoint_status ---"
kubectl -n "$NS" get ciliumendpoint "$POD" -o yaml 2>/dev/null | sed -n '1,60p'

# --- pre-measurement policy map + metrics ------------------------------------
echo "--- cnp_present ---"
kubectl -n "$NS" get cnp -o custom-columns='NAME:.metadata.name,VALID:.status.conditions[0].status' --no-headers 2>/dev/null || kubectl -n "$NS" get cnp --no-headers
echo "--- bpf_policy_get_${EPID} ---"
[ -n "$EPID" ] && cdbg bpf policy get "$EPID" 2>&1
echo "--- l7_policy_get_${EPID} ---"
[ -n "$EPID" ] && cdbg policy get "$EPID" 2>&1
echo "--- metrics_before ---"
cdbg metrics list 2>/dev/null | grep -E 'cilium_(policy_l7|fqdn_selectors|identity_label_sources)' || echo "no_matching_metric"
echo "--- fqdn_cache_before ---"
cdbg fqdn cache list 2>&1

# --- traffic: monitor policy-verdict while the probe resolves + connects ------
( timeout 22 kubectl -n kube-system exec "$CPOD" -c cilium-agent -- \
    cilium-dbg monitor --type policy-verdict --related-to "$EPID" > "$SCRATCH/monitor.log" 2>&1 ) &
MONPID=$!
sleep 2

{
  echo "--- probe_getent_example.com ---"
  kubectl -n "$NS" exec "$POD" -- getent hosts example.com 2>&1
  echo "getent_exit=$?"
  echo "--- probe_getent_example.org ---"
  kubectl -n "$NS" exec "$POD" -- getent hosts example.org 2>&1
  echo "getent_exit=$?"
  echo "--- probe_curl4_example.com ---"
  kubectl -n "$NS" exec "$POD" -- curl -4 -sS -o /dev/null \
    -w 'http_code=%{http_code} time_total=%{time_total}\n' --max-time 10 https://example.com 2>&1
  echo "curl4_exit=$?"
  echo "--- probe_curl6_example.com ---"
  kubectl -n "$NS" exec "$POD" -- curl -6 -sS -o /dev/null \
    -w 'http_code=%{http_code} time_total=%{time_total}\n' --max-time 10 https://example.com 2>&1
  echo "curl6_exit=$?"
  echo "--- probe_curl4_offpolicy_example.net ---"
  kubectl -n "$NS" exec "$POD" -- curl -4 -sS -o /dev/null \
    -w 'http_code=%{http_code} time_total=%{time_total}\n' --max-time 8 https://example.net 2>&1
  echo "curl4_offpolicy_exit=$?"
} | tee "$SCRATCH/probe.log"

wait "$MONPID" 2>/dev/null
echo "--- monitor_policy_verdict (22s window) ---"
cat "$SCRATCH/monitor.log" 2>/dev/null | head -60

# --- post-measurement ---------------------------------------------------------
echo "--- metrics_after ---"
cdbg metrics list 2>/dev/null | grep -E 'cilium_(policy_l7|fqdn_selectors|identity_label_sources)' || echo "no_matching_metric"
echo "--- fqdn_cache_after ---"
cdbg fqdn cache list 2>&1
echo "--- identity_list_fqdn ---"
cdbg identity list 2>/dev/null | grep -i fqdn || echo "no_fqdn_identity"
echo "--- cilium_status_head ---"
cdbg status 2>&1 | head -12
echo "===== END STAGE: $LABEL ====="
