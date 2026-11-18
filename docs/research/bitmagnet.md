# Bitmagnet as Prowlarr indexer — research (curated)

Status: research, 2026-11-10. Verdict: **DEFER** (see trigger below).
Question driving this doc: is Bitmagnet an alternative to Prowlarr, and does
rare content in the operator's want-list make its deployment ROI-positive?

## Mental model (read this first)

Bitmagnet is NOT an alternative to Prowlarr. Prowlarr is the aggregator;
Bitmagnet is one more source that feeds it over Torznab. Jackett is not an
alternative either — it ships the identical `bitmagnet.yml` *client*. The DHT
crawl itself is only provided by Bitmagnet (or equivalent).

## Verified integration mechanics

- Torznab endpoint on HTTP **:3333** (`/torznab`, API at `/torznab/api`);
  same port serves webui/graphql/metrics.
  Sources: <https://bitmagnet.io/guides/endpoints.html>,
  <https://bitmagnet.io/guides/servarr-integration.html>
- Official Prowlarr setup: Add Indexer → Generic Torznab →
  `http://bitmagnet:3333/torznab`, no further config.
- Prowlarr ships a **native** `BitMagnet (Local DHT)` indexer but with URLs
  hardcoded to `http://127.0.0.1:3333/` / `http://bitmagnet:3333/` and
  `settings: []` — in k8s the native one only works if the Service is named
  `bitmagnet` in Prowlarr's namespace; otherwise Generic Torznab (free URL).
  Sources: Prowlarr Indexers `upstream:definitions/v11/bitmagnet.yml`,
  <https://github.com/Prowlarr/Indexers/pull/511>,
  <https://github.com/Prowlarr/Prowlarr/issues/2196>
- **No authentication conclusively.** The maintainer says only the dashboard
  cannot be protected alone, suggests reverse proxy, auth with users/roles is
  "a future version". Sources:
  <https://github.com/bitmagnet-io/bitmagnet/discussions/464>
- Hardening lever exists: `http_server.options` (default `["*"]`) can disable
  components (`cors, pprof, graphql, import, prometheus, torznab, status,
  webui`) — minimal posture is torznab-only. Source:
  <https://bitmagnet.io/setup/configuration.html>
- Repo is `bitmagnet-io/bitmagnet` (not mgmgrand); site declares alpha
  ("API and DB schema will change before 1.0"). No official k8s manifests
  (request: issues/526); only third-party charts bundling their own Postgres.
