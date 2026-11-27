# Arr-stack vocabulary — functional reading map

Status: Active companion (2026-11-18). SSOT for definitions: [`docs/conventions/ubiquitous-language.md`](../conventions/ubiquitous-language.md). This page is a **reading map**, not a second registry: it says which layer each term belongs to and what problem the component solves. Definitions, aliases and relations live only in the glossary.

## How to read this map

The arr-stack is five layers. A term is easy to misread when you put it in the wrong layer: `Prowlarr` searches, it does not download; `RomM` reads, it does not import; a `DAT` identifies bytes, it does not supply them. Follow the layers from left to right and the wiring becomes mechanical.

| Layer | Canonical term | Canonical definition | Functional role (one line) |
|---|---|---|---|
| Adquisición | `torrent-provider` | [glossary](../conventions/ubiquitous-language.md#torrent-provider--proposed-2026-11-10) | The decision unit for a source family; admitted as a whole, not per domain. |
| Adquisición | `tracker` | [glossary](../conventions/ubiquitous-language.md#tracker--proposed-2026-11-10) | The site/community endpoint that indexes torrents and coordinates peers. |
| Adquisición | `indexer` | [glossary](../conventions/ubiquitous-language.md#indexer--proposed-2026-11-10) | The Prowlarr configuration object that an app queries; carries priority and egress entries. |
| Adquisición | `indexer-definition` | [glossary](../conventions/ubiquitous-language.md#indexer-definition--proposed-2026-11-10) | The upstream file describing links, privacy and category maps; the only sanctioned domain source. |
| Adquisición | `torznab` | [glossary](../conventions/ubiquitous-language.md#torznab--proposed-2026-11-18) | Torrent-flavoured XML search API exposed by indexers, Prowlarr, Jackett and BitMagnet. |
| Adquisición | `newznab` | [glossary](../conventions/ubiquitous-language.md#newznab--proposed-2026-11-18) | The Usenet XML search API that `torznab` extends. |
| Adquisición | `torrent-plane` | [glossary](../conventions/ubiquitous-language.md#torrent-plane--proposed-2026-11-10) | gluetun + qBittorrent on one netns and one filesystem; keeps imports as hardlinks. |
| Integridad | `dat` | [glossary](../conventions/ubiquitous-language.md#dat--proposed-2026-11-18) | Independent manifest of expected name/size/checksum; verifies bytes before promotion. |
| Biblioteca | `media-library` | [glossary](../conventions/ubiquitous-language.md#media-library--proposed-2026-11-10) | The single `/data/media/...` tree; managers RW, consumers RO by `subPath`. |
| Biblioteca | `media-stack` | [glossary](../conventions/ubiquitous-language.md#media-stack--proposed-2026-11-10) | The whole family of torrent plane + managers + consumers on one volume. |
| Biblioteca | `k8s-envelope` | [glossary](../conventions/ubiquitous-language.md#k8s-envelope--proposed) | The mandatory workload wrapper that carries storage, security and network decisions. |
| Reader / metadata | `library-manager` | [glossary](../conventions/ubiquitous-language.md#library-manager--confirmed) | The app that owns metadata and decides library entries; distinct from a reader. |
| Reader / metadata | `metadata-enrichment` | [glossary](../conventions/ubiquitous-language.md#metadata-enrichment--proposed-2026-11-18) | The P0–P4 plan that separates regenerable cache from operator knowledge. |
| Red | `coverage-gap` | [glossary](../conventions/ubiquitous-language.md#coverage-gap--proposed-2026-11-10) | The named artefact that justifies admitting a new provider. |
| Red | `domain-surface` | [glossary](../conventions/ubiquitous-language.md#domain-surface--proposed-2026-11-10) | The active domains a provider contributes to egress policy and future maintenance. |

If an anchor does not resolve, the glossary is authoritative: search the term there and fix the link, never re-define the term here.

## Distinguish these before designing anything

- **tracker ≠ indexer ≠ torrent-provider.** The tracker is the site; the indexer is Prowlarr's object for it; the provider is our admission decision unit. One tracker can have several indexers; several trackers can be one provider decision.
- **indexer ≠ indexer-definition.** The definition is an upstream file; the indexer is the local configured instance. Domains for Cilium come from the definition, not from the website.
- **newznab ≠ torznab.** Newznab is Usenet; Torznab is torrents. Prowlarr normalises both, qBittorrent only understands the latter's output.
- **DAT ≠ RomM catalog.** The DAT identifies known dumps by hash; the RomM catalog is a regenerable metadata cache rebuilt from IGDB/ScreenScraper. They are different subjects in different layers.
- **frontend ≠ core ≠ emulator.** RetroArch and ES-DE are frontends; a core is what a frontend hosts; DuckStation is a standalone emulator (and its licence blocks repackaging). Choosing a frontend does not choose an emulator.
- **library manager ≠ reader.** Radarr/Lidarr/the DAT writer decide and write library entries; Jellyfin/Navidrome/Komga/RomM only read them.
- **hardlink ≠ copy.** A hardlink keeps one inode and preserves the seed; a copy doubles space and orphans the torrent. The mount matrix in `docs/guides/arr-stack-topology.md` exists to protect this.

## The five functional layers

1. **Adquisición** — find bytes and transfer them: indexer APIs → search aggregator → `*arr` decision (where one exists) → torrent client.
2. **Integridad** — decide whether the bytes are the expected ones: DAT/size/hash, FLAC verification, or quality-profile rules depending on the lane.
3. **Biblioteca** — publish the verified bytes into one canonical tree with a single writer.
4. **Reader + metadata** — expose the library read-only and enrich it with regenerable metadata.
5. **Ejecución + estado** — play or emulate, and protect what cannot be re-derived (saves, BIOS, app state).

The full worked example and the subsystem-agnostic comparison live in `docs/guides/arr-stack-rebuild-from-scratch.md`. The games-lane specifics live in `.agents/skills/arr-games/SKILL.md` and `docs/guides/arr-stack-standards.md` §L3c.

## Evidence pointers

- Games `*arr` gap and category-mapping failure: `docs/research/videogames-lane.md:67,85-86`.
- DAT as independent integrity subject: `docs/conventions/ubiquitous-language.md` (`dat`) and `docs/research/videogames-lane.md:90-96`.
- Mount contract that protects hardlinks: `docs/guides/arr-stack-topology.md` and `docs/adr/114-arr-stack-media-storage.md`.
