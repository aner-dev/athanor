# Headscale

Self-hosted Tailscale control plane for the homelab WireGuard mesh. Single replica on SQLite with an embedded DERP relay, MagicDNS for node-to-node hostnames, and automatic API key rotation. Flux reconciles `base/` through `production/` with Kustomize as the sole label injector.

## Layout

| Path | Contents |
|------|----------|
| `base/headscale-server.yaml` | `Headscale` CR: version, storage, `server_url`, listeners, database, DERP, DNS, API key rotation |
| `base/headscale-user.yaml` | Default Headscale user |
| `base/namespace.yaml` | `headscale-system` namespace |
| `base/kustomization.yaml` | Namespace pin + resources + `labels:` transformer (SSOT) |
| `production/kustomization.yaml` | Overlays `../base` (no divergence today) |

## `headscale-server.yaml` rationale

| Block | Decision |
|-------|----------|
| `version: v0.28.0`, `replicas: 1` | Pinned single instance; fits the single-node cluster, no HA to operate |
| `persistent_volume_claim` (5Gi, `longhorn-strict-local`, Retain) | SQLite state survives pod rescheduling; deterministic size and class per ADR-074 |
| `server_url: https://vpn.yourdomain.dedyn.io` | Public deSEC endpoint clients enroll against (swap the placeholder per environment) |
| `listen_addr: 0.0.0.0:8080`, `grpc_listen_addr: 0.0.0.0:50443` + `grpc_allow_insecure: true` | Plaintext inside the cluster; Cilium Gateway owns the edge TLS boundary |
| `database.type: sqlite` | SQLite over PostgreSQL per ADR-074; WAL-safe file backup, no CNPG Cluster |
| `derp.server` (region 999 `athanor-relay`, STUN `:3478`) | Embedded relay so NAT-blocked peers connect without leaving the cluster |
| `dns` (`magic_dns: true`, `base_domain`) | Hostname-based node-to-node traffic instead of raw Tailscale IPs |
| `api_key.auto_manage` (90d expiry, 10d rotation buffer) | Keys rotate before they lapse; no manual reissue |

## Why `headscale-server.yaml` carries no `metadata.labels`

Deliberate omission, not an oversight. Governance labels flow exclusively from the `labels:` transformer in `base/kustomization.yaml`:

```yaml
labels:
  - includeSelectors: false
    pairs:
      app.kubernetes.io/name: headscale
      app.kubernetes.io/part-of: headscale
      athanor.io/delivery-method: gitops
```

- **Single source of truth.** Kustomize injects these tags into every rendered manifest (including this CR) at Flux reconcile time. Declaring the same keys on the resource would duplicate the source of truth.
- **Collision avoidance.** Defining identical keys in both the resource and the transformer produces `yaml: unmarshal errors: mapping key already defined` and fails reconciliation (ADR-045).
- **Selector safety.** The transformer uses `includeSelectors: false`, so immutable selectors are never rewritten (ADR-045, consolidated by ADR-058).
- **Exception that proves the rule.** Only narrow functional labels consumed by Cilium policies (e.g. `athanor.io/network-zone`) belong hardcoded in manifests or pod templates — never governance tags.

Edit labels in `base/kustomization.yaml`. Leave this file to runtime workload parameters.

## Why `baseline`, not `restricted`, for Pod Security

`headscale-system` enforces the `baseline` Pod Security Standard (`namespace.yaml`). Deliberate, not lax.

| Question | Answer |
|----------|--------|
| What would `restricted` demand? | Every pod must declare `runAsNonRoot: true`, `seccompProfile.type: RuntimeDefault`, `allowPrivilegeEscalation: false`, and `capabilities.drop: ["ALL"]` — otherwise the API server rejects it at admission. |
| Why can't we satisfy that? | We don't author these pods. The server StatefulSet is rendered by the upstream `headscale-operator` chart (0.4.0, installed with empty values) from the `Headscale` CR. Our manifests set zero `securityContext` fields anywhere on this path, and the chart/CR exposes no knobs for them — so `enforce: restricted` would reject the operator-generated pods and the workload would never start. |
| What does `baseline` still give us? | It bans the genuinely dangerous surface: host namespaces, `privileged`, hostPath escapes, and friends. What it permits is ordinary operator-default pods. |
| Is this consistent with the rest of the cluster? | Yes — it's the house pattern: hand-authored Deployments (`blocky`, `linkding`, `forgejo`, `ntfy`) carry `restricted` because we write their pod specs; third-party controllers (`headscale-operator`, `cert-manager`, `external-secrets`, `openbao`) sit at `baseline`; host-access daemons (`cilium`, `longhorn`, `node-exporter`) need `privileged`. |
| Upgrade path? | When the upstream chart/CR gains `podSecurityContext`/`securityContext` support (or the image ships non-root + seccomp-safe defaults), set them and flip the namespace label to `restricted`. Patching operator-rendered pods via Kustomize post-render is possible but fragile across upgrades — not worth it for a single control-plane pod. |

