# Radarr library procedure — TRaSH distilled, movies-first

Status: Active. Date: 2026-11-16. Lane: `feat/radarr-envelope`
(ODD `odd/tasks/radarr-deployment.md`, T1: S1, S3, S5).
Scope: how the Radarr library is configured and operated for the first five
movies. Shapes and orders, never a number we invented.
Companion: `docs/guides/trash-guides-principles.md` (theory), this repo's
`apps/media/radarr/profiles/` (the profile + Custom Formats as code),
`apps/media/radarr/base/README.md` (the envelope).

TRaSH sources read for this page (all at `TRaSH-Guides/Guides` commit
`fa08c05a7471111ab4451280d6a727d1ae83b8af`, retrieved 2026-11-16; the `…` below
is `https://raw.githubusercontent.com/TRaSH-Guides/Guides/fa08c05a7471111ab4451280d6a727d1ae83b8af/`):

| shorthand | source |
| --- | --- |
| `[SIZE]` | `…docs/Radarr/Radarr-Quality-Settings-File-Size.md` (page: <https://trash-guides.info/Radarr/Radarr-Quality-Settings-File-Size/>) |
| `[NAMING]` | `…docs/Radarr/Radarr-recommended-naming-scheme.md` (page: <https://trash-guides.info/Radarr/Radarr-recommended-naming-scheme/>) |
| `[PROFILE]` | `…docs/Radarr/radarr-setup-quality-profiles.md`, section *HD Bluray + WEB* (page: <https://trash-guides.info/Radarr/radarr-setup-quality-profiles/#hd-bluray-web>) |
| `[CF]` | `…docs/Radarr/Radarr-collection-of-custom-formats.md` (page: <https://trash-guides.info/Radarr/Radarr-collection-of-custom-formats/>) |
| `[NAMEDATA]` / `[SIZEDATA]` / `[PROFILEDATA]` | `…docs/json/radarr/naming/radarr-naming.json`, `…docs/json/radarr/quality-size/movie.json`, `…docs/json/radarr/quality-profiles/hd-bluray-web.json` |

Where this page says "the guide is silent", it is: nothing below was filled in
from memory, and the gaps are listed in §7 instead of being papered over.

---

## 1. The ordering rule: size → naming → profiles → Custom Formats

Source: `[PROFILE]` opens with "I suggest to follow the following Guides first"
(`upstream:includes/cf/radarr-suggest-attention.md`), and the guide's own page order in
`docs/Radarr/.pages` is `Quality-Settings-File-Size → recommended-naming-scheme →
setup-quality-profiles → import-custom-formats → update-custom-formats →
collection-of-custom-formats`. The order is not stylistic, and inverting it is
what produces the "stuck queue" reports:

1. **File size** (`[SIZE]`, `[SIZEDATA]`) — the numeric floor/ceiling per quality,
   in MB per minute of runtime. This is the first filter: it kills fake releases
   (a "1080p Bluray" that is 900 MB) before any scoring happens, because Radarr
   rejects on size before it compares Custom Format scores.
2. **Naming** (`[NAMING]`, `[NAMEDATA]`) — the on-disk contract. It is set before
   the profiles because a rename loop is indistinguishable from a download loop
   from the outside: a file that Radarr renames into a shape its own import
   parser cannot read gets imported again and again.
3. **Profiles** (`[PROFILE]`, `[PROFILEDATA]`) — which qualities are wanted, in
   which order, and the two thresholds. A profile is a ladder, not a filter.
4. **Custom Formats** (`[CF]`) — the tie-breakers *inside* a quality. TRaSH:
   "Never invert — size limits prevent fakes, naming prevents loops, profiles
   consume both" (`docs/guides/trash-guides-principles.md` §0).

`[PROFILE]` also states the invariant that survives all four steps: **"Generally
quality trumps all"**. Custom Formats refine a quality; they never override it
(`upstream:includes/merge-quality/radarr-current-logic.md`: Quality → Custom Format score →
Protocol → Indexer priority → Indexer flags → Seeds/Peers → Age → Size).

What is code and what is not, today:

| step | where it lives | applied by |
| --- | --- | --- |
| profile + Custom Formats | `apps/media/radarr/profiles/` (spec + vendored CFs) | `mise run radarr:profiles` — the only automated step |
| file sizes | TRaSH `[SIZE]` table, Radarr `Settings → Quality` | **manual**, not encoded here (see §7, gap 1) |
| naming | TRaSH `[NAMING]`, Radarr `Settings → Media Management` | **manual**, not encoded here (see §7, gap 1) |

---

## 2. The score algebra, and the two silent zeros

Sources: `[PROFILE]` *Basics* + *FAQ & INFO*, `upstream:includes/shared/custom-format-basic-scoring-information.md`,
`upstream:includes/merge-quality/radarr-current-logic.md`.

A release's Custom Format score is the **sum of every matching Custom Format's
score** (TRaSH's own worked example: A=10, B=20, C=30; a release matching B and C
scores 50). The profile then applies two thresholds:

| knob | TRaSH value for HD Bluray + WEB | what it does |
| --- | --- | --- |
| Minimum Custom Format Score | `0` | a release below this is **rejected**, not merely deprioritised |
| Upgrade Until Custom Format Score | `10000` | upgrades keep happening until this is reached; TRaSH calls it the "maximum possible" sentinel |

The four rules that follow, all quoted from `[PROFILE]`:

- **`0` is informational, not neutral.** "A score of 0 results in the custom
  format being informational only." Thirteen streaming-service Custom Formats are
  shipped at `0` in this profile on purpose (they exist for naming); they decide
  nothing.
- **Negatives are the blocklist half.** "Custom formats that match with
  undesirable attributes should be given a negative score … low enough that even
  if all of the other formats with positive scores were added, the score would
  still fall below the minimum." That is why `BR-DISK`, `LQ`, `x265 (HD)`, `AV1`,
  `3D`, `Extras` and friends are `-10000` and not `-10`: `(-10)+(+10)=0` and the
  release still clears a minimum of `0`.
- **A score below the minimum downloads nothing — silently.** This is the trap
  worth memorising. Two shapes of it:
  - if you raise *Minimum Custom Format Score* above what a Custom Format is
    worth, every release that matches only that Custom Format becomes
    undownloadable, and Radarr's UI shows a rejected release, not an error;
  - if you score the Custom Format you *want* at `0`, it never influences
    anything and the profile happily grabs a lower-quality release that scores
    the same. Neither case raises a health warning. The symptom is a movie
    sitting in "Wanted" with indexers returning results.
- **Quality still wins.** A `-10000` on a WEBDL-2160p release does not make a
  WEBDL-1080p release beat it if 2160p is higher in the profile's ladder; it only
  decides between releases of the *same* quality. That is why the quality order
  in the spec matters as much as the scores.

Applied state, for this profile: 36 Custom Formats, scores from `1800` down to
`-10000`, minimum `0`, upgrade-until `10000`. The name→score table with the TRaSH
row each one came from is `apps/media/radarr/profiles/PROVENANCE.md`.

---

## 3. The qualities, and why the order is the preference

Sources: `[PROFILEDATA]` (machine-readable), `[PROFILE]` main-settings image,
`upstream:includes/starr/move-quality-to-top.md`.

`[PROFILE]` publishes the profile's ladder as a screenshot, which is why the
repo takes the order from `[PROFILEDATA]` — the same commit's data file that
renders that screenshot. Enabled: **Bluray-1080p, WEB 1080p (a group of
WEBRip-1080p + WEBDL-1080p), Bluray-720p**, cutoff **Bluray-1080p**, upgrades
allowed, language `Original`. All 26 qualities are listed in the spec, enabled and
disabled, because order is preference:

> "The order listed in the profile matters even if a quality is not checked …
> Qualities higher in the list are more preferred even if not checked. Qualities
> within the same group are equal. Only checked qualities are wanted."
> — `upstream:includes/starr/move-quality-to-top.md`

Two consequences that bite in practice:

- **`BR-DISK` must stay unchecked.** `[PROFILE]` warns twice ("Make sure you don't
  check the BR-DISK"). An unchecked `BR-DISK` still outranks nothing, but a
  checked one drops ISOs and Blu-ray folder structures into the library, and the
  BR-DISK Custom Format at `-10000` is the second layer of defence, not the first.
- **WEB 720p is deliberately off.** `[PROFILE]`: "you will hardly find any
  releases that aren't done as 1080p WEB-DL."

---

## 4. Naming, as the contract the Jellyfin layout reads

Sources: `[NAMING]`, `[NAMEDATA]`, `upstream:includes/radarr/imdb-vs-tmdb.md`, and the
repo's own downstream boundary (`odd/tasks/radarr-deployment.md` S5, S8).

Two facts decide the scheme:

1. **The ID token belongs in the file name, not only the folder.** `[NAMING]`
   warns that folder names are written when the movie is *added*, so the
   IMDb/TMDb id can be missing or wrong at that moment — "if you add the ID to the
   filename instead, the IMDb/TMDb ID will be pulled fresh for any download or
   upgrade." A Jellyfin library that resolves movies by id then does not care
   where the file came from.
2. **Jellyfin has its own token spelling.** `[NAMEDATA]` ships a Jellyfin variant
   distinct from the Emby/Plex ones, and the bracket/prefix characters are not
   interchangeable (`[imdbid-…]` vs `[imdb-…]`, folder vs file).

The Jellyfin values as published (`[NAMEDATA]`, `jellyfin-imdb`):

```text
Movie Folder Format:
  {Movie CleanTitle} ({Release Year}) [imdbid-{ImdbId}]

Standard Movie Format:
  {Movie CleanTitle} {(Release Year)} [imdbid-{ImdbId}] - {{Edition Tags}}
  {[MediaInfo 3D]}{[Custom Formats]}{[Quality Full]}
  {[Mediainfo AudioCodec}{ Mediainfo AudioChannels]}
  {[MediaInfo VideoDynamicRangeType]}{[Mediainfo VideoCodec]}{-Release Group}
```

Why this protects the downstream layout (S5, S8):

- `{Movie CleanTitle} ({Release Year})` is the anchor Jellyfin matches on; the
  `[imdbid-…]` token makes the match exact instead of fuzzy, so a rename never
  makes Jellyfin rediscover a movie as a *new* item (new watch state, new
  artwork).
- `{{Edition Tags}}` (double braces → the token renders as `{edition-…}`
  parentheses in TRaSH's examples) keeps editions distinguishable; Jellyfin
  treats a differently-editioned copy as a separate version rather than
  overwriting.
- The `{[Custom Formats]}` block is what makes the result *self-describing*: the
  release group and the matched Custom Format names end up in the file name, so a
  "why did Radarr pick this one?" question is answerable from `ls`, without an
  API.
- `-Release Group` is the trace back to the tracker release. It is also what the
  failure loop in §6 needs.

The repo rule that outranks all of it: **nothing writes metadata inside
`/data/media`** (`odd/tasks/radarr-deployment.md` L4). Naming moves files; it must
never rewrite them to embed tags, because rewriting creates a new inode and
orphans the seeded torrent. Radarr is the only renamer of the movies lane.

---

## 5. File size, the first filter (manual step, values from TRaSH)

Source: `[SIZE]` + `[SIZEDATA]`. Units are MB per minute of runtime; `[SIZE]`
shows `preferred` set as high as possible (the page's own note: enable *Show
Advanced*, then push *Preferred* to the max so Radarr treats max as the target).

The three qualities this profile enables, as published in `[SIZEDATA]`
(`upstream:docs/json/radarr/quality-size/movie.json`):

| quality | min (MB/min) | preferred | max |
| --- | --: | --: | --: |
| Bluray-1080p | 50.8 | 1999 | 2000 |
| WEBDL-1080p | 12.5 | 1999 | 2000 |
| WEBRip-1080p | 12.5 | 1999 | 2000 |
| Bluray-720p | 25.7 | 1999 | 2000 |

Read the whole table on the page (14 movie qualities); these four rows are here
only because they belong to the qualities this profile wants. `[SIZE]`'s own FAQ
explains why sizes start at 720p, why the movie table is stricter than the anime
table, and that an ISO appearing under a "Bluray = max" setting means `BR-DISK` is
checked or its Custom Format is missing.

---

## 6. The failure loop: blocklist, never delete

Sources: `[PROFILE]` *Proper and Repacks* + `upstream:includes/merge-quality/radarr-current-logic.md`,
the queue endpoints documented in `docs/guides/trash-guides-principles.md` §6, and
the library invariants in `odd/tasks/radarr-deployment.md` L4.

The failure modes, in the order they happen, and what each one is answered with:

| symptom | cause | action |
| --- | --- | --- |
| release grabbed, then re-grabbed as a "upgrade" of itself | the release title and the file contents disagree (a `DTS-ES` title over `DTS` audio) | this is *why* the naming scheme and the `x265 (HD)` / `LQ` Custom Formats exist; if it still happens, blocklist the release so it can never be chosen again |
| a PROPER/REPACK is ignored | Radarr's legacy *Proper & Repacks* preference ranks it outside custom scoring | `[PROFILE]` says set `Media Management → File Management → Proper & Repacks` to **Do Not Prefer** and let the `Repack/Proper` Custom Format (score `5`) decide — which is what this profile does |
| a bad release is already in the queue | wrong group, wrong language track, corrupt file | remove it **with the blocklist flag**: the queue's remove endpoint (`DELETE /api/v3/queue/{id}?removeFromClient=true&blocklist=true`) takes the release out of qBittorrent *and* records the blocklist entry, so the next search ignores it |
| a bad file is already in the library | imported before the Custom Formats were right | the library copy stays; a *released* blocklist entry means Radarr will not re-grab that release, and the upgrade path will replace the file when something better scores higher |

The rule behind the table: **blocklist, never delete.** Deleting the movie or its
file removes Radarr's record of what it learned (the release is bad), so the same
release returns on the next RSS sync; and deleting a file that is still seeding
breaks the shared inode the torrent is verifying against — the seed dies and the
torrent is burnt, the exact failure the hardlink layout exists to prevent. Remove
from the queue with the blocklist flag; let the upgrade path replace library
files; never `rm` under `/data/media` to "fix" a grab.

Idle-until-VPN (S7): lookups are live via the gost proxy, but nothing downloads
until the VPN month opens. The acceptance for this slice is a healthy envelope,
an applied profile, live lookups, and **zero grabs** — a queue that is empty
because nothing was asked for, not because nothing works. Indexer-synced search
(T2b) stays deferred: Prowlarr has no proxy lane, so the wanted list cannot be
proven yet.

---

## 7. Movies-first: the 5-film ROI list

Source for the shape: `odd/tasks/radarr-deployment.md` S1 (movies-first; the
5-film ROI proves Prowlarr → Radarr → qBittorrent → import → Jellyfin), S7
(zero downloads pre-VPN). **The titles are the operator's pick in §7.1 below —
the table above stays as the reusable rule**, because a title chosen by an agent
proves nothing about the chain.

Each slot exists to break one link if the link is broken. Run them in order; the
first failure names the layer.

| # | what the film must be | which link it proves | what a failure looks like |
| --- | --- | --- | --- |
| 1 | a recent film available as a **1080p WEB-DL** from a Tier-01 group | Prowlarr search → Radarr scoring → qBit grab → hardlink import → Jellyfin match. The full chain, on the easiest possible release | Prowlarr: no results (indexer/egress). Radarr: results but no grab (score below minimum). qBit: grab but stalled (client/category). Import: file in `/data/torrents/complete` but not in `/data/media` (path or permission). Jellyfin: item shows as unknown (naming) |
| 2 | an older film whose best available release is **Bluray-1080p** | the *upgrade* path: a WEB-DL imports first, then Bluray replaces it, and the **cutoff** stops there. Also proves the seed survives the upgrade (two hardlinks, one inode) | never upgrades (cutoff already reached, or `upgradeAllowed` off); upgrades forever (cutoff not the top wanted quality); seed dies after upgrade (Radarr copied instead of hardlinked) |
| 3 | a film whose only 1080p candidates are **BR-DISK/ISO, x265-HD, or an LQ group** | the negative half of the algebra (`-10000`) and the "don't check BR-DISK" rule | Radarr grabs the ISO or the x265 rip anyway → the Unwanted Custom Formats are missing from the profile, or the minimum score is too low to reject them. Symptom is silent: a rejected release looks identical to "no release" in the movie's Wanted row |
| 4 | a film released in **two editions** (e.g. theatrical + director's cut) | the naming contract: `{{Edition Tags}}` + `[imdbid-…]` in the file name, and Jellyfin's ability to keep the two versions distinct instead of merging or duplicating them | the second edition overwrites/duplicates the first in Jellyfin, or shows as a separate movie with empty metadata → naming tokens wrong for Jellyfin's parser |
| 5 | a film that **already has a PROPER/REPACK** in circulation | the Repack custom scoring: with *Proper & Repacks* set to *Do Not Prefer*, the `Repack/Proper` Custom Format is the only thing that can prefer the repack | the repack is ignored (setting still on *Prefer*, so the CF is moot) or the repack is grabbed over a Tier-01 original (CF scores not loaded into the profile) |

Why five and not fifty: each slot is a *link*, not a title. Slot 1 proves the
chain works at all; 2 and 5 prove the upgrade logic does not loop forever or
ignore corrections; 3 proves the blocklist half of the score algebra actually
blocks; 4 proves the downstream (Jellyfin) contract survives a rename. A sixth
film would test the same five links again.

Verification per film, in this order (all read-only, no grab needed for the first
three):

1. `GET /api/v3/qualityprofile` — the profile exists with 36 `formatItems` and the
   expected scores (`mise run radarr:profiles --dry-run` reproduces the intended
   payload offline).
2. `GET /api/v3/rootfolder` — `/data/media/movies` present.
3. `GET /api/v3/downloadclient` — qBittorrent pointed at category
   `radarr-movies`.
4. `POST /api/v3/command {"name":"MoviesSearch"}` for that one movie, then
   `GET /api/v3/queue` — one grab, one release name, and (after import) an
   identical inode in `/data/torrents/complete` and `/data/media/movies`.

## 7.1 The operator's five (decided 2026-11-15)

The titles are the operator's, and they map onto the five slots above as
follows. The `TMDB id` column is what must be recorded when each film is added:
searching by title is how the wrong entry gets added, and this list has three
films where that is a live risk.

| # | film | slot it fills | the trap it carries |
| --- | --- | --- | --- |
| 1 | **Kill Bill** (2003) | 1 — the full chain on an easy WEB-DL | There is **no single "Kill Bill"**: Vol. 1 and Vol. 2 are separate entries, and *The Whole Bloody Affair* is a third. Pick one deliberately and record why; if the search returns three results, that is the film doing its job. |
| 2 | **The Killing** (1956, Kubrick) | 2 — older film whose best fit is **Bluray-1080p**, so the upgrade and the **cutoff** get exercised | B&W 1h25 with a Criterion Blu-ray: small file, few candidates. If nothing better than WEB-DL appears, the upgrade half of the slot goes untested and that must be recorded, not assumed. |
| 3 | **Alice in Wonderland** (1951, Disney — not Pixar, which did not exist until 1995) | 3 — the **negative** half: animation attracts x265 encodes, LQ groups and full-disc ISOs | Remake flood: 1915, 1933, 1951, 2010 all share the title. Year alone is weak here — TMDB id or nothing. If a 1080p Bluray-rip from a good group is abundant, the `-10000` blocklist never fires and the slot proves nothing. |
| 4 | **The Shining** (1980, Kubrick) | 4 — **two editions**: the 146-minute US cut and the 119-minute European cut | Both cuts circulate as 1080p Bluray. This is the film that proves `{{Edition Tags}}` and that Jellyfin keeps two versions apart; a rename that collapses them is the failure this slot exists to catch. |
| 4b | **Napoléon** (1927, Abel Gance) | 4 in its hardest form — **more than two editions**: the Coppola restoration (~4h), the Brownlow restoration (~5.5h), the BFI reconstruction, plus the triptych finale | Also the heaviest and rarest thing on the list: silent, hours long, restorations with their own rights, and thin seeding. Run it **last**, not first — it is the case most likely to look like a chain failure when it is an availability fact. |

### The honest gap

**None of the five is a REPACK case (slot 5).** A `Repack/Proper` cannot be
chosen in advance: it depends on what the indexers currently circulate, and
manufacturing the condition would prove nothing. So slot 5 is **opportunistic**:
when a REPACK appears for any of these five during the ROI window, that is the
run, and `Repack/Proper` scoring gets its proof then. Recorded here so nobody
later reads "five films, five slots" as full coverage.

Second gap, smaller: **no non-English title**. The profile pins
`language: Original`, and subtitle handling downstream (Jellyfin) is therefore
untested by this list. Add one when the chain is green; do not let a first
contact with the chain be a film whose only copies are dubbed.

### Order to run them

`Kill Bill` → `The Killing` → `Alice` → `The Shining` → `Napoléon`. Each one
fails in a different layer, so the first failure names the layer; running the
heaviest last means a chain problem never hides behind a rare-seed problem.

---

## 8. Where the guide was silent or ambiguous (recorded, not filled)

1. **Naming and file sizes are not encoded as code in this slice.** The ODD scope
   for T1 is the profile + Custom Formats (S9 chose "vendored JSON + apply
   script" for the *profile*). Sizes and naming remain manual settings documented
   above; making them code needs the same treatment and its own spec file, which
   is a follow-up, not something to improvise here.
2. **The profile's ladder is published as a screenshot.** The order and the
   thresholds are taken from `[PROFILEDATA]` at the same commit (which renders
   that screenshot), never read off the image.
3. **`[PROFILEDATA]` lists only 9 Custom Formats** (6 tiers + 3 repacks) in
   `formatItems`, while `[PROFILE]` calls 36 "required" (it also includes the
   *Unwanted* and *Streaming Services* groups). The spec follows the **page** for
   the set, and the JSON for the ladder; the 9 are a subset of the 36.
4. **Two optional groups are named but not applied**: *Miscellaneous (Optional)*
   (6 Custom Formats) and *Movie Versions* (8). `[PROFILE]` marks them optional
   and writes "use this only if you want to avoid X", so applying them would be a
   preference decision, not a distillation. They are listed with their `trash_id`
   and default score under `not_vendored:` in the spec, so enabling one later is
   one line plus one fetch.
5. **`Audio Formats` are explicitly not used** by this profile ("HD Bluray Encodes
   do not often come with HD audio"), and `HDR Formats` belong to the UHD
   profiles: neither has a score for this profile, so neither is vendored.
6. **`PLAY` carries a score only in the SQP-4 profile** (`trash_scores` has
   `sqp-4-ma-hybrid: 1040` and no `default`); for HD Bluray + WEB its table row is
   literally `0`, and that is what the spec encodes.
7. **The five film titles are chosen in §7.1** (operator decision 2026-11-15). The criteria in §7 stay as the reusable rule; picking titles for future runs is still the operator's decision and depends on what the indexers actually carry on the VPN day.
8. **The apply script reads quality ids, groups and the
   language object from `GET /api/v3/qualityprofile/schema` instead of hardcoding
   them, so an API rename surfaces as a named error rather than as a wrong id.
   Live shape proven in T2a (2026-11-15) against the real API: 36 Custom Formats,
   profile HD Bluray + WEB, root folder present.
