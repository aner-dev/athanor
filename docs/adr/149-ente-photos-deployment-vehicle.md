# ADR-149: Ente Photos Deployment Vehicle — bjw-s app-template

Status: Accepted
Date: 2026-11-24
Last Reviewed: 2026-11-24
Deciders: Aner
Technical Domain: Application Deployment / Chart Vehicle
Related ADRs: ADR-113, ADR-045, ADR-047, ADR-052, ADR-088, ADR-145

## Context

Self-hosted Ente Photos is being onboarded as an Android-only, Tailnet-only workload: encrypted photo blobs belong in `athanor-vault` (ADR-047), Postgres data and WAL go through CNPG with Barman as the sole PITR plane to `s3://athanor-backups/ente/`, and credentials are ESO/OpenBao references (ADR-088). The vehicle for its HelmRelease must be selected before storage, policy and secret shapes are authored, per the chart-vehicle decision order in `docs/conventions/chart-vehicle.md`.

ADR-113 (`docs/adr/113-chart-vehicle-default.md:3,13`) is `Proposed` and remains untouched: a vendor chart wins; with no vendor chart, use bjw-s `app-template`; raw manifests are allowed only for the CronJob/static-route class with a recorded reason. Ente's [official self-hosting Kubernetes guide](https://ente.com/help/self-hosting/guides/photos-k8s-helm) links a community-maintained chart, but that chart is not published by the software vendor and therefore does not satisfy ADR-113's "vendor chart" branch:

