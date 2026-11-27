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
version you run, not a claim of live acceptance. The repository ships exactly
this pack in `templates/feishin/themes/`.

`~/.config/feishin/Themes/pansofia-starter.json`

```json
{
  "name": "Pansofia Starter",
  "type": "dark",
  "variables": {
    "primary": "#b7a07a",
    "background": "#1b1714",
    "foreground": "#e8dcc8"
  }
}
```

`~/.config/feishin/Themes/pansofia-starter.css` (optional companion)

```css
:root {
  --pansofia-accent: #b7a07a;
}
```

## Installing the theme pack

The pack is installed by a script, not by hand, so the files that reach the
desktop are always the files in Git:

```bash
scripts/render-feishin-theme.sh --dry-run   # target + file list, writes nothing
scripts/render-feishin-theme.sh             # installs into the theme directory
scripts/render-feishin-theme.sh --force     # replaces existing files, keeping <name>.bak
```

The target is `${XDG_CONFIG_HOME:-$HOME/.config}/feishin/Themes`. The script
**refuses** to overwrite an existing theme without `--force`, because the theme
directory is host state and a hand-edited theme is not recoverable from Git.
It also refuses to render a pack that mentions a credential-shaped key, so the
theme path cannot become a back door for server settings.

Selecting the theme stays a one-time UI action stored in localStorage; copying
files alone does not select anything, and no script can. The palette itself is
an approach idea, **not an acceptance criterion**: the surface is validated by
period and movement being visible, not by how the client looks.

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
