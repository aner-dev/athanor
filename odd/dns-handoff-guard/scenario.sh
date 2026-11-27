#!/usr/bin/env bash
# scenario.sh <with|without|none> [--restart-agent] — switch the lane scenario.
#
#   with    : CNP with `rules.dns` (the shape production is supposed to have)
#   without : CNP without `rules.dns` (CONTROL: no redirect to the FQDN proxy)
#   none    : no CNP at all (baseline connectivity)
#
# `--restart-agent` rolls the cilium DS between rows: `fqdn cache clean` empties
# the cache but the `fqdn:*` identity stays in ipcache (measured in the pilot),
# so any row that must start from a clean identity mapping restarts the agent.
set -uo pipefail

WHAT="${1:?usage: scenario.sh <with|without|none> [--restart-agent]}"
RESTART=0
[ "${2:-}" = "--restart-agent" ] && RESTART=1

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NS="dns-handoff-guard"
POD="probe-endpoint-dns"

: "${KUBECONFIG:?KUBECONFIG must be the dedicated lane kubeconfig (.k3d-fix-dns-handoff-guard.kubeconfig)}"
case "$KUBECONFIG" in
  *fix-dns-handoff-guard*) ;;
  *) echo "REFUSING: KUBECONFIG=$KUBECONFIG is not the dedicated lane kubeconfig" >&2; exit 1 ;;
esac

CPOD="$(kubectl -n kube-system get pod -l k8s-app=cilium -o jsonpath='{.items[0].metadata.name}')"
cdbg() { kubectl -n kube-system exec "$CPOD" -c cilium-agent -- cilium-dbg "$@"; }

echo "==> scenario=$WHAT restart_agent=$RESTART"
kubectl delete cnp -n "$NS" --all --ignore-not-found >/dev/null 2>&1
kubectl delete pod -n "$NS" -l app=dns-handoff-probe --ignore-not-found --wait=true >/dev/null 2>&1
cdbg fqdn cache clean >/dev/null 2>&1

case "$WHAT" in
  with)    kubectl apply -f "$DIR/manifests/20-cnp-with-dns-rules.yaml" >/dev/null ;;
  without) kubectl apply -f "$DIR/manifests/30-cnp-without-dns-rules.yaml" >/dev/null ;;
  none)    : ;;
  *) echo "unknown scenario '$WHAT'" >&2; exit 2 ;;
esac

COREDNS_IP="$(kubectl -n kube-system get pod -l k8s-app=kube-dns -o jsonpath='{.items[0].status.podIP}')"
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT
sed "s/__COREDNS_ENDPOINT_IP__/$COREDNS_IP/" "$DIR/manifests/10-probe-endpoint-dns.yaml" > "$SCRATCH/probe.yaml"
kubectl apply -f "$SCRATCH/probe.yaml" >/dev/null
kubectl -n "$NS" wait --for=condition=Ready "pod/$POD" --timeout=180s >/dev/null

if [ "$RESTART" = "1" ]; then
  echo "==> rolling cilium agent (ipcache residue control)"
  kubectl -n kube-system rollout restart ds/cilium >/dev/null
  kubectl -n kube-system rollout status ds/cilium --timeout=300s >/dev/null
  sleep 5
fi
sleep 10
echo "==> endpoint_id=$(kubectl -n "$NS" get ciliumendpoint "$POD" -o jsonpath='{.status.id}') coredns=$COREDNS_IP"
