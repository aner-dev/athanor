# ARR egress proxy — scope, granularity, and what a proxy can and cannot buy

**Purpose.** Decision reference for *where* the forward proxy sits in the media
stack and *what* it is allowed to cover. The operational runbook (connection
strings, verification commands, rollback) lives in the
[GOST egress proxy human guide](gost-egress-proxy-human-guide.md); the incident
that motivated it is `docs/til/2026-11-16-cilium-fqdn-proxy-mute-forward-proxy.md`.

**Non-goal.** This document does not re-litigate whether the FQDN datapath works.
It went mute, upstream closed the report `not_planned`, and the proxy exists as a
bypass that happens to also be the shape we want the day a paid VPN arrives.

## 1. Four things are called "the proxy". They are not interchangeable.

| Layer | Where it lives | What it covers | What it misses |
| --- | --- | --- | --- |
| **Client env var** (`HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY`) | HelmRelease values | every outbound HTTP(S) of that process, via `.NET DefaultProxy` | apps that ignore env, and anything whose in-app proxy is set |
| **In-app global proxy** (`Settings → General → Proxy`) | `config.xml` | that app, app-wide, metadata and updates included | per-indexer scope — and it *switches off* the env-var path |
| **In-app indexer proxy** (`Settings → Indexers → Indexer Proxies`) | app config | only the indexers/tags it is attached to | app sync, metadata, update checks keep going direct |
| **CNP lane** (`toEndpoints: gost :8888`) | CiliumNetworkPolicy | *permission* to reach the proxy | routing — it grants, it does not steer; other lanes stay open too |

The property all four share: **none of them change the source address.** gost
egresses on the node's own IP (`toEntities: world`, no tunnel). Only a VPN/tun
hop changes identity — see §6.

## 2. Reach for the cheapest rung that solves the problem

1. **Nothing.** The default. Most *arr apps need no proxy at all.
2. **Env var on one app.** No UI coupling, works today for the .NET Servarr apps
   and for `beets`.
3. **Indexer proxy by tag.** When two of fifteen indexers need different egress,
   scope the proxy to those two and leave the rest direct. This is the ecosystem
   recommendation (TRaSH, Servarr wiki) and the reason a global proxy is usually
   the wrong first move.
4. **Sole-egress namespace.** Do not. It converts an allowlist of named
   destinations into "any HTTPS that reaches the proxy", and it takes
   per-destination evidence out of the CNP — the artifact that is supposed to be
   the reviewable statement of intent.

## 3. The trap that makes rung 2 fragile

A lane wired only through `HTTP_PROXY` works *because* the in-app proxy is off.
In `NzbDrone.Core/Http/HttpProxySettingsProvider.cs` the settings provider returns
`null` when `ProxyEnabled` is false, `ManagedHttpDispatcher` then leaves
`handler.Proxy` unset, and .NET falls back to `HttpClient.DefaultProxy`, which
reads the environment. Enable `Use Proxy` — or attach an **Indexer Proxy**, which
is exactly what §2 rung 3 recommends — and `handler.Proxy` is assigned explicitly:
the environment variable is silently ignored for the already-cached client.

Practical rule: pick **one** mechanism per app and write down which one. Mixing
them produces a proxy that works until someone follows the recommended scoping
and quietly stops working.

Two secondary traps in the same place:

- `.NET`'s `NO_PROXY` had no CIDR support until a runtime fix landed in mid-2026,
  so `10.42.0.0/16` may be inert depending on the image's runtime. What actually
  keeps cluster traffic off the proxy is the hostname form: `.svc,.local`. Keep
  both, and do not treat the CIDR entries as load-bearing.
- In-app bypass matches CIDR only when the host is already an IP literal
  (`IPAddress.TryParse`), so `radarr.arr.svc.cluster.local` is *not* covered by a
  range entry — it needs the literal name or a wildcard.

## 4. Per-app matrix

`needs metadata` = talks to the internet on its own (indexers, provider APIs,
update checks). `reads env` = honours `HTTP(S)_PROXY` without in-app config.

| App | Needs metadata | Reads env | Current state | Note |
| --- | --- | --- | --- | --- |
| `prowlarr` | yes — indexers plus Servarr update hosts | yes (.NET) | not proxied | largest FQDN surface: 21 named peers in `apps/media/base/networking/cnp.yaml` |
| `radarr` | yes — TMDB, `api.radarr.video`, Servarr hosts | yes | proxied (env) | mould reference |
| `lidarr` | yes — `api.lidarr.audio`, MusicBrainz, Servarr hosts | yes | proxied (env) | first client of the mould |
| `beets` | yes — MusicBrainz | yes (CronJob sets both cases) | proxied (env) | |
| `bazarr` | yes — subtitle providers | yes (.NET) | not proxied | providers rate-limit per IP; a proxy does not raise those limits |
| `chaptarr` | yes — `api2.chaptarr.com` | — | proxied as **sole** egress | the one place rung 4 exists; recorded as a deliberate exception |
| `mylar3` | yes — comic providers | verify per HTTP library | not proxied | Python: `requests`/`httpx` honour env only with `trust_env`, so assume nothing |
| `librarr` | verify before extending | verify | not proxied | no measurement recorded |
| `soularr` | no — talks to `slskd` and Lidarr inside the namespace | — | not proxied | out of scope by design |
| `qbittorrent` | yes — trackers and peers | **no** | not proxied | its proxy support is GUI/settings only, is scoped, and DHT breaks under an HTTP proxy. Torrent traffic needs a tun/VPN netns, never a CONNECT proxy |
| `slskd` | yes — Soulseek peers | no | not proxied | own plane, inbound-heavy; a forward proxy does not describe it |
| `qui`, `jellyfin`, `navidrome`, `komga`, `romm`, `audiobookshelf` | no acquisition egress | — | not proxied | out of scope |

