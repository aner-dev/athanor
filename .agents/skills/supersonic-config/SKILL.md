---
name: supersonic-config
description: "Trigger: supersonic config, supersonic settings, Supersonic desktop client settings, server endpoint / playlist queue / transcoding change for Supersonic. Routes to the reviewed data spec, the vendored upstream schema with provenance, the idempotent apply task and the human guide. Does not duplicate the schema or the guide."
license: Apache-2.0
---

# Supersonic config — router

Load this when a Supersonic desktop setting must change. Read the sources, do
not re-derive the schema from memory:

- **Spec (DATA, review surface):** `config/host/supersonic/settings.spec.json`
  (`schema_version`, `active_profile`, declared settings).
- **Schema + provenance:** `config/host/supersonic/vendor/config.go` and
  `config/host/supersonic/vendor/PROVENANCE.md` (v0.22.1, byte-identical,
  hashed; read before adding a field or an enum value).
- **Apply command:** `mise run supersonic:config --dry-run` then
  `mise run supersonic:config`; third-party wrappers:
  `mise/tasks/supersonic/config`, applier `config/host/supersonic/apply.py`.
- **Human procedure:** `docs/guides/supersonic-config.md`.

Boundaries: no password, token or keyring value in the repo or in script
output — Supersonic v0.22.1 has no password field; credentials are entered by
the human in the app UI. Verify by effect: offline dry-run, apply (backup +
readback), then a second run reporting `0 changed / N unchanged`, and confirm
the visible result in the app after restart. Never declare two active servers:
the tailnet HTTPS name is `AltHostname` on the one LAN HTTP server entry until
the profile is deliberately switched.
