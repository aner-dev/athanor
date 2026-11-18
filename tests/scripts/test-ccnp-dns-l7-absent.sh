#!/usr/bin/env bash
# tests/scripts/test-ccnp-dns-l7-absent.sh
#
# Regression probe for the 2026-11-15 cluster-wide DNS outage.
#
# What happened: `rules.dns` (L7) was added to `ccnp-global-dns-egress` to make the
# FQDN proxy see the queries. The redirect installed, but the proxy never received
# a single query (`policy_l7_total{proxy_type="fqdn",rule="received"} = 0`) because
# the pod→L7 hand-off does not complete on this datapath: the flow arrives at the
# redirect and never reaches the proxy (no RST, `downstream_cx_total` flat, with the
# policy allowing it). The exact cause is still open — the original
# "listener is not IP_TRANSPARENT" reading was REFUTED, see the LIFTING CONDITION
# below. The result was not a
# denied egress — it was a cluster-wide DNS outage in under a minute, in every
# namespace, while the node itself kept resolving.
#
# The property that must never silently regress: the DNS plane carries NO L7 rules
# and NO FQDN selectors. Engaging a proxy on the DNS path can only be re-landed
# together with a measured `received > 0` on that proxy (the four-check gate in
# odd/tasks/forgejo-oidc-discovery.md), never as a policy edit alone.
#
# LIFTING CONDITION (declared, never discovered).
#
# This prohibition is CORRECT only while the pod→L7 hand-off does not complete.
# The condition names HOW TO KNOW, never a cause - the cause is not isolated.
#
#   still broken, measured: `received = 0` with the policy engaged, the TPROXY
#   counter incrementing, and `downstream_cx_total` flat: the flow is redirected
#   and never arrives (no RST, with the policy allowing it).
#
#   fixed, and the only exit: `received > 0` on the engaged proxy, then the A->B
#   order below - never a field in `config_dump`.
#
#   The listener socket is NOT the problem, and that is measured, not assumed:
#   the Gateway maps to `127.0.0.1:12759` (`cilium-dbg service list`:
#   192.168.100.241:443 -> 127.0.0.1:12759) and that exact socket carries
#   `transparent` (`ss -lntOe --inet-sockopt` -> inet-sockopt: (... transparent ...),
#   fwmark:0xb00). Cilium never sets the config_dump field; cilium-envoy sets the
#   socket option. So do not go looking for a missing socket option: what is open is
#   the response path (mark validation / reverse NAT); see
#   docs/research/postmortem-2026-11-15-datapath-handoff.md §8.
#
# Lifting this gate belongs to the PR that fixes the hand-off, not to a PR that
# weakens the assertions, and not a separate heroic act. Upstream
# cilium/cilium#49962 is CLOSED as not_planned, so there is nothing to wait for
# from there either.
#
# Lifting it is ALSO not enough on its own: the A→B order still holds, and it is
# written down in odd/tasks/fqdn-egress-recovery.md — "B cannot land before A.
# Engaging a proxy whose hand-off is broken converts 'toFQDNs silently deny' into
# 'DNS dies' … acceptance criteria starting at `received > 0`". So the re-land of
# `rules.dns` proves `received > 0` on the engaged proxy FIRST, and deleting this
# gate is the last step of that PR, never the first.
#
# If you are reading this because the gate is red and you want it green: the gate
# is not the problem. Read the FAIL message, then the postmortem.
#
# Static check by design: runs pre-merge, no cluster, no kubeconfig.
# Set CCNP_DNS_POLICY to point the probe at another file (used to prove the probe
# actually fails on the pre-revert shape).

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
POLICY="${CCNP_DNS_POLICY:-$ROOT/infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml}"

fail() { echo "FAIL: $*" >&2; FAILED=1; }
ok()   { echo "ok: $*"; }
FAILED=0

[ -f "$POLICY" ] || { echo "FAIL: missing $POLICY" >&2; exit 1; }
echo "policy: $POLICY"

# Comments explain WHY the rule is absent; matching that prose would make the
# explanation indistinguishable from the key coming back. Assert on code only.
code() { sed 's/[[:space:]]*#.*//' "$1" | sed '/^[[:space:]]*$/d'; }

# --- 1. no L7 rules on the DNS path -----------------------------------------
# Iterate EVERY document, not a fixed pair: a guard that only looks at the first
# two documents lets a third one reintroduce the outage and report green (found
# by independent verification on the first version of this probe).
docs=$(awk '/^---$/{c++} END{print c+1}' "$POLICY")
for doc in $(seq 0 $((docs - 1))); do
  body=$(awk -v n="$doc" 'BEGIN{c=0} /^---$/{c++; next} c==n' "$POLICY")
  [ -n "$(printf '%s' "$body" | tr -d '[:space:]')" ] || continue
  name=$(printf '%s\n' "$body" | awk '/^  name: /{print $2; exit}')
  [ -n "$name" ] || name="document $doc"

  # `rules:` under a toPorts entry is the L7 switch. Any of it on the DNS plane
  # installs an HTTP/DNS proxy hop that this datapath cannot complete.
  if printf '%s\n' "$body" | sed 's/[[:space:]]*#.*//' | grep -Eq '^[[:space:]]+rules:'; then
    fail "${name}: carries an L7 'rules:' block — the DNS path must stay L4 until the pod→L7 hand-off completes . See docs/research/postmortem-2026-11-15-datapath-handoff.md §4a; lifting this gate is part of the PR that fixes the hand-off, and the re-land still proves received > 0 first (odd/tasks/fqdn-egress-recovery.md, order A→B). — re-land only with received > 0 first, then delete this gate (order A→B: odd/tasks/fqdn-egress-recovery.md)"
  else
    ok "${name}: no L7 rules block"
  fi
done

# --- 2. no FQDN selectors on the DNS path ------------------------------------
if code "$POLICY" | grep -Eq 'toFQDNs|matchName|matchPattern'; then
  fail "the DNS policy carries an FQDN selector — the FQDN proxy never receives on this datapath (measured: received=0) until the pod→L7 hand-off completes; see docs/research/postmortem-2026-11-15-datapath-handoff.md §4a — re-land only with received > 0 first, then delete this gate (order A→B: odd/tasks/fqdn-egress-recovery.md)"
else
  ok "no FQDN selector on the DNS path"
fi

# --- 3. the L4 lanes are still there (the revert must not have emptied it) ---
code "$POLICY" | grep -q 'cidr: 10.43.0.0/16' \
  || fail "ccnp-global-dns-egress lost its address lane (cidr: 10.43.0.0/16)"
code "$POLICY" | grep -q 'k8s:k8s-app: kube-dns' \
  || fail "ccnp-global-dns-egress lost its identity lane (k8s:k8s-app: kube-dns)"
code "$POLICY" | grep -q '"53"' \
  || fail "ccnp-global-dns-egress lost its :53 port pin"
[ "$FAILED" -eq 0 ] && ok "both L4 lanes and the :53 pin are intact"

if [ "$FAILED" -ne 0 ]; then
  echo "FAIL: the DNS plane is not in its safe shape — the pod→L7 hand-off is still broken , so engaging a proxy here takes DNS down cluster-wide. Postmortem: docs/research/postmortem-2026-11-15-datapath-handoff.md §4a. Lift this gate only in the PR that fixes the hand-off, and only after received > 0 on the engaged proxy (order A→B: odd/tasks/fqdn-egress-recovery.md)." >&2
  exit 1
fi
echo "PASS: DNS plane stays L4-only (no L7 rules, no FQDN selectors)"
