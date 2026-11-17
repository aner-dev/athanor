# Gateway backends hierarchy reference

Every HTTPS (and the two raw-TCP) lanes the cluster serves, in one map: which
Gateway listener terminates them, which route claims the hostname, and which
Service:port answers. Read this when adding a route, when a hostname returns 503,
or when a route attaches to the wrong Gateway.

This is a **descriptive reference**, not a standard. The normative documents live
elsewhere and are referenced, never copied: [homelab-networking.md](homelab-networking.md)
(Cilium + Gateway foundation, IPAM, zero-trust HOW), [httproute.md](httproute.md)
(route authoring notes), [referencegrant.md](referencegrant.md) (cross-namespace
references), [cilium-options.md](cilium-options.md) (helm values that decide the
datapath), ADR-040 (namespace-prefixed selectors), ADR-061 (policy lanes),
ADR-086 (policy tiers), ADR-110 (proxy-return rule).

Last verified against `forgejo/main@799f571b` (2026-11-06).

## 1. The layers, top to bottom

| # | Layer | Object | Namespace | Owned by |
|---|---|---|---|---|
| 1 | Routing implementation | GatewayClass `cilium-internal` / `cilium-external` | cluster-scoped | Cilium CRDs (`infrastructure/controllers/core/networking/cilium/`) |
| 2 | Listener + TLS | Gateway `internal-gateway`, `external-gateway` | `kube-system` | platform |
| 3 | Hostname claim | HTTPRoute / TCPRoute, one per app | the app's own namespace | the app |
| 4 | Backend | Service + Deployment/StatefulSet | the app's own namespace | the app |

Two things live *beside* layer 1 and are commonly mistaken for it:

- `CiliumEnvoyConfig` is **off** in this cluster (`envoyConfig.enabled: false`,
  `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:279`).
  There is no per-app Envoy config object to find. The Gateway API path is the
  only Envoy surface, and Envoy's admin/metrics endpoint is therefore not
  exposed today — see §8.
- Network policy on top of the dataplane is Cilium-native, tiered per ADR-086,
  and does not appear in the Gateway objects at all. A route can be `Accepted`
  and still be dropped by a CNP on the way to the backend.

Nothing in the repository enforces layers 2–4 as a whole: no gate checks that a
route's `parentRefs` names an existing listener or that a `backendRefs` service
exists. That gap is what §7 lists and what the L7 pipeline track targets.

## 2. The two Gateways

Both are `gateway.networking.k8s.io/v1`, both in `kube-system`, both terminate
TLS at the Gateway (never per-route, never re-encrypted to the backend).

| Gateway | Class | Listeners | TLS | allowedRoutes |
|---|---|---|---|---|
| `internal-gateway` | `cilium-internal` | `http` 80/HTTP, `websecure` 443/HTTPS, `ssh` 2222/TCP, `ntfy-tls` 9444/TCP | `Terminate` on `websecure` with `athanor-internal-wildcard-tls` | `namespaces.from: All` on every listener |
| `external-gateway` | `cilium-external` | `http` 80/HTTP, `websecure` 443/HTTPS | `Terminate` on `websecure` with `athanor-public-wildcard-tls` | `from: Selector` — only namespaces labelled `athanor.io/gateway=external` (ADR-040 namespace-prefixed selector) |

Files:
`infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml`,
`infrastructure/controllers/core/networking/cilium/base/networking/gateways/external/gateway-external.yaml`.

The asymmetry is deliberate: the internal Gateway is permissive (any route may
attach and must still claim a hostname), the external one is opt-in by namespace
label. A route published on the internet therefore has two independent gates to
pass — the namespace label and the hostname — and neither is implied by the other.

## 3. HTTPS lanes — hostname → gateway → backend

`sectionName: websecure` on `internal-gateway` unless stated otherwise.

