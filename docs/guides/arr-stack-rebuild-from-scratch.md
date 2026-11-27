# Rebuild the arr-stack from scratch — functional plan

Status: Active plan (2026-11-18). Companion: `docs/guides/arr-stack-vocabulary.md`. Terminology SSOT: `docs/conventions/ubiquitous-language.md`. This document explains wiring and reconstruction order; it does not duplicate manifest values or app configuration.

## 1. The games `*arr` gap: ROMarr and Gamarr are related, but neither is the missing role

Your question is the right one: the gap exists, and it was already found before this session. The decisive line is `docs/research/videogames-lane.md:67`: “la capa 4 (adquisición) es el hueco real. No existe un equivalente de `*arr` para ROMs”. `docs/guides/arr-stack-intent.md:65-66` gives games a library intent but not an acquisition manager.

| Project | What it really is | Measured shape | Verdict in this repo |
|---|---|---|---|
| **ROMarr** (`BlizzHacker/romarr`, MIT) | Third-party games library manager with interactive search, queue and manual import | `POST /api/v1/manualimport` imported a synthetic file by **copy**, not hardlink; wanted→download path was never invoked (`upstream:homelab.pilot-romarr-gaps/docs/research/romarr-evaluation.md:26-30,68,137`) | Adopted as **reference shape and config-as-code**, not deployed as the grab service; “config-as-code + library-directory bridge, **no** un `SourceDriver` drop-in” (`:157`) |
| **Gamarr (histórico)** | Earlier candidate | “nunca se integró”; kept only as rejection record (`upstream:homelab.docs-romarr-over-gamarr/odd/tasks/romarr-over-gamarr.md:8,25`) | Rejected; doctrine is ROMarr over Gamarr (`docs/research/videogames-lane.md:85`) |
| **Gamarr Go** (`JeremiahM37/gamarr`) | Real Go app, closest to `*arr` mechanics | `/api/wishlist` + `POST /api/import/files` measured 200, real hardlink, torrent watcher `category=games`; **no `add` to qBit was tested** (`upstream:homelab.pilot-romarr-gaps/docs/research/gamarr-go-evaluation.md:29-30,39,46,76`) | Wired at `replicas: 0`, deliberately not deployable (`upstream:homelab.feat-games-source-bridge/docs/guides/gamarr-integration.md:1-3,42`) |

A Sonarr/Radarr role is defined as: “monitors wanted items, scores releases … hands the chosen release to a download client, then imports and renames” (`upstream:homelab.feat-abs-api-key-auth/docs/conventions/ubiquitous-language.md:220`). Neither measured app completes that loop.

So: **they are related to the gap, but they are not the missing role.** The gap is genuine; the implementation is not straightforward. The blockers already recorded are:

- No Prowlarr games application type: upstream PR #2725 is open, “hoy no hay a quién sincronizarlo” (`docs/research/videogames-lane.md:85`).
- Category mapping is unusable as identity: `docs/research/videogames-lane.md:86`.
- Admissibility is operator-owned; the agent does not pick domains or trackers (`upstream:homelab.feat-games-source-bridge/docs/guides/gamarr-integration.md:92-117`).
- Single-writer boundary: ROMarr may point to its own directory or `verified/`, never `media/games` (`upstream:homelab.pilot-romarr-gaps/docs/research/romarr-evaluation.md:157`).
- No physical hardware or corpus in the current host: “el host no tiene lectora/dumper/consola” (`upstream:homelab.feat-abs-api-key-auth/docs/research/sdrl-bytes-source-adapters.md:20,61`).
- Gamarr's built-in sources cannot be disabled cleanly; several config/API attempts failed (`gamarr-integration.md:23-42`).

There are closed tasks that look like the missing role — source policy T4, selector T5, as-code T2, bridge T3, closure T6 (`upstream:homelab.feat-ci-observability-gaps/odd/tasks/romarr-as-code-plan.md:3,19-25`; `upstream:homelab.feat-abs-api-key-auth/odd/tasks/romarr-source-policy.md:3`; `…/bytes-source-selector.md:3`) — but their own gaps are still untracked: no concrete source, no plugin pin, no live seccomp, selector only prints, no emulator/bytes proof (`upstream:homelab.feat-abs-api-key-auth/docs/research/romarr-odd-gaps.md:52-56,62-67,81-83`). The activation gate for `games-source-bridge` is marked not performed (`games-source-bridge.md:16-18`; `gamarr-integration.md:131`).

**Conclusion for the plan:** the honest design target is not “deploy ROMarr as Sonarr-for-games”. It is a **selector/policy bridge** that turns an operator-chosen source into a verified byte stream and hands it to the existing single writer. That bridge is the missing `*arr`-shaped component, and its contract can be designed before any app is activated.

## 2. DAT as an independent integrity subject

### 2.1 Order of operations

The verified order is:

1. Bytes arrive in staging (`incoming/` or `torrents/complete`).
2. DAT verification runs **there**, on the original dump: size + CRC32/SHA-1 against the known dump (`upstream:homelab.docs-romarr-over-gamarr/docs/conventions/acquisition-sdrl.md:22-27`; `docs/research/emulator-bios-and-media-prep.md:49-51`).
3. Only a verified + admitted artefact is promoted to `verified/<platform>/`, then published to `media/games/<platform>/` (`acquisition-sdrl.md:22-27`; `upstream:homelab.docs-romarr-over-gamarr/docs/guides/sdrl-ingest-pipeline.md:36`).
4. CHD conversion and `chdman verify` happen after identity verification; a third-party DAT check does not replace the engine's own `verify` (`acquisition-sdrl.md:106`; `sdrl-ingest-pipeline.md:196,239`).
5. RomM scans the published subtree read-only (`apps/media/romm/base/README.md:22,58-64`).

Why DAT cannot be “before” in the literal sense: a DAT is a list of expected names/sizes/checksums, not a source of bytes. It can tell you the target; it cannot verify a file you do not have. It is **before publish**, not before existence.

### 2.2 Why the index category cannot replace it

`docs/research/videogames-lane.md:86` is the SSOT: there is no ROM category in Newznab; console IDs exist (Console `1000`, NDS `1010`, PS3 `1080`, Console/Other `1090`, PS4 `1180`, PC/Games `4050`, PC/ISO `4020`) but authors map ROM sets to arbitrary IDs. `blueroms.yml` sends SNES/N64 to `Console/NDS` and PS1/PS2 to `Console/PS3`. The conclusion is verbatim: **“Filtrar ROMs por categoría es no fiable por construcción.”** Repeated in `.agents/skills/arr-games/SKILL.md:31` and `docs/guides/arr-stack-standards.md:49`.

An index category is a discovery hint. A DAT is identity. Mixing them makes the catalog lie.

### 2.3 Reference status

No standalone DAT reference exists. The functionality is embedded in:

- `docs/research/videogames-lane.md:90-96` — definition and verdict;
- `docs/research/videogames-sources-index.md:26-28,78` — source index;
- `docs/adr/129-arr-stack-games-leg.md:51-58,70` — architecture decision;
- `upstream:homelab.docs-romarr-over-gamarr/docs/guides/sdrl-ingest-pipeline.md:196,239` — ingest order;
- `.agents/skills/arr-games/SKILL.md:25,31` — lane rule;
- `docs/conventions/ubiquitous-language.md` — canonical term `dat` (added in this feature).

That is a real documentation gap. This section is the functional map; the canonical definition stays in the glossary.

### 2.4 Contract sketch — DAT as subject, decoupled from any lane

| Aspect | Contract |
|---|---|
| Identity | A named DAT file (No-Intro / Redump / MAME-FBNeo) with a version/ref. |
| Input | One candidate file or dump, plus its declared size and checksum. |
| Output | A verdict: `VERIFIED` or `UNVERIFIED`, with the matched DAT entry. |
| Invariant | The DAT never writes library bytes, never chooses a source, never grants rights, never reads RomM's catalog. |
| Interface | `verify(candidate, dat_ref) -> verdict`; consumed by the writer before `promote`. |
| Not | A search index, a torrent list, a metadata cache, an authorization record. |
| Cross-lane analogue | FLAC verification in music and quality-profile checks in movies are the same *shape*: integrity before publish, different verifier. |

This is deliberately a **subject/object split**: DAT is the object being consulted; the importer is the subject that asks. Making that explicit lets music or movies reuse the same verify→promote boundary with their own verifier without importing ROM terminology.

## 3. Five-layer model: what is invariant and what changes per subsystem

| Layer | Invariant across lanes | Games | Music | Movies / series |
|---|---|---|---|---|
| Adquisición | A search API, a decision step, a transfer client | DAT/igir primary; Prowlarr/qBit fallback (`.agents/skills/arr-games/SKILL.md:24-27`; `videogames-lane.md:96`) | Prowlarr/qBit + Soulseek `slskd`/`soularr` (`docs/research/music-acquisition-rationale.md:12,15-16`; `docs/adr/123-soulseek-lane-engine-choice.md:72,81`) | Prowlarr → Radarr/Sonarr → qBit (`.agents/skills/arr-movies-series/SKILL.md:12,16,37`) |
| Integridad | Bytes are checked before publish, with a lane-specific verifier | DAT size + CRC32 (`.agents/skills/arr-games/SKILL.md:25`) | FLAC gate before import (`music-acquisition-rationale.md:14`) | Quality profile + naming rules (`.agents/skills/arr-movies-series/SKILL.md:15,17-18`) |
| Biblioteca | One filesystem, one writer, RW managers / RO consumers | DAT manager writes; RomM never writes (`.agents/skills/arr-games/SKILL.md:13,17`) | Lidarr is the mover/importer; Beets/Picard write tags (`.agents/skills/arr-music/SKILL.md:15-16`) | Radarr/Sonarr sole writer (`apps/media/radarr/base/README.md:4`) |
| Reader + metadata | Reader is RO; metadata is regenerable or operator-owned | RomM P0/P1 cache, vault P3/P4 (`videogames-lane.md:59`; `docs/conventions/metadata-enrichment.md:34-38`) | Navidrome reads tags only (`.agents/skills/arr-music/SKILL.md:18,21`) | Jellyfin RO mount; no metadata writes in `media` (`.agents/skills/arr-movies-series/SKILL.md:37`; `apps/media/radarr/base/README.md:87-91`) |
| Ejecución + estado | Playback state is not re-derivable from media | Cores/frontend on workstation; saves/BIOS through RomM `/config`, never `media/games` (`arr-stack-games-enveloping.md:11,27-28,84`) | No emulator layer; reader is the player (`arr-stack-standards.md:64-65`) | No emulator layer; Lidarr/Radarr state in app config (`.agents/skills/arr-music/SKILL.md:15`; `.agents/skills/arr-movies-series/SKILL.md:47`) |

