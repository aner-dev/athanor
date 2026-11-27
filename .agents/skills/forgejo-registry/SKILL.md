---
name: forgejo-registry
description: >
  Forgejo container registry operator — how to reach it, authenticate, push/pull
  images and OCI artifacts, and diagnose failures in the athanor homelab. Use when
  an agent must push or pull anything (runner images, app images, flux artifacts),
  needs registry credentials or hostnames, hits 401/403 on registry operations,
  or asks where an image/artifact lives. Covers podman and flux CLI flows, the
  gateway-outage workarounds, and the gt-vs-forgejo-cli split.
license: Apache-2.0
---

# Forgejo Registry Operator

You operate `registry.athanor.local` (canonical) — the Forgejo built-in OCI
registry. Doctrine (naming, tags, pins) lives in
`docs/conventions/oci-artifact-standard.md` and
`docs/conventions/container-build-standard.md`; THIS skill is the executable
layer: hostnames, credentials, commands, failure modes. When doctrine and this
skill disagree, doctrine wins and this skill gets fixed.

## Access matrix (which hostname when)

| From → to | URL host | Notes |
|---|---|---|
| CI job (runner, in-cluster) → registry | `registry.athanor.local` (https) | Canonical. Works once gateway L7 is healthy |
| CI job → registry, gateway down | In-cluster Service DNS (`forgejo` ns, port 3000) + `--insecure-registry` | Same backing store; producer/consumer URLs may differ, digests are the identity |
| Workstation → registry, gateway healthy | `registry.athanor.local` (https) | System bundle trusts the Athanor Root CA (`mise run refresh-ca` after rotations) |
| Workstation → registry, gateway down | `localhost:3000` port-forward + `--insecure-registry` | Gets you to the front door ONLY — see troubleshooting (token challenge) |
| Workstation → registry, gateway down, push needed | hosts-override + sudo 443 tunnel, then canonical URL | Full ceremony in `references/push-pull.md`; **mandatory /etc/hosts cleanup after** |

`forgejo.athanor.local` serves the UI (same backend, couples registry to the UI
route — avoid for automation). `forgejo.homelab.internal` and `forgejo.home.ar`
are dead names from previous generations — never use, never reintroduce.

## Auth

- Registry login = Forgejo user + personal access token with **`write:package`**
  (push) / **`read:package`** (private pulls). Token name is free
  (`ci-oci-publish` pattern); least privilege always.
- CI jobs read `REGISTRY_USER` / `REGISTRY_TOKEN` action secrets and pass
  `--creds "$USER:$TOKEN"` (flux) — no login step, no container runtime needed.
- Interactive/docker-config flows MUST land creds in `~/.docker/config.json`
  (what flux/ORAS read). **Podman nuance:** `podman login` defaults to a
  different authfile — always pass `--authfile ~/.docker/config.json`
  (or `REGISTRY_AUTH_FILE`) when another tool consumes the login.
- One org: everything org-owned under **`athanor/`**. New org only with a
  named isolation need, via ADR. Token user needs org membership with write.
- Reuse tokens per purpose (`ci-oci-publish` for CI, existing per-CLI tokens
  for workstations). Do NOT mint a new PAT per task — token sprawl is how
  rotation becomes impossible. Never print, paste, or commit values.
- **Prove secret existence by listing names, never by reading values — BEFORE
  claiming blocked-on-secrets.** `gt secret list -R <owner>/<name>`
  returns names only (values never leave the server; output is safe to run and
  paste). An empty repo list does NOT mean absent: secrets may live at ORG
  scope, which repo jobs resolve fine — and NEITHER `gt` NOR `fj-ex` can list
  org-level secrets (verified tool gap 2026-10-30; `fj-ex actions` has no
  secrets subcommand at all). The rule: repo-list first, then check the UI
  scope (repo vs org) or ask — never declare blocked-on-missing-secrets on an
  empty repo list alone. Lesson paid 2026-10-30: `REGISTRY_USER/TOKEN` existed
  at org scope while the lane sat blocked assuming creation was pending.

### Runner-job pulls (host podman)

- Auth resolution order for job containers: `$XDG_RUNTIME_DIR/containers/auth.json`
  first, then `~/.config/containers/auth.json`. This consumer NEVER reads
  `~/.docker/config.json`.
- Lifetime trap: `podman login` defaults to the runtime file (tmpfs, wiped on
  reboot), so a plain re-login is NOT durable.
- Persistent re-login: `REGISTRY_AUTH_FILE=~/.config/containers/auth.json mise run podman-login`
  (PAT read from OpenBao `secret/data/host/agent/gt` property
  `forgejo_registry_token`, `--password-stdin`, never prints values — no
  `secret-tool` lookup, no KeePassXC pop-up:
  `docs/conventions/host-credential-standard.md`).
- Verification: `podman manifest inspect <registry>/<org>/<image>@sha256:<digest>`.
  Benign `Treating single images as manifest lists is not implemented` means auth
  is OK (manifest returned); real failure
  `unable to retrieve auth token: invalid username/password: unauthorized` means
  stale credentials.
- Symptom index: every CI job dying in ~1s means the job never ran a check —
  verify registry auth BEFORE blaming runner infra.

## Layout (where things live)

`{registry}/athanor/<name>`: `ci/*` runner images, `crds` platform CRDs,
`<app>` per `src/<app>` (see container-build-standard). Consumers pin tag +
digest (app-template precedent); `latest` is for humans.

## CLI split (do not standardize two CLIs for one job)

- **`gt`** for everything repo/API-level: PRs, issues, releases, packages
  listing, `auth login` sessions (keyring-backed), env-only auth
  (`GITEA_TOKEN` + `GITEA_CLI_HOST`, never `gt auth token` — it prints the secret).
- **`forgejo-cli`** (pinned in mise, currently zero invocations): NOT
  standardized. Adopt only with a demonstrated admin/actions-only gap `gt`
  cannot fill — and note `fj-cli` token activity 2026-10-10 as the open
  question to resolve before unpinning.

### Registry-inspection ladder (read-only; pick ONE per job)

- **`crane`** (ships in the `aqua:google/go-containerregistry` pin — no separate
  pin): discover/list/copy (`crane ls`, `crane digest`, `crane copy`). First
  choice for tag discovery and digest reads.
- **`oras`** (pinned): manifest-level inspection (`manifest fetch`, `discover`)
  and, post-T2/T3, attaching SBOMs/signatures. Diagnostic-first until signing
  produces artifacts to attach.
- **`regctl`** (pinned): digest-level config reads when a second opinion on
  crane/oras output is needed. Tie-break only, never the default.
- **Verify (trial-gated):** `cosign verify` + `trivy image` against the registry
  land in `references/push-pull.md` once T2/T3 go green; until then they are
  SIGNAL-only in CI, not agent recipes.

## Procedures

Load the reference for the task at hand; SKILL.md never carries full command
chains:

- Push/pull recipes (podman, flux, workstation ceremony, UI verify):
  `references/push-pull.md`
- Upstream mirroring (flux-mirror list, dry-run, schedules, mirror failures):
  `references/mirroring.md`
- Failure diagnosis (401 vs 403 vs token-challenge, stale-hosts, scopes):
  `references/troubleshooting.md`
