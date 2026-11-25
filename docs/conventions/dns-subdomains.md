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
| `vpn.athanor.fyi` | CF proxied CNAME → tunnel → HAProxy TLS front → headscale:8080 | Tailnet control plane (Android trusts public roots only). **Road-only:** CF Tunnel (L7) strips the TS2021 `Upgrade` header, so enrollment cannot complete through this path — see control-plane exception below. |

- **DNS is tofu-managed** (`tofu/cloudflare/`: `cloudflare_dns_record` + import
  for existing records; `prevent_destroy`). Dashboard is read-only lookup
  (account/zone/record IDs) — never hand-edit records there.
- **TLS:** LE wildcard `athanor-public-wildcard-tls` on external-gateway
  (`websecure` listener, Full Strict) for public SITES. The tailnet control
  plane terminated at the in-cluster HAProxy (`headscale-server-tls`, ADR-137)
  since Cilium Envoy does not carry TS2021. One tunnel UUID fans out by
  hostname; a second cloudflared buys nothing.
- **Split-horizon with a control-plane exception (updated 2026-11-24, ADR-137):**
  Blocky `customDNS` maps `vpn.athanor.fyi → 192.168.100.245` (the HAProxy
  `mode tcp` TLS front), NOT `.240` (external-gateway Envoy). Off-LAN resolves
  via CF to the tunnel, which works for `/health` but **drops the TS2021
  Upgrade header** — enrollment/control must use a plaintext/L4 path:
  `http://192.168.100.244` (headscale-plaintext LB) or `.245` (HAProxy).
  Road access needs the VPS HAProxy L4; the public-site rule below stays
  authoritative for `portfolio.athanor.fyi`/apex/www only. The `.local` route
  stays alongside (dual routes, one backend).

## Split DNS on the tailnet

Clients can resolve `*.athanor.local` off-LAN via restricted nameservers:
headscale `dns.nameservers.split` (ADR-146) sends `athanor.local` queries
to Blocky (`192.168.100.242`) **through the tunnel**, while every other
domain keeps the device's local resolver (`override_local_dns: false`).
This does not create a public name: `.local` stays internal. The host
keeps `--accept-dns=false`; only tailnet clients that accept DNS get the
names. Verify: `navidrome.athanor.local` resolves off-LAN, `google.com`
still uses local DNS.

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
