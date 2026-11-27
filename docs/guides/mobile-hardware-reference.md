# Mobile hardware reference — Android-only client plane

**Decision (2026-11-13):** this homelab is **Android-only**, permanently. No
iOS/iPadOS client is selected, documented, or treated as a requirement, and
no Apple hardware enters the client plane. Recorded verbatim from the owner:
*"no uso ni usaré en el futuro NADA de iOS"* (S4,
`odd/tasks/audiobook-engine.md`).

This page is the *decision and its consequences*. The measured device row
lives in [hardware-inventory.md](hardware-inventory.md) § "Client endpoints
(alerting plane)" — that table is the SSOT (model, SoC, RAM, storage,
display, battery, OS) and is not duplicated here, so it cannot rot in two
places.

## Device identity (pointer, not measurement)

Honor X6a Plus (WDY-LX3, regional Plus variant) — MediaTek Helio G36 + 6 GB,
256 GB + microSDXC, 6.56" 1612x720 90 Hz, 5200 mAh, Android 14 / MagicOS 8.0.
Source of truth: [hardware-inventory.md](hardware-inventory.md). Re-read it
on device change; update it there, never here.

**Privacy rule (carries over unchanged):** model + role + OS only. IMEI,
serial, SIM numbers and phone numbers never enter this repo — same firewall
as the ntfy PII rule.

## What Android-only decides

1. **Distribution:** a client must be on F-Droid or ship a sideloadable
   GitHub/GitLab release APK (version + date recorded when it is chosen).
   Play-only apps are out — Play was already rejected for the alerting client
   (Google dependency, and self-hosted topics never use FCM).
2. **No Play Services, no Firebase.** Push arrives from self-hosted ntfy over
   the tailnet; a client that needs FCM for basic function is out.
3. **No Apple-only protocol in any requirement.** AirPlay, HomeKit, iCloud
   sync, Apple Watch parity and CarPlay are not acceptance criteria and never
   become them. A candidate that only exists on iOS is a non-candidate, not a
   deferred one.
4. **Trust path is named per client.** `.athanor.local` is served by a
   private CA that Android does not trust by default (the Roku precedent in
   [arr-stack-standards.md](arr-stack-standards.md) L4 is the same problem
   class). A client choice must state which path it uses — tailnet name with
   a publicly-trusted certificate, or an installed CA — and prove it by
   effect, not by assumption.

## Consequences measured on *this* device

- **Doze is real here.** MagicOS/EMUI doze eats the data path with the screen
  off; the app silently does nothing while the backend is healthy
  ([TIL 2026-10-29](../til/2026-10-29-tailscale-android-silent-death-cilium-edge.md)
  §5). Any long-running client must be foreground-service based, background
  sync is never assumed, and manual tests keep the app in the foreground.
- **Mid-tier SoC + 6 GB RAM.** No on-device analysis, DSP, transcoding or
  ReplayGain writing. Transcoding is server-side (Navidrome → Opus per
  ADR-116); metadata enrichment happens on the PC
  ([music-player-intent.md](music-player-intent.md)).
- **1612x720 at 6.56".** Dense tables and multi-column grids are unusable;
  list-first UIs win. Adaptive/tablet layouts are not a priority.
- **microSDXC.** Offline caches and downloads are the cheap path on this
  device; streaming over the tailnet is the convenience path, not the plan.
- **adb hygiene.** `adb shell input text` corrupts secrets (IME autocaps, no
  reliable commit) — the human types keys and URLs, the agent navigates,
  screenshots and verifies
  ([TIL 2026-10-29](../til/2026-10-29-tailscale-android-silent-death-cilium-edge.md) §2).
  adb-over-WiFi also drops when the phone sleeps; re-read IP:port.

## Client selection checklist (Android only)

1. Distribution path exists **today** (F-Droid current, or a release APK);
   version and date recorded.
2. No Play Services / FCM dependency.
3. Android floor ≤ the device's OS (14); Android 7+ preferred.
4. Trust path for the server hostname named and proven.
5. Doze behaviour known: foreground-service, or the limitation is written
   down.
6. Offline downloads/cache supported.
7. Evidence is an on-device 5-minute check (screen + behaviour), never a
   claim copied from another document.

## Rejected as a class

- iOS/iPadOS-only clients, Play-only clients, anything requiring a
  Google/Firebase account.
- On-device metadata enrichment, analysis and ReplayGain tools: rejected as a
  *class*, not per app — the phone has no writer role in the enrichment plane
  ([music-player-intent.md](music-player-intent.md)).

## Verification

- Device facts: `docs/guides/hardware-inventory.md` (single owner).
- No-iOS decision holds while no iOS candidate appears in `docs/` or
  `odd/tasks/`; a future recommendation naming one contradicts this page and
  must be rejected in review.
