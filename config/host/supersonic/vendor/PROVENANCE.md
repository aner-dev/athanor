# Provenance — vendored Supersonic v0.22.1 config schema

`config.go` in this directory is an **unmodified verbatim copy** of the upstream
Go source. It is the schema authority for our declarative spec; our spec never
retypes a field name that cannot be found here.

| thing | value |
| --- | --- |
| Source URL | `https://raw.githubusercontent.com/supersonic-app/supersonic/v0.22.1/backend/config.go` |
| Tag / commit | `v0.22.1` (annotated tag `6ccc175423e0c503f62c37afa8a754ed5f0b4c76`, commit `b7b43ed7dd98abfc0c6faa32cc66965381a58e9f`) |
| Retrieval date | **2026-11-22** |
| Vendored file | `config/host/supersonic/vendor/config.go` — 360 lines, 9368 bytes |
| `sha256` | `cbf60a42c70dae137f179afdb09766c02d2c7a28886cbb8c6f840b2b74aad3a4` |
| Re-fetch check | `curl -fsSL <source URL> \| sha256sum` must reproduce that digest byte-for-byte |

The copy was written by `curl -o` directly from the pinned tag; no formatting,
key reordering, or edits were applied. Cross-check for the on-disk TOML shape:
`https://raw.githubusercontent.com/supersonic-app/supersonic/v0.22.1/.devcontainer/default-config.toml`
at the same tag shows `[[Servers]]` blocks with the embedded connection fields
flattened (no `ServerConnection` subtable), `ID` as a UUID string, and `Default`
as a boolean.

## Fields this integration depends on

- `Config.Application` (`AppConfig`): `SavePlayQueue`, `SaveQueueToServer`,
  `EnablePasswordStorage`.
- `Config.Servers` (`[]*ServerConfig`): `ServerType`, `Hostname`, `AltHostname`,
  `LegacyAuth`, `SkipSSLVerify` (promoted from the embedded
  `ServerConnection`), plus `ID` (`google/uuid.UUID`, rendered as a string),
  `Nickname`, `Default`, `SelectedLibrary`.
- `Config.Transcoding` (`TranscodingConfig`): `ForceRawFile`,
  `RequestTranscode`.
- Upstream constants: `ServerTypeSubsonic = "Subsonic"`,
  `ServerTypeJellyfin = "Jellyfin"`.
- **There is no password field in `ServerConfig` or anywhere in `Config`.**
  `EnablePasswordStorage` only enables OS-keyring storage; credentials are a
  human first-run action in the app UI, never a repo value.

## Upstream defaults we deliberately did not override

| field | v0.22.1 default | our action |
| --- | --- | --- |
| `Application.SavePlayQueue` | `true` | pinned in the spec |
| `Application.SaveQueueToServer` | `false` | overridden to `true` in the spec (Navidrome play-queue sync) |
| `Application.EnablePasswordStorage` | `true` | pinned in the spec (keyring, not plaintext) |
| `Transcoding.ForceRawFile` | `false` | overridden to `true` (raw FLAC on the LAN) |
| `Transcoding.RequestTranscode` | `false` | pinned in the spec |
| `Transcoding.Codec` | `"opus"` | left undeclared |
| `Transcoding.MaxBitRateKBPS` | `160` | left undeclared |
| `Servers[].SkipSSLVerify` | per-server field, no default in this file; zero value `false` | pinned to `false` in the spec |
| `Application.EnableOSMediaPlayerAPIs` | `true` | left undeclared |
| `ReplayGain.Mode` | `ReplayGainNone` | **left undeclared** (see below) |

## Unproven enum

`ReplayGainConfig.Mode` is a plain `string` in `config.go`, and `DefaultConfig`
assigns the constant `ReplayGainNone`; the permitted values are not defined in
this vendored file. We do **not** change `ReplayGain.Mode`: changing an
unproven enum would be a guess. No other enum is changed either — only the
`ServerType = "Subsonic"` constant defined above is used.
