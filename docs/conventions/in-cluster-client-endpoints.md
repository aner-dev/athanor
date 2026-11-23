# Convention: in-cluster clients address services by ClusterIP, never by a Gateway VIP

**Rule.** A workload that makes a server-side call from inside a pod MUST address
the target by its **ClusterIP** (or `svc.ns.svc.cluster.local`), never by a
`*.athanor.local` name or the Gateway VIP.

**Why.** On this datapath, a pod-originated flow to a Gateway **L7** listener does
not complete: the kernel redirects it (`-> proxy port <n>` in
`cilium-dbg monitor --type trace`, and the `CILIUM_PRE_mangle` TPROXY rule counts
traffic), routes it to Envoy's loopback listener — and the flow does not complete:
no RST, no `downstream_cx_total`, no upstream connection, with the policy allowing
it. The exact cause is still open (`transparent=null` was proposed and **refuted**;
see the postmortem §8 — the leading hypothesis is mark/route validation). Traffic from the **host** is
unaffected (200 in ~11 ms against the same VIP), which is why this reads as a
mystery until you compare the two clients. Measured 2026-11-15; mechanism and
counterproofs in `docs/research/postmortem-2026-11-15-datapath-handoff.md` and the
`Pending (NOT FILED)` section of `docs/research/cilium-issues-index.md`
(upstream `#49962`, open, no ETA).

**What this forbids, concretely.**

| Context | Forbidden | Use |
| --- | --- | --- |
| Server-side call from a pod (anything an init container, a Job, or the app itself dials) | `https://<app>.athanor.local`, `<app>.athanor.local:443`, the VIP `192.168.100.241:*` | `<svc>.<ns>.svc.cluster.local:<port>` or the ClusterIP |
| Browsers and external clients | nothing changes | the public/split-horizon name is correct for them |
| Health probes, `env` values that become URLs, webhook targets, registry endpoints | the internal name or the VIP | the in-cluster Service address |

Precedent that already works this way: `RENOVATE_ENDPOINT` and the canary's
`quay.io` retarget. Precedent that does **not**: Forgejo's `gitea.oauth`
`autoDiscoverUrl` pointed at `https://auth.athanor.local`, the init container
timed out every time, and with `strategy: Recreate` that took the forge down
(`#518` withdrew it).

**The one case where the name cannot be replaced — and how it is solved.** An
OIDC issuer must match the `iss` claim byte for byte, so you cannot swap it for a
ClusterIP. The pattern is a **local TLS endpoint that serves the same name**:
something inside the cluster terminates TLS for that name with the existing
internal certificate, is reachable by ClusterIP, and the consuming pod carries
`hostAliases` pointing the name at that Service. The pod never touches the VIP,
and the issuer stays correct.

**It is shipped, so copy it instead of inventing a fifth variant.**
`apps/authelia/base/networking/in-cluster-issuer/` is the reference
implementation: nginx-unprivileged terminating TLS with the internal certificate,
forwarding to Authelia with `Host` plus `X-Forwarded-Proto: https` (which is how
Authelia derives the issuer — the same thing the Gateway does), a **pinned**
ClusterIP, and two identity lanes. Verified from a pod carrying the consumer's
namespace identity, 2026-11-16: discovery `200` with
`"issuer":"https://auth.athanor.local"`, the advertised token endpoint answering
`401`, and Forgejo's own init completing the install
(`forgejo admin auth list` → `Authelia / OAuth2 / true`). The proxy's access log
carrying a `Go-http-client/1.1` discovery fetch is what proves the traffic took
the in-cluster path rather than the VIP.

Pinning the ClusterIP is not cosmetic: `hostAliases` takes a literal IP, so the
two manifests are coupled — changing one without the other breaks the login.
CoreDNS rewriting was rejected: cluster-wide blast radius, and it has already
cost two outages.

**`hostAliases` fixes DNS, not proxy selection.** When a consumer also sets
`HTTP_PROXY`/`HTTPS_PROXY` for other traffic (Miniflux's feeds), Go routes the
server-side OIDC discovery and token legs through that proxy even for the issuer
name. Set `NO_PROXY`/`no_proxy` on the app container to include both the issuer
FQDN (`auth.athanor.local`) and the pinned bridge IP (`10.43.250.10`, plus
loopback). The policy halves are separate: Cilium matches `toPorts` after DNAT,
so the consumer's egress must name the bridge container port `8443` (not Service
`443`), and the destination CNP must list that consumer's namespace/identity
explicitly. Missing either gives a hang or `302 /`, not a DNS error. Incident and
proof in the [Miniflux OIDC proxy/DNAT TIL](../til/2026-11-23-miniflux-oidc-proxy-and-cnp-dnat.md);
issuer-lane rationale in [ADR-119](../adr/119-identity-plane-authelia-hybrid-sso.md)
§6.

Four checks, because a discovery `200` alone proves nothing (the list lives in
`odd/tasks/forgejo-oidc-discovery.md`, closed 2026-11-16): the discovery carries
the exact issuer, the **token endpoint answers**, the consumer is `1/1` with the
block applied AND the provider registered, and a real browser login completes.
The third is the one everyone skips and the one that took the forge down three
times.

**Audit.** Anything in this repo that a pod dials and that carries an internal
public name:

```sh
rg -n 'athanor\.local|192\.168\.100\.241' apps/ infrastructure/ \
  | rg -v 'HTTPRoute|Gateway|TLSRoute|hostname:|host:|\.md:'
```

Each hit has to be justified as browser-facing or replaced by a ClusterIP.

**Enforcement.** Review checklist plus
`tests/scripts/test-ccnp-dns-l7-absent.sh` for the DNS-plane half of the same
class (no proxy may be engaged on a path whose hand-off is broken). There is no
automated gate for the VIP half yet: the honest detector is a probe from a pod
against the name, which is a live check, not a pre-merge one.

**Related.** `docs/research/postmortem-2026-11-16-forgejo-oidc-rollout.md` (the
three outages this pattern ended, and why the two earlier attempts failed in
different places), `docs/conventions/cilium-network-policy-manifests.md`,
`docs/guides/cilium-options.md`, `docs/til/2026-11-15-cilium-config-needs-agent-restart.md`
(a Cilium config change does not restart the agent — verify `cilium-dbg config`
after a manual rollout, never the YAML).
