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
and the issuer stays correct. Options and the acceptance gate:
`odd/tasks/forgejo-oidc-discovery.md` (S2, plus the four checks a discovery 200
does not prove).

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

**Related.** `docs/conventions/cilium-network-policy-manifests.md`,
`docs/guides/cilium-options.md`, `docs/til/2026-11-15-cilium-config-needs-agent-restart.md`
(a Cilium config change does not restart the agent — verify `cilium-dbg config`
after a manual rollout, never the YAML).
