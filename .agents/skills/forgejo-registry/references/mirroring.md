# Upstream Mirroring Procedures (flux-mirror)

Doctrine: `docs/conventions/oci-mirror-standard.md` (what/when to mirror,
layout, semver+limit, drift-gating). This file is hands-on: config, dry-run,
schedules, mirror-specific failures. Registry access/auth/troubleshooting
basics live in `SKILL.md` and sibling references — not repeated here.

## The one list (`mirrors/configs/upstream.yaml`)

```yaml
apiVersion: mirror.plugin.fluxcd.io/v1beta1
kind: Config
charts:            # HTTP/S sources only (pascaliske, longhorn, stakater, ...)
  - name: reloader
    source: https://stakater.github.io/stakater-charts
    destination: oci://registry.athanor.local/athanor/charts
    version: ">=2.0.0"
    limit: 2
artifacts:         # OCI-to-OCI (ghcr.io, quay.io charts/images we consume)
  - source: ghcr.io/bjw-s/helm/app-template
    destination: registry.athanor.local/athanor/charts/app-template
    selector:
      semver: ">=3.0.0"
      limit: 2
hosts:
  - host: registry.athanor.local
    username: ${REGISTRY_USER}
    credential:
      value: ${REGISTRY_TOKEN}
```

Rules enforced at review: canonical host, `athanor/<name>` layout, semver
range (never exact), limit set, `${REGISTRY_USER}`/`${REGISTRY_TOKEN}` only.
The retired keda seed (`keda-http-mirror.yaml`) violates all four — template
from here, never from it.

## Dry-run before every merge (no exceptions)

```bash
# ephemeral binary, nothing installed (pin per standard for real runs)
podman run -i --rm --network host \
  ghcr.io/fluxcd/flux-mirror:v0.9.0 \
  sync - --dry-run --no-progress -o yaml < mirrors/configs/upstream.yaml
```

Read the rows: `would-copy` (will land), `would-overwrite` (tag mutated —
investigate, never blanket `--overwrite`), `failed` (plan error, entry name
in the message). Exit 0 with would-rows is the normal green.

## Schedules (shapes, not applied here)

- **Steady state:** in-cluster CronJob (`flux-system`, `0 */6 * * *`,
  `concurrencyPolicy: Forbid`, image pinned by digest, ConfigMap-mounted
  config, Secret-derived env, minimal RBAC for the credential Secret).
  Destination canonical https.
- **Gateway-down interim:** same CronJob against direct Service DNS over
  ClusterIP HTTP with `--insecure` (documented exception, same backing
  store) — OR park syncing until healed. Never invent a third URL.
- **CI dry-run SIGNAL (optional, later):** scheduled workflow running the
  dry-run above for plan visibility; needs destination reads, so it shares
  the gateway fate — do not build it until the canonical path answers.

## Mirror-specific failures

- **Entry `failed` at plan time** (`ListTags` rejected, DNS, 403): source or
  destination unreachable — check gateway status first (triage in SKILL.md),
  then source repo renames (stakater-style moves happen).
- **Row `drifted` (exit 2):** destination content differs under the same tag —
  upstream mutated a tag. Alert, investigate, `--overwrite` only as deliberate
  repair with the digest recorded.
- **`signature-too-new` skips:** cosign `minAge` deferral, not an error —
  resolves on next schedule.
- **401 on destination:** PAT scope (`write:package`) or org membership, same
  as any push (SKILL.md auth).
- **Workstation ad-hoc syncs:** same binary via podman as above (no plugin
  install needed); never `--overwrite` ad-hoc.
