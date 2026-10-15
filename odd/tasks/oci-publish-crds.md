# ODD: Rewrite publish-crds producer + OCI artifact standard

**Route:** inline direct (workflow + doc, single-file edits; no subagents).
**Authorized by:** user 2026-10-12 (canonical `registry.athanor.local/athanor/crds`
recommended, no veto; consumers 01-04 intact; static-only close accepted).
**TDD:** n/a (workflow + docs). **Delivery:** work-unit commits, conventional,
no attribution, no push. **Delegation mandate:** inline only.

## Problem

`.forgejo/workflows/publish-crds.yaml` is broken by design: `flux run login`
does not exist, producer pushes to `forgejo.home.ar/aner/charts/platform-crds`
(dead parking-IP host, non-conventional layout), `--revision` format invalid,
`:latest` floating. Consumers (`clusters/athanor/sources/01-04-oci.yaml`) point
at dead `forgejo.homelab.internal` and are commented out (dormant gitless path).

## Strategy (two lanes)

- **Lane 1 (this track):** rewrite producer to canonical https path + standards
  doc. Static verification only — live https push/pull pends gateway fix
  (upstream cilium-envoy bug, other worktree; both registry hostnames Envoy-403
  verified 2026-10-12).
- **Lane 2 (manual ceremony, user-executed):** workstation `flux push artifact`
  via localhost:3000 + `--insecure-registry` can place the artifact without
  waiting. Recipe recorded in the standard doc; execution is the user's call.

## Canonical (locked unless vetoed)

`oci://registry.athanor.local/athanor/crds` — dedicated gateway registry route
+ `athanor/<name>` layout (matches consumers + `athanor/ci/*` images).

## Actionable Checklist

- [ ] O1 standards doc `docs/conventions/oci-artifact-standard.md`: naming
  `{registry}/{owner}/{image}`, tags (short-SHA canonical + `latest` floating
  on main), auth (docker-login → docker config + podman `--authfile` nuance),
  push flags (`--path/--source/--revision <branch>@sha1:<sha>`), consumption
  (tag + digest pin per app-template precedent), backlog pointer (dormant
  01-04 consumers, gitless track, missing controllers/configs/apps producers),
  Lane-2 manual ceremony recipe.
- [ ] O2 rewrite `publish-crds.yaml`: `runs-on: debian-slim`, mise scoped list
  + flux pin (lock entry, deliberate commit), podman login with authfile to
  docker config, push short-SHA tag + `latest`, valid `--revision`, canonical
  URL. No flux diff/apply; L6 never in CI.
- [ ] O3 verify + close: `bash -n`, yamllint workflow, python YAML parse, flux
  flags check; commits (doc + workflow, separate units); record outcome +
  pending (gateway unblock → first live push; REGISTRY_TOKEN secret existence
  is owner's runtime prerequisite, verify at push time).

## Scope constraints

Touch: `.forgejo/workflows/publish-crds.yaml`, `docs/conventions/oci-artifact-standard.md`,
`mise.toml`/`mise.lock` ONLY for the flux pin entry. Explicitly OUT: consumers
01-04 (intact, locked), gitless enablement, controllers/configs/apps producers,
gateway fix (other worktree), secrets creation (never handle values).

## Acceptance Criteria

- Workflow parses (bash -n + yamllint clean) and matches every normative rule
  of the new standard doc (auth, tags, revision, URL, runner).
- Standard doc merged on branch; consumers backlog pointer present.
- Live push explicitly recorded as pending-gateway, not as done.

## Applicable Checks

- `bash -n` + yamllint on workflow; python yaml.safe_load job list.
- `mise x <flux-pin> -- flux push artifact --help` flag check (offline-safe).
- `git status` shows only the touched surfaces above.
