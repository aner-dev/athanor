# Tor HTTP CONNECT sidecar — design only (2026-11-22)

**Verdict: DESIGN-ONLY, scoped to a future Miniflux sidecar.** The Tor daemon is the anonymity source; gost is only an HTTP CONNECT adapter for clients that cannot speak SOCKS5. This document creates no daemon, Service, CNP, manifest, secret, deployment or cluster-wide Tor proxy. Every leak/fail-closed gate below stays `unknown` until the E1 tests named in §5 are actually run; config text is not a pass.

## 1. Roles: who builds the circuit

- **Tor daemon** is the Tor client. `SocksPort 9050` is its SOCKS5 interface: the daemon builds and maintains circuits and performs DNS resolution on the remote side of that boundary. No daemon means no circuit and no anonymity property — only a forwarded TCP socket.
- **Tor Browser's `9150`** is a conventional port for the *bundled* Tor in that browser. It is recorded here as a convention, **unverified** in this slice (no browser/daemon inventory was run), not as a service contract to design against.
- **gost v2** is a forward-proxy protocol adapter. Existing evidence: `-L http://:8888` plus `-L socks5://:1080` (`apps/media/gost/base/helm-release.yaml`); upstream SOCKS5 chaining (`-F socks5://…` in v2) is documented upstream. It moves bytes between a listener and an upstream; it does not choose guards or exits, build circuits, or anonymize anything. Its only role in this design is translating HTTP CONNECT for an app that cannot emit SOCKS5.

## 2. Intended flow and remote DNS

```text
Miniflux -- HTTP_PROXY=http://<sidecar>:8888 --> gost sidecar (HTTP CONNECT)
        -- SOCKS5 upstream -----------------> Tor daemon (SocksPort 9050)
        -- Tor circuit ---------------------> Tor network --> destination
```

1. The app speaks only HTTP proxy protocol and sets `HTTP_PROXY`/`HTTPS_PROXY` to the sidecar's HTTP listener (the stable interface pattern from `odd/tasks/gost-egress-proxy.md` S5, but a **new sidecar**, not the existing `gost.media` workload).
2. gost's sole upstream is the Tor daemon's SOCKS5 port. It forwards the *hostname*, not a pre-resolved address. Remote DNS is mandatory: if gost or the app resolves names locally first, the DNS query leaves via the cluster resolver/node and binds the destination to the pod's own network identity before the circuit exists.
3. The Tor daemon opens the circuit and resolves the name from the Tor side. The app never holds a Tor control connection and never shares a browser profile.

There is no fallback leg in this chain. If the SOCKS5 upstream is unavailable, the HTTP CONNECT request fails; it must never be retried directly.

## 3. Why pointing Tor Browser at gost is wrong

Tor Browser's anonymity comes from *its own* Tor client building a circuit. gost cannot supply that.

- Sending the browser's web traffic to gost's HTTP listener replaces the circuit path with gost's upstream. With no Tor daemon behind this gost today, that upstream is ordinary residential egress: the circuit is bypassed and the destination sees the host IP.
- Configuring gost as a *bootstrap transport* for the browser's bundled Tor is a different thing: it only changes how that browser reaches the Tor network. It gives no circuit to Miniflux or any other workload, adds an observable proxy hop, and still needs the full E1 leak proof before any anonymity claim.
- Circuits are per Tor client and per compartment. A cluster service cannot inherit a browser's circuit, and Tor Browser is a single-user compartment, not a workload with a lifecycle.

Using Tor Browser as a mental model for "HTTP proxy" is therefore a category error: the browser is the client of SOCKS5, not a SOCKS5 server for others.

## 4. Evidence the setup is incomplete

The dangling Forgejo value is the proof, not an exception:

- `apps/forgejo/base/helm-release.yaml:442` sets `PROXY_URL` to `socks5://egress-proxy.privacy.svc.cluster.local:9050`.
- `apps/forgejo/README.md:5-6` claims that value masks origin telemetry for HTTP(S) mirrors; SSH mirrors already bypass it.
- `docs/research/socks5-forward-proxy-reference.md:44-55` and `docs/research/rss-reader-selection.md:228` grade it **DANGLING**: there is no `privacy` namespace, Service or manifest behind that name, so it is NXDOMAIN. `docs/research/proxy-engine-map.md:64` repeats the inventory state.

No SOCKS5 endpoint exists at port 9050 in-cluster; the string is aspirational. Do not adopt the `egress-proxy.privacy` DNS name in this design as if it were real, and do not treat Forgejo's config as evidence that a Tor daemon is running. Repairing or removing that `PROXY_URL` is a separate slice.

## 5. Fail-closed design gates

