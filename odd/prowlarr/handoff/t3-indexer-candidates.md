# T3 — candidate indexer table (evidence for the operator to tick)

Status: **presented, not applied.** No domain here is invented: every entry is
copied verbatim from a Prowlarr indexer definition (primary source the app itself
syncs from). The final `toFQDNs` rule is written only after the operator ticks
rows and adds his private accounts.

Field correction against the original brief: the YAML definitions use **`type:`**
(`public` / `private` / `semiPrivate`) and **`links:`** — there is no `privacy:`
or `baseUrl:` key. `legacylinks:` is a separate list and is **not** quoted below
as an active domain (it holds retired mirrors). Definitions live in
`github.com/Prowlarr/Indexers/definitions/v11/*.yml`; native C# indexers live in
`github.com/Prowlarr/Prowlarr/src/NzbDrone.Core/Indexers/Definitions/`.

Removal in Prowlarr is expressed by **deleting the file**, so "no definition
found" below means the tracker cannot be added to Prowlarr at all today (proven
by the BitSearch deletion commit `df68bbc6`, 2026-04-02).

## Public / semi-public

| indexer | tipo | definición | `links:` (active, verbatim) | nota |
|---|---|---|---|---|
| 1337x | public | `definitions/v11/1337x.yml` (commit 2026-10-12) | `1337x.to` · `1337x.st` · `x1337x.ws` · `x1337x.eu` · `x1337x.cc` | Rows real. **Reachability is the doubt, not the tracker**: the definition points at `1337x-status.org` (PGP-signed), whose 2026-04-17 message reports a sustained weeks-long attack with automatic IP blocking and the Tor v3 onion switched off. Open Prowlarr issues are Cloudflare/bot-check, and an unauthenticated fetch got HTTP 403. Expect intermittent 403 without FlareSolverr/proxy — TRaSH covers that in `/Prowlarr/prowlarr-setup-flaresolverr/`. |
| The Pirate Bay | public | `definitions/v11/thepiratebay.yml` (2026-10-01) | 18 links, primary `thepiratebay.org` + 17 mirrors (`tpb.party`, `thehiddenbay.com`, `piratebay.live`, proxyninja/torrentbay mirrors, …) | Largest domain surface in the set → the CNP rule grows proportionally. Many `links:` are proxies rather than the tracker itself. |
| YTS | public | `definitions/v11/yts.yml` (2026-10-01) | `yts.gg` · `yts.ninjaproxy1.com` · `yts.proxyninja.org` · `yts.torrentbay.st` · `yts.torrentsbay.org` | Movies only, small 720/1080/2160 encodes — the cheapest per-movie footprint against the ~810GB budget. |
| EZTV | public | `definitions/v11/eztv.yml` (2026-06-28) | `eztvx.to` · `eztv.wf` · `eztv.tf` · `eztv.yt` · `eztv1.xyz` | **TV only** (`categories: 1: TV`), no movie mode — out of a movies-first scope unless TV is wanted too. |
| LimeTorrents | public | `definitions/v11/limetorrents.yml` (2026-10-01) | `limetorrents.fun` · + 4 proxyninja/torrentbay mirrors | Maps both `Movies` and `TV/Anime` categories. |
| Kickass (KAT) `.to` clone | public | `definitions/v11/kickasstorrents-to.yml` (2026-11-04) | `kickass.torrentbay.st` · `kickass.torrentsbay.org` · `kickasstorrents.ninjaproxy1.com` · `kickasstorrents.proxyninja.org` | The canonical `kickasstorrents.to` / `katcr.to` moved to `legacylinks` (comment: blocks Jackett UA) — so the "real" domains are no longer active entries. |
| Kickass (KAT) `.ws` clone | public | `definitions/v11/kickasstorrents-ws.yml` (2026-06-28) | `kickass.ws` · `kickasstorrents.bz` · `kkickass.com` · `kkat.net` · `kick4ss.com` · `kickasst.net` · `kickasstorrents.id` · `thekat.cc` · `kattracker.com` | Separate definition, `replaces: kickasstorrent-kathow`. Two Kickass definitions = two rows to tick, not one. |
| Nyaa.si | public | `definitions/v11/nyaasi.yml` (2026-08-20) | `nyaa.si` · `nyaa.iss.ink` · `nyaa.land` · `nyaa.mom` · `nyaa.media` | Operator-confirmed for anime. Maps anime as both `TV/Anime` and `Movies/Other` ("Radarr uses t=movie"). TRaSH's anime profile states the reason it matters: *"The vast majority of releases can be found on Nyaa"*. |
| AnimeTosho | public | `definitions/v11/animetosho-xyz.yml` (2026-09-30) | `animetosho.net` (+ `legacylinks: animetosho.xyz`) | Aggregator: queries `{{ .Config.api-url }}/api/torznab`, default host **`feed.animetosho.net`** — a second host that the CNP will need and that is *not* in `links:`. |
| Tokyo Toshokan | public | `definitions/v11/tokyotosho.yml` (2026-05-11) | `tokyotosho.info` · `tokyotosho.se` · `tokyo-tosho.net` | Anime/raws/batch category picker; index/metadata oriented rather than a download source. |
| ShanaProject | public | `definitions/v11/shanaproject.yml` (2025-08-24) | `shanaproject.com` | Oldest definition in the set (single link), title-only search per its own note ("do not add season/episode or quality"). |
| TorrentGalaxy · RARBG · BitSearch · SolidTorrents · SubsPlease · BakaBT (yml) · Nyaa Pantsu · AniDex | — | **no definition / removed** | — | Cannot be added to Prowlarr today. TorrentGalaxy, RARBG, SolidTorrents, SubsPlease, Nyaa Pantsu, AniDex: no file and no history. BitSearch: file deleted 2026-04-02. BakaBT has no YAML but *does* exist as a native C# definition — see the private table. |

