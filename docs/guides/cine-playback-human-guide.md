# Cine Playback Human Guide: Jellyfin, Bazarr, MPV and VLC

Operator guide. Canonical server is Jellyfin ("Shellfin" spoken alias). No live state here.

## What each piece is

- **Jellyfin (L4 reader):** your library. Reads `media/movies + media/tv + media/youtube` RO via subPath, serves over `*.athanor.local` + Tailnet, Roku via `http://jellyfin.athanor.local:80`. It never writes NFO. Use it for everything by default: browse, resume, watch-state, Roku/TV/phone.
- **Bazarr (subtitle sidecar):** invisible plumbing. Triggered by Radarr/Sonarr via API, fetches `.srt/.ass` from subtitle providers, drops them next to the video. You never "watch in Bazarr" — you notice it only when subs are missing or wrong. Its only learning superpower is bilingual subs.
- **Radarr (writer, offscreen here):** owns the video file + minimal NFO. You don't play from Radarr.

## Do you stop using MPV and VLC? No

Jellyfin becomes the default. MPV and VLC stay for what a server-client can't do well.

| Player | Keep it for | Why Jellyfin can't replace it |
|---|---|---|
| MPV | critical viewing, frame-stepping, screenshots for PKM notes, shader upscaling, A-B loop for language study, exact color/sync check | frame-accurate control, lightweight, no transcode surprises, works air-gapped on any file |
| VLC | weird files, quick open, network streams, transcode/remux one-off, phone-to-TV emergency, audio-track/subtitle forensics | plays everything without library scan, fastest "just open this file" path, best codec fallback |
| Jellyfin clients (web/Roku/mobile) | daily watching, resume, shared household, watch-state that feeds the vault stub | library + state + remote; MPV/VLC leave no watch history |

Rule of thumb: Jellyfin to *live in*, MPV to *study*, VLC to *rescue*.

## Functional flows

1. Daily: open Jellyfin → play → pause/resume anywhere → watch-state becomes the vault stub (Fase 2 importer).
2. Study: find timestamp in Jellyfin → open same path in MPV (`/data/media/...` on workstation or downloaded copy) → frame-step, screenshot chapter → paste into `t-pelicula` note.
3. Missing/bad sub: open Bazarr Wanted/Missing → manual search → upgrade → replay in Jellyfin. If sync is off by ms, fix in MPV (`--sub-delay`) to measure, then store the corrected `.srt` via Bazarr.
4. Weird file won't play on Roku: open in VLC on laptop → confirm tracks → decide: remux (VLC) or let Jellyfin transcode.

## Design notes that bite

- Jellyfin never writes: if subs/posters look wrong, fix is in Radarr NFO or Bazarr `.srt`, never "edit in Jellyfin and hope".
- Bazarr writes ONLY `*.srt/*.ass`. If it touches video, stop it — it broke the writer contract.
- `media/youtube` libraries stay separate from `media/movies` in Jellyfin, or P0 identity gets muddy.
- Roku speaks HTTP only (`:80`), never your private CA https. Tailnet for off-LAN, never a public route.

## Related

- `docs/research/cine-harness-decision.md` (P2/P4/gate/paths verdicts)
- `odd/tasks/cine-harness-phase1.md` (Fase 1 slices T1-T4)
- `docs/guides/arr-stack-topology.md` (mount contract + `youtube/` ACTIVA)
