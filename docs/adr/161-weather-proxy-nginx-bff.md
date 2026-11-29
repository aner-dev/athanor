# ADR-161: Weather BFF on nginx — Dedicated Reverse Proxy Behind the Internal Gateway

## Status

**Proposed**

- **Date:** 2026-11-29
- **Deciders:** Aner
- **Technical Domain:** Networking / Egress

## Context

The decloud lane needs weather for a dual nomad/casa-fija life with 80% node RAM used today. Evaluated options: Open-Meteo public + minimal proxy, Open-Meteo self-host (8GB min / 16GB rec / 100-150GB NVMe / AVX2), Bright Sky self-host (Hetzner CPX31, <4GB of 8GB, ~40GB since 2010, Postgres + Redis, Germany focus), MET Norway Locationforecast (remote only, mandatory User-Agent + cache headers, 9 days), Pirate Weather self-host (AWS Lambda/EFS/EC2-NVMe tied, no homelab compose), wttr.in self-host (2016 fork, WWO-key panic, rejected).

Proxy engines evaluated: in-cluster HAProxy (L4 TCP TLS terminator for headscale, `mode tcp`, egress `toEndpoints headscale:8080`), gost (forward `CONNECT :8888` + `SOCKS5 :1080`, egress `world :80/:443`, ingress media-only, no cache/rewrite), Traefik (edge router, no built-in cache, 80-120MB), Caddy (cache only via plugin), nginx-unprivileged (already operated in `tiles` + authelia issuer), tinyproxy/privoxy (forward-only, wrong role).

Load-bearing constraint: ADR-122 Accepted — `toFQDNs` is not an admissible egress peer form until the pod→L7 hand-off is fixed and the canary is green. Peer-form order: in-cluster forward proxy → `toCIDRSet` → `toFQDNs` last. The internal gateway (Cilium/Envoy Gateway API, `tls.mode: Terminate` on `websecure`) already terminates TLS, so the BFF backend receives plain HTTP and needs no edge-TLS strength.

## Decision

1. Deploy a dedicated weather BFF on `nginxinc/nginx-unprivileged` behind `internal-gateway/websecure` as `weather.athanor.local`, 1 replica `Recreate`, Tier Nano (`50m/64Mi` requests), internal-only, no ExternalAuth (Breezy/DAVx5-class clients do native auth, same precedent as Radicale app-login).
2. Rewrite three Open-Meteo upstreams plus MET Norway behind one internal host: `/forecast`, `/air-quality`, `/geocoding`, `/yr`. Inject a proper `User-Agent`, normalize coords to 4 decimals for cache keys, honor `Expires`/`If-Modified-Since`, single-flight via `proxy_cache_lock`, attribution CC BY.
3. Cache on `emptyDir` (100-200MB, `proxy_cache_path`), no PVC: cache is reconstructible, never canonical.
4. Egress via the in-cluster forward proxy: one `toEndpoints` peer to `gost.media:8888` (ADR-122 form 1). No `toFQDNs`, no `toCIDRSet` for CDN pools, no widening of gost ingress beyond the weather namespace lane.
5. No `/metrics` scrape from this workload (nginx serves no Prometheus endpoint here); declare absence in the README. No secrets (no ESO/SOPS). Namespace carries the standard `apps` zone + `gateway: internal` + PSS restricted labels.
6. Rejected: Open-Meteo/Bright Sky/Pirate self-host (RAM/complexity), wttr.in fork, Traefik behind Envoy (double L7, heaviest), Caddy (cache via external plugin), tinyproxy/privoxy (forward-only), second HAProxy instance as BFF (viable with agents configuring, but weaker API-cache semantics: in-memory small-object cache, no `proxy_cache_lock` equivalent, hand-rolled `resolvers` + ACL TTLs).

## Consequences

### Positive

- Fits 80% RAM: ~10-20MB RSS instead of 4-8GB self-host datasets.
- ADR-122 compliant by construction: no `toFQDNs`, enumerable `toEndpoints` to gost, world egress stays the proxy's job.
- Best functional value long-term: correct API cache (key, lock, valid, revalidation), runtime DNS via `resolver` + variable (no `[emerg] host not found` restarts per 2026-11-28 precedent), Breezy `freenet` triple-URL override points at one internal host.
- Operable: same `app-template 5.3.0` + `HTTPRoute` + `ReferenceGrant` mold as tiles/radicale, `nginx -t` reviewable by agents and humans.

### Negative / Trade-offs

- Adds one more `media/gost` client lane (weather → :8888); gost ingress CNP gains a fromEndpoints entry — a shared-component touch (risk item 3), verified independently.
- Breezy instance-URL switch is manual (no auto-failover public/proxy).
- Open-Meteo free tier is non-commercial and logs IP+coords 90d: proxy hides phone IP but not coords; commercial use re-opens the self-host/paid decision.
- MET Norway secondary inherits strict UA + cache-header discipline; misbehaving polling gets blocked upstream.

## Related ADRs

- **Complements:** [ADR-122](122-l7-dns-egress-standard.md) (proxy-first egress order; this is the first form-1 consumer outside media)
- **Related:** [ADR-132](132-decloud-geo-stack.md) (geo stack planes; weather surface lives here)
- **Related:** [ADR-137](137-haproxy-tls-for-tailnet-control-plane.md), [ADR-138](138-haproxy-over-nginx-for-tailnet-tls.md) (HAProxy stays the L4/TLS edge; not the BFF)
- **Related:** [ADR-119](119-identity-plane-authelia-hybrid-sso.md) (no edge filter for native clients, radicale precedent)
- **Related:** [ADR-061](061-cilium-peer-selector-standard.md), [ADR-081](081-cilium-selector-implementation-standard.md) (short/long lanes, Gates A/B/C)
