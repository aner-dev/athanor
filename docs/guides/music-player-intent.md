# Music player intent — playback on the phone, enrichment on the PC

**Decision (2026-11-13; client evidence refreshed 2026-11-22):** the phone is a **playback endpoint, always**. One
client, search → play, done. Everything complex — metadata, analysis,
ReplayGain, playlists, curation — happens in the gentle-shell harness and
`~/pkm` sessions **on the PC**, never on the phone. Recorded from the owner:
*"simplemente voy a poner 'psalmen davis 1' → play. todo lo complejo en
metadata y demás se hace en el gentle-shell harness y ~/pkm sessions en mi PC,
no celular"* (S5, `odd/tasks/audiobook-engine.md`).

## The intent in one line

Type an album or track name, hit play, listen. The client is transport.
Metadata is already correct before the phone ever sees the file.

## Two planes, one writer each

| Plane | Machine | Does | Never does |
|---|---|---|---|
| **Playback** | phone (Android only, [mobile-hardware-reference.md](mobile-hardware-reference.md)) | search, queue, gapless playback, offline cache, volume | edit tags, analyse audio, write ReplayGain, curate library, build smart playlists |
| **Enrichment** | PC (gentle-shell harness + `~/pkm`) | acquire → import → tag → gain → serve; snapshots and reports | listen (no playback role) |

The enrichment lane, unchanged and cited from the arr-stack standards:
`qBit (VPN) → complete → Lidarr import → Picard/Beets (no VPN) → rsgain →
Navidrome RO scan`
([arr-stack-standards.md](arr-stack-standards.md) L3b; same order in
`~/pkm`-side notes `docs/research/melomania-base.md:29` and the house skill
`.agents/skills/arr-music/SKILL.md`).

Three invariants that make the split work:

1. **`rsgain` is the single tag writer** for ReplayGain — "el ÚNICO paso que
   escribe tags → solo en lane del writer (Beets/Picard), nunca en paralelo"
   (`.agents/skills/flac-verification/SKILL.md` §5). A phone client that
   writes gain tags creates a second writer and nondeterministic tags.
2. **Navidrome is read-only over tags, and groups by tags, not paths**
   (`arr-stack-standards.md` L3b). Anything the client would need to "fix" is
   a tagging defect to fix on the PC.
3. **FLAC is the master; the phone gets a transcode** (ADR-116). No
   on-device conversion exists or is wanted.

Corollary: **the client is a UX choice, not an architecture choice.** Any
client that searches, plays, and caches is equivalent for this intent —
which is why the shortlist below is ranked by weight and friction, not by
feature count.

## Client shortlist (measured 2026-11-13)

| Client | State | Fit for this intent |
|---|---|---|
| **subtracks** (primary) | 804 stars, Kotlin + Compose, v3.1.0 (2026-10-24), current on F-Droid, Android 7+, 8.5 MiB, gapless, downloads/offline, fast whole-library search, editable queue | Closest match: light, F-Droid-current, gapless, search-first. Android Auto undocumented — treat as unknown, not as a feature |
| **Tempo** (secondary) | Upstream v3.9.0 is stale (last push 2025-01-31); active fork **Tempus** v4.32.0 (2026-11-11) keeps the same API surface and adds real-position `savePlayQueue`/`getPlayQueue`. The GitHub build is first-class and carries Android Auto + Chromecast | The fallback when true server-side queue sync or Android Auto is required — install Tempus from GitHub/F-Droid, not the stale Tempo |
| **Ultrasonic** (third) | 330 stars, GitHub repo archived, alive on GitLab, F-Droid 4.9.0 updated 2026-03-11, Bluetooth/Android Auto resume | Viable standby, no advantage over the two above |
| Audinaut | 134 stars, Java, archived, last push 2022 / release 2020 | Rejected — stale |
| DSub | legacy | Rejected — superseded lineage |
| **Symfonium** | one-time paid, no subscription | Rejected on intent (below) |

### Contradiction resolved (2026-11-22)

`odd/tasks/navidrome.md:52-53` recommends "Tempus (Android) + Supersonic
(desktop)" and bans `subtracks` with *"subtracks does not resume — do not
recommend it"*. Both halves need correction, with primary-source evidence:

- `subtracks` really does **not** call Navidrome's `savePlayQueue` /
  `getPlayQueue` (repo-wide source search, `SubsonicSource.kt`), so the pkm
  harness was right about the missing **server-side** queue sync.
- It **does** resume locally: `PlaybackController.kt` restores
  `playback_cursor` with `startPositionMs`, and `QueueDao.kt` persists it every
  15 s. The blanket "does not resume" claim is therefore refuted for the
  on-device case.
- "Tempus" was initially a typo for Tempo, but Tempus now exists as a real,
  active fork of Tempo v3.9.0 (v4.32.0, 2026-11-11) and does implement both
  API directions.

Decision unchanged: **subtracks stays primary**, with no cross-device resume
promise. The ban in `odd/tasks/navidrome.md` is stale and must not be repeated.
Desktop verdict lives in `apps/media/navidrome/base/README.md`: Feishin primary
for visual adaptability, Supersonic fallback, Web UI for admin only.

## Symfonium: rejected on intent, not on price

The price is not the argument (one-time purchase, no subscription). The
argument is that almost every differentiating feature has no role in a
playback-only phone:

| Symfonium feature | Verdict for this intent |
|---|---|
| auto / manual / playback cache | partially useful — offline already exists for free in the alternatives |
| casting (Chromecast / UPnP / DLNA / Sonos) | not wanted: tailnet + Bluetooth/headset is the listening path |
| WearOS / AndroidTV | no such devices in the client plane ([mobile-hardware-reference.md](mobile-hardware-reference.md)) |
| multi-provider (several servers) | contradicts the single-Navidrome design |
| smart playlists / smart queues | PC/harness work, explicitly not phone work |
| `Group track by work` | capped by Navidrome anyway — Work/Movement import is still open upstream (`navidrome#279`); partial workaround is the `Tags.work` ini alias |
| rich metadata UI | renders what Navidrome already serves; the enrichment is already vendored in `.md` + harness for free |

Paying would buy a better *renderer* of metadata the PC plane already
produced, plus a casting surface that is deliberately out of scope. That is
the whole rejection.

## Acceptance for a playback client

1. Search → play from the library search field, no browsing tree required.
2. Gapless for continuous/classical albums, or the limitation is written
   down.
3. Queue and position survive an app restart locally; server-side queue sync
   is explicitly out of scope for `subtracks` (see the resolved contradiction
   above).
4. Offline downloads playable in airplane mode; cache is not a hidden stream.
5. No tag-write path active in the client (disabled in settings, and stated).
6. Trust path for the server hostname named and proven (private CA vs
   tailnet name), per [mobile-hardware-reference.md](mobile-hardware-reference.md).
7. Foreground playback survives Doze; background sync is never assumed.

## Open items

- **Android Auto:** undecided. If it materialises, Tempo's GitHub build is
  the AA-capable candidate; subtracks' AA support is undocumented.
- **subtracks resume claim:** resolved in source (local cursor persisted
  every 15 s, restored on start). A 5-minute on-device check is still the final
  behavioral proof, but the claim is no longer 'unverified'.
- **Navidrome Work/Movement import:** open upstream (`navidrome#279`); until
  it lands, classical grouping is partial via the `Tags.work` alias.
- **Client choice stays reversible:** because the client is UX, switching it
  is not an architectural decision and needs no ADR.
