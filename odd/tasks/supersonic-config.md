# supersonic-config — host client settings as code

Supersonic is the chosen desktop transport for Navidrome, but its settings live in `~/.config/supersonic/config.toml` and would otherwise be click-ops. This lane makes the non-secret settings a reviewed spec with an idempotent applier, and records the host-install boundary.

Status: Active. Date: 2026-11-22.
Branch `feat/supersonic-config` from `forgejo/main` `825b79544`. Delivery: `single-pr`. Test runner: `scripts/validate-json.sh` / `scripts/validate-yaml.sh` where applicable, `scripts/check-base-integrity.sh --base forgejo/main --all`, plus the applier's own `--dry-run` and second-run idempotence check.
Lane: L2-L3 local (host config data, docs and a local script; no cluster manifest or live cluster access).

## Problem

The operator asked to install Supersonic and integrate it optimally, with all settings as code. The AUR install cannot be executed by the agent: `sudo -n true` and `doas -n true` both report authentication required. The exact one-line install command is handed to the human; everything else is versioned here.

## Specs

- **S1** "instala y hace la config integration necesaria y optima." Check: the install command is handed to the human with the exact package and version; the agent-owned integration is a declarative spec plus an idempotent applier under `config/host/supersonic/` and a `mise` task.
- **S2** "SIempre prefiero todo config as code y through agentic." Check: config values are DATA in the repo, not prose; the applier has an offline `--dry-run`, a readback after apply, and a second run reporting zero changes. No password, token or keyring value enters the repo.
- **S3** "QUiza debemos crear una 'supersonic agentic skill' para que el agente la cargue cuando yo le pida cambiar la config? un 'curamiento' de supersonic docs? O no vale la pena?" Check: a thin skill exists under `.agents/skills/supersonic-config/` pointing at the spec, the vendored upstream schema with provenance, and the apply command — without duplicating the docs.
- **S4** "que mas?" Check: the close-out report names the remaining operational steps (host install, first-run credential entry, library seed, live proof) and the Tempus decision.
- **S5** "Ya instale subtracks, asi que instalo tempus tambien por las dudas?" Check: the report gives an evidence-based verdict using the resolved client research; no extra install is performed without a distinct need.

## Tasks

- T1 [x] S1-S2 — write the declarative spec, provenance, idempotent applier and `mise` task. Route: delegated. Handoff: `odd/supersonic-config/handoff/implementation`.
- T2 [x] S3 — write the thin agentic skill. Route: delegated. Handoff: `odd/supersonic-config/handoff/implementation`.
- T3 [x] S4-S5 — write the human guide and close-out recommendations. Route: delegated; parent corrected the stale Tempus paragraph. Handoff: `odd/supersonic-config/handoff/implementation`.
- T4 [x] S1-S5 — parent review, gates and commit. Route: inline. Handoff: `odd/supersonic-config/handoff/implementation`.

## Log

- L1 (user, verbatim, 2026-11-22): "instala y hace la config integration necesaria y optima. SIempre prefiero todo config as code y through agentic. QUiza debemos crear una 'supersonic agentic skill' para que el agente la cargue cuando yo le pida cambiar la config? un 'curamiento' de supersonic docs? O no vale la pena? que mas? Ya instale subtracks, asi que instalo tempus tambien por las dudas?"
- L2 (blocker, 2026-11-22): `sudo -n true` → "a password is required"; `doas -n true` → "Authentication required". No passwordless path exists for this agent, so `yay -S aur/supersonic-desktop` cannot be executed here. Hand the command to the human; do not ask for or handle the password in chat.
- L3 (upstream evidence, 2026-11-22): `backend/config.go` at `v0.22.1` (fetched from raw.githubusercontent.com) defines the TOML schema. Config dir is `~/.config/supersonic/config.toml` (XDG-aware). `ServerConfig` fields: `ServerType`, `Hostname`, `AltHostname`, `Username`, `LegacyAuth`, `SkipSSLVerify`, `ID` (uuid), `Nickname`, `Default`, `SelectedLibrary`. There is **no password field** — passwords go to the OS keyring when `Application.EnablePasswordStorage=true`. Defaults relevant to this intent: `SavePlayQueue=true`, `SaveQueueToServer=false`, `ForceRawFile=false`, `RequestTranscode=false`, `Codec=opus`, `MaxBitRateKBPS=160`, `SkipSSLVerify` per-server, `EnableOSMediaPlayerAPIs=true`.
- L4 (decision, 2026-11-22): the spec targets the temporary LAN HTTP endpoint `http://navidrome.athanor.local` (port 80) and keeps an `https` alternate for the tailnet phase. It sets `SaveQueueToServer=true` so Navidrome's `getPlayQueue`/`savePlayQueue` is used, and `ForceRawFile=true` / `RequestTranscode=false` so FLAC masters are not transcoded on the LAN. No credential material is versioned; first-run password entry stays a human step in the app UI.
- L5 (decision, 2026-11-22): a thin skill IS worth it — the operator explicitly expects to ask the agent for future config changes, and the convention's durable surface is the spec + provenance, not a duplicated doc. The skill is a router, not a second source of truth.
- L6 (handoff, 2026-11-22): T1, T2, T3 and T4 evidence at `odd/supersonic-config/handoff/implementation` — worker commit-free output reviewed by the parent; spec, applier, wrapper, skill and guide present; guide's Tempus paragraph corrected against the refreshed client research; gates and idempotence proof recorded in the handoff.