## 5. Why the ecosystem says "not the whole stack through a VPN"

TRaSH, verbatim: *"It's not recommended to run any of the Starr apps through a
VPN… it is not a matter if VPNs will cause issues with the Starr Apps, but when:
image providers will block you and cloudflare is in front of most of Starr
servers (updates, metadata, etc.) and liable to block you too."* Servarr's own
wiki is firmer: *"Only your torrent client should be behind a VPN - not the *Arr
applications"*, with a section titled *"Why Gluetun is Usually NOT Needed"*.

The mechanisms behind the advice, in the order they bite:

- **The services the apps depend on are Cloudflare-fronted.** Datacenter and VPN
  ranges are the most aggressively challenged class of address. Moving metadata
  behind a VPN can *lower* the success rate, not raise it.
- **App-to-app traffic follows the tunnel.** Prowlarr calls Radarr and the
  download client inside the namespace; put the app behind a VPN netns and those
  calls either leave through the tunnel or need exclusions wired *before* first
  boot (gluetun's k8s notes).
- **DNS gets rewritten** by the tunnel client, which is how "Prowlarr cannot see
  Sonarr" incidents start.
- **A shared VPN address is an identity, and private trackers treat it as a
  person.** Servarr's own guidance warns that a shared VPN IP can be read as
  *account sharing*. You would be paying monthly to get banned.
- **The traffic classes are different.** The swarm sees peer IPs no matter how
  the announce reached the tracker. Indexer requests need no anonymity; payload
  transfer does. Only qBittorrent's plane needs the tunnel.

## 6. What a paid VPN actually changes

It changes exactly one thing, and it is the important one: **the source
address.** That is what a same-IP proxy provably cannot fix — court-ordered
destination-IP blocks, country geo-fencing, and IP-reputation rejections.

It does not change the rest, and two of them can get worse:

- **Address class, not just country.** You trade a residential AR address for a
  datacenter, shared one. Some indexers improve, some degrade. Measure per
  indexer; do not assume a direction.
- **Reach it through the proxy, not around it.** The VPN hop belongs *behind* gost
  (`-F socks5://…`), so no client is reconfigured. That chain head is the entire
  reason gost was chosen over tinyproxy.
- **Indexer proxying never anonymizes torrent traffic.** The announce is not the
  swarm. qBittorrent still needs the tun/netns; an HTTP CONNECT proxy cannot carry
  UDP, so DHT and µTP do not traverse it at all.
- **FlareSolverr needs the same egress independently** — it does not inherit the
  app's proxy, so challenge-protected indexers stay broken until it is moved too.
- **Geo cuts both ways.** Leaving an AR exit unlocks trackers that geo-fence AR
  in, and can lock out others that geo-fence it out.

## 7. Where the tunnel ends — the qBittorrent boundary

The VPN's job is the **transport identity of the swarm**, and it stops the moment
the bytes are on disk. Everything after that is filesystem and LAN: import,
rename, hardlink, transcode, playback. None of it gains anything from a tunnel,
and a tunnel in that path only costs throughput.

Three boundaries are easy to get wrong:

- **(a) The `.torrent` fetch belongs to the download client, not the indexer.**
  Prowlarr searches on clearnet and hands qBittorrent a URL or a magnet; the
  client performs the GET inside its own network namespace. On a private tracker
  the passkey travels in that URL and the tracker compares the announce IP with
  the fetch IP — so an indexer that downloads the `.torrent` itself, while the
  client announces through the tunnel, buys the account an **IP mismatch** flag.
- **(b) Inbound is what keeps the account alive.** Seeding needs a port the
  provider forwards into the client's namespace. Without it connectability
  drops, ratio suffers, and hit-and-run rules get expensive. That makes port
  forwarding a **selection criterion for the VPN**, not a setting inside it.
- **(c) The tunnel covers who fetched, not what you do with it afterwards.** A
  publicly exposed Jellyfin, a subtitle lookup by title hash, a watch-history
  sync — all leave from the residential address. Correct by design, and worth
  stating explicitly so nobody mistakes it for anonymity.

Corollary for the matrix in §4: `qbittorrent` is the only row where the answer is
"tunnel or nothing". Every other row asks whether the app can *reach* the
internet, and a forward proxy answers that. qBittorrent asks whether it can *be*
someone on a peer network — and only a tunnel changes that.

## 8. Verification by effect

The gate is a pair, not a single green light:

1. an authenticated lookup from **inside the client's pod** returns `200`, and
2. the proxy log shows the matching `CONNECT <host>:443` for that request.

A green "Test All Indexers" after a change proves the proxy works; it does not
prove the change was needed. Record the RED first — the whole argument for
touching egress is causality, and causality needs a before.

## 9. Known traps, collected

- `NO_PROXY` and CIDR: see §3 — use the hostname form.
- `Lidarr#5354` ("proxy bypass for local addresses is non-functional") is
  **closed `not_planned`** and contested. Do not cite it as a confirmed bug; cite
  the CIDR and hostname behaviour instead, which is verifiable in code.
- **`1337x` returns `403` from a residential AR address** (measured 2026-11-26,
  same IP that gets `200` from `nyaa.si`). That is a UA/fingerprint challenge, not
  a routing failure: a proxy on the same address does not fix it, and that is why
  the indexer is outside the CNP's peer set.
- A sole-egress proxy lane must still allow `:53` to cluster DNS explicitly.
  Default-deny plus a proxy lane with no DNS rule fails on the first lookup.
- HTTP CONNECT is TCP only: no DHT, no µTP, no QUIC/HTTP3.