| Hostname | Route file | Backend Service:port |
|---|---|---|
| `auth.athanor.local` | `apps/authelia/base/networking/route-http.yaml` | `authelia:9091` (portal, deliberately no ExternalAuth filter) |
| `forgejo.athanor.local` | `apps/forgejo/base/networking/route-http-ui.yaml` | `forgejo-forgejo-http:3000` |
| `registry.athanor.local` | `apps/forgejo/base/networking/route-http-registry.yaml` | `forgejo-forgejo-http:3000` |
| `grafana.athanor.local` | `apps/observability/grafana/base/networking/route-http.yaml` | `grafana-grafana:80` |
| `flux.athanor.local` | `infrastructure/controllers/core/system/flux-operator/base/networking/route-http.yaml` | `flux-system-flux-operator:9080` |
| `longhorn.athanor.local` | `infrastructure/controllers/core/storage/longhorn/base/networking/route-http.yaml` | `longhorn-frontend:80` |
| `bao.athanor.local` | `infrastructure/controllers/core/security/openbao/base/networking/route-http.yaml` | `openbao-openbao:8200` |
| `hubble.athanor.local` | `infrastructure/controllers/core/networking/cilium/base/networking/route-http-hubble-ui.yaml` | `hubble-ui:80` |
| `ntfy.athanor.local` | `apps/observability/ntfy/base/networking/route-http.yaml` | `ntfy:8080` |
| `linkding.athanor.local` | `apps/linkding/base/networking/route-http.yaml` | `linkding:9090` |
| `blocky.athanor.local` | `infrastructure/controllers/extended/networking/blocky/base/networking/route-http.yaml` **and** `.../blocky-ui/.../route-http.yaml` | `blocky:4000` (both) |
| `rustfs.athanor.local` | `infrastructure/controllers/extended/storage/rustfs/base/networking/route-http.yaml` | `rustfs-console:9001` |
| `vmui.athanor.local` | `infrastructure/controllers/extended/observability/victoriametrics/base/networking/route-http.yaml` | `vmsingle-athanor-metrics-db:8428` |
| `vmagent.athanor.local` | same file (second document) | `vmagent-vmagent:8429` |
| `atuin.homelab.local` | `apps/atuin/base/networking/route-http.yaml` | `atuin:8888` |
| `vpn.athanor.local` | `apps/headscale/base/networking/route-http.yaml` | `headscale:8080` |
| `headplane.athanor.local` | `apps/headplane/base/networking/route-http.yaml` | `headplane-headplane:3000` |
| `personal-site.athanor.local` | `apps/personal-site/base/networking/route-internal.yaml` | `personal-site:8080` |
| `portfolio.athanor.local` | `apps/portfolio-site/base/networking/route-internal.yaml` | `portfolio-site:8080` |

Publishing on `external-gateway`, all `sectionName: http` **and** `websecure`
(the same route attaches to both listeners, so 80 redirects never apply today):

| Hostname | Route file | Backend Service:port |
|---|---|---|
| `athanor.fyi`, `www.athanor.fyi` | `apps/personal-site/base/networking/route-external.yaml` | `personal-site:8080` |
| `portfolio.athanor.fyi` | `apps/portfolio-site/base/networking/route-external.yaml` | `portfolio-site:8080` |
| `vpn.athanor.fyi` | `apps/headscale/base/networking/route-external.yaml` | `headscale:8080` |

The three external hostnames are the *only* ones with a second route object
(`route-external.yaml`) beside the internal one; the application, its Service and
its container port are the same in both lanes.

## 4. Raw TCP lanes

Two listeners carry bytes, not HTTP. Neither has TLS at the Gateway — the payload
is opaque to it:

