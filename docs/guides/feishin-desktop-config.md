# Feishin desktop — config as code (bounded)

Navidrome is the **server** (Subsonic-compatible music API). Feishin is the
**primary desktop client** for the Pansofia surface because it speaks
Navidrome, Jellyfin and OpenSubsonic and can adapt its presentation through
file-backed themes. [Supersonic](supersonic-desktop-config.md) stays the
fallback for transport-only use. The visual theme is an approach idea from S4,
**not an acceptance criterion**: T39 is verified by period/movement visibility,
not by how the client looks.

## What can and cannot be templated

| Surface | GitOps-safe? | Where it actually lives |
| --- | --- | --- |
| Theme **files** | Yes — plain files in Git, copied to the Linux theme directory | `~/.config/feishin/Themes` (`$XDG_CONFIG_HOME/feishin/Themes` when set) |
| Theme **selection** | No | Feishin's localStorage/renderer store — not safely templateable, never commit a localStorage dump |
| Server metadata (URL, username) | No | renderer store (Electron local storage); treat as host-local state |
| Server password | **Never** | Electron `safeStorage`, encrypted under the desktop keyring — never in Git, a template, a shell command or a transcript |

No server block, credential, token or password belongs in this repository.
The manual server-setup step stays in the Feishin UI; the keyring boundary is
the same one the [Supersonic fallback guide](supersonic-desktop-config.md)
enforces.

## Minimal file-backed theme template

Theme packs are JSON descriptors plus optional CSS overrides. Exact keys vary
by Feishin build, so this is a minimal starting shape to verify against the
version you run, not a claim of live acceptance:

`~/.config/feishin/Themes/pansofia-brown-coffee.json`

```json
{
  "name": "Pansofia Brown Coffee",
  "type": "dark",
  "variables": {
    "primary": "#b7a07a",
    "background": "#1b1714",
    "foreground": "#e8dcc8"
  }
}
```

`~/.config/feishin/Themes/pansofia-brown-coffee.css` (optional companion)

```css
:root {
  --pansofia-accent: #b7a07a;
}
```

Copy the files with ordinary dotfile management; do not render server settings
into them. Selecting the theme is a one-time UI action stored in localStorage
and will not survive a fresh profile by copying these files alone.

## Server connection (manual, no secrets in Git)

- URL: `https://navidrome.athanor.local` — include the scheme, no `:4533`.
- DNS: resolve `*.athanor.local` through Blocky `192.168.100.242`.
- TLS: trust the homelab private CA in the desktop store; do not disable
  verification to make the connection pass.
- Authenticate in the Feishin UI; the password is held by Electron
  `safeStorage`. If a login prompt returns, re-enter it through the UI/keyring,
  never by committing a config value.

## Verify (no live claim here)

A real check needs the Feishin desktop and a tagged track: confirm the library
loads, a period/movement is visible through Navidrome's OpenSubsonic metadata,
and the theme files are present. None of that has been applied or observed by
this config slice.
