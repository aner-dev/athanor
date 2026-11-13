#!/usr/bin/env bash
# tests/scripts/test-ccnp-coredns-address-lanes.sh
#
# Regression probe for the DNS baseline CCNPs.
#
# The cluster DNS baseline grants :53 to the kube-dns ClusterIP. A pod's resolver
# dials that ClusterIP, which has no ipcache entry, so it is only policy-resolvable
# AS AN ADDRESS: an identity peer (`toEndpoints`, and `toServices` too — it compiles
# to the same backend selector) matches only after the datapath rewrites the
# ClusterIP into a backend pod IP. On a node where socket-level load balancing is
# inert, the flow is evaluated as identity `world`, nothing matches, and DNS dies
# for every workload. Same mechanism for CoreDNS reaching the apiserver through
# 10.43.0.1:443. Measured 2026-11-13; rationale and matrix in
# docs/til/2026-11-13-clusterip-evaluated-as-world.md and
# odd/tasks/ccnp-dns-clusterip-lane.md.
#
# So the two properties that must never silently regress are:
#   1. each CCNP keeps BOTH lanes — the address lane (the one that survives a
#      datapath without translation) and the identity lane (the post-DNAT form
#      production actually evaluates) — and the address lane stays port-pinned;
#   2. no CIDR is added to any other rule: the address lane is the single
#      documented exception to the policy deny-list, and its narrowness is what
#      keeps the grant scoped to the DNS plane.
#
# Static check by design: runs pre-merge, no cluster, no kubeconfig.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
POLICY="$ROOT/infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml"

fail() { echo "FAIL: $*" >&2; FAILED=1; }
ok()   { echo "ok: $*"; }
FAILED=0

[ -f "$POLICY" ] || { echo "FAIL: missing $POLICY" >&2; exit 1; }

# Split the file into its two documents so an assertion cannot be satisfied by
# the wrong policy.
awk '/^---$/{n++; next} {print > ("/tmp/ccnp-doc" n)}' n=0 "$POLICY"
DNS_EGRESS="/tmp/ccnp-doc0"
COREDNS_SERVER="/tmp/ccnp-doc1"

grep -q 'name: ccnp-global-dns-egress' "$DNS_EGRESS" \
  || fail "doc 0 is not ccnp-global-dns-egress"
grep -q 'name: ccnp-coredns-server' "$COREDNS_SERVER" \
  || fail "doc 1 is not ccnp-coredns-server"

# --- 1. ccnp-global-dns-egress: address lane + identity lane, both on :53 -----
dns_section() { sed -n '/^  egress:/,/^---$/p' "$DNS_EGRESS"; }

dns_section | grep -q 'cidr: 10.43.0.0/16' \
  || fail "ccnp-global-dns-egress lost the address lane (cidr: 10.43.0.0/16)"
dns_section | grep -q 'k8s:k8s-app: kube-dns' \
  || fail "ccnp-global-dns-egress lost the identity lane (k8s:k8s-app: kube-dns)"
dns_section | grep -q '"53"' \
  || fail "ccnp-global-dns-egress lost its :53 port pin"
# Comment-stripped view: matching the prose that EXPLAINS why toServices is out
# would otherwise be indistinguishable from the key coming back.
dns_keys() { dns_section | sed 's/#.*//' ; }

dns_keys | grep -qE '^[[:space:]]*-?[[:space:]]*toServices:' \
  && fail "ccnp-global-dns-egress carries toServices again: it compiles to the endpoint identity and grants nothing new (measured 2026-11-13)"

# --- 2. ccnp-coredns-server: address lane for the API + entity lane -----------
srv_section() { sed -n '/^  egress:/,$p' "$COREDNS_SERVER"; }

srv_section | grep -q 'cidr: 10.43.0.1/32' \
  || fail "ccnp-coredns-server lost the address lane for the apiserver (cidr: 10.43.0.1/32)"
srv_section | grep -q 'kube-apiserver' \
  || fail "ccnp-coredns-server lost the kube-apiserver entity lane"
for p in '"443"' '"6443"'; do
  srv_section | grep -q "$p" || fail "ccnp-coredns-server lost the $p port pin"
done

# --- 3. the address lane stays the ONLY CIDR in these policies ---------------
n_cidr=$(sed 's/#.*//' "$POLICY" | grep -c 'cidr:')
[ "$n_cidr" -eq 2 ] \
  || fail "expected exactly 2 CIDR lanes in ccnp-coredns.yaml (the two address lanes), found $n_cidr"

# --- 4. port 53 breadth: only the DNS plane exposes it as a Service ----------
# A Service exposing :53 becomes reachable cluster-wide because of the address
# lane, so the invariant "only resolvers expose 53" is what keeps the grant
# narrow. Chart values are where such a Service would be declared.
if command -v rg >/dev/null 2>&1; then
  hits=$(rg -n --glob '*.yaml' -e 'port:\s*"?53"?' "$ROOT/apps" "$ROOT/infrastructure" 2>/dev/null \
         | rg -v 'networkpolic|cnp|ccnp' | rg -v "^$ROOT/pr-hidden" || true)
  if [ -n "$hits" ]; then
    echo "note: manifests declaring port 53 outside policy files (review: only the DNS plane may expose :53):"
    printf '%s\n' "$hits" | sed 's/^/  /'
  fi
fi

rm -f /tmp/ccnp-doc0 /tmp/ccnp-doc1

if [ "$FAILED" -ne 0 ]; then
  echo "FAIL: ccnp-coredns address lanes are not in the expected shape" >&2
  exit 1
fi
echo "PASS: ccnp-coredns keeps its address lanes (port-pinned) and identity lanes"