| Listener | Gateway | Backend Service:port | Route file | What it serves |
|---|---|---|---|---|
| `ssh` 2222/TCP | `internal-gateway` | `forgejo-forgejo-ssh:2222` | `apps/forgejo/base/networking/route-tcp-ssh.yaml` | git over SSH |
| `ntfy-tls` 9444/TCP | `internal-gateway` | `ntfy:8443` | `apps/observability/ntfy/base/networking/route-tcp-ui.yaml` | ntfy UI over its own TLS (pure-L4 bypass, upstream cilium#49297 workaround) |

The `ntfy-tls` lane exists because the ingress-only workaround family in
cilium#49297 cannot express that hop at L7; the Gateway carries it as L4 and lets
the app terminate TLS. Provider addressing on the client side is documented in the
ntfy runbook, not here.

## 5. Why the hierarchy is shaped this way

**The Gateway owns the listener and the certificate; the app owns the hostname.**
`internal-gateway` is in `kube-system` because a listener is cluster infrastructure:
one wildcard certificate (`athanor-internal-wildcard-tls`), one TLS posture, one
place to look when every hostname breaks at once — which is exactly the 503/5s
class. Routes live in app namespaces so that adding an app never mutates a
platform namespace; the cost is that a wrong `backendRefs` is an app-side error
whose only symptom appears in Envoy.

**TLS terminates at the Gateway, never per route.** Both Gateways declare
`Terminate` on `websecure`; not one HTTPRoute in the repo carries a `tls:` block.
This is why "which mode is this route in?" has no per-route answer: the mode is a
property of the listener, and a reviewer looking for TLS evidence on a route is
looking in the wrong object. (Verified 2026-11-06 after the same question came up
during the Gateway 503 arc — the listeners were `Terminate` all along.)

**Routes reference same-namespace Services.** That is why the cluster has exactly
one `ReferenceGrant` (`apps/linkding/base/networking/reference-grant.yaml`) instead
of seventeen: the default rule of the Gateway API — cross-namespace backend
references need an explicit grant — is satisfied by construction, because every
`backendRefs` entry above points at a Service in the route's own namespace. A new
route that points at another namespace's Service is therefore not "another route",
it is a new `ReferenceGrant` plus a review.

**Two domains encode the trust boundary.** `*.athanor.local` is LAN-only and
resolves internally; `*.athanor.fyi` is the public surface and only those three
hostnames exist there. Enforcing the split at the hostname level, not the path
level, means the public surface is enumerable by reading one table — the one in §3.

**No `CiliumEnvoyConfig`.** The Gateway API path is the only one used; there is no
second, hand-written Envoy configuration to keep in sync with it.

## 6. Known anomalies (observed, not authorized to change)

Recorded so the next reader does not spend an hour finding them again. Changing
any of these is a separate decision with the operator — this document does not
propose a fix.

1. **`blocky.athanor.local` is claimed twice.** `blocky` and `blocky-ui` both ship
   an HTTPRoute named `blocky` with `hostnames: ["blocky.athanor.local"]` and
   `backendRefs: blocky:4000`. Two routes with the same `metadata.name` in the same
   namespace, competing for one hostname — the duplicate-Cluster-name class that
   broke the Gateway before (`odd/tasks/fix-gateway-403.md`). One of the two is
   dead weight; which one is intended is an operator decision.
2. **`atuin.homelab.local` is the only hostname outside both domains.** Every other
   internal host is `*.athanor.local`. Whether the DNS zone, the certificate, or
   the route is the intended shape is not recorded anywhere I could find.
3. **External routes attach to `http` and `websecure` together**, so the external
   surface answers on port 80 as well as 443 with no redirect. Deliberate or not,
   it is not written down.

## 7. What is not verified by anything today

Validation layers L1–L4 (see [testing-and-validation.md](testing-and-validation.md))
prove the manifests render and pass schema. Nothing proves that:

- a route's `parentRefs.sectionName` names a listener that exists;
- a route's `backendRefs` names a Service that exists and listens on that port;
- the hostname is unique across routes;
- an HTTPS lane actually serves 200 through Envoy.

The 503/5s class (2026-11-06, PR #308) is invisible to L1–L4 by construction: the
mark clobber lived in the kernel datapath, below every object those layers
validate. Addressing it is the Gateway L7 traffic pipeline track
(`odd/tasks/feat-l7-testing.md`), which targets a k3d reproduction plus a
node-level signal — never a blackbox probe of the VIP, which cannot distinguish an
L7 answer from an L4 one.
