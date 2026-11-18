# OCI Artifact Standard (Flux + Forgejo registry)

**Status:** doctrine. **Decided:** 2026-10-12 (publish-crds investigation).
**Audience:** any agent editing `.forgejo/workflows/publish-*.yaml`, adding an OCI
producer, or consuming an OCI artifact. Read this whole file first.
**Canonical artifact today:** `oci://registry.athanor.local/athanor/crds`
(platform CRDs; sole live producer: `publish-crds.yaml`).

## WHY (the failure this replaces)

The old `publish-crds.yaml` was broken by design: `flux run login` does not
exist (no such command), it pushed to `forgejo.home.ar` (dead parking-IP host),
`aner/charts/platform-crds` (matches no naming convention), bare-SHA
`--revision` (invalid format), floating `:latest` only. Consumers pointed at a
third dead name (`forgejo.homelab.internal`). Three hostnames, zero working
pushes. This document is the single source that prevents the next rewrite from
re-inventing any of it.

## Normative rules

- **MUST:** registry host `registry.athanor.local` — the dedicated route the
  gateway exposes for the container registry
  (`apps/forgejo/base/networking/route-http-registry.yaml`). Verified live
  2026-10-12: both `registry.` and `forgejo.` return Envoy blanket-403 until the
  gateway track lands; the winner is picked by gateway intent, not probing.
- **MUST:** after a registry-host move, re-login on every consumer (workstations,
  host podman for runner jobs, flux/ORAS flows) — see `forgejo-registry` skill
  §Auth "Runner-job pulls (host podman)".
- **MUST:** repo layout `athanor/<name>` (`{registry}/{owner}/{image}` per
  [Forgejo docs](https://forgejo.org/docs/latest/user/packages/container/),
  owner = `athanor` org — consistent with `athanor/ci/*` runner images).
  NEVER `aner/charts/*` or any other layout.
- **MUST:** tag every push with the short Git SHA (`git rev-parse --short HEAD`)
  AND update the floating `latest` (two pushes, same content). NEVER
  floating-only tags — consumers and auditors need the immutable reference.
- **MUST:** `--source` = repo URL, `--revision` = `<branch>@sha1:<full-sha>`
  (e.g. `main@sha1:abc123...`). NEVER a bare SHA.
- **MUST:** `--reproducible` on manifest artifacts (identical content =
  identical digest, no phantom drift across re-pushes).
- **MUST:** auth via `flux push artifact --creds "$USER:$TOKEN"`.
  NEVER `flux run login` (nonexistent). NEVER a login step that assumes docker —
  CI jobs have no container runtime; `--creds` needs none. Podman nuance for
  workstation ceremony: `podman login` defaults to a non-docker authfile, so
  pass `--authfile ~/.docker/config.json` (or `REGISTRY_AUTH_FILE`) whenever a
  tool reads `~/.docker/config.json`.
- **MUST:** `runs-on: debian-slim` + the mise contract from
  [ci-workflow-standard](ci-workflow-standard.md) (sentinel, trust, scoped
  `--locked` list containing exactly the tools the job uses, `mise exec --`).
- **MUST:** a render check (`kustomize build <path>`) before the push —
  never publish what does not render.
- **NEVER:** print secrets. Job needs `REGISTRY_USER` + `REGISTRY_TOKEN`
  (Forgejo action secrets, `packages:write`) — their existence is the owner's
  runtime prerequisite, verified at push time, never by the agent.
- **NEVER:** tofu, flux apply/diff, or kubeconfig in producer jobs. L6 never
  runs in CI.

## Canonical pattern (copy-paste)

```yaml
runs-on: debian-slim
steps:
  - name: Checkout
    uses: actions/checkout@v4
    with:
      fetch-depth: 0

  - name: Setup mise toolchain
    run: |
      export ATHANOR_CI_GATE=1
      mise trust
      mise install --locked kustomize flux2

  - name: Render check (fail blocks publish)
    run: |
      export ATHANOR_CI_GATE=1
      mise exec -- kustomize build ./infrastructure/crds > /dev/null

  - name: Push OCI artifact (short-SHA + latest)
    run: |
      export ATHANOR_CI_GATE=1
      SHA_TAG="$(git rev-parse --short HEAD)"
      for TAG in "$SHA_TAG" latest; do
        mise exec -- flux push artifact "oci://registry.athanor.local/athanor/crds:${TAG}" \
          --path="./infrastructure/crds" \
          --source="${{ github.server_url }}/${{ github.repository }}" \
          --revision="main@sha1:${{ github.sha }}" \
          --reproducible \
          --creds "${{ secrets.REGISTRY_USER }}:${{ secrets.REGISTRY_TOKEN }}"
      done
```

## Consumption (when gitless activates)

- `OCIRepository` with `url: oci://registry.athanor.local/athanor/<name>`,
  `ref.tag` pinned, **plus digest pin** (precedent: app-template
  `repository-oci.yaml` pins tag + `sha256:`). Floating `latest` is for
  humans; Flux pins digests.
- Producer URL and consumer URL may differ in host/route ONLY while pointing
  at the same backing store (e.g. workstation ceremony via `localhost:3000`
  below) — artifacts are content-addressed; the digest is the identity.

## Manual ceremony (user-executed, until gateway unblocks https pushes)

Workstation with flux CLI + a registry token, via the existing direct access
(port-forward or LAN route that bypasses the broken gateway L7):

```bash
flux push artifact oci://localhost:3000/athanor/crds:$(git rev-parse --short HEAD) \
  --path=./infrastructure/crds \
  --source="$(git config --get remote.origin.url)" \
  --revision="main@sha1:$(git rev-parse HEAD)" \
  --reproducible \
  --insecure-registry \
  --creds "<user>:<token>"
```

Same backing store as the canonical URL; no doctrine change needed.

## Reserved names (dormant — no producers, no consumers live)

| Artifact | Canonical URL | State |
|---|---|---|
| `crds` (platform CRDs) | `oci://registry.athanor.local/athanor/crds` | LIVE producer (`publish-crds.yaml`); consumption dormant |
| `controllers` | `oci://registry.athanor.local/athanor/controllers` | Sketch only (`02-controllers-oci.yaml`, commented out, dead hostname) |
| `configs` | `oci://registry.athanor.local/athanor/configs` | Same (`03-configs-oci.yaml`) |
| `apps` | `oci://registry.athanor.local/athanor/apps` | Same (`04-apps-oci.yaml`) |

`clusters/athanor/sources/kustomization.yaml` lists the four OCI sources
(crds, controllers, configs, apps) commented out, on their stale hostnames,
until the gitless track owns them — do not half-update dormant files.

## Explicitly out of scope

- Enabling OCI consumption (the gitless track, separate task).
- Producers for controllers/configs/apps (do not exist).
- The gateway https unblock (other worktree) — live pushes pend it.
- Signing (cosign) — revisit when artifacts carry workloads, not CRDs.

## References

- Upstream: https://fluxcd.io/flux/cmd/flux_push_artifact/ (auth, flags, SHA-tag convention)
- Upstream: https://fluxcd.io/flux/cheatsheets/oci-artifacts/ (producer/consumer wiring)
- Upstream: https://forgejo.org/docs/latest/user/packages/container/ (naming, login)
- Gateway intent: [route-http-registry](../../apps/forgejo/base/networking/route-http-registry.yaml)
- Dormant consumers: the four OCI sources deregistered in `clusters/athanor/sources/kustomization.yaml`
- Digest-pin precedent: app-template `repository-oci.yaml`
- Tracker: `odd/tasks/oci-publish-crds.md`
