# Supersonic desktop — config as code

Navidrome is the **server** (Subsonic-compatible music API). Supersonic and
Feishin are separate desktop **clients**: [Feishin](feishin-desktop-config.md)
is the primary desktop surface for visual adaptability, while Supersonic is
the fallback for transport-only use. This guide is for the fallback only.
Point Supersonic at Navidrome, never at the Feishin web UI. Appearance is an
optional observation, not an acceptance criterion.

## Desktop prerequisites

- **Exact URL:** `https://navidrome.athanor.local`. No `:4533` suffix. Always
  include the scheme: without one, Supersonic prefixes `http://` and the
  connection fails.
- **DNS:** the desktop must resolve `*.athanor.local` through Blocky
  `192.168.100.242` (`.242`) — via DHCP or an explicit per-network DNS setting.
  A public resolver will not answer for this zone.
- **TLS:** the hostname is served with the homelab private CA. Trust that CA in
  the desktop's trust store. The alternative is `SkipSSLVerify = true`, which
  disables certificate validation and accepts man-in-the-middle risk; the
  template deliberately keeps it `false`.

## Render the config

`templates/supersonic/config.toml.tmpl` holds the whole `[[Servers]]` block;
`scripts/render-supersonic-config.sh` writes it to
`${XDG_CONFIG_HOME:-$HOME/.config}/supersonic/config.toml` (or call with
`XDG_CONFIG_HOME` set to relocate the config root). No password is ever part of
the template, the script, or the rendered file. Portable Supersonic installs use
`supersonic_portable/config/config.toml` beside the binary and are out of scope.

```sh
export SUPERSONIC_NAVIDROME_USER='<navidrome username>'
# Optional overrides: SUPERSONIC_HOSTNAME, SUPERSONIC_ALT_HOSTNAME,
# SUPERSONIC_NICKNAME, SUPERSONIC_SERVER_ID.

scripts/render-supersonic-config.sh --dry-run   # path + redacted summary, writes nothing
scripts/render-supersonic-config.sh             # creates the config; refuses to overwrite
scripts/render-supersonic-config.sh --force     # replaces it, saving config.toml.bak (mode 600)
```

The default server ID is the deterministic UUID
`b7e704d9-c64c-589d-b898-c345ab0fa872` (UUIDv5 of the Navidrome URL). Keep it
stable: it is the keyring account name.

## The one remaining human step

Supersonic keeps the Navidrome password in the **OS keyring** (via
`zalando/go-keyring`), under service `supersonic` and account = the server ID
above. Store the Navidrome password there once — either by completing the
single login dialog Supersonic shows when the entry is missing, or through your
desktop keyring manager's own UI. The value must never appear in `config.toml`,
a shell command, the repo, or a transcript; agents must not use a keyring CLI
for this step. Supersonic rewrites `config.toml` roughly every two minutes and
at exit, so only the keyring is durable.

## Verify

- Launch Supersonic: no login dialog appears.
- The server list shows the configured nickname (default `Navidrome`) pointing
  at `https://navidrome.athanor.local`, with the library available.
- No credential is committed: the password remains in the OS keyring, never in
  `config.toml`, a template, a shell command or a transcript. This boundary is
  unchanged by Feishin being the primary client.

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Connection refused / wrong host | URL missing scheme, or `:4533` added | Use exactly `https://navidrome.athanor.local` |
| Login dialog still opens | No keyring entry for service `supersonic` / account = server ID | Store the password in the OS keyring once, using the exact UUID |
| `navidrome.athanor.local` does not resolve | Desktop not using Blocky `.242` | Point desktop DNS at `192.168.100.242` and retry |
| Certificate rejected | Private CA not trusted, or stale CA | Install/trust the homelab CA; only then consider `SkipSSLVerify = true` |
