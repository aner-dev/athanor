# Supersonic desktop — config as code

Supersonic 0.22.1 is the desktop Subsonic transport for Navidrome. Its settings
live in `~/.config/supersonic/config.toml` (XDG-aware) and would otherwise be
click-ops. This lane makes the non-secret settings a reviewed DATA spec with an
idempotent applier, following
[the runtime-settings-as-code convention](../conventions/runtime-settings-as-code.md).

## Files

| Path | Role |
| --- | --- |
| `config/host/supersonic/settings.spec.json` | Declared values (DATA, `schema_version: 1`, named profile `lan-http`). No credentials. |
| `config/host/supersonic/vendor/config.go` + `PROVENANCE.md` | Upstream v0.22.1 schema, byte-identical and hashed; the authority for field names and defaults. |
| `config/host/supersonic/apply.py` | Python 3 stdlib applier: offline dry-run, merge (never delete), timestamped backup, readback, idempotence. |
| `mise/tasks/supersonic/config` | Thin executable wrapper (`mise run supersonic:config`). |
| `.agents/skills/supersonic-config/SKILL.md` | Thin router for future config-change requests. |

## 1. Install — human step, exact command

```sh
yay -S aur/supersonic-desktop    # AUR package version 0.22.1-1
```

The agent cannot run it here: `sudo -n true` reports that a password is
required and `doas -n true` reports "Authentication required". The install
command is handed over verbatim; no password is asked for, handled, or stored
by the agent.

## 2. First run — human step, credentials stay in the keyring

Launch Supersonic once and enter the Navidrome server URL, username and
password in the app UI. There is **no password field** in the v0.22.1 TOML
schema: `Application.EnablePasswordStorage` (pinned `true` in our spec) keeps
the credential in the OS keyring. Never put a password, token or keyring value
in the spec, a script argument, or script output. The spec deliberately omits
`Servers[].Username` so later applies do not undo the UI entry.

## 3. Apply the reviewed settings

```sh
mise run supersonic:config --dry-run     # zero writes, zero sockets; exit 1 when drift exists
mise run supersonic:config               # merge, backup, write, read back
mise run supersonic:config               # second run: 0 changed / N unchanged
```

`SUPERSONIC_CONFIG_DIR=<dir>` redirects the destination to `<dir>/config.toml`
for offline proof; without it the applier uses `XDG_CONFIG_HOME/supersonic` or
`~/.config/supersonic`. `--check` is an alias-like read-only drift check. Exit
codes: `0` clean/applied, `1` drift in dry-run/check or readback mismatch, `2`
spec/TOML/filesystem error, `3` app still running (write refused; close it and
retry). A backup named `config.toml.bak.<UTC timestamp>` is made before the
first write to an existing config; undeclared keys and other server entries are
preserved, never deleted. Note that the applier rewrites the TOML formatting,
so app-added comments are not preserved.

Declared intent: exactly one active server (`ServerType = "Subsonic"`,
`Nickname = "navidrome"`, `Default = true`), `SaveQueueToServer = true` so
Navidrome's play-queue API is used, `ForceRawFile = true` with
`RequestTranscode = false` so FLAC masters stream raw on the LAN. `ReplayGain.Mode`
is **not** changed: v0.22.1 types it as a string and its allowed enum is not
proven by the vendored file.

### Temporary LAN HTTP caveat

The active profile is `lan-http`: `http://navidrome.athanor.local` on port 80.
That traffic is **cleartext** and is only acceptable on the trusted LAN while
the tailnet endpoint is not live. `https://navidrome.athanor.local` is recorded
as `AltHostname` on the *same server entry* — a fallback name, not a second
active server. When the tailnet works, change the named profile deliberately
to the HTTPS endpoint, re-run dry-run/apply, and remove the HTTP exception.
Never declare two `Default = true` servers.

## 4. Verify by effect

1. Dry-run reports the exact key paths it would change and writes nothing.
2. Apply reads the file back and compares it with the merged intent.
3. The second run reports `0 changed / N unchanged` and rewrites nothing.
4. Restart Supersonic and confirm in the app UI that the server, queue-sync
   and raw-FLAC behaviour match the spec. A file readback is not a substitute
   for the app's own visible state.

## 5. Remaining operational steps and the Tempus verdict

Still human/live work after merge: (a) run the AUR install above; (b) enter the
credential in the app UI; (c) confirm the Navidrome library is seeded and
select it if the UI offers more than one; (d) play one FLAC album and confirm
raw streaming plus queue persistence across a restart.

**Do not install Tempus just in case.** The client research was refreshed on
2026-11-22 in [`docs/guides/music-player-intent.md`](music-player-intent.md):
subtracks stays primary (light, F-Droid-current, gapless, offline,
search-first). It does **not** call Navidrome's `savePlayQueue`/`getPlayQueue`,
but it persists `playback_cursor` every 15 s and restores it locally — the old
"subtracks cannot resume" ban was half right and is now stale. Tempus is *not*
a typo in the current research: it is a real active fork of Tempo (v4.32.0,
2026-11-11) and implements both API directions. Treat it as the fallback only
when **server-side queue sync / cross-device resume** becomes a proven
requirement; installing a second client speculatively adds another update
surface with no current benefit. Supersonic's `SaveQueueToServer = true` is
desktop-side Navidrome queue sync and proves nothing about the Android client.