## MagicDNS vs. Blocky: why Blocky does not replace it

Three DNS planes, three owners. Blocky never substitutes MagicDNS — at most it complements it later.

| Plane | Owner | Scope |
|-------|-------|-------|
| Overlay (`*.internal.yourdomain.dedyn.io` → `100.x`) | MagicDNS (this stack) | Only nodes enrolled in the tailnet |
| LAN (`*.athanor.local` → `192.168.100.241`) | Blocky (`customDNS` in `infrastructure/.../blocky/base/config.yaml:82-89`) | LAN + cluster via `192.168.100.242:53` |
| Public (`vpn.yourdomain.dedyn.io`) | deSEC (per ADR-027 split) | Internet |

Verified in-repo: Blocky answers DNS on LAN through a LoadBalancer (`helm-release.yaml`, `.242:53` UDP/TCP) with Quad9 encrypted upstreams, denylist blocking, and a hand-authored Deployment that meets `restricted` (`runAsNonRoot`, `RuntimeDefault` seccomp, `drop: ["ALL"]` + `NET_BIND_SERVICE`). It holds zero tailnet knowledge — no `100.x`, no `base_domain`, no headscale reference anywhere under `blocky/` or `blocky-ui/`.

Why replacement is impossible, not just inadvisable:

- **Only the control plane knows the overlay.** `100.x` addresses exist solely inside WireGuard. Blocky cannot be authoritative for a zone whose data it can never observe; hand-copying tailnet A records into `customDNS` would rot into split-brain.
- **Reachability points the wrong way.** Remote tailnet clients (the whole point of the mesh) cannot reach LAN-only `.242`. Disabling MagicDNS in favor of Blocky would blind exactly the clients the tailnet exists for.
- **Different jobs.** MagicDNS is an automatic per-node phonebook (one FQDN per machine, control-plane distributed, answered locally per node). Blocky is a filtering resolver (blocklists, `clientLookup` per-pod lanes, conditional forwarding — see `docs/guides/blocky-deployment.md`). Neither implements the other.

Legitimate future combination (explicitly out of scope today — see `odd/tasks/headscale-deployment.md` follow-up "MagicDNS-vs-Blocky full reconciliation"):

1. Headscale announces Blocky as a tailnet nameserver (global or split-DNS for `athanor.local`), so roaming clients resolve LAN names and keep ad-blocking on the road. Prerequisites: real `base_domain` (placeholders still present), operator CRD support for `dns.nameservers` (verify against pinned chart 0.4.0; bump is a separate follow-up), and tailnet→LAN reachability via a subnet router advertising `192.168.100.0/24`. Without the router, announcing Blocky is useless.
2. Headscale `dns.extra_records` for a handful of static tailnet names. Minor; only if a real need appears.

Until then: MagicDNS names the overlay, Blocky filters the LAN, deSEC publishes the internet.

## Follow-up: tailnet nameserver announcement (gated, not started)

The future integration is planned in `odd/tasks/blocky-headscale-integration.md` (DRAFT — execution not authorized). Do not start it until ALL four gates clear, in order: G1 paid VPS with publicly reachable `server_url`; G2 deSEC track landed with a real `base_domain`; G3 remote tailnet login proven from outside; G4 operator CRD confirmed to support `dns.nameservers`. H1 (chart DNS surface) and H2 (subnet router, LAN-validable) are VPS-independent and may advance early; H3 (announcing Blocky as split-DNS) waits for all gates.

## References

