# ADR-159: No Lidarr for Classical Music Acquisition

**Status:** Proposed

**Date:** 2026-11-26

## Context

The cluster runs (or is planned to run) an *arr stack for media acquisition. Lidarr is
the music member of that family, and it inherits the family's data model: **artist →
release group → release**, tracked per artist, matched against MusicBrainz, monitored
for future releases.

Classical music does not fit that model, and this is not a bug that a better metadata
profile fixes:

- A single work carries a composer, a conductor, an orchestra, an ensemble and often
  several soloists. MusicBrainz puts the **composer** in the artist field for classical
  releases; Lidarr therefore files a Herbert von Karajan Beethoven cycle under
  *Beethoven*, and the same recording appears again under the orchestra that actually
  made it. Community reports name this as the first wall: releases with
  `composer as first artist, performers after` break Lidarr's naming and matching.
- The unit a classical listener wants is **the work in a specific performance**, not the
  album as a commercial release. Lidarr's unit is the release.
- Compilations and box sets — the normal delivery format for classical — are exactly the
  case Lidarr's model handles worst. A 28-CD integral is one "release group" that
  contains dozens of works with different soloists per disc.
- Public documentation is explicit rather than anecdotal: *"Lidarr's data model —
  artist to release-group to release, tracked per-artist — maps poorly onto how
  classical music is actually catalogued"*, and *"classical music and most
  compilations: Lidarr was not built for this"*.

Meanwhile the actual acquisition channel for classical FLAC is Soulseek, and its shape is
different in a way the cluster can exploit:

- **`slskd`** is a self-hosted daemon with a **REST API**, designed to be reached over
  HTTP and secured with a token. Automated search-and-queue is possible without touching
  the web UI.
- Classical shares on Soulseek are conventionally named by **label + catalogue number**
  and performers — `HM HMC 901850.51`, `Linn CKD 607`, `CPO 999675-2`. The catalogue
  number is a far better search key than a work title, which collides across hundreds of
  recordings.
- The metadata quality that makes this work is **unpaid cataloguing labour by the
  community**, not a database the cluster controls. It is good precisely where a serious
  uploader curated it, and absent where nobody did.

The knowledge that says *which* recording to acquire already exists outside the arr
stack: in the PKM vault's listening guides, as work-by-work wantlists with performer,
label, catalogue number and a tiered critical verdict. The cluster's job is to fetch a
named target, not to discover it.

## Decision Drivers

- The vault owns **what** to acquire (verdicts, tiers, wantlists); the cluster owns
  **how** to acquire it. Duplicating judgement into Lidarr would put unverified
  recommendations in the monitoring path.
- A search key that is exact (`label + catalogue`) removes the UI scrolling loop that
  makes Soulseek painful for classical, without requiring any tracker membership.
- Adding a component that must be permanently babysat for one genre costs more than the
  genre is worth in automation.

## Decision

1. **Do not deploy or use Lidarr for classical music.** Not for monitoring, not for
   automatic search, not for import organisation. This is a permanent exclusion, not a
   configuration gap to be revisited when metadata improves.
2. **Acquire classical through a wantlist pipeline:**
   - the wantlist lives in the vault (`notes/guia-escucha *.md`), one row per work with
     performer + label + catalogue number;
   - the cluster reads that list and issues searches against **`slskd`'s REST API**,
     keyed on **catalogue number and performer**, filtered to FLAC;
   - candidates are queued, downloaded, and verified (`metaflac` for format, duration and
     bit depth) before being moved into the library;
   - **no automatic import without verification**: a mislabelled community upload is the
     normal failure mode, and the check is cheap.
3. **Lidarr remains in scope for non-classical music** (rock, pop, jazz, electronic),
   where artist → release group → release is the correct model and monitoring buys real
   value.
4. **Tagging uses a two-pass scheme**, not Lidarr's: technical tags from the files
   (`beets` or Picard), and a classical schema that separates composer / work / movement
   / performers / label+catalogue. The library's identity is the **catalogue number**,
   because it is the only field that does not collide across recordings of the same work.