- Repository `l4gdev/helm-charts`, maintainer `L4G`; ArtifactHub API reports `repository.official: false` and `verified_publisher: true` — publisher identity verification is not vendor authorship. Chart `0.2.0` declares `appVersion: latest`; the chart-directory history has three versions and its last commit is dated 2026-05-04.
- [`values.yaml`](https://raw.githubusercontent.com/l4gdev/helm-charts/main/charts/ente-photos/values.yaml) sets `museum.image.tag` and `web.image.tag` to `latest` with no digest key, and accepts inline secrets. [`values.schema.json`](https://raw.githubusercontent.com/l4gdev/helm-charts/main/charts/ente-photos/values.schema.json) exposes `commonLabels`, `networkPolicy` and `metrics.serviceMonitor`. These conflict with ADR-045 label SSOT, standalone CiliumNetworkPolicy authoring under the ADR-081 Gates A/B/C, VM-native scraping, and the ESO/OpenBao secret boundary.
- The chart does support external Postgres via a CNPG `existingSecret`, external S3 for primary/derived/additional buckets with path-style addressing, `internal.admins`, `disableRegistration`, `apps.*` and `db.sslmode`. Those features are workload requirements, not evidence of a vendor-maintained chart, and they can be expressed in house-owned configMaps and values.

The house alternative is already pinned: `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:8,13,17` points at `oci://ghcr.io/bjw-s-labs/helm/app-template`, tag `5.3.0`, digest `sha256:0e13b145656490310ada364d8eb708e5f4f6384c7deb60d3f5f0fa56950ff63a`. `.agents/skills/app-template-workload/SKILL.md:18,21,27,33-37,50-57` restricts values to `controllers`, `defaultPodOptions`, `persistence`, `global`, `service` and `configMaps`; it forbids ingress/route, `networkpolicies`, `serviceMonitor`, `rawResources`, `secrets` and `serviceAccount`, requires real liveness/readiness endpoints, and defines a mandatory schema-diff/revalidation upgrade protocol for pin bumps. `apps/atuin/base/helm-release.yaml:1-14` is the envelope exemplar (HelmRelease `chartRef` to the shared OCIRepository, then `values:`).

## Decision

Use **bjw-s `app-template`** as the HelmRelease vehicle for self-hosted Ente Photos. The HelmRelease envelope references the shared pinned OCIRepository; the `values:` block is authored in the house subset (one controller per Museum and web component, pod defaults, persistence, `global`, `service`, `configMaps`), with exact image tags owned by the workload.

Explicitly classify the community-maintained Ente chart linked by Ente's official k8s guide as a **third-party chart, not a "vendor chart" under ADR-113**. Its `repository.official: false`, `L4G` maintainership, `latest` app/image tags without a digest, inline-secret acceptance, `commonLabels`, `networkPolicy` and `metrics.serviceMonitor` keys make it inadmissible as the vehicle; the decision does not forbid reading its source or values as documentation of Ente's config surface.

This is a **related-only** decision. It supersedes nothing: ADR-113 stays `Proposed`, ADR-145 stays `Accepted`, and ADR-045, ADR-047, ADR-052 and ADR-088 stay live. Reversal requires a future ADR that supersedes this record, never a status flip in this file.

### Considered options

| Option | Evidence | Verdict |
| --- | --- | --- |
| Vendor/native Ente chart | Ente's own k8s guide links `l4gdev/helm-charts`; no vendor-authored chart pin is available (ADR-113 `docs/adr/113-chart-vehicle-default.md:3,13`). | Not available — the ADR-113 vendor branch cannot be taken. |
| Community `ente-photos` chart `0.2.0` (`l4gdev/helm-charts`) | `repository.official: false`, `L4G` maintainer, `verified_publisher: true`; `appVersion: latest`; `museum.image.tag`/`web.image.tag` default `latest`, no digest key; inline secrets accepted; `commonLabels`, `networkPolicy`, `metrics.serviceMonitor` in the schema; last chart-dir commit 2026-05-04, three versions. | Rejected — third-party supply chain and four direct conflicts with house label, CNP, observability and secret contracts. Its external Postgres/S3, `internal.admins`, `disableRegistration`, `apps.*` and `db.sslmode` support does not change the vehicle verdict. |
| bjw-s `app-template` at the shared pin | Hard default for a chartless workload under ADR-113; OCI tag `5.3.0` + digest `sha256:0e13b145…ff63a`; constrained values subset, real probes, mandatory pin-upgrade protocol; exemplar at `apps/atuin/base/helm-release.yaml:1-14`. | Accepted. |
| Raw manifests (no HelmRelease) | ADR-113 permits raw only for CronJob/static-route workloads; Ente Photos is a long-running multi-component app. | Rejected — no recorded reason admissible for this class. |

## Consequences

### Positive

- The vehicle is the house-owned, digest-pinned chart; no third-party chart's release cadence or schema controls the deployment.
- `values:` stay inside the audited subset, so labels, policy, exposure, secrets and scraping keep their existing owners.
- Ente's actual configuration surface (S3 buckets and path style, `internal.admins`, `disableRegistration`, `apps.*`, `db.sslmode`) is still usable through house-owned configMaps and values.

### Negative / Trade-offs

- No third-party chart security SLA exists for Ente Photos: neither chart upgrades nor CVE response are inherited from a vendor or from `L4G`. Supply-chain trust rests on the shared app-template OCI pin and workload-owned images.
- The workload must hand-author resources the community chart would have rendered, and own their lifecycle; see the resulting shape below.
- Bumping the shared chart pin is not a local edit: the app-template upgrade protocol (schema diff, revalidation of every consumer, skill/snippet sync in the same change, single version at lane close) applies to this workload too.

### Resulting workload shape

- Hand-author Museum and web as separate app-template `controllers`, with real liveness/readiness endpoints and workload-owned exact image tags (no `latest`).
- Author `museum.yaml` as a house `configMaps` entry; keep credentials out of it and out of values.
- Author the CNPG `Cluster` separately on `longhorn-strict-local` — ADR-145 is `Accepted`, `longhorn-postgres` is retired, and Barman remains the sole Postgres backup plane.
- Project all sensitive material through ESO/OpenBao references per ADR-088; no inline secrets from the community chart pattern.
- Author a standalone `CiliumNetworkPolicy` through the ADR-081 Gates A/B/C workflow; never set `networkpolicies` in values.
- Expose the app Tailnet-only, with no public HTTPRoute.
- Add a `VMServiceScrape` (with the pod scrape label) if Museum or web actually exposes an endpoint; if none exists, record the absence rather than inventing a target.
- Label the namespace and pods from the Kustomization as ADR-045/ADR-052 SSOT, including the two-layer S3 labels for RustFS access.
- Removal of Ente Photos leaves these as separate resources to retire; there is no single third-party chart release to uninstall as an atomic cleanup.

### Reversal

This decision is reversible only by a future ADR that explicitly supersedes ADR-149 and flips this file's status under ADR-053 §2. Do not flip `Status:` in place and do not edit this Context, Decision or Consequences to pretend a different vehicle was chosen.

## Amendment 2026-11-25 — the browser client is out of scope

The envelope originally shipped two controllers. `ghcr.io/ente/web` is the Photos
client compiled for the browser; it is not an admin console, and it was removed
after the first live reconcile, for reasons that are properties of the artifact
rather than of this cluster:

1. **It cannot run under the namespace's Pod Security posture.** The image's
   entrypoint rewrites its own bundle (`/docker-entrypoint.d/90-replace-ente-env.sh`
   runs `sed -i` over `/out`) and therefore needs root, while `ente` enforces
   `pod-security.kubernetes.io/enforce: restricted`. The pod failed with
   `container has runAsNonRoot and image will run as root`. No chart value fixes
   that; it needs a differently built image.
2. **Its one differentiating feature does not work self-hosted.** Public album
   links depend on `apps.*`, which still points at the hosted Ente endpoints.
3. **The capability it was carried for is served better elsewhere.** Ente ships a
   desktop client (Linux/macOS/Windows) that accepts a custom server exactly like
   the Android app, and — unlike the web app — it performs the continuous
   one-way incremental export this repo's backup guide depends on for plaintext
   exports. "Have Ente on the laptop" is preserved; "have a browser tab" is not.

Consequence: one controller, one hostname (`ente-api.athanor.local`), no bucket
`cors.json` dependency for this slice, and one less surface in the identity-plane
contract. Reintroducing the browser client is a dependency change (build a
non-root image) with its own PR, not a value in this envelope.

### Why the browser build is the wrong shape for a self-hosted instance

The three reasons above are local to this deployment. The general one is about
what the artifact is *for*.

**It exists to solve a distribution problem we do not have.** Ente ships the
browser build so that a hosted instance can be used by people who will never
install anything: a link in a family email, a client on a locked-down work
laptop, a stranger following a shared album. Its design centre is "many users,
one URL, zero setup". A self-hosted instance of this size has the opposite
profile: one operator, one family, every device already trusted and already
reachable over the tailnet, and a client (the mobile app) that is not optional
because it holds the recovery key.

**Everything it offers beyond the app is hosted-coupled.** No-install access is
worth nothing when the endpoint is a private tailnet host that needs a client
certificate authority installed. Public album links — its one real feature the
app lacks — resolve through `apps.*`, and those keys still point at Ente's hosted
endpoints; making them work is a companion-endpoint slice, not a value in this
envelope. Strip the hosted differentiators and what remains is the same client in
a browser tab.

**Its costs are structural, its benefits are optional.** Keeping it means:

| Cost | Why it is not negotiable |
| --- | --- |
| A root-requiring image | The entrypoint rewrites its own bundle (`sed -i` over `/out`); `restricted` PSS refuses it, and the only fix is building a different image (dependency change) |
| A second hostname | Wildcard DNS matches one label, so it is a new route, a new identity-plane row, and one more live surface to keep classified |
| Bucket CORS | Browser uploads/downloads need `cors.json` on the shared vault bucket — a gate on the storage plane, for one accessory client |
| A second image to pin and re-audit | 92 MB, its own digest, its own root surface, on every bump |

Against that: a browser tab. The desktop client covers the same need, accepts a
custom server exactly like the app, and — unlike the web build — performs the
continuous one-way incremental export that `docs/guides/ente-backup-strategy.md`
depends on for plaintext exports.

**What we would be trading, stated plainly.** Not "the UI": the UI is the client
on the device. What is lost is one delivery channel (a tab), and what is kept is
the capability (Ente on a computer). When a delivery channel *is* the capability
— a person who cannot install an app at all — the desktop client is still the
answer, because it can run from a download without touching the cluster.

**Rule to revisit.** Bring the browser build back only when a real user cannot
install anything and cannot be handed the desktop binary, and then as its own
slice with all four costs paid explicitly: a non-root image built and pinned in
the registry, `apps.*` configured, bucket `cors.json` landed, and the route plus
identity-plane row classified. "It would be nice to open it in Firefox" is not
that trigger.

## Related ADRs

Related ADRs (all live; none superseded by this record):

- [ADR-113](113-chart-vehicle-default.md) — chart-vehicle rule; stays `Proposed`, related only.
- [ADR-045](045-SSOT-kustomization-labels.md) — labels come from the Kustomization, not `commonLabels`.
- [ADR-047](047-rustfs-s3-buckets-naming-convention.md) — encrypted blobs go to `athanor-vault`, backups to `athanor-backups`.
- [ADR-052](052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md) — two-layer S3 client labels on namespace and pods.
- [ADR-088](088-secret-payload-contract.md) — ESO/OpenBao payload shape; no inline secrets.
- [ADR-145](145-one-strict-local-stateful-storage-class.md) — `longhorn-strict-local` is the single stateful class; stays `Accepted`.

## References

- [Ente self-hosting photos Kubernetes guide](https://ente.com/help/self-hosting/guides/photos-k8s-helm)
- [Community chart Chart.yaml](https://raw.githubusercontent.com/l4gdev/helm-charts/main/charts/ente-photos/Chart.yaml), [values.yaml](https://raw.githubusercontent.com/l4gdev/helm-charts/main/charts/ente-photos/values.yaml), [values.schema.json](https://raw.githubusercontent.com/l4gdev/helm-charts/main/charts/ente-photos/values.schema.json); ArtifactHub API (`official: false`, `verified_publisher: true`) and commits API (2026-05-04, three versions)
- `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:8,13,17`
- `.agents/skills/app-template-workload/SKILL.md:18,21,27,33-37,50-57`
- `apps/atuin/base/helm-release.yaml:1-14`