- ADR-045: Kustomize label SSOT and transformer boundary.
- ADR-058: Label SSOT consolidation (supersedes ADR-020).
- ADR-064: Headscale deployment decisions (URL, prefixes, no-OIDC-first).
- ADR-074: Headscale storage strategy (SQLite over PostgreSQL, volume + backup contract).
- `docs/conventions/label-placement-protocol.md`: governance vs. identity vs. functional layers.

## Configuration reference (operator v0.6.1)

|**Configuration Block**|**Production Relevance**|**Senior Audit Question**|
|---|---|---|
|**`spec.config.oidc`**|Links Headscale to your **Kanidm** IAM engine for true Single Sign-On.|Are client scopes (`openid`, `profile`, `groups`) correctly declared to pass identities?|
|**`spec.config.dns`**|Configures **MagicDNS** so your nodes can reach each other using hostnames instead of raw tailscale IPs.|Is the `base_domain` parameter mapped out to match your homelab’s internal zone split?|
|**`spec.config.prefixes`**|Dictates the exact internal IPv4 and IPv6 routing blocks allocated to your WireGuard overlay mesh.|Do these subnets intersect or collide with your existing K3s cluster pod/service CIDRs?|
|**`spec.config.derp`**|Controls Design Encrypted Relay Protocol servers to bypass strict NAT firewalls when direct connections fail.|Should you disable global STUN paths and pin localized relay endpoints for security?|

## Decision: public DNS + TLS via deSEC (DNS01)

**Why:** the tailnet control plane (`server_url`) and any future external route need a stable public name plus publicly trusted TLS. deSEC provides both for free: API-driven DNS (dynamic updates included), DNSSEC, and DNS01 challenges for Let's Encrypt — including wildcards, which HTTP01 cannot issue. The documented strategy is public LE certificates with split-brain DNS (Blocky) instead of distributing a private CA to every device (see `infrastructure/controllers/core/security/cert-manager/production/desec-webhook/README.md`).

**Benefits over the alternatives:**
- vs LAN-only names: off-LAN node enrollment and a server URL that survives network moves.
- vs private CA (OpenBao PKI): zero per-device trust installation; universal green lock.
- vs Cloudflare/other DNS APIs: free, API-first, DNSSEC by default, no account lock-in for the zone itself.

**Status (2026-10-11): integration in progress — webhook + ESO live per desec U1 (`odd/tasks/desec-io-integration.md`); issuer pending owned zone (`athanor.fyi` planned). Internal TLS still served by the OpenBao wildcard, untouched.**

**Zone standard:** public names follow `<service>.athanor.<owned-zone>` delegated to deSEC; overlay (MagicDNS) names stay provider-free. `dedyn.io` new registrations are suspended upstream and were never used here (verified NXDOMAIN), so no existing name depends on it — switching zones later is a two-line change (`server_url` + issuer `dnsZones`).

## Functionality: the `HeadscaleUser` email field

**What it does:** in `HeadscaleUser` (`base/headscale-user.yaml`), `username` is the internal key that owns the registered nodes, `displayName` is cosmetic, and `email` is asserted metadata — surfaced in `headscale users list` / admin UI. Headscale never verifies it and sends no mail to it. Without OIDC it has zero functional effect. It becomes load-bearing in two contexts: (a) with OIDC, where the `email` claim maps login → user (auto-match/creation); (b) operationally, as the human contact behind key rotation, node approval, and ACL ownership.

**Why one user is enough here:** every own device (phones, laptop, any Tailscale-capable TV client) enrolls as a *node* under the single `anerleon` user — extra users buy nothing for own hardware. Additional users only pay off as *isolation* between identities (guests, family with restricted ACLs), which additionally needs `policy.mode=database` + `acl_policy` (declared follow-up, not this phase). Devices that cannot run a Tailscale client at all (e.g. Roku OS) never join the tailnet — they consume services over LAN, and their isolation belongs at L2/L3 (dedicated VLAN + firewall + filtered DNS), never in tailnet ACLs. Hand-maintaining real emails in git would build a plaintext PII inventory with no consumer; at OIDC time the IdP becomes the email source of truth instead.

**Decision (2026-10-11): dummy email stands for the single-user use case.** `aner@athanor.internal` (fictional internal domain) stays in `base/headscale-user.yaml`. No real address unless OIDC lands — then the claim-matching address is set in one commit. Never invent PII.
