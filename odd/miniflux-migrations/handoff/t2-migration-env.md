# T2 handoff — migration env

- Added `RUN_MIGRATIONS: "1"` to the Miniflux container env in apps/miniflux/base/helm-release.yaml, with a comment citing Miniflux 2.3.5 first-boot requirement.
- No schema command was run against the live database; no secret values were added or printed.
- No admin bootstrap changed: Miniflux may still need an explicit admin user creation after the app listens.
