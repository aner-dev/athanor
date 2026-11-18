# Lidarr library procedure (L3b — quality, acquisition, import)

Status: ACTIVE — written before the VPN month, executed afterwards.
Owner: `odd/tasks/lidarr-deployment.md` (specs S2, S4, S5, S6, S11, S12).
Siblings: `arr-stack-standards.md` (layer map L0–L4), `trash-guides-principles.md`
(§8: TRaSH has ZERO Lidarr guides → Davo's Community Guide + `wiki.servarr.com`),
`docs/research/lidarr-pipeline.md` (the research this procedure distils).

Why this file exists: TRaSH cannot be applied to Lidarr by copying, and the
Servarr wiki documents *settings*, not *our decisions*. Everything below is a
decision with its mechanism, so the next operator does not re-derive it.

## 0. What Lidarr is (one paragraph)

A library manager, not a search engine. It watches artist → discography →
albums, grabs releases **directly to qBittorrent**, watches the queue, imports
what completes, and renames. Prowlarr owns the indexer list and pushes it in
(`Add and Remove Only`); it never proxies the download. The operative pitfall:
Lidarr tracks files by **absolute path** (no content hash), so it is the only
process that may move or rename anything under the root folder — a manual `mv`
orphans `lidarr.db` permanently.

## 1. Gates — none of these are optional, and three are not manifests

| Gate | How it is proven | Owner |
|---|---|---|
| VPN month (no P2P without the tunnel) | qBit idle, kill-switch blocking; nothing downloads before it | human |
| qBit category `lidarr-music`, save path `/data/torrents/complete` | `GET /api/v2/torrents/categories` lists it — **before** the download client is added (S11) | human, click-ops |
| Prowlarr → Lidarr application, sync `Add and Remove Only`, music categories enabled in the indexer test | Prowlarr `Applications` shows Lidarr with a green test | human |
| Contract record `k8s/media/lidarr` (`api_key`) | ExternalSecret `lidarr-secrets` synced; `curl -H "X-Api-Key: $KEY" .../api/v1/system/status` → 200 | agent, under ceremony |

## 2. Metadata profile — decide before monitoring an artist

MusicBrainz distinguishes the **release group** ("the album") from the
**release** ("a specific edition"): the 2005 studio album is a release group;
its CD, vinyl and remaster are releases inside it. Lidarr's `Album` **is the
release group**, and it tracks one of the releases as the *active release*.

- Release **status**: Lidarr imports only the statuses you tick — `Official`,
  `Promotion`, `Bootleg`, `Pseudo-Release`. It **skips `unknown` entirely**,
  even when the release is complete. If an album will not appear, check its
  status on MusicBrainz before suspecting Lidarr.
- Release **type**: `Unknown` cannot be filtered on (no profile entry exists),
  so an album whose type is unknown in MusicBrainz behaves unpredictably.
- Fix belongs upstream (edit MusicBrainz), never in a manual folder drop.

## 3. Quality profile + Custom Formats — force FLAC with a score, not a wish

Lidarr *does* have Custom Formats: `ReleaseTitle` (regex), `ReleaseGroup`,
`IndexerFlag`, `Source`, each with a score, plus per-profile **Minimum Custom
Format Score** and a Test Parsing button. What does not exist is a TRaSH guide
for it.

Design rule: **quality ladder first, score second.**
1. Quality profile lists lossless only (FLAC, ALAC) with lossless as the
   allowed group. Truncate the ladder: any lossy source (`mp3/m4a/ogg/opus`)
   collapses to `Unknown`, which the import rejects — so a bad release fails at
   release-evaluation time instead of polluting the library.
2. Custom Formats *uplift* what is already lossless (proper edition, better
   group, scene flag), they do not create losslessness.
3. **Minimum Custom Format Score must be reachable.** The classic failure is
   setting a minimum of 1 while a normal release scores 0: every search logs
   `custom formats have score 0 below Artist profile minimum 1` and **nothing
   ever downloads**, silently. Set the floor to a score that at least one
   realistic candidate achieves, and confirm with Test Parsing against a real
   release title from each enabled indexer before monitoring anything.
4. Import/export the CF set as JSON once it works; a profile rebuilt by hand
   after a `/config` restore is a different profile.

## 4. Acquisition loop

1. Add artist → monitor albums up to the current release.
2. `Wanted → Missing` (nothing acquired) and `Wanted → Cutoff Unmet` (below the
   profile) are the two work queues; the manual search button is the override.
3. Grab goes **direct** to qBit with category `lidarr-music`.
4. **Torrent failures are manual by design.** No auto-redownload loop: from the
   queue, `Remove and Blocklist` the bad release. `Blocklist` is what stops the
   same broken release from being re-grabbed forever.
5. **Never remove a torrent from the client to "clean up".** The import lives on
   that torrent's files; client-side removal loses the import. Pause instead.

## 5. Import — the inode is the contract

- `Write Tags: Never` (S4). Tags belong to Beets, and tag writing rewrites the
  inode the swarm is hashing.
- Import the files, never copy: filesystem relationships must allow hardlinks.
  Both ends live on ONE claim mounted once: `/data/torrents/complete` →
  `/data/media/music` (S12).
- Verify by effect, not by trusting the setting:
  `stat -c %d` on both paths must print the **same device id**, and after the
  first import `stat -c %i` on the torrent file and the library file must print
  the **same inode**. Different inode = a copy = the setting is not doing what
  the label says.
- Rename mask: `{Album Artist}/{Album}/{Track} - {Title}` — no `work`,
  `movement` or classical tokens. Classical work-level tagging is Beets'
  (`Classical Extras` + `parentwork`), applied after seeding.
- Externals (Bandcamp, slskd) enter only through `Wanted → Manual Import`.
  Copying into the root folder bypasses the pipeline and Lidarr will not see
  it. Manual Import is also where you choose the **pressing** when several
  releases exist inside the release group.

## 6. Recovering a release that will not be found

1. Find the **release group** on MusicBrainz; copy its MBID.
2. Add/search with the MBID prefix — `mbid:`, `lidarr:` or `lidarrid:`, all
   case-insensitive: `mbid:9255f594-b912-4bdf-87a2-ada04502a459`.
3. Still missing → check the release **status** (§2). `unknown` is skipped by
   design; the fix is upstream.
4. Album shown but "duración 0" / wrong track count → the metadata server's
   copy of the release is incomplete; re-check later, or pick the pressing via
   Manual Import.

## 7. Metadata server health (the one external dependency)

Every artist/album/release lookup goes through SkyHook at
`api.lidarr.audio`. It is the only egress besides the servarr cloud hosts
(`lidarr.servarr.com`, `releases.servarr.com`) and it is enumerated in
`apps/media/lidarr/base/networking/cnp.yaml`.

Symptom of a broken lane: artist search returns nothing, or add-artist spins
forever, while the WebUI is healthy. Check the lane, not the app:

```
kubectl -n media exec deploy/lidarr -- curl -sS -o /dev/null -w '%{http_code}\n' \
  https://api.lidarr.audio/api/v0.4/artist/lookup?term=test
```

`200`/`404` = reachable. `000` with a timeout = the CNP FQDN lane or DNS, not
Lidarr. Never "fix" this by opening world egress.

## 8. Serving the result

Navidrome reads tags and ignores folders, so **tags are the contract**: a file
that imports cleanly but carries no `Album Artist` will scatter in the UI.
`ND_SCANNER_SCHEDULE` is `0` (no periodic scan), so refreshing the library
after an import is a deliberate rescan, not a wait.

## 9. Acceptance

Tail test per `odd/tasks/lidarr-deployment.md` S9 (public-domain FLAC fixtures
F1/F2, sha256 + `flac -t` + import→tags→serve→cleanup). The import half can be
proven before the VPN month; the grab half cannot.

## 10. Open, recorded — never silent

- **Beets vehicle** landed as the suspended toolbox (S10):
  `apps/media/beets/base/` — a `batch/v1` CronJob that is `suspend: true` on a
  31-February schedule, run on demand with `mise run beets:run`. It tags **in
  place** (never moves, copies or renames — Lidarr is the only renamer per §5)
  and must only run on files that are **no longer seeding**: retagging rewrites
  the inode qBittorrent is hashing, which kills the seed. Its state (library
  db) lives at `/data/media/.beets` inside the `qbittorrent-data` claim, and
  `apps/media/beets/base/config.yaml` enables MusicBrainz + the `parentwork` plugin — the §5
  work-level tags (`work`/`mb_workid`/`movement`) come from there. Until an
  operator runs it, classical albums import with release tags only and will
  look wrong in Navidrome. That is expected, not a bug to work around by hand.
- **aurral** (discovery) is explicitly out of scope until L3b proves itself
  (`music-acquisition-rationale.md` Q3).
- Nothing here authorizes a tracker, an indexer, or a private account: that
  filter is `torrent-provider-criteria.md`.
