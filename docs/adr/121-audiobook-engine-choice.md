# ADR-121: Audiobook engine choice: Audiobookshelf, audioserve rejected

- **Status:** Proposed
- **Date:** 2026-11-13
- **Deciders:** Aner
- **Technical Domain:** arr-stack media

## Context

"mis audiobooks son biblioteca de ermitaño" — the audiobook library is
irreplaceable (S1, `odd/tasks/audiobook-engine.md`): it is not a
re-downloadable arr-stack media class (ADR-047), so it lives on
`longhorn-media-retain` and its backup lane is Longhorn snapshot + the
RustFS/snapshot path, never "re-acquire it later".

That decision does not answer the engine question. The engine must: index a
library of several hundred titles, hold a metadata DB, serve playback to an
**Android-only** client over the tailnet
([mobile-hardware-reference.md](../guides/mobile-hardware-reference.md)),
survive a single-node cluster, and keep the *library* writable while the
player stays a transport (same split as music,
[music-player-intent.md](../guides/music-player-intent.md)).

Two facts shape the field (measured 2026-11-13, sources in
`docs/research/audiobook-engine-curation.md` §1 and §5):

1. **Audiobookshelf is the only engine with a living client and a metadata
   DB.** ~15k stars, Node + SQLite (`absdatabase.sqlite`), idle 113–130 MB
   and low CPU except during transcode. It is also the only ecosystem with a
   *live* acquisition pattern (Prowlarr + qBit + `AudioBookRequest` → ABS):
   Readarr is archived and BookSonic is dead (LSIO deprecation 2024-12-24).
2. **The Rust field is a field of one, and it is a different product.**
   `audioserve` (865 stars) is folder-tree, no DB, no scraping, no podcasts,
   no ebooks, no users. The rest are not production-ready: `audiobookroom`
   13 stars stale, `own-audio/server` 0 pre-alpha, `OperaLibre` 1,
   `vorleser` 25 last active 2017.

## Decision

**1. Audiobookshelf is the audiobook engine.** One Node process, SQLite
only — no PostgreSQL (upstream's thumbnail/scan pressure issues were not
"solved" by a Postgres switch; PR #5098 is unmerged and the DB question stays
open upstream).

**2. Its failure modes are budgeted, not denied.** The documented pathology
is *scanning*, not steady state: ffprobe fan-out blowing memory (9 GB OOM
#2793; 4–8 GB with 150 ebooks #2750; heap growth with 75 k titles #3770),
partially mitigated upstream (#1484, `max-old-space-size` guidance for
Raspberry Pi #1938) plus a library-specific memory leak (#5155, fixed in
v2.33.1). The deploy slice therefore hard-codes: memory cap 1–2 Gi with
`max-old-space-size` set inside the cap, `/config` retained, `/metadata/streams`
on `emptyDir` (never on the retained claim), and scans batched off-peak —
outside the VPN window, since scanning is CPU/IO, not acquisition.

**3. Storage and namespace follow the existing decisions, not a new one.**
Library path `/data/media/audiobooks` on the single shared claim
(`longhorn-media-retain`, RWO xfs, ADR-114) mounted **read-write** for ABS —
it writes progress and metadata, unlike Navidrome, which stays read-only. The
workload lands in `media/` (`apps/media/audiobookshelf/base/`), inheriting
`privileged` + `warn: restricted` (ADR-117) and the identity/quota floor
(ADR-120).

**4. A dedicated `restricted` namespace is legitimate but not taken.** It
becomes correct only if the library is curated by hand with no qBit/arr
feeder in front of it. Taking it today would split a single filesystem and
amend ADR-114 for a topology preference, not for a measured need — the
feeder exists (Prowlarr + qBit + AudioBookRequest).

**5. audioserve is rejected**, on its own stated design rather than on
language: folder-tree store with no metadata DB (its README calls tags a
"mess"), search over folders only, no Audible/GoogleBooks/OpenLibrary
scraping, no podcasts, no ebooks, no users (a shared secret, positions kept
per device group, backup via `--positions-backup-file`), a rigid folder
contract (`Author Last, First/Book/001 - Ch.opus`, chapters as m4b/virtual,
or a sidecar `book.mp3.chapters`, or `--chapters-from-duration`; cover = first
jpg/png, description = first html/txt/md; `$$` and `|` forbidden; UTF-8 only),
and a cache keyed on the **absolute path hash**, so moving a book orphans both
its cache and its positions. Its clients are a PWA (the real one) plus an
Android app last touched 2024-02-10. The toil is 2–5 minutes per book, done by
hand, plus a bulk pass — against Audiobookshelf's Quick Match (Audnexus,
GoogleBooks, OpenLibrary, iTunes, FantLab, AudiobookCovers, custom providers).
For a few hundred hermit titles, the manual pass *is* the product.

