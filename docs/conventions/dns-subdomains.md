# Homelab DNS & FQDN Convention

## Overview
This document defines the Single Source of Truth (SSOT) for network naming within the internal infrastructure. We follow a **Convention over Configuration** pattern to simplify the deployment of new services.

Rewritten 2026-10-12 against the live Blocky config: the previous
`*.homelab.local` scheme is retired (survives only in the unadopted atuin
overlay and history). Open disposition: ADR-027 (`.internal` TLD) status
unresolved — see Engram `dns-doc-stale`.

## The Root Zone
The internal TLD for all Kubernetes services is:
`*.athanor.local`

Authoritative mapping (Blocky `customDNS`, `infrastructure/controllers/extended/networking/blocky/base/config.yaml`):

| Hostname | IP Address | Description |
| :--- | :--- | :--- |
| `athanor.local` | `192.168.100.241` | Gateway API Envoy ingress (HTTP/HTTPS) |
| `*.athanor.local` | `192.168.100.241` | Wildcard — all service subdomains |

`.241` is the `internal-gateway`; `.240` is reserved for `external-gateway`
per the same config comment. No static per-hardware entries exist today
(TV/DHCP integration is a TODO in the Blocky config, not a mapping).

## Public names (`*.athanor.fyi`) — de-facto standard, recorded T5 headscale-access

Rule: **public name → external-gateway, `.local` → internal-gateway.** No doc
stated it for `.fyi` before; this amendment is the SSOT (verified against
`apps/portfolio-site` T11 and `apps/headscale` T1, both live-shaped).

| Hostname | Path | Description |
| :--- | :--- | :--- |
| `portfolio.athanor.fyi` | CF proxied CNAME → tunnel → external-gateway `:443` | Public read-only site (tunnel origin + `originServerName`, Full Strict) |
| `vpn.athanor.fyi` | Same tunnel, second ingress hostname → external-gateway `:443` | Tailnet control plane (Android trusts public roots only); LAN clients split-horizon below |

- **DNS is tofu-managed** (`tofu/cloudflare/`: `cloudflare_dns_record` + import
  for existing records; `prevent_destroy`). Dashboard is read-only lookup
  (account/zone/record IDs) — never hand-edit records there.
- **TLS:** LE wildcard `athanor-public-wildcard-tls` on external-gateway
  (`websecure` listener, Full Strict). One tunnel UUID fans out by hostname;
  a second cloudflared buys nothing.
- **Split-horizon (no CF round-trip at home):** Blocky `customDNS` maps the
  public name to the external-gateway LB VIP (`.240`, verified live:
  `cilium-gateway-external-gateway 192.168.100.240 :443`). Off-LAN resolves
  via CF to the tunnel. Precedent: `vpn.athanor.fyi → 192.168.100.240`
  (`infrastructure/controllers/extended/networking/blocky/base/config.yaml`). The `.local` route stays alongside (dual
  routes, one backend) — internal names never leave the LAN.

## Kubernetes Ingress (The "Dynamic" Layer)
We use a **Wildcard DNS** entry to route all subdomains to the Gateway. This allows for instant deployment of new services without modifying DNS records.

**Wildcard Mapping:**
`*.athanor.local` -> `192.168.100.241` (Gateway API Envoy ingress)

### FQDN Structure
All Kubernetes services must follow this format:
`<service-name>.athanor.local`

**Examples (live):**
- `forgejo.athanor.local`
- `registry.athanor.local`
- `linkding.athanor.local`

## Traffic Flow (Under the Hood)
1. **Resolution:** Blocky resolves any `*.athanor.local` query to `192.168.100.241`.
2. **Ingress:** The client connects to the Gateway on Port 443 (HTTPS).
3. **Routing:** The Gateway inspects the **HTTP Host Header** and matches it against the `HTTPRoute` manifest.
4. **Encryption:** TLS termination is handled by the Gateway using certificates issued by `cert-manager`.

## In-cluster Service DNS (not this scheme)
Service-to-service traffic (e.g. S3 clients → RustFS) must use cluster-local
Service DNS, never a `*.athanor.local` hostname: no Gateway hop, no certs,
no external DNS. See ADR-073 §Decision-3 (endpoint pending live verification).

## Troubleshooting
- **DNS Lookup:** `dig +short <service>.athanor.local @<blocky-ip>`
- **HTTP Headers:** `curl -vI -H "Host: <service>.athanor.local" https://192.168.100.241 --insecure`
