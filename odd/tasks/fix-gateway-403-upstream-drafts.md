# Upstream drafts — the `#49297` family

> **DO NOT POST ANY OF THIS VERBATIM — cilium's Generative AI Policy forbids it.** Both texts
> were written by an agent, and the policy's Unacceptable Use section is explicit: *"it is not
> acceptable to use Generative AI tools to: Communicate in any Cilium community space with
> content that is substantially written using Generative AI tools ... whether initiating or
> responding to discussion with other community members"*. Posting these as-is risks the issue
> or comment being closed without discussion.
>
> What they are good for: the evidence, the ordering, and the claims to make. Treat them as a
> fact sheet and write the final text yourself, so you can justify every line in review.
> Fragment form (easier to rewrite from):
> `/tmp/opencode/49297-comment-facts.md`, `/tmp/opencode/cec-duplicate-issue-facts.md`.
>
> If the final text is non-trivially AI-assisted, disclose it: cilium's bug-report form has a
> **required** "AI Influence Level" dropdown, plus a required Generative AI Policy checkbox.
> AIL 2 or higher, per the policy's Transparency section.
>
> Nothing here has been posted to GitHub.
>
> Evidence trail: `odd/tasks/fix-gateway-403.md` (live state, SSOT) and
> `odd/tasks/fix-gateway-403-cec-ingestion.md` (CEC investigation; its §7 holds an earlier
> version of draft B, which this file supersedes).
>
> Verified 2026-10-17 before writing: the live internal CEC now holds 9 Clusters / 9 unique —
> **the duplicate is gone**, because F3 removed the second listener that produced it. So draft
> B's trigger attribution stays an inference that upstream must confirm on a scratch Gateway,
> while its agent-side mechanism is proven and reproducible from any CEC.

---

## A. Comment on `cilium/cilium#49297`

**Where:** <https://github.com/cilium/cilium/issues/49297> — one comment, no new issue.

**Why it adds something.** As of this writing the thread already contains: the identity 8→2
mechanism (ankitaojha123), the `world`-next-to-`ingress` workaround, and the author's own
follow-up proving that workaround ineffective on 1.20.1/1.20.2 with xDS-verified programming.
Nothing below repeats those. The new facts are (1) the deny is identity-independent, which
answers the open question at the end of the last comment, (2) TLS passthrough does **not**
escape it, and (3) a diagnostic signature for "denied above the datapath".

**Do not post:** the version-downgrade theory. The issue's own Regression section falsifies it.

### Text

```markdown
Adding data points from a 1.20.3 cluster, two of which I don't think are in the thread yet.

**The 403 is identity-independent.** I get the identical `403 Access denied` (15 bytes,
`server: envoy`) through the Gateway from three different origins: `reserved:host` (my
workstation is a cluster node), a normal pod identity, and a pod whose identity the backend
CNP *explicitly allows* on `:3000`. I also extended the backend CNP's `:3000` allow-list with
`host` (patched live, re-probed, reverted) — no change. If that is useful for the open
question at the end of the previous comment: whatever rejects the upstream hop is not
deciding on the client's identity, so it is not a missing entry on the source side of the
allow-list.

**TLS passthrough does NOT avoid it.** This is worth flagging because it is the obvious way
out and it does not work. A listener with `protocol: TLS` + `tls.mode: Passthrough` is still
handled by cilium-envoy: the CEC for that Gateway shows the listener carrying a
`tls_inspector` listener filter plus SNI-matched `tcp_proxy` chains (there is no per-port
listener for the passthrough port at all). The upstream hop is therefore still evaluated as
`reserved:ingress` → `reserved:world` and still denied, exactly like the HTTP path it was
meant to bypass.

Symptom, in case it helps someone identify this faster: the TCP connect succeeds and the
connection is reset immediately after ClientHello, while `cilium-dbg monitor --type drop`
prints *nothing*. An empty datapath verdict with a reset means the denial is above the
datapath (Envoy), not a policy drop.

**A `protocol: TCP` listener is unaffected.** On the same Gateway, the SSH listener carries a
full handshake from the same host and has zero entries in the CEC — consistent with the SSH
behaviour in the original report. When I rebuilt my broken lane as `protocol: TCP` +
`TCPRoute` (datapath only, no Envoy config generated at all) it worked end to end: HTTP/2 200
from the backend, certificate terminating in the backend itself. So the fault looks confined
to the listener path that Envoy programs, and that is the axis I could not find a way around
from the user side — hence the workaround here is "stop using an Envoy-programmed listener",
not "fix the policy".

Happy to provide dumps (xDS `config_dump`, `cilium endpoint get`, the CEC YAML) if useful.
```

---

## B. New upstream issue — duplicated xDS resource name silently drops the whole CEC

**Where:** new issue in `cilium/cilium`. Suggested labels: `kind/bug`, `sig/gateway-api`,
`area/envoy`.

**Positioning.** This is a *separate* defect from `#49297` and needs its own issue: the failure
mode (silent, whole-object drop with all-green status) is worse than the symptom it caused and
is independent of it. Cross-reference `#49297` in the body, do not comment there.

### Title

```
[Gateway API] A CiliumEnvoyConfig with a duplicated xDS resource name is dropped in full, removing every listener of the Gateway while it still reports Programmed=True
```

