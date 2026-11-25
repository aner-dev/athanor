# ADR-149: Music player desktop client choice — Feishin primary, Supersonic fallback, rmpc deferred

## Status

Proposed

- **Date:** 2026-11-25
- **Deciders:** Aner
- **Technical Domain:** Application / Media

## Context

The homelab runs Navidrome as the music server (Subsonic/OpenSubsonic API). The
client decision has two layers: mobile (ADR out of scope, documented in
[navidrome-music-player-clients.md](../guides/navidrome-music-player-clients.md))
and desktop. This ADR covers desktop only.

An earlier evaluation pass (recorded in `odd/tasks/navidrome-surface-config.md`
Log L2 and `docs/guides/music-player-intent.md` §Feature ceiling) concluded that
**Supersonic should be primary** because it provides native gapless playback
and a verified bidirectional queue (`savePlayQueue` / `getPlayQueue` both
directions verified in source), while Feishin was judged equal at best for a
transport-only intent.

The decision moved to **Feishin as primary** only after the criteria expanded
to include:

1. **File-backed theming** — Feishin desktop themes are JSON descriptors with
   linked CSS files under `~/.config/feishin/Themes/`, so a theme is a
   repository artifact, not a click-path ([feishin-desktop-config.md](../guides/feishin-desktop-config.md)).
   Supersonic themes are palette-only TOML (colour values, no layout).
   Navidrome's own web UI ships compiled themes with no file-backed theme path.

2. **Configurable keybindings** — Feishin exposes keyboard bindings in its
   settings UI; the reference is not vendored in this repo, so neither "has vim
   modes" nor "has configurable bindings" may be claimed as verified.
   Supersonic has no documented keybinding configuration. Navidrome web UI has
   no modal vim editing documented (recorded as an explicit absence in
   [music-player-intent.md](../guides/music-player-intent.md) §Feature ceiling
   A).

Both navigation axes the operator wants (browse by artist, browse by
period/genre) are standard Subsonic/OpenSubsonic surfaces:
`getArtists`, `getArtist`, `getGenres`, `getAlbumList2?type=byGenre`. They
need no server configuration and are available to any compliant client.

**rmpc** (mierak/rmpc) is a terminal Music Player Daemon client: it needs MPD
on `127.0.0.1:6600`. Navidrome exposes no official MPD, and the MPDrome bridge
is unverified against Navidrome 0.64.2 ([music-player-intent.md](../guides/music-player-intent.md)
§Feature ceiling A; `odd/tasks/navidrome-surface-config.md` Log L2). It stays
deferred, not rejected.

The operator's direct question: **why Feishin rather than the Navidrome web
UI, given the web UI is always present and needs no install?** This ADR
answers that comparison directly.

## Decision

1. **Feishin is the primary desktop client** for the Navidrome music surface.
   Reason: file-backed JSON + CSS theming makes the visual adaptation a
   repository artifact; keyboard bindings are configurable (reference not
   vendored, claimed as an absence of evidence); it speaks Navidrome,
   Jellyfin and OpenSubsonic.

2. **Supersonic is the fallback desktop client**. It provides native gapless
   playback, a verified bidirectional server queue (`savePlayQueue` /
   `getPlayQueue` both directions), 15-band EQ, MPRIS/media keys, and stores
   the password in the OS keyring ([supersonic-desktop-config.md](../guides/supersonic-desktop-config.md)).
   It remains the transport-only choice when theming and keybindings are not
   required.

