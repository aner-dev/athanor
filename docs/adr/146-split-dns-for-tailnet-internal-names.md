# ADR-146: Split-DNS for `*.athanor.local` on the tailnet

- **Status:** Proposed
- **Date:** 2026-11-24
- **Deciders:** Aner
- **Technical Domain:** Networking / DNS / VPN
- **Related ADRs:** [ADR-026](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md), [ADR-064](064-headscale-deployment-decisions.md), [ADR-137](137-haproxy-tls-for-tailnet-control-plane.md)

## Context

Internal services use `*.athanor.local` names (e.g.
`navidrome.athanor.local`) resolved by Blocky (`192.168.100.242`) through the
internal Gateway. Those names are correct on the home LAN, but a tailnet
client **outside** the house has no Blocky: public DNS returns NXDOMAIN for
`.local`, and MagicDNS only answers `<node>.ts.athanor.fyi`. The workaround
in this lane was to reach services by raw LAN IP through the subnet route
(`http://192.168.100.x:4533`) — functional, but fragile: any port or IP
change breaks every device, and the cluster doctrine prefers names as SSOT.

headscale v0.29.4 supports split DNS (`dns.nameservers.split`), which
distributes a map of domains → resolvers to clients. Two behaviors matter for
the design:

- The config key is `split` (not `split_domains`): `Nameservers.Split
  map[string][]string` at `hscontrol/types/config.go:160-163`, read by
  `viper.GetStringMapStringSlice("dns.nameservers.split")` at `:911`
  (verified in `config-example.yaml:348-355`).
- With `override_local_dns: false`, split resolvers go to `cfg.Routes`
  (restricted nameservers) and global resolvers to `FallbackResolvers`
  (`config.go:1005-1012`). The client is **not** DNS-hijacked: only the listed
  domains are queried through the tunnel; everything else keeps the device's
  local resolver.

## Decision

1. **Split-DNS for `athanor.local` only.** In
  `apps/headscale/base/headscale-server.yaml`, under `dns.nameservers`, add:
  `split: { athanor.local: [192.168.100.242] }` (Blocky). All other DNS
  (including `athanor.fyi`, MagicDNS base) is untouched.
2. **`override_local_dns` stays `false`.** Global resolver lists stay empty
  (`FallbackResolvers`); the device's normal DNS remains primary for
  non-tailnet names. The host keeps `--accept-dns=false` (it already runs the
  `host-dns-recovery.sh` invariant): accepting MagicDNS on the host is what
  broke `/etc/resolv.conf` and cascaded into CoreDNS → cloudflared → headscale
  on 2026-11-24. Do not re-enable it.
3. **No public exposure.** This ADR does not create any `*.fyi` hostname and
  does not touch the Cloudflare Tunnel. Internal names stay internal.
4. **Verification is by effect** (see Execution): from the phone outside the
  LAN, `athanor.local` must resolve via Blocky through the tunnel while
  `google.com` keeps the local resolver. `nameserver` on the host must remain
  `10.43.174.174`/`9.9.9.9`, never `100.100.100.100`.
5. **Related, not superseding.** ADR-026 keeps public wildcard certificates
  for the Gateway; ADR-064 keeps `server_url` and `ts.athanor.fyi`; ADR-137
  keeps the HAProxy TLS front. None is edited.

## Consequences

### Positive

- One name per service on every network: `navidrome.athanor.local` works at
  home and off-LAN, without publishing anything.
- No public surface, no new certificate, no CF UI work. Blocky is already HA
  (two replicas + PDB).
- Failure domain is small: only `athanor.local` queries depend on the tunnel
  being up; general DNS does not.

### Negative / Trade-offs

- The tailnet client must accept DNS (`--accept-dns` on Linux, the DNS toggle
  in the Android app). A client with DNS off keeps working by IP but will not
  see the new names — documented in the verify section.
- If Blocky is unreachable while roaming, `athanor.local` fails while the
  rest of the internet still resolves. This is the intended trade: private
  names depend on the private resolver.
- Any future public `.fyi` name is a separate exposure ADR, not this one.