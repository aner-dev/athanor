# ADR-158: Podcasts in Audiobookshelf — separate library, Jellyfin explicitly out

- **Status:** Proposed
- **Date:** 2026-11-29
- **Deciders:** Aner
- **Technical Domain:** Application / Media

## Context

The homelab runs Audiobookshelf (ABS) as the audiobook engine (ADR-121) and
Jellyfin as the video reader (`movies` / `tv` / `youtube` libraries). The open
question is where podcasts live: ABS, Jellyfin, or Navidrome.

The spoken-library lane already assumes two ABS libraries (`audiobooks`,
`podcasts`) with distinct `mediaType` values (`book` vs `podcast`) and
distinct mount paths (`/audiobooks`, `/podcasts`). That assumption was
operational — recorded in `.agents/skills/spoken-library/SKILL.md` and
`docs/research/spoken-library-topology.md` — but never decided at ADR level.
Meanwhile Jellyfin kept appearing as a candidate because its vendor presets
include a `jellyfin_audio` classification, which reads like a placement
verdict. It is not.

Measured deploy shape (not doctrine): ABS exposes `/podcasts` as a read-write
`subPath: media/podcasts` of the single shared claim alongside `/audiobooks`
(`apps/media/audiobookshelf/base/README.md`, `apps/media/audiobookshelf/base/helm-release.yaml`),
both owned `568:568` and pre-created before first scan. No RSS auto-download
is wired by design.

## Decision

1. **Podcasts live in Audiobookshelf, as a second library named `podcasts`.**
   Shape: `mediaType: podcast`, `provider: itunes` (metadata matcher only;
   inert with local NFOs), folder `/podcasts`. Creation and scans go through
   the ABS native API, never through UI clicks after the initial Admin setup
   (same rule as `audiobooks`).

2. **One library per content contract, never per semantic domain.**
   `audiobooks` (`mediaType: book`, provider `google`) and `podcasts`
   (`mediaType: podcast`, provider `itunes`) are the only two spoken libraries.
   No per-show, per-genre, or per-language libraries in ABS — that grouping
   belongs to the PKM vault, not to the server.

3. **Ingest path is vendored files plus sidecars, no RSS fetcher.**
   Episodes land in `/data/media/podcasts/` (deployed: `media/podcasts`
   subPath) with sidecars; the transcription Job runs over the inbox and
   leaves the `.md` beside the audio; then `POST /api/libraries/<id>/scan`.
   There is no feed poller inside ABS in v1. Feed following stays a
   workstation-side decision (yt-dlp dump + dedup gate), not a server cron.

4. **Audio optimisation and metadata rules are inherited, not forked.**
   Every podcast file passes the same `opus40` gate as audiobooks
   (`docs/conventions/audio-optimization.md`) before library scan, and the
   same metadata-as-code norm
   (`docs/conventions/spoken-library-metadata-as-code.md`): `narrators` stays
   `string[]` with server-side aggregation, `stats` are read-only, cover is
   `local_path` or `repo_file`, `match` is explicit with operator allowlist.

5. **Jellyfin is explicitly not a podcast home** (see section below).
   Navidrome is likewise not a podcast home: it is the music/Subsonic lane
   with external services disabled (`apps/media/navidrome/base/README.md`).

## Why not in Jellyfin

Jellyfin is the video L4 reader: its libraries are `movies`, `tv`, `youtube`
(`apps/media/jellyfin/README.md`). Podcasts fail on all four axes that matter:

| Axis | Audiobookshelf (`podcasts` library) | Jellyfin | Why it decides |
|------|-------------------------------------|----------|----------------|
| **Content contract** | First-class `mediaType: podcast`, episode / season / feed identity, iTunes matcher | No podcast library type; audio under Jellyfin is music-shaped (`jellyfin_audio` is a vendor ingest preset, not a library placement) | A preset classification is not a home; the server has nowhere to put feed identity |
| **Progress model** | Per-episode position, playback speed, per-user progress DB (the reason ADR-121 chose ABS) | Video-oriented resume + watched state; podcast queue / per-episode progress semantics are absent | Podcasts are resumed dozens of times per series; video resume is the wrong primitive |
| **Acquisition fit** | File + sidecar + scan + PKM note (spoken-library lane); no fetcher by design, dedup before CPU | No feed ingestion lane in this repo; the arr-stack router records books/audiobooks as having no lane at all | Putting podcasts in Jellyfin would invent a new acquisition path with no writer |
| **Client story** | ABS web + ABS Android app + third-party ABS-API clients (same transport as audiobooks) | Video clients (TV/desktop); no podcast-native client against this server | Splitting spoken audio across two transports doubles the phone story for no gain |

Operational corollary: the single shared `/data` claim (ADR-114) already
carries both subPaths. Adding podcasts to Jellyfin would duplicate the bytes
or cross-mount a second reader onto a writer-owned subtree, violating the
writer/reader boundary (ADR-133): ABS owns `media/podcasts`, readers consume
read-only.

## Consequences

### Positive

- **One spoken transport.** Audiobooks and podcasts share auth, progress,
  scan, optimisation, and phone playback. The tailnet story is one host
  (`audiobookshelf.athanor.local`), one ACL entry, one client class.
- **No new volume, no new namespace, no new backup lane.** Both libraries sit
  on the existing shared claim under ADR-114; lifecycle class and snapshot
  membership are unchanged (ADR-131).
- **Feed identity is explicit.** `feed URL` or `canal:show` is recorded in the
  PKM note per work (spoken-library skill §8); the server holds bytes and
  progress, the vault holds identity and dedup.

### Negative / Trade-offs

- **No server-side feed polling in v1.** Following a show is a workstation
  action (dump, dedup, vendor, scan). If hands-free subscription ever matters,
  it needs its own puller with its own egress/CNP decision — explicitly not
  smuggled into this ADR.
- **Deployed-path vs ADR-121 text drift is now visible.** ADR-121 names
  `/data/media/audiobooks` on `longhorn-media-retain`; the deployed ABS uses
  `/audiobooks` + `/podcasts` subPaths of `qbittorrent-data`. This ADR records
  the deployed shape without amending ADR-121; reconciling the two is
  follow-up work, not part of this decision.
- **Jellyfin keeps zero spoken-word responsibility.** Any future "audio in
  Jellyfin" proposal must overturn §Why-not with measured evidence, not with
  the `jellyfin_audio` preset name.

## Considered Options

| Option | Verdict | Why |
|--------|---------|-----|
| ABS second library `podcasts` (`mediaType: podcast`) | **Adopt** | First-class podcast contract, progress model, one spoken transport, no new storage |
| Jellyfin audio / music library for podcasts | **Reject** | No podcast type, video resume primitive, no feed lane, second phone transport; preset name is not placement |
| Navidrome for podcasts | **Reject** | Music/Subsonic lane, external services disabled; wrong content contract |
| Dedicated podcast app (e.g. Podfetch, Audiobookshelf RSS loop) | **Defer** | No measured need while vendoring covers the corpus; feed polling is a separate egress/CNP decision |
| Per-show libraries in ABS | **Reject** | Library-per-domain is the vault's job; server libraries follow content contracts only |

## Related ADRs

- ADR-121 (Audiobook engine choice) — ABS as the spoken engine; this ADR extends its library topology with `podcasts`.
- ADR-114 (arr-stack Media Storage Strategy) — the single shared `/data` claim both libraries live on.
- ADR-133 (Acquisition Writers and Read-Only Readers) — ABS owns `media/podcasts`; no second writer.
- ADR-130 (Two representations per work) — archival object vs working reflowable; applies to vendored episodes unchanged.
- ADR-131 (Longhorn Lifecycle Classes) — snapshot membership by class, unaffected by adding a second library.
- ADR-150 (Music player desktop client choice) — the client-is-transport pattern this ADR follows for spoken audio.
- ADR-146 (Split-DNS for tailnet internal names) — the single-host tailnet story this decision keeps simple.

## References

- `.agents/skills/spoken-library/SKILL.md` — two-library shape, API creation, scan, dedup gate, no-RSS rule
- `docs/research/spoken-library-topology.md` — `podcasts` as separate ABS library, serialized shows under `podcasts/`
- `docs/conventions/audio-optimization.md` — mandatory `opus40` gate before scan
- `docs/conventions/spoken-library-metadata-as-code.md` — metadata owner/field rules
- `apps/media/audiobookshelf/base/README.md` — deployed `/audiobooks` + `/podcasts` subPaths, pre-create + ownership
- `apps/media/audiobookshelf/base/helm-release.yaml` — subPath mounts, memory/scan budgeting
- `apps/media/jellyfin/README.md` — `movies` / `tv` / `youtube` libraries; video reader scope
- `apps/media/navidrome/base/README.md` — music/Subsonic lane, external services disabled
- `docs/research/abs-metadata-api-surface.md` — verified vs unverified ABS API surface
