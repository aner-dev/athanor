# portfolio-site — operator README (ADR-074 exit contract)

Static portfolio site for `portfolio.athanor.fyi`. T3 skeleton: templates +
route structure for the frozen map (`docs/portfolio/content-spec.md` §1);
real copy lands in T9 (`TODO-T9` markers).

## What it does

Bakes the Zola source in this directory into static HTML and serves it as a
read-only public site. Stateless: content files baked into the image, no PVC,
no datastore.

## Resources (per `docs/conventions/hardware-limits.md`)

Static file server — smallest tier is ample. Declared for the T4 HelmRelease:

```yaml
resources:
  requests:
    cpu: 50m      # hardware-limits.md: Nano, <1% of 8000m available
    memory: 64Mi  # hardware-limits.md: Nano, <1% of 28 GB available
  limits:
    cpu: 100m     # hardware-limits.md: Nano cap
    memory: 128Mi # hardware-limits.md: Nano cap
```

## How to run

Local preview (needs the pinned Zola binary, see `AGENTS.md`):

```sh
cd src/portfolio-site && zola serve
```

Image build (no push — push rides CI/human):

```sh
podman build --format oci -t portfolio-site:dev .
```

Pending push (NOT executed in T3):

```sh
podman tag portfolio-site:dev registry.athanor.local/athanor/portfolio-site:0.1.0
podman push registry.athanor.local/athanor/portfolio-site:0.1.0
```

Confirmed host per `oci-artifact-standard` + forgejo-registry skill:
`registry.athanor.local`, layout `athanor/<name>` (`forgejo.athanor.local:3000`
and `aner/…` are dead/pre-convention names — never use). Push NOT executed in
T3; record the returned digest into `apps/portfolio-site/base/helm-release.yaml`
(`image.digest`) at push time.

## Image references (digest-pinned)

| Stage | Reference | Digest |
|---|---|---|
| Build | `ghcr.io/getzola/zola:v0.23.6` | `sha256:722c7af3c6a7c0ccc37f01d85d47ee3e8b53ea6399f2b7dd7f9b82af7624fd61` |
| Runtime | `ghcr.io/static-web-server/static-web-server:2` | `sha256:94618e3d17802265a21926217e6f9e7832b311b6fbf5933684001739fafed06a` |

Zola publishes no `latest` tag — the version pin is a correctness requirement,
not a preference. Tarball cross-check: musl
`sha256:7d77a4220a4f699cba2fc0e0c7859f780e887e269159ad4fab90e11ea16c906f`,
gnu `sha256:8f5132b3522412d04e395e0b25f6d68613ad272a873e54a2b3ebf664873024a4`
(release `v0.23.6` asset digests).