These are requirements for a future implementation, **not** results. Grade them with the sysadmin `network-path gate` (`sysadmin:skills/anonymity-audit/references/network-path-gate.md`, local worktree `/home/aner/sysadmin/skills/anonymity-audit/references/network-path-gate.md`): E0 protocol fact, E1 test you ran, E2 claim. Only E1 can produce `pass`; an E2 quote or a config line never does.

| Gate | Required property | Status now |
| --- | --- | --- |
| No direct fallback | One upstream only (Tor SOCKS5). No direct forwarder, no HTTP_PROXY passthrough, no retry to `world:80/443` when Tor dies. Tunnel-down probe must show failed fetches for the whole window. | `unknown` — E1 tunnel-down test pending |
| No local DNS leak | Hostnames reach the SOCKS5 boundary unresolved; no cluster/bridge/WAN resolver answers. Verify with an E1 query-path test and a packet capture from the isolated workload. | `unknown` — E1 DNS-path test pending |
| Tor leak controls | `TestSocks 1` and `SafeSocks 1` configured so non-SOCKS-aware traffic is rejected/detected. Configuration alone is `claimed`; the observed leak test is the pass. | `unknown` — E1 check pending |
| `SocksPort` auth | Tor listener bound to the sidecar path with `SocksPort` authentication or `SocksPolicy` restricting sources; no auth-free listener reachable from unrelated namespaces. Credentials are ESO/OpenBao names only, never values in Git or logs. | `unknown` — E1 reachability/auth test pending |
| Circuit mapping | Per-consumer isolation (SOCKS auth identity / session grouping) so Miniflux traffic is not multiplexed onto the media proxy's circuits or Forgejo's future path. Mapping and credentials are never committed. | `unknown` — E1 circuit/isolation test pending |
| SSRF still blocked | `FETCHER_ALLOW_PRIVATE_NETWORKS=0` and the app's private-network/SSRF checks stay on with the proxy configured; the proxy must not become a general in-cluster HTTP client or a route to internal HTTP services. | `unknown` — E1 SSRF regression check pending |
| Existing E1 leak-proof gate | Report the skill's `network_path` block first (`egress`, `kill_switch`, `qbit_binding`, `dns_path`, `webrtc_ipv6`, `tor_vpn_ordering`, `fingerprint`), each graded from observations; name every unresolved test in `pending_e1`. Non-applicable fields for a fetcher are marked excluded-by-scope, never silently passed. No combined Tor+VPN recipe and no BitTorrent-over-Tor claim. | `unknown` — gate not run for Miniflux |

The CNP side of a future slice must express the same chain (app→gost, gost→Tor SOCKS5, Tor→world) rather than reusing the media gost policy's broad `world:80/443` leg; ADR-122's `toFQDNs` caveat still applies. No such manifest exists here.

## 6. Scope boundary

This is a **future `feat/miniflux` sidecar** design only. The existing `gost.media` workload stays exactly as verified in L9 of `odd/tasks/gost-egress-proxy.md` (media-only selector, Nano class, `:8888`/`:1080`); it is not a Tor proxy and must not become one. A cluster-wide Tor proxy would turn every namespace's traffic into exit-node traffic, share a single reputation/blast radius, and needs both a real consumer outside `media` and a security ADR (S4 of that plan). No trigger exists today.

## 7. Sources and next steps

Sources:

- [gost v2.12.0 README](https://github.com/ginuerzh/gost/blob/v2.12.0/README.md) — listener/upstream SOCKS5 chaining.
- [Tor manual](https://www.torproject.org/docs/tor-manual.html) — `SocksPort`, `TestSocks`, `SafeSocks`, `SocksPolicy`.
- [Tor SOCKS extensions spec](https://spec.torproject.org/socks-extensions.html) — hostname/remote DNS over SOCKS.
- [Tor check-for-leaks](https://support.torproject.org/little-t-tor/troubleshooting/check-for-leaks/) — leak-check procedure.
- [Privoxy FAQ (Tor)](https://www.privoxy.org/faq/misc.html#TOR) — fallback if gost cannot prove remote-DNS isolation (analysis only, not a decision).
- In-repo: `docs/research/rss-reader-selection.md:228,232-247`, `docs/research/proxy-engine-map.md:64`, `docs/research/gost-egress-scope-decision.md:68`, `docs/research/socks5-forward-proxy-reference.md:44-55`, `odd/tasks/gost-egress-proxy.md`.

Next steps (each needs explicit authorization):

1. Decide the Miniflux slice and the Tor-egress security review; no cluster-wide selector.
2. Name the SOCKS5 auth secret in ESO/OpenBao, then prove remote DNS and fail-closed behaviour with E1 tests in a disposable lane before writing manifests.
3. Run the network-path gate, record the `network_path` block and keep `pending_e1` honest; only then author CNP/HelmRelease validation for the sidecar.
4. Separately repair or retire the dangling Forgejo `PROXY_URL`.