Where the analogy breaks:

- The torrent plane and `/data` are shared (`arr-stack-standards.md:7,14,26,70`), but games' primary corpus is outside Prowlarr's tracker firewall (`videogames-lane.md:96`; ADR-129:123).
- DAT is games-only (`videogames-lane.md:90`); Soulseek is outside Prowlarr (`docs/guides/torrent-provider-criteria.md:23`).
- Metadata ownership differs: RomM cache + vault, music tags/Beets, movies no metadata writes (`metadata-enrichment.md:34-38,85-86`).
- Only games invert deployment order: corpus before reader (`arr-stack-standards.md:70`; ADR-129:157).

So the five-layer table is a good **invariant skeleton**, not a universal implementation. The variables are the verifier, the writer, the reader, the metadata source and the execution layer. That is exactly the decomposition you wanted: the layers are the constants; the apps are the parameters.

## 4. Rebuild from scratch — eight layers

Each layer is independently constructible and verifiable. Build in this order; do not add layer N+1 until N has a passing check.

1. **API shape** — write a minimal Torznab client: one search request, parse XML, print title/size/link. Newznab is the sibling shape (`docs/research/bitmagnet.md:16,133`; `docs/research/videogames-lane.md:86`). Check: the parser prints one real result.
2. **Aggregator** — add Prowlarr as the normaliser: two indexers, health status, sync levels; it never downloads (`docs/guides/arr-stack-standards.md:26-30`). Check: both indexers return through one search UI.
3. **Transfer client** — qBittorrent API: add by magnet, observe states to `complete`, keep seeding (`docs/guides/arr-stack-standards.md:21`; `docs/research/qbittorrent-ui.md:8`; `docs/guides/lidarr-library-procedure.md:28`). Check: file present in `torrents/complete`.
4. **Integrity** — implement `verify(candidate, dat_ref)` from §2.4 (or the lane's FLAC/quality equivalent). Check: a mutated byte fails.
5. **Library writer** — create `media/<kind>/<slug>/` and link with `stat -c %d` identical on both sides; provoke `EXDEV` with a `subPath` to learn why the mount contract exists (`docs/guides/arr-stack-topology.md:18-25`; `docs/guides/arr-stack-storage-strategy.md:49-58`). Check: same inode, no copy.
6. **Reader** — mount the subtree RO, disable export/write features (`apps/media/romm/base/README.md:22,58-64`). Check: rescan rebuilds the catalog without writing library bytes.
7. **Network boundary** — gluetun with kill-switch; Tor Browser stays a separate TCP compartment (`docs/guides/arr-stack-standards.md:18-24`; `.agents/skills/torrent-plane/SKILL.md:12,18`). Check: traffic stops when the tunnel drops.
8. **Missing selector/policy** — the games `*arr`-shaped bridge from §1: operator-chosen source → policy → selector → verified bytes → single writer. Check: the selector's output is a candidate plus its source class, not a download decision made by the agent.

## 5. Validation commands (offline)

- `bash scripts/check-doc-links.sh docs/guides` — offline link checker; CI runs the full form (`scripts/check-doc-links.sh:9,30-34`; `.forgejo/workflows/pr-gate.yaml:913`). It is a SIGNAL with a baseline, not an absolute-green gate (`.forgejo/workflows/pr-gate.yaml:888-891,911-913`).
- `bash scripts/check-vocabulary.sh` — offline grep sweep (`scripts/check-vocabulary.sh:5-9,36-42`). Its FAIL pattern currently covers only the three deprecated pipeline aliases listed in the glossary's Rejected terms (`:37`), so it does not sweep new R-stack aliases unless extended.
- Manual structural check after edits: confirm `docs/conventions/ubiquitous-language.md` still contains the only definitions, and this guide contains only pointers and functional roles.
