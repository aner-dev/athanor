# VPS edge — HAProxy L4 passthrough (host-plane artifacts)

These are the **host-plane** files for the box that will hold `headscale`'s
public face. They are not Flux-managed and never will be: the VPS is not a
cluster member, so nothing under `apps/`, `clusters/` or `infrastructure/`
should reference this directory.

| File | What it is |
|---|---|
| `haproxy.cfg.template` | HAProxy `mode tcp` config, rendered per host (`${VPS_EDGE_BIND}`, `${VPS_TS_BACKEND_ADDR}`) |
| `haproxy-edge.service` | systemd unit, non-root + one capability (`CAP_NET_BIND_SERVICE`) |
| `firewall.nft.template` | nftables default-deny, `443/tcp` public, `22/tcp` from a rendered source set |
| `check-byte-preservation.sh` | the RED/GREEN proof that the edge preserves the ts2021 handshake (T3) |

Read `docs/guides/haproxy-vps-edge.md` first: it explains *why* this edge exists
and what it refuses to do. This README is the mechanical half.

## What this edge is, in one line

`mode tcp`, no HTTP parsing, no TLS termination, no per-connection logs — so the
`Upgrade: tailscale-control-protocol` handshake reaches headscale byte for byte,
and headscale stays the only party that owns the certificate and sees the
identity.

## Assumptions (state them out loud, they are decisions)

- **systemd host** (Debian 12/Ubuntu LTS class). The unit is the only OS-specific
  file; on an OpenRC box translate it — the HAProxy and firewall artifacts are
  unchanged.
- **headscale listens on loopback** `127.0.0.1:8443` with its own TLS. If it
  listens elsewhere, change `VPS_TS_BACKEND_ADDR` at render time and nothing else.
- **No DERP on this box yet.** `3478/udp` ships with the DERP follow-up task, not
  with this cutover.
- **No PROXY protocol.** The client address is not forwarded: headscale logs the
  peer as `127.0.0.1`. That is intentional (S5) and the price of keeping the
  edge byte-transparent. If per-client attribution is ever needed, terminate
  TLS at headscale and use headscale's own logs, not an L4 header.

## Prove it locally, before buying anything

`check-byte-preservation.sh` is the executable version of the claim above. It
needs `podman` and `python3` on a workstation and no VPS at all:

```
bash hosts/vps-edge/check-byte-preservation.sh
```

It renders the template, runs that exact rendered config in the pinned HAProxy
image, and drives one `POST /ts2021` handshake through two vehicles:

| Vehicle | Expectation |
|---|---|
| The rendered edge (`mode tcp`) | backend receives the request **byte for byte** (sha256 equal), `Upgrade: tailscale-control-protocol` intact, `101` comes back |
| A stripping middlebox (drops `Upgrade`/`Connection`, like Cloudflare/Envoy) | backend receives **different** bytes and no `Upgrade` header |

The second vehicle is not decoration: if the harness cannot fail, a passing
first vehicle proves nothing. Last measured run (three consecutive runs, same
hashes): 233 B preserved through the edge, 175 B after stripping.

## Render and install

zsh-safe: one command per line, no heredocs.

```
VPS_EDGE_BIND=0.0.0.0:443 VPS_TS_BACKEND_ADDR=127.0.0.1:8443 envsubst '${VPS_EDGE_BIND} ${VPS_TS_BACKEND_ADDR}' < hosts/vps-edge/haproxy.cfg.template | doas tee /etc/haproxy/haproxy.cfg > /dev/null
```

```
VPS_SSH_SOURCES='203.0.113.7/32' envsubst '${VPS_SSH_SOURCES}' < hosts/vps-edge/firewall.nft.template | doas tee /etc/nftables.conf > /dev/null
```

> `flush ruleset` por SSH te puede dejar afuera si `${VPS_SSH_SOURCES}` sale
> mal. Antes del `-f`, corré `doas nft -c -f /etc/nftables.conf` y tené la
> consola del proveedor a mano. `ssh_sources` es solo IPv4 (`type ipv4_addr` +
> `ip saddr`): SSH por v6 queda denegado a propósito hasta que se decida lo
> contrario.

```
doas haproxy -c -f /etc/haproxy/haproxy.cfg
```

```
doas systemctl daemon-reload
```

```
doas systemctl enable --now haproxy-edge.service
```

```
doas systemctl enable --now nftables.service
```

Before enabling the unit, create the runtime user once:

```
doas useradd --system --no-create-home --shell /usr/sbin/nologin haproxy
```

`ssh` hardening that the firewall plan assumes (key-only, one user, no root):

```
doas sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
```

```
doas sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
```

```
doas systemctl reload ssh
```

Verify by effect, never by the exit code alone:

```
doas systemctl --no-pager status haproxy-edge.service
```

```
doas nft list ruleset | sed -n '/table inet edge/,$p'
```

```
doas ss -ltnp | rg ':443\b'
```

## What was checked locally (and what could not be)

Rendered with the values above, then:

| Check | Command | Result |
|---|---|---|
| HAProxy syntax | `podman run --rm -v $cfg:/usr/local/etc/haproxy/haproxy.cfg:ro docker.io/library/haproxy:3.1-alpine haproxy -c -f ...` | `exit 0`, no diagnostics (3.1.17) |
| Checker actually parses | same command on a config with a missing `default_backend` | `[ALERT] unable to find required default_backend` + `exit 1` |
| nftables syntax | `unshare -rn nft --check -f edge.nft` | `exit 0` |
| nftables checker actually parses | same command on an unbalanced rule | `Error: syntax error, unexpected end of file` + `exit 1` |
| Unit hardening flags present | structural assertion over the unit file | 17 flags present, 0 missing |
| Unit assertion can fail | same assertion over a unit with three flags removed | 3 `MISSING` + `exit 1` |
| Byte preservation (T3) | `bash hosts/vps-edge/check-byte-preservation.sh` | `exit 0`, 4 PASS, 0 FAIL — identical sha256 through the edge, different sha256 + no `Upgrade` through the stripping vehicle |
| `systemd-analyze verify` | — | **not run**: no systemd on the development workstation; run it once on the VPS as the first post-purchase step |

Both validators got a negative control, because "printed nothing" and "found
nothing" are the same output.

## Deliberate omissions

- No `log` directive and no `option httplog`/`tcplog`: a connection log is a
  record of who connected. Counters live behind `stats socket ... level admin`,
  which is `0600` and root-readable.
- No `bind` ACLs, no SNI routing, no `inspect-delay`: tomorrow's L7 features stay
  available, today they would require reading HTTP.
- No `daemon` in `global`: the unit runs `-Ws` (master/worker, systemd mode).
  `Type=notify` needs a systemd-linked HAProxy build; if `systemctl status` shows
  the unit hanging on start, switch `Type=notify` to `Type=simple` — nothing else
  changes.
- No `PrivateUsers=yes` in the unit, on purpose: inside a user namespace the
  process stops holding `CAP_NET_BIND_SERVICE` over the host network namespace and
  `:443` fails with `EACCES`.
- The admin socket needs its directory to exist before HAProxy starts. On the VPS
  `RuntimeDirectory=haproxy` creates it owned by the unit's user; the proof script
  stands in with a writable mount, which is also how that requirement was found
  (the first run of the proof failed with `cannot bind UNIX socket`).