- Operational gotcha: FlareSolverr tags in Prowlarr block the Bitmagnet →
  Sonarr/Radarr flow (upstream PR #427).

## Resource cost (verified with caveats)

- Official FAQ: **~300MB RAM (bitmagnet) + ≥1GB RAM (Postgres); ~80GB disk
  per 10M torrents; no upper bound; SSD preferred.**
  Source: <https://bitmagnet.io/faq.html>
- Real-world reports (community): ~100GB for ~13M torrents and ~4GB RAM
  (ProxmoxVE discussion #4436); 143k torrents ≈ 2.5GB (issues/186); 21M
  entries with `shared_buffers=2GB` (discussions/445). The "50GB in months"
  claim was not found verbatim but is arithmetically consistent (crawler does
  100–1000 torrents/min per FAQ → 10M in ~1–10 weeks).
- **No disk cap exists** (enhancement request issues/495; reporter ran out of
  disk and the UI stopped responding). Deleting does not prevent re-crawl
  (no bloom filter, issues/70).
- Postgres: any instance via `postgres.dsn` / `postgres.host`; migrations do
  `CREATE EXTENSION IF NOT EXISTS pg_trgm` (pg_trgm is trusted since PG13, so
  CNPG reuse is plausible but unmeasured). Hidden cost: TMDB — without your
  own API key you get 1 req/s and the classifier becomes the bottleneck.

## Signal quality (the weak leg)

- Seeder counts are a **BEP33 "very rough estimate"**; the FAQ admits
  *"how do I know if a torrent is being seeded? The short answer is you
  can't"*. It cannot search specific hashes either — it samples at random.
- Prowlarr's Cardigann definition defaults `seeders: 1` / `leechers: 1` when
  the attribute is missing → *arr sees inflated signals.
- Immature classifier: FAQ admits excess `Unknown`, and deleting by
  classification kills misclassified items.
- Community consensus: **complement/fallback, not primary** ("don't see it
  replacing Prowlarr", "neat novelty, not especially useful") vs one HN user
  running it as replacement after a year with "lots of junk and gets stale".

## Security posture (minimal, if ever deployed)

Internal-only Service (ClusterIP), no Ingress/HTTPRoute, CNP ingress only
from Prowlarr, `http_server.options` reduced to torznab, egress behind
VPN/Gluetun (FAQ's own recommendation; DHT touches copyrighted metadata),
TMDB key of your own or classifier off. DHT needs 3334/tcp+udp; no verified
Bitmagnet-behind-Gluetun pattern in k8s exists today (unknown).

## What "rare content" concretely means (by library lane)

Rare = outside your indexers' circuit, i.e. shared by magnet with no tracker
upload — that is the only thing Bitmagnet uniquely sees:

- Classical FLAC: out-of-print editions, dead small labels, 90s vinyl rips
  living on one melomane's disk. Best-case lane for Bitmagnet.
- Old anime: 80s OVAs, TV raws, dead fansubs whose trackers closed a decade
  ago. Nyaa (already covered via Prowlarr) handles everything licensed.
- Arthouse film: documentaries with 2 DHT seeders that never reached a
  tracker. Private trackers (PTP/KG) still rule this lane.
- Audiobooks: leftovers outside MAM; unpredictable quality.
- Manga/comics: almost no help — that world lives on direct download, not
  torrent. Do not count it.

Caveat that governs all lanes: existence in the index ≠ seeded. Verify by
hand before spending 80GB (see trigger).

## Why event-driven (pause-when-idle) does not fix the ROI

The cost is the accumulated database, not the running process:

- RAM (~1.3GB) can go to zero (scale to 0) — but it was already negligible
  against 28Gi. You save what never hurt.
- Disk (80GB+, uncapped) is the index itself: delete it and there is nothing
  to search when "activated"; keep the PVC while stopped and the cost never
  moves. The expensive resource is precisely the asset.
- Build time: 100–1000 torrents/min → 10M takes 1–10 weeks. "Turn on when
  needed" means searching an empty or rotten index.
- Rot: DHT churn is brutal; a weeks-paused DB goes stale, and without a
  bloom filter deletions get re-crawled (issues/70), burning time and disk
  again. Cold-start also needs DHT routing-table warmup — it is a submerged
  sensor, not an instant grep.

No architecture makes an uncapped index cheap. What is honest: always-on
crawler with a bounded DB — and no bound exists (issues/495).

## Core concepts (for the operator's first pass)

- **DHT**: a tracker smashed into pieces and shared among all users. No
  central server: every torrent client is a slice of the index; clients ask
  each other in chains ("who has this hash?") until someone answers. Mainline
  DHT = millions of PCs forming one ownerless index. A **magnet link** is just
  the address (the hash) in that collective index — hence no tracker needed.
- **Tracker vs DHT**: a tracker is a server with the official list of who
  shares what (public = open; private = accounts, ratio, rules). DHT is the
  informal network: no accounts, no ratio, no guarantees. Bitmagnet is a robot
  that joins the informal network, asks everyone what they have, and builds
  its own local database of what it saw — which is why it sees things no
  tracker has, and why much of what it saw no longer exists when you search
  (nobody tells it when someone powers off).
- **Torznab**: the standard plug between Prowlarr and indexers ("search X" →
  "here is a torrent list with size/seeders/category"). Bitmagnet exposes the
  plug; Prowlarr treats it as one more indexer without knowing a DHT crawler
  lives inside.
- **Seeders/leechers + BEP33**: seeders hold the complete file; more seeders
  = a real download. BEP33 is the DHT-native way to ask "how many seeders?",
  and it yields a rough estimate. Bitmagnet cannot verify real downloads, so
  its number is a rumor — and Prowlarr writes `1` when there is not even that.
- **Gluetun (kill-switch)**: a VPN container acting as the exit door — qBit
  (and in theory the crawler) only reach the internet through it. If the VPN
  drops, nothing leaves; the home IP never touches a public swarm.

## Miss-counter proposal (operator's idea, refined)

Raw idea: log every "X not found in Prowlarr", accumulate on demand, deploy
Bitmagnet at 50 misses/week. Verdict: **good idea with one correction — do
not instrument Prowlarr** (it exposes no search-miss event). Use the two
sources that already exist:

1. **Automatic**: *arr `Missing`/`Wanted` lists. Radarr/Sonarr/Lidarr APIs
   already track wanted-but-not-found items — that IS the miss signal, no
   hook needed. Poll for items missing > N days.
2. **Manual**: the true rare-want list. A local file where the operator logs
   "searched X, absent from every indexer". This is the list Bitmagnet would
   actually serve.

Pipeline mapping (per `.agents/skills/alerts-pipeline/SKILL.md`): host
producer script (`~/bin/`, cron; counts only, never prompt text) → push
counts to vmsingle (stable labels, `llm-usage` precedent) → Grafana curve of
misses over time (a progress curve IS justified here — the trigger is a rate)
→ VMRule threshold → route to the existing topic of its consumer class (no new
topic per convention; severity in URL params). Reachability caveat from the
skill applies: host has no cluster DNS, resolve via kubectl at runtime.

Threshold calibration (the "50 in 1 week" is arbitrary — the explore below
calibrates it): proposal is a conjunction, e.g. ≥20 items missing >30 days
OR ≥50 new misses in 7d. Either arm alone is noise; both together are demand.

This counter doubles as the pilot's evaluation instrument (it measures the
"verified by hand" leg of the trigger).

## Proposed ODD explore (not started)

Standalone explore or T0 inside the Prowlarr track: (1) confirm *arr Missing
API fields per app (Radarr/Sonarr/Lidarr) and auth shape from the host;
(2) confirm vmsingle push pattern + VMRule threshold syntax against
`llm-usage` precedent; (3) calibrate the trigger numbers against 2–4 weeks
of real misses; (4) record decision: counter-first, Bitmagnet still deferred.
Read-only until the counter design is accepted; no manifests, no topics.

## Recommendation (3 lines)

**Defer**, not now: one real upside (DHT nobody else gives you) paid with
~10% of `/home` uncapped, on an alpha without auth or official k8s support,
for rare content that is still unmeasured demand. When the trigger fires:
torznab-only hardening, ClusterIP + Prowlarr-only CNP, existing CNPG (no
dedicated Postgres), own TMDB key or classifier off, VPN egress or no
deploy.

## Decision trigger (all three, or stay deferred)

1. A concrete, recurrent need your current indexers do not return, verified
   BY HAND (a real search that fails in Prowlarr and exists in DHT);
2. ≥120GB genuinely assignable (80GB DB + WAL/bloat + snapshots, × Longhorn
   replicas) inside `/home` without touching margin;
3. Pod VPN egress resolved (Gluetun pattern verified, not assumed).

## One-line verdict

Over-engineering for now — a real upside paid with uncapped disk on an
alpha without auth or k8s support; it earns its 80GB only when rare content
becomes measured demand, not curiosity.

## Sources

- <https://bitmagnet.io/> · <https://bitmagnet.io/faq.html> ·
  <https://bitmagnet.io/guides/servarr-integration.html> ·
  <https://bitmagnet.io/guides/endpoints.html> ·
  <https://bitmagnet.io/setup/installation.html> ·
  <https://bitmagnet.io/setup/configuration.html>
- <https://github.com/bitmagnet-io/bitmagnet> (real repo) · releases ·
  issues/495 · issues/70 · issues/186 · issues/526 · discussions/445 ·
  discussions/464 · PR/427 · `migrations/00001_init.sql`
- Prowlarr `upstream:definitions/v11/bitmagnet.yml` ·
  <https://github.com/Prowlarr/Indexers/pull/511> ·
  <https://github.com/Prowlarr/Prowlarr/issues/2196>
- Jackett `upstream:src/Jackett.Common/Definitions/bitmagnet.yml`
- <https://github.com/community-scripts/ProxmoxVE/discussions/4436> ·
  <https://www.reddit.com/r/unRAID/comments/1fgrl43/binhexbitmagnet_has_anyone_used_it_is_it_worth/> ·
  <https://news.ycombinator.com/item?id=48665630> ·
  <https://torrentfreak.com/bitmagnet-allows-people-to-run-their-own-decentralized-torrent-indexer-locally-240218/>
- Third-party chart (unofficial):
  <https://github.com/k8s-home-lab/helm-charts/tree/master/charts/stable/bitmagnet>
