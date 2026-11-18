# ADR-132: De-cloud geo stack — five separable planes, local-first

- **Status:** Proposed
- **Date:** 2026-11-18
- **Deciders:** Aner
- **Technical Domain:** Application / geo — maps, geocoding, routing, street imagery

## Context

The homelab hosts a self-hosted replacement for the "maps" cloud service:
browsing, address search, fastest route, and — eventually — street-level
imagery. Phase 1 shipped on 2026-11-18: an OpenMapTiles vector archive of
Argentina built by planetiler (`apps/tiles/`, PRs #630, #632, #633, #635, #640,
#642, #645), served as PMTiles by an unprivileged nginx, with static SDF glyph
ranges for labels.

Two pressures make this an ADR rather than a README:

1. **The threat model forbids a per-visit third party.** A basemap, a geocoder,
   a router and an imagery viewer can each be either local or somebody else's
   server. "Mostly local" is not a posture: the request that leaves the browser
   is the leak, whichever layer it belongs to.
2. **The candidate space mixes postures that look alike.** Mapillary serves a
   beautiful street view and is owned by Meta; Panoramax serves a smaller one
   and is MIT, self-hostable, and answers anonymous read tokens. Photon and
   Nominatim both geocode but answer different questions. Choosing per layer,
   once, in writing, is what keeps the next slice from re-litigating it.

Measured evidence (2026-11-18) behind the per-plane verdicts:

- **Imagery is never part of OSM.** `openstreetmap-website/config/layers.yml`
  lists map styles only; imagery appears as link tags (`mapillary=*`,
  `panoramax=*`) consumed by editor overlays. A self-hosted viewer must ship
  its own imagery layer.
- **Mapillary** has been Meta-owned since 2020-06 and its viewer requires a
  registered application **and** a client access token (`mapillary-js` README),
  so every view is an authenticated call to Meta. Excluded by the threat model,
  not by taste.
- **KartaView** (ex-OpenStreetCam) moved to Grab in 2019; its server backend and
  current apps are proprietary and the GitHub source is documented as
  outdated/unmaintained, with app releases ending 2024-05. Excluded on
  maintenance, not posture.
- **Panoramax** is MIT on both server and web viewer, installs from a compose
  file (PostgreSQL 14+/PostGIS 3.4+, `DB_URL`, `FS_URL` on filesystem or object
  storage, optional OAuth, and account-less read tokens via
  `POST /api/auth/tokens/generate`), serves STAC sequences of pictures with a
  MapLibre + Photo-Sphere-Viewer front end, and accepts uploads through
  `POST /api/upload_sets`.
- **Nominatim** answers free-form *and* structured place queries, returns
  `house_number`/`road`, and treats address interpolations and TIGER
  housenumbers as first-class result types. **Photon** answers the same
  structured questions (`OpenSearch`-only) over a Nominatim-derived index and
  expands interpolations too, trading house-number fidelity for autocomplete
  speed.
- **Valhalla** is MIT and exposes route, matrix, **isochrones**, map matching
  and turn-by-turn in one service, ships as a single container
  (`ghcr.io/valhalla/valhalla-scripted`) that builds tiles from a PBF dropped in
  `/custom_files`, and documents "small memory footprint on memory constrained
  devices". **OSRM** computes "the fastest route" but has no isochrone
  endpoint and needs three separate preprocessing steps. **GraphHopper** adds
  isochrones and a MapLibre-consumable `/navigate` at JVM cost with a
  community-only image.
- **Panoramax coverage for Argentina is sparse but non-zero**: the national
  instance `panoramax.libre.net.ar` answers a federation search in a La Pampa
  bounding box with 360° items near Santa Rosa.

## Decision

The geo capability is **five independently deployable planes**, each with its
own local-first verdict, exposure and lifecycle. No plane may depend on a third
party at request time; a plane that cannot meet that stays out.

| Plane | Verdict | State |
|---|---|---|
| **Tiles** | planetiler → PMTiles on the claim, served by nginx with Range + CORS; monthly CronJob rebuild | **Shipped** |
| **Labels** | Static SDF glyph ranges (Noto Sans Regular, 4 Latin ranges, ~345 KB) served by the same nginx — a directory, never a glyph server | **Shipped** |
| **Search / geocode** | **Nominatim** on the country extract: the address authority (structured queries, interpolation, `house_number`). Photon is an optional accelerator for autocomplete, not a second source of truth | Phase 2 |
| **Routing** | **Valhalla**: one container, self-built tiles, fastest route + isochrones + turn-by-turn narratives | Phase 2 |
| **Imagery** | **Self-hosted Panoramax**, uploaded from the operator's own captures. Public instances are read-through only, never the primary source | Phase 3 |

Explicit non-decisions: no Mapillary (Meta, token-gated), no KartaView
(unmaintained), no glyph *server* (a directory of 345 KB beats a 282 MB
tileserver-gl or a Martin workload for a single fontstack), no third-party
basemap tiles anywhere in the stack.

Consequences worth stating up front: address search and routing each need the
country PBF and a persistent database, so phase 2 is the point where this stops
being one pod and becomes a small family with its own backup lane. Street
imagery is the only plane whose **coverage cannot be built**, only collected:
for a mid-size Argentine province the honest plan is to capture and upload your
own sequences, because no crowd-sourced dataset covers it densely.

## Alternatives considered

- **Mapillary as the imagery plane** — best coverage by far, disqualified: Meta
  ownership plus a per-view authenticated token is the exact linkability the
  threat model ranks first.
- **tileserver-gl for glyphs and tiles** — 282 MB image duplicating a role
  nginx already fills, and fontstack concatenation is unused with one font.
- **Martin** — the right engine *if* on-the-fly glyph generation from many
  fonts is ever needed; today it is a workload to audit for zero gain.
- **OSRM** — smallest runtime, but no isochrones and a three-step preprocessing
  chain; Valhalla buys the same fastest-route answer in one container.
- **Photon alone for addresses** — faster to query and good enough for a search
  box, but the address authority (interpolation and house-number fidelity)
  lives in Nominatim, and one source of truth is worth more than two.

## Consequences

- Each new plane repeats the platform work: namespace, CNP with the gateway
  ingress/world lane, pinned image, PVC + backup verdict, probes, and a
  scrape-or-declared-absence decision. Phase 2 is not a one-pod change.
- The tiles CronJob rebuilds the archive unconditionally on every run, which
  costs a full rebuild when only an asset fetch is wanted. Tracked as debt in
  `odd/tasks/decloud-geo-cal.md`.
- Coverage of street imagery is a data-acquisition problem, not a software one;
  the software choice (Panoramax) is settled here so the capture effort is not
  blocked on an ADR later.

## References

- `odd/tasks/decloud-geo-cal.md` — phase tracker and the five build failures
- `apps/tiles/base/` — shipped tiles + labels plane
- `docs/til/2026-11-18-planetiler-country-extract.md` — the build lessons
- `docs/conventions/app-credential-defaults.md` — credentials for the next planes
- Panoramax: `gitlab.com/panoramax/server/api`, `docs.panoramax.fr`
- Nominatim `docs/api/Search.md`; Photon `komoot/photon` README + `docs/api-v1.md`
- Valhalla `README.md` + `docker/README.md`; OSRM `README.md`; GraphHopper `README.md`
- OSM imagery policy: `wiki.openstreetmap.org/wiki/Mapillary`, `/wiki/KartaView`