### Body

````markdown
### What happened

A `CiliumEnvoyConfig` whose `spec.resources` contains two entries with the same type and name
(a duplicated `Cluster`) is discarded **in full** by the Cilium agent:

```
level=warn source=/go/src/github.com/cilium/cilium/pkg/ciliumenvoyconfig/k8s_reflector.go:136
msg="Skipping CiliumEnvoyConfig due to malformed xDS resources"
error="duplicate Cluster name \"forgejo:forgejo-forgejo-http:3000\""
```

The object never reaches the store, no Envoy resources are produced, and the `Gateway` keeps
reporting `Accepted=True` / `Programmed=True` — the operator writes that status independently
of agent ingestion. Because one Gateway maps to a single CEC, one duplicated resource name
removes every listener and route of that Gateway, not just the offending resource.

This is not the same defect as #49297: it is a separate, silent failure mode that happened to
be present at the same time. It is worth fixing on its own because the blast radius (whole
Gateway) and the observability (nothing) are both worse than the symptom it produced.

### How it was found

```
$ kubectl -n kube-system get cec cilium-gateway-internal-gateway -o json \
  | jq -r '[.spec.resources[]|select(."@type"|test("Cluster"))|.name]
           |group_by(.)[]|select(length>1)|"DUPLICATE x\(length): \(.[0])"'
DUPLICATE x2: forgejo:forgejo-forgejo-http:3000
```

`spec.resources` histogram of the live object: 2 `Listener` + 2 `RouteConfiguration` +
10 `Cluster` (9 unique). The two duplicated `Cluster` resources are byte-identical.

While the object was in that state, every agent-side surface was empty:

- `cilium-dbg envoy admin config_dump` — the CEC name does not appear anywhere
- `cilium-dbg envoy admin listeners` — no listener for that Gateway
- `cilium-dbg statedb` → `ciliumenvoyconfigs` — object absent

### Why it is worth fixing separately from #49297

The drop is invisible from the object's own status **and** from the health surface:
`cilium-dbg statedb` `health` reported `job-reconcile :: OK, N object(s)` while the reflector
reported `1 total objects` for the same resource. A Gateway can therefore be entirely dead
with a fully green status.

### Reproduction (agent side, deterministic)

The agent-side behaviour does not need a Gateway:

1. Take any CEC that ingests correctly and is currently producing Envoy resources.
2. Apply a copy of it (scratch namespace) with one `Cluster` entry duplicated so two entries
   share the same `name`.
3. Observe: the agent logs the warning above, and the copy never appears in `statedb` /
   `envoy admin config_dump` / `envoy admin listeners`.
4. Delete only the duplicated entry, re-apply: the same object ingests and materialises real
   listeners. Verified live with a scratch copy of our own CEC — the deduped copy produced
   `listener::…` and `listener-443::…` and the warning disappeared, while the original object
   still had zero xDS presence.

### Where the duplicate comes from (needs confirmation, operator side)

This part is an inference, not a reproduction — I did not isolate the operator. Our live route
set on one Gateway was:

| Route | Listener | Backend |
|---|---|---|
| `HTTPRoute forgejo-http` | `websecure` 443, terminate | `forgejo-forgejo-http:3000` |
| `HTTPRoute forgejo-container-registry-http` | `websecure` 443, terminate | `forgejo-forgejo-http:3000` |
| `TLSRoute forgejo-tls-ui` | second listener, 9443, passthrough | `forgejo-forgejo-http:3000` |
| `TLSRoute forgejo-tls-registry` | second listener, 9443, passthrough | `forgejo-forgejo-http:3000` |

The same backend Service is referenced from two different listeners and the operator emitted
the same `Cluster` name twice. The name looks derived from namespace + service + port with no
listener/mode dimension, in which case any two listeners pointing at the same backend Service
and port collide by construction. A scratch Gateway with two listeners sharing one backend
should settle it.

Note for context: I have since removed the second listener for unrelated reasons, and the
duplicate is gone from the live object (9 Clusters, 9 unique), so I cannot re-observe the
trigger here without building that scratch Gateway.

### Expected

- De-duplicate identical xDS resources, or skip only the offending resource instead of
  dropping the whole `CiliumEnvoyConfig`; and
- surface the failure on the object (status or event) — a Gateway whose CEC was never
  ingested should not report `Programmed=True`.

### Environment

Single-node k3s `v1.34.5+k3s1`, kube-proxy replacement with LB IPAM, host-networked Envoy
DaemonSet, `GatewayClass: io.cilium/gateway-controller`.
`quay.io/cilium/cilium:v1.20.3`, `quay.io/cilium/operator-generic:v1.20.3`,
`quay.io/cilium/cilium-envoy:v1.38.6`.
````

---

## Publication checklist (human)

- [ ] Draft A pasted as a **comment** on `#49297` (author is the issue reporter — natural
      follow-up; the open questions at the end of the last comment are what it answers).
- [ ] Draft B pasted as a **new issue**, labels `kind/bug` + `sig/gateway-api` + `area/envoy`,
      body cross-referencing `#49297`.
- [ ] Do **not** post the version-downgrade theory anywhere.
- [ ] After posting, record the issue/comment URLs in `odd/tasks/fix-gateway-403.md` (CEC-5)
      and flip CEC-5 to done.
