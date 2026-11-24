# Navidrome music player clients — subtracks vs Tempus

## Verdict

Use **subtracks** as the primary Android client. Keep **Tempus** as the
fallback for the single case subtracks does not cover: resuming a queue from
**server-side** state. Both scrobble to Navidrome; the difference is what
survives failure and where the resume position lives.

This page compares exactly those two mobile options. The broader
client-selection source is [music-player-intent.md](music-player-intent.md) and
is unchanged by this comparison.

This is **reversible UX, not architecture**. The phone is transport only, in
the owner's words: *"simplemente voy a poner 'psalmen davis 1' -> play. todo lo
complejo en metadata y demas se hace en el gentle-shell harness y ~/pkm sessions
en mi PC, no celular"*. Adapter A **reads** server state; it is a reader, not a
writer. When reading Navidrome history, do **not** double-count `play_count`
and `scrobble` rows — they are different records of the same listening event.

## Comparison

| Axis | subtracks (`austinried/subtracks`) | Tempus (`eddyizm/tempus`) |
|---|---|---|
| Scrobbling | Subsonic `scrobble`: now-playing with `submission=false`, submitted at half-duration or 4 min with `submission=true` | Scrobbles skipped tracks (PR #916) |
| Short plays | Tracks under 30 s are excluded | See `USAGE.md` note below |
| Failed / offline scrobbles | Persist in an **ordered outbox**, replayed later | A play that never reaches the server is **not** sent later |
| Local resume | Position saved every 15 s (`POSITION_SAVE_INTERVAL_MS = 15_000L`) | Position saved/restored with the queue (PR #1248, merged 2026-10-24) |
| Server-side queue | No `savePlayQueue` / `getPlayQueue` calls at all | `getPlayQueue` / `savePlayQueue` plus `createServerBookmark` / `getBookmarks` |
| Lineage | Standalone Kotlin/Compose client | Active continuation of Tempo; **not** `wavewavebelt/tempus` |

## Details

### subtracks — `austinried/subtracks`

- `SubsonicSource.kt` builds the `scrobble` call with `id`, `submission` and
  `time`. `Scrobbler.kt` sends `submission=false` for now-playing, then
  `submission=true` at half-duration or 4 minutes; plays shorter than 30 s are
  excluded.
- Failed and offline scrobbles are kept in an **ordered outbox**
  (`docs/architecture.md`), so a transient outage does not erase the listening
  record. This is the durable-scrobble half of the verdict.
- `PlaybackController.kt` saves the local position every 15 s
  (`POSITION_SAVE_INTERVAL_MS = 15_000L`): resume is local, not a server queue.
- There are **no** `savePlayQueue` / `getPlayQueue` calls. If queue state must
  come back from Navidrome, this client is not the vehicle.

### Tempus — `eddyizm/tempus`

- Use `eddyizm/tempus`, the active continuation of Tempo. The similarly named
  `wavewavebelt/tempus` is **not** the client this verdict refers to.
- PR #1248, merged **2026-10-24**, adds save/load queue **and** position — the
  server-side resume capability subtracks lacks.
- PR #916 adds scrobbling of skipped tracks.
- `USAGE.md` is explicit: a play that does not reach the server is not sent
  later. No local outbox is claimed here.
- `QueueRepository.java` exposes `getPlayQueue`, `savePlayQueue`,
  `createServerBookmark` and `getBookmarks`; queue and bookmark state are
  server-resident.

### What Navidrome actually records

- Both clients scrobble to Navidrome, and the Subsonic `scrobble` endpoint
  updates the server's play state (OpenSubsonic docs). That write is a playback
  record, not a metadata write — the PC plane still owns tags and enrichment.
- Navidrome **v0.64.2** `core/scrobbler/play_tracker.go` records
  `{TrackID, Timestamp}`; local scrobble history exists since **0.59**.
- `EnableExternalServices=false` in this deployment stops Last.fm and
  ListenBrainz forwarding. It does **not** disable the local `annotation` /
  `scrobbles` data — do not read the flag as "no scrobble history".

### Stale claim to correct

`odd/tasks/navidrome.md:52-53` says *"subtracks does not resume — do not
recommend it"*; [music-player-intent.md](music-player-intent.md) §60-65 already
marks that claim as evidence-less. The source-level evidence above settles the
recorded gap: subtracks saves local position every 15 s and persists scrobbles
in an ordered outbox, while having no server queue API. Keep the stale line
flagged, do not silently edit that task, and do not repeat the ban.

## Checklist

- [ ] Install subtracks as the default; search → play with no library tree
      browsing.
- [ ] Play a track past the 4-minute/half-duration threshold and confirm the
      local `scrobble` record in Navidrome (not just an external service).
- [ ] Force an offline/failed scrobble and confirm the ordered outbox replays
      it; short (<30 s) plays are expected to be excluded.
- [ ] Kill the app mid-track and confirm local position resumes within the
      15 s save window.
- [ ] Only if server-side queue resume is required, switch to `eddyizm/tempus`
      (PR #1248 build or later) and verify queue + position come back from the
      server; never install `wavewavebelt/tempus` by mistake.
- [ ] Confirm the client has no tag-write path and that Adapter A remains a
      read-only consumer of server state.
- [ ] Count `play_count` and `scrobble` rows separately when checking history.
- [ ] Keep credentials out of the repo, chat and this guide; the phone stores
      only what the client itself requires.