3. **The Navidrome web UI is the admin surface, not the listening surface.**
   Upstream closed Web UI gapless as `not_planned` (navidrome#745); its queue
   state is browser-local; it has no file-backed theme path; no modal vim
   editing is documented. It stays for browsing, tag inspection, and admin
   actions (user management, scan triggers).

4. **rmpc is deferred**. It requires MPD, which Navidrome does not officially
   expose; the MPDrome bridge is unverified against 0.64.2.

5. **Mobile is explicitly out of scope for this ADR**. The mobile decision
   (subtracks primary, Tempus fallback) is recorded in
   [navidrome-music-player-clients.md](../guides/navidrome-music-player-clients.md)
   and [music-player-intent.md](../guides/music-player-intent.md).

## Comparison: Feishin versus Navidrome Web UI

| Axis | Feishin (desktop) | Navidrome Web UI | Source |
|------|-------------------|------------------|--------|
| **File-backed theming** | Yes — JSON + linked CSS under `~/.config/feishin/Themes/` | No — themes compiled into binary, no file-backed path | [feishin-desktop-config.md](../guides/feishin-desktop-config.md); [music-player-intent.md](../guides/music-player-intent.md) §Feature ceiling B |
| **Keyboard / modal navigation** | Configurable bindings in settings UI; vim modes not verified (reference not vendored) | No modal vim editing documented (explicit absence) | [music-player-intent.md](../guides/music-player-intent.md) §Feature ceiling A |
| **Client config location & versionability** | Theme files in `~/.config/feishin/Themes/` (Git-manageable); server URL/username in renderer store (localStorage, not templateable); password in Electron `safeStorage` (never in Git) | No client config — it is the server's own UI; all state in `navidrome.db` or browser localStorage | [feishin-desktop-config.md](../guides/feishin-desktop-config.md) |
| **Browsing axes (artist, period/genre)** | Standard Subsonic/OpenSubsonic: `getArtists`, `getArtist`, `getGenres`, `getAlbumList2?type=byGenre` — no server config needed | Same axes — both clients share the same server API | Subsonic/OpenSubsonic spec; [music-player-intent.md](../guides/music-player-intent.md) |
| **Gapless playback** | Supported (not independently verified in this repo) | `not_planned` (navidrome#745) | Upstream issue; [supersonic-desktop-config.md](../guides/supersonic-desktop-config.md) claims gapless |
| **Bidirectional server queue** | Not verified in this repo (absence of evidence) | Browser-local only; no `savePlayQueue`/`getPlayQueue` from web UI | [music-player-intent.md](../guides/music-player-intent.md) §Feature ceiling |
| **Operational cost** | Extra install (Flatpak/AppImage/binary), manual server setup in UI, theme selection in localStorage | Zero install — always present with Navidrome | [feishin-desktop-config.md](../guides/feishin-desktop-config.md) |

**Absence notes:** "Not verified" and "no documented X" mean no source in this
repo establishes the claim — they are absences of evidence, not evidence of
absence. Treat as research tasks, never as proven limitations.

## Consequences

### Positive

- **Client is UX, not architecture.** Switching the desktop client later is
  reversible and is not an architectural commitment. Server state (tags, smart
  playlists `.nsp`, covers, `play_count`, scrobbles) survives any client
  change — which is the actual reason the server owns identity.

- **File-backed theming enables config-as-code for the visual layer.** A theme
  is a JSON + CSS file pair in Git, copied to the theme directory. Theme
  *selection* remains a one-time UI action stored in localStorage and is not
  templateable ([feishin-desktop-config.md](../guides/feishin-desktop-config.md)).

- **Supersonic remains a verified fallback for transport-only use.** Gapless,
  bidirectional queue, EQ, MPRIS — all work without theming or keybinding
  investment.

### Negative / Trade-offs

- **Feishin's server setup is NOT fully config-as-code.** The server URL,
  username, and password live in the renderer store (localStorage) and Electron
  `safeStorage` respectively. The manual server-setup step stays in the Feishin
  UI; no credential or server block belongs in Git. Do not promise otherwise.

- **Theme selection is not templateable.** Copying theme files to
  `~/.config/feishin/Themes/` does not activate the theme — the user must
  select it once in the UI. This is a localStorage write that does not survive
  a fresh profile.

- **Operational cost of an extra install.** Feishin must be installed on each
  desktop (Flatpak, AppImage, or binary). The web UI requires zero install.

- **Keybinding claim is an absence of evidence.** Feishin's keyboard-bindings
  reference is not vendored here, so "configurable keybindings" is a claimed
  capability without a pinned source. If it matters, vendor the reference.

## Considered Options

| Option | Verdict | Why |
|--------|---------|-----|
| Feishin primary, Supersonic fallback | **Adopt** | File-backed theming + configurable keybindings (claimed) outweigh gapless+bidirectional-queue-only for the expanded criteria |
| Supersonic primary, Feishin fallback | **Reject** | Was the earlier verdict; criteria expanded to theming/keybindings, which Supersonic does not provide (palette-only TOML, no keybinding config) |
| Navidrome web UI as primary listening surface | **Reject** | No gapless (`not_planned`), browser-local queue, no file-backed themes, no modal editing; admin/browsing only |
| rmpc as primary | **Defer** | Requires MPD; Navidrome exposes no official MPD; MPDrome bridge unverified against 0.64.2 |
| Psysonic / Aonsoku / Sublime Music | **Reject** | Psysonic newer/feature-heavy; Aonsoku unresolved gapless issue; Sublime Music end-of-maintenance |

## Related ADRs

- ADR-113 (Chart Vehicle Default) — Feishin/Supersonic are clients, not workloads; ADR-113 governs server-side chart choice only.
- ADR-121 (Audiobook engine choice) — establishes the "client is transport, server owns identity" pattern this ADR follows.

## References

- [docs/guides/feishin-desktop-config.md](../guides/feishin-desktop-config.md) — Feishin config-as-code (bounded), theme file structure, server setup manual step
- [docs/guides/supersonic-desktop-config.md](../guides/supersonic-desktop-config.md) — Supersonic config-as-code, keyring password, gapless + bidirectional queue
- [docs/guides/music-player-intent.md](../guides/music-player-intent.md) — intent, client shortlist, feature ceiling (A/B/C), resolved contradictions
- [docs/guides/navidrome-music-player-clients.md](../guides/navidrome-music-player-clients.md) — mobile decision (subtracks/Tempus), explicitly out of scope here
- [apps/media/navidrome/base/README.md](../../apps/media/navidrome/base/README.md) — deployed shape, client list, surface config
- `odd/tasks/navidrome-surface-config.md` — Log L2 (criteria change recorded), Log L4 (static verification)
- Upstream: navidrome#745 (Web UI gapless `not_planned`); Feishin repo (theme structure, keybinding settings); Supersonic repo (queue API, gapless, EQ)