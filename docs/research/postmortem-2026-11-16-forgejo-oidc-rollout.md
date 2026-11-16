# Postmortem — 2026-11-16 — the Forgejo OIDC block took the forge down three times

**Status:** resolved. **Class:** rollout coupling, not a datapath bug.
**Damage:** three full outages of `forgejo.athanor.local` (`#430`, `#442`,
2026-11-15), each one a `Recreate` with a failing init container — no degraded
state, no old pod, nothing serving.
**Fix:** a TLS endpoint inside the cluster that serves the public name on a pinned
ClusterIP (`apps/authelia/base/networking/in-cluster-issuer/`), plus the OIDC
block re-landed only after that endpoint was verified from the consumer's own
network identity.

## Summary, in 60 seconds

Forgejo's OIDC client lives in the Gitea **init container**. It fetches
`autoDiscoverUrl` at pod start, and the issuer it gets back must match the name
the browser will use, byte for byte. That is a network dependency inside pod
initialisation, and `strategy: Recreate` turns any failure there into a
whole-site outage: the old pod is gone before the new one can serve.

The name `auth.athanor.local` only resolved, inside a pod, through the Gateway
VIP — and the `pod → L7 listener` hand-off is broken in this cluster
([postmortem 2026-11-15](postmortem-2026-11-15-datapath-handoff.md)). So the init
timed out, forever, and the forge stayed down until the block was removed by
hand.

The fix has nothing to do with Cilium: serve the same name from inside the
cluster, on a ClusterIP, with the existing internal certificate.

## Timeline of the three attempts, and why each one failed

| Attempt | What was tried | Why it failed |
| --- | --- | --- |
| `#430`, `#442` | `autoDiscoverUrl: https://auth.athanor.local`, plain pod egress | the name resolved to the Gateway VIP; the hand-off to the L7 listener drops the connection (`received=0`, no RST, TPROXY counting) → init timeout → `Recreate` → outage |
| `#498`, `#507` | in-cluster HTTP Service for Authelia | the request reached Authelia, but Authelia derives the issuer from `X-Forwarded-Proto`; a plain-HTTP in-cluster call gets `400`, and forcing `https` yields an issuer that no longer matches the browser's |
| `#518` | withdraw the block entirely under Flux | correct as a recovery, not as a fix: the forge came back, SSO stayed off |
| `#527` + `#529` | TLS endpoint in-cluster, pinned ClusterIP, `hostAliases` in the consumer pod | **works**: discovery `200` with the issuer intact, token endpoint answering, provider installed |

## Root cause, in two layers

**The dependency.** An OIDC client is a client: it needs name resolution, TLS
trust, and an authoritative `issuer` string at start-up. Placing that inside an
init container converts "the identity provider is unreachable" into "the service
cannot start at all".

**The amplifier.** `strategy: Recreate` means there is no overlap: the running
pod is deleted before the new one is ready. With `maxUnavailable: 0` semantics a
rolling strategy would have kept the old pod serving while the init failed; with
`Recreate` the failure *is* the outage. This is why the same mistake cost three
outages instead of three failed deployments.

## Hypotheses that were checked and retired

| Hypothesis | Verdict | Evidence |
| --- | --- | --- |
| Cilium's `transparent` listener field was null, so no `IP_TRANSPARENT` | **refuted** | no code path sets it; cilium-envoy applies `IP_TRANSPARENT` unconditionally in `bpf_metadata.cc`, and the live listener at `127.0.0.1:12759` shows `transparent` in `ss -lntOe` |
| The Gateway listener rotates ports | **refuted** | `12759` is stable; an earlier reading was a different measurement window |
| `bpf.tproxy: true` in chart values broke ingress | **refuted** | a comment-only commit was blamed; the value predates it and ingress was healthy with `EnableBPFTProxy: true` |
| Give the pod the Authelia ClusterIP and be done | **insufficient** | the ClusterIP works, but the issuer then differs from the browser's → discovery rejected |
| Rewrite the name in CoreDNS | **rejected by decision** | cluster-wide blast radius, and the DNS plane had already been taken down twice |

## The procedure that would have prevented all three

Now codified in
[`docs/conventions/in-cluster-client-endpoints.md`](../conventions/in-cluster-client-endpoints.md)
and the closed ODD
(`odd/tasks/forgejo-oidc-discovery.md`). Four checks, **in this order, before the
block goes back in**:

1. the discovery answers **from a pod carrying the consumer's namespace identity**
   (so the policy lane is exercised, not bypassed) and carries the exact `issuer`;
2. the **token endpoint answers** (`401` for a bogus code is a pass) — discovery
   alone proves the client can be constructed, not that login can complete;
3. the consumer is `1/1` **with the block applied** *and* registers the provider
   (`forgejo admin auth list`). A green pod without the provider is the failure
   this check exists for;
4. a real browser login completes.

The first three are mechanical. The fourth is the only one that tests the thing
users care about, and it is the one a human must do.

**Also part of the fix:** the revert recipe is written **next to the block**, not in
a PR description — `strategy: Recreate` means an init failure is an outage, so the
person reading that file at 02:00 needs the way out in the same screen. That
recipe was exercised for real (`#518`), which is why it can be trusted now.

## What made the third attempt different

Not more care — more measurement. The endpoint was probed from a pod **before** the
block was re-landed, with the block still absent, so a failure cost nothing. The CA
question was answered by comparing fingerprints (the pod already mounted the root,
inherited from the earlier attempts; `C4:A1:22:41…` matched) instead of adding a
new trust path. And the proof of success was the *init's own access log line*
(`Go-http-client/1.1` fetching the discovery) rather than a `200` obtained by
`curl` from somewhere else.

## Follow-ups

Done: the in-cluster issuer endpoint; the convention section; the four-check gate;
the revert recipe beside the block; the guard's own observability (see
`docs/guides/host-plane-guard-operations.md`).

Open, and owned elsewhere: the `pod → VIP` hand-off itself. Until that works, the
in-cluster endpoint stays — and it retires the same day the hand-off does, which is
the price of a workaround done properly: it declares when it can leave.

## Lessons

- **A network fetch inside an init container is a whole-service dependency.**
  Treat it as one: verify the fetch from the consumer's identity before you deploy
  it, and keep a way back next to it.
- **`Recreate` converts init failures into outages.** If a workload must fetch at
  start-up, prefer a strategy that keeps the old pod alive through a failed init,
  or verify the fetch out-of-band first. Choose deliberately; this one was
  inherited.
- **The issuer is not a URL.** Any OIDC design that substitutes the host the client
  dials must keep the `iss` string identical — which is why "just point it at the
  ClusterIP" cannot work, and why a local TLS endpoint is the honest answer.
- **A discovery `200` proves the least interesting half.** The token endpoint is
  the call the init never proves.
- **Blame the amplifier too.** Each individual attempt was a plausible design; what
  turned them into three outages was the deployment strategy that removes the
  previous pod first.