**6. No custom engine in v1.** Writing one re-implements a solved problem
with none of the ecosystem (clients, scrapers, provider set). Revisit only if
Audiobookshelf stops being maintained while the library keeps growing.

## Consequences

- **Playback path is ABS's own API, not Subsonic.** Upstream rejected Subsonic
  support explicitly (#399, NOT_PLANNED — ABS ships its own API). Consequence
  to be explicit about: the music-side Subsonic client shortlist
  ([music-player-intent.md](../guides/music-player-intent.md)) does **not** play the
  audiobook library; audiobooks are heard through the ABS web app / its
  Android app / a third-party ABS-API client. Two clients, one intent
  (playback only) — accepted rather than solved.
- The library dir is the one media path the engine writes to, so backup and
  retention are inherited from ADR-114 (Longhorn snapshot + RecurringJob
  group); `/config` is `keep` on `longhorn-strict-local` and must be retained
  or the DB (progress, users, sessions) is lost while the audio survives.
- Scan cost is a scheduled operation with a memory ceiling: a first scan of a
  large library can still OOM a 2 Gi cap. Documented mitigation is batching +
  `max-old-space-size`, and the failure mode is a restarted pod, not a lost
  library.
- No PostgreSQL means backup is the SQLite file plus the library snapshot —
  consistent with the rest of the arr family, and the reason headscale and
  Navidrome also stay SQLite.
- Deploy is not authorised by this ADR: the vehicle (ADR-113) and the values
  are the deploy slice's to decide once a library exists.

## Considered Options

| Option | Verdict |
|---|---|
| Audiobookshelf | **adopted** — only engine with DB + live client + provider set; failure mode is scans, which are budgetable |
| audioserve | rejected — no metadata DB, no scraping, no podcasts/ebooks/users, rigid naming contract, absolute-path cache key, stale Android client, 2–5 min/book manual toil |
| Custom engine (`src/` lane) | rejected for v1 — re-implements the ecosystem without its clients or scrapers; trigger to revisit recorded |
| Dedicated `restricted` namespace | rejected now — only correct for a hand-curated library with no feeder; taking it amends ADR-114 |
| Rust replacements (`audiobookroom`, `own-audio/server`, `OperaLibre`, `vorleser`) | rejected — 0–25 stars, stale or pre-alpha; nothing production-ready |

## Related ADRs

- ADR-114 (arr-stack Media Storage Strategy) — the single shared `/data`
  claim the library path lives on; the namespace/path decision depends on it.
- ADR-117 (Capability-Class Privileged for the Media Namespace) — the
  admission level `media` carries, inherited by this workload.
- ADR-120 (Cluster Workload RBAC and Resource Floor) — the SA/automount/quota
  floor the deploy slice must satisfy.
- ADR-116 (NUNCA WAV — FLAC as master) — masters are FLAC; mobile delivery is
  a transcode, never a second library.
- ADR-047 (S3 Bucket Taxonomy) — the contrast class: audiobooks are **not**
  re-downloadable, so they stay in the retain lane, not the bucket taxonomy.
- ADR-113 (Chart Vehicle Default) — the vehicle for the deploy slice, decided
  there, not here.

## References

- Audiobookshelf: upstream project `advplyr/audiobookshelf`; scan-memory
  reports `#2793`, `#2750`, `#3770`, mitigations `#1484`/`#1938`, leak
  `#5155` (v2.33.1), transcode concurrency `#280`/`#1483`, Postgres status
  `#2046`/PR `#5098`, Subsonic `#399` (NOT_PLANNED).
- audioserve: `izderadicka/audioserve` (+ `audioserve-android`) — folder
  contract, chapters, cache-key and positions behaviour taken from its README
  and CLI flags.
- Client side: `LeoKlaus/plappa` (third-party ABS API client); ABS app `#621`
  for its own Android client.
- Full measurement table, star counts and dates:
  `docs/research/audiobook-engine-curation.md` §1 and §5.