## Private (tick only the accounts you actually hold)

| indexer | tipo | definición | `links:` (verbatim) | especialización (definición propia) |
|---|---|---|---|---|
| PassThePopcorn | private (native C#) | `Definitions/PassThePopcorn/PassThePopcorn.cs` | `passthepopcorn.me` | Movies / TV |
| HDBits | private (native) | `Definitions/HDBits/HDBits.cs` | `hdbits.org` | "Best HD Tracker" |
| BeyondHD | private (native) | `Definitions/BeyondHD.cs` | `beyond-hd.me` | HD Movies / TV |
| Blutopia | private | `definitions/v11/blutopia-api.yml` | `blutopia.cc` (legacy `blutopia.xyz`) | HD Movies / TV |
| Aither | private | `definitions/v11/aither-api.yml` | `aither.cc` | HD Movies / TV |
| PrivateHD | private (native) | `Definitions/PrivateHD.cs` | `privatehd.to` | HD Movies / TV (sister of AvistaZ/CinemaZ/AnimeZ) |
| HD-Torrents | private | `definitions/v11/hdtorrents.yml` **and** native `HDTorrents.cs` | `hdts.ru` · `hd-torrents.org` · `hd-torrents.net` · `hd-torrents.me` | HD Movies / TV / Music / 3X |
| TorrentLeech | private | `definitions/v11/torrentleech.yml` | `torrentleech.org` · `.cc` · `.me` · `tleechreload.org` · `tlgetin.cc` · `rss.torrentleech.cc` | 0day / General |
| FileList | private (native) | `Definitions/FileList/FileList.cs` | `filelist.io` · `thefl.org` | Romanian 0day / General |
| IPTorrents | private (native) | `Definitions/IPTorrents.cs` | 12 links, primary `iptorrents.com` + `ipt.lol`, `ipt.cool`, `ipt.world`, `nemo.`/`ipt.` vanity mirrors | 0day / General |
| TorrentDay | private (native) | `Definitions/TorrentDay.cs` | 15 links, primary `tday.love` / `torrentday.com` + `td.`/`tday.` vanity mirrors | TV / Movies / General |
| AnimeBytes | private (native) | `Definitions/AnimeBytes.cs` | `animebytes.tv` | "the largest private torrent tracker that specialises in anime" |
| BakaBT | private (native) | `Definitions/BakaBT.cs` | `bakabt.me` | Anime community |
| U2 (dmhy) | private | `definitions/v11/u2.yml` | `u2.dmhy.org` | Chinese private tracker for anime |
| UHDBits | — | **no definition** | — | Cannot be added by Prowlarr today (absent from `definitions/` and from the generated supported-indexer list; it existed in 2025 and is gone). |

## TRaSH, honestly

There is **no TRaSH indexer-selection page**. The whole `Prowlarr/` section is
four URLs: `/Prowlarr/`, `/prowlarr-setup-flaresolverr/`,
`/prowlarr-setup-limited-api/`, `/prowlarr-setup-proxy/` — none of them about
*which* indexers to pick. TRaSH touches indexers only inside quality profiles;
the one sentence relevant to this scope is from
`/Radarr/radarr-setup-quality-profiles-anime/`: "The vast majority of releases
can be found on Nyaa" (with SeaDex as the quality aim). Two of those four pages
are directly useful operationally: flaresolverr (the 1337x bot-check) and proxy.

## What the final rule will look like

For each ticked row: one `toFQDNs` block on 443/TCP with the `matchName` entries
from that row's `links:` (plus `feed.animetosho.net` if AnimeTosho is ticked).
Private trackers' domains are enumeration-friendly; if a ticked private tracker
turns out to rotate non-enumerably, it gets a documented per-indexer exception
(S8), never a world lane.
