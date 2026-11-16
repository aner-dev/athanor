# The FQDN proxy went mute, and a forward proxy was the way around it

## Context

Lidarr, Radarr and beets all lost their metadata plane on 2026-11-16 while
downloads and DNS were fine. The pods died on `EHOSTUNREACH 113` (also seen as
`SocketException (113): Host is unreachable` / `(101): Network unreachable` in
the .NET logs), always against the same kind of peer: `api.lidarr.audio`,
`api.radarr.video`, `api.themoviedb.org`, `musicbrainz.org`.

Every one of those FQDNs was already enumerated in the workload's
`CiliumNetworkPolicy` under `toFQDNs`. The policies were correct and reviewed.
They admitted nothing.

## Surprise

`toFQDNs` is not a rule, it is a *cache*: Cilium only learns the IPs behind a
name when its FQDN proxy observes the DNS answer. Ours was mute —
`received=0`, empty cache — so the rules matched no address at all and every
lookup fell to default-deny on a policy that reads as if it covers the peer.
Upstream (`cilium/cilium#49962`) was closed `not_planned`: there is no fix
coming, so "wait for the datapath" is not a plan.

The second surprise is the shape of the way out. The obvious options all fail
for a bad reason: Traefik/Caddy are reverse proxies (wrong direction), Blocky
is DNS-only, and embedding a proxy in gluetun ties metadata to the VPN's
lifecycle — which is exactly what sits at `replicas: 0` while the subscription
lapses. What works is a tiny **forward** proxy in the same namespace, dialling
the internet itself, with the clients told about it through plain env vars. The
cluster's FQDN machinery is then out of the path entirely, which is the point.

## What to do next time

- **Fingerprint first**: `toFQDNs` + `EHOSTUNREACH` + DNS resolving = check the
  FQDN proxy's counters before touching the CNP. `received=0` and an empty cache
  mean the policy is fine and the cache is the broken part.
- **Shape of the bypass** (mould: `apps/media/gost`, then `lidarr`, `radarr`,
  `beets`): one `gost` pod publishing HTTP CONNECT `:8888` and SOCKS5 `:1080`;
  the clients get `HTTP_PROXY`/`HTTPS_PROXY` plus
  `NO_PROXY=localhost,127.0.0.1,10.42.0.0/16,10.43.0.0/16,.svc,.local`; each
  client's CNP gains a same-namespace `toEndpoints` lane to the proxy on `:8888`
  (gost's own ingress is namespace-wide, so a new client needs no proxy edit);
  the proxy's egress is `world` on `:80`/`:443`.
- **Keep the `toFQDNs` rule.** It costs nothing, it is the correct declaration of
  the peer set, and the day the datapath is fixed it starts working again. The
  proxy is a bypass, not a replacement.
- **Prove it by effect, not by shape**: an authenticated lookup from inside the
  client's own pod (`200`) *and* the proxy's log line
  `[http] <podIP> -> http://:8888 -> <host>:443`. The pair matters — the API
  answer proves the request succeeded, the log proves it went through the proxy.
  On a k3d lane, aim both probes at the **pod IP**: k3d does not translate a
  Service ClusterIP before the L3 policy check, so a ClusterIP verdict there is
  untrustworthy (`docs/til/2026-11-13-no-pod-route-to-internal-gateway.md` has
  the relative).
- **`mise.toml` pins `KUBECONFIG=$HOME/.kube/config` for every task it runs**,
  so a lane invocation that exports only `KUBECONFIG` is silently redirected at
  the LIVE cluster. Export the lane file as `K3D_KUBECONFIG` and make the lane
  script prefer it over `KUBECONFIG` — and keep a context guard in the script,
  because the guard is what caught this on a run aimed at a lane
  (`context 'athanor'`).
- **.NET reads the uppercase trio on Unix; Python's `requests` prefers
  lowercase.** That is why lidarr/radarr set `HTTP_PROXY` and beets sets both
  cases — it is the runtime's asymmetry, not an oversight.
- A `.NET` app also honours its own in-app proxy settings, so the env var is
  only one of two places to look; the env is the one you can review in git.
  Lidarr#5354 is the reminder that the UI-level bypass is not dependable.