5. **The cluster stores no verdicts.** It may cache a wantlist snapshot for idempotency,
   but the vault stays the single source of truth for what is worth acquiring.

## Considered Options

- **Lidarr with custom metadata profiles and naming for classical.** Rejected: the
  failure is in the data model (artist = composer), not in the naming template. Every
  workaround shifts the problem to a per-release manual fix.
- **Lidarr + `Lidarr.Plugin.Slskd` for everything.** Rejected for classical: the plugin
  bridges Lidarr to `slskd`, so it inherits the artist-centric matching that fails. It is
  acceptable for non-classical.
- **`slskdquestrr` alone.** Rejected as the whole answer: it scores by format, bitrate,
  relevance and queue length — useful, but it searches by album or track **name**, which
  is the wrong key for classical. Kept as an optional convenience layer over `slskd`.
- **Manual download in Nicotine+.** Rejected as the standing method: it works, and it is
  the current practice, but the scrolling loop is the bottleneck this ADR exists to
  remove.
- **Private trackers as the primary channel.** Rejected as a dependency: no classical-only
  private tracker is publicly documented, entry is interview/application based, and the
  catalogue-number search works on Soulseek without any membership.

## Consequences

**Easier**

- Classical acquisition becomes a batch operation over a typed list instead of a manual
  search session.
- The search key is exact, so false positives collapse; the remaining risk is a wrong
  upload, caught by `metaflac` verification.
- Judgement stays in one place (the vault), so a corrected wantlist immediately changes
  what the cluster fetches.

**Harder**

- One more small service/script to own: the wantlist→`slskd` bridge is cluster code that
  needs its own checks. It is smaller than a Lidarr instance, but it is not free.
- Soulseek availability is peer-dependent: a wanted edition may simply not be online, and
  the pipeline must report "not found" rather than substitute a different edition. The
  vault's rule applies to the cluster too — **a missing edition is written as missing, not
  replaced**.
- The library needs a classical-specific tagging schema from day one; retrofitting it
  later means re-tagging everything.
- Anyone expecting the arr stack to behave uniformly across media types will be surprised
  by the exception. This ADR is the record that the exception is deliberate.

## References

- Community and vendor-model discussion: r/Lidarr threads on multiple-artist and
  MusicBrainz categorisation (2023-02-21, 2026-04-18); "Lidarr Album Matching Failures and
  Metadata Profiles Explained", Big Iron (2026-08-27).
- `slskd` — self-hosted Soulseek daemon with REST API and Docker (github.com/slskd/slskd).
- `slskdquestrr` — request UI over `slskd`, prefers FLAC, scores by format/bitrate/
  relevance/queue (github.com/rj45connector/slskdquestrr).
- `Lidarr.Plugin.Slskd` — Lidarr↔`slskd` bridge (github.com/allquiet-hub/Lidarr.Plugin.Slskd).
- Vault-side doctrine: `~/pkm/docs/guia-harness-musica-agentes.md` and
  `~/pkm/notes/guia-escucha *.md` (wantlists with performer, label, catalogue number and
  tiered verdicts).

## Related ADRs

- **ADR-123 (Soulseek engine: `slskd` + `soularr`, import stays Lidarr's)** — **narrowed
  by this ADR for classical music only.** ADR-123's rule that import is Lidarr's job holds
  for non-classical. For classical, import leaves Lidarr's hands: the bridge fetches a
  named target and verifies it, and nothing is imported unverified. `soularr` is not
  rejected — it is simply the wrong tool for a wantlist keyed on catalogue numbers,
  because it searches by artist/album names.
- **Soulseek single identity** (proposed ADR, number TBD — the `127` number is taken by the indexed mise-task ADR; see PR body) — unaffected: this ADR adds a client lane, not a
  second identity.
- **ADR-114 (arr-stack media storage)** — the classical library lives under the same media
  storage rules; only the acquisition and import path differs.
- **ADR-150 (desktop music client)** — unaffected; playback is file-backed either way.

*Created 2026-11-26. Supersedes nothing. Narrows ADR-123 for the classical case.*
