# Librarr (books acquisition writer)

Owns monitoring, search and import for `media/books`. This is **the writer**,
not a reader (ADR-133): the reading surface stays Komga. Librarr exposes an
OPDS catalog of its own, but this slice does not make it the reading product;
the intended flow is acquisition/import here, then reading in Komga.

Envelope contract: `odd/tasks/librarr-books-engine.md` T1–T3, S4–S5. No live
cluster, no provider/VPN change and no secret material were touched.

## Envelope

- **Image:** `ghcr.io/jeremiahm37/librarr:v1.5.0`, OCI index digest
  `sha256:adab7505c58dcbc536f66b23bf30cd02e3bd4abf8ae10875ab793c8b6536bfaf`
  (read with `crane digest` at authoring time). Never `:latest` or `canary`.
- **Chart:** no native chart → bjw-s app-template 5.3.0 from the shared OCI
  pin (ADR-113/ADR-066 CRD class 3).
- **WebUI/API:** `:5050` via ClusterIP Service `librarr`. `GET /api/health`
  is the unauthenticated liveness/readiness route declared in the image's
  OpenAPI document; it is a real process signal, not an app-state assertion.
- **Identity:** image `User: librarr` is uid 1000 in the image, but the pod
  overrides it to the fleet's `568:568` so it can write the shared claim.
  Rootfs is read-only with `/tmp` as an emptyDir.
- **Exposure:** internal-only HTTPRoute `librarr.athanor.local` on
  `internal-gateway` (kube-system). No external gateway, no LB, no public
  name. Blocky `customDNS` maps this hostname to the internal-gateway VIP in
  `infrastructure/controllers/extended/networking/blocky/base/config.yaml`.

## Sources registry (the load-bearing control)

`configMaps.sources` renders a ConfigMap mounted read-only at
`/etc/librarr/sources.json`, selected with `LIBRARR_SOURCES_PATH`. The image
resolves sources in the order PATH → URL → embedded defaults, and PATH wins,
so the upstream default endpoint list is never loaded. The JSON contains only
one driver key (`prowlarr`) with Torznab and Newznab protocols; no other
search source is declared, and no CSV-import surface is enabled. Prowlarr
itself is configured through `PROWLARR_URL` + `PROWLARR_API_KEY`, not through
the registry — the registry's job here is fail-closed omission of every other
driver. See `docs/research/librarr-integration.md`.

## Credentials

Only references, never values:

| Env | Source |
| --- | --- |
| `PROWLARR_API_KEY` | existing ESO Secret `prowlarr-secrets`, key `API_KEY` (`apps/media/base/security/external-secret.yaml`) |
| `QB_USER` | existing ESO Secret `qbittorrent-secrets`, key `QBIT_USERNAME` (`apps/media/qbittorrent/base/security/external-secret.yaml`) |
| `QB_PASS` | existing ESO Secret `qbittorrent-secrets`, key `QBIT_PASSWORD` (same manifest) |

No new ExternalSecret is authored: ADR-088 requires a contract payload, and
`contracts/contract.yaml` is outside this slice's edit surface. All three
target Secrets already exist in `media`; a `secretKeyRef` to an unsynced
Secret would park the pod in `CreateContainerConfigError`, so verify ESO is
Ready before enabling the release.

## Storage

- `/config` is a 2Gi `longhorn-strict-local` RWO PVC holding `librarr.db`
  (library graph, wanted list, requests, users, settings), with
  `helm.sh/resource-policy: keep`. It carries the `librarr` RecurringJob
  group label as intent; the imperative Volume label must still be applied
  before any job protects it (`base/storage/recurring-jobs.yaml`).
- The shared `qbittorrent-data` claim is mounted **once** at `/data`, with no
  `subPath`. `IMPORT_MODE=hardlink` plus one vfsmount keeps `link(2)` from
  `/data/torrents/complete` into `/data/media/books` from returning EXDEV.
- The init container creates only `/data/media/books` and `/data/incoming`
  with `568:568`; it does not recursively chown existing library bytes.

## Network

`networking/cnp.yaml` selects `app.kubernetes.io/name=librarr` with
namespace-prefixed peer selectors. Ingress: gateway `ingress` entity and the
`media` family on 5050. Egress: Prowlarr 9696 and qBittorrent 8080 only. No
world lane, no `toFQDNs`, no DNS block and no metrics lane. Tracker egress
stays Prowlarr's; DNS is inherited from `ccnp-global-dns-egress`.

Two reciprocal halves are NOT in this slice's edit surface and are tracked as
blocker/human steps:

1. `apps/media/qbittorrent/base/networking/cnp.yaml` needs an explicit
   `librarr → :8080` ingress lane (that CNP enumerates callers). Without it
   the grab is `POLICY_DENIED` even though this pod's egress allows it.
2. Blocky `customDNS` needs one `librarr.athanor.local` entry for the route
   to resolve from the Tailnet.

## Operator steps (post-merge, after the provider/VPN gates)

1. Confirm the three ESO targets are synced in `media` (names and keys only;
   never read or print values).
2. Create the qBittorrent category `books` with save path
   `/data/torrents/complete`; verify it in the WebUI before enabling grabs.
3. In Prowlarr, add Librarr as a Torznab/Newznab application and map the
   books categories. Prowlarr's existing family CNP lane already admits
   `:9696`; no duplicate rule is added here.
4. Apply the Longhorn Volume label for group `librarr` after resolving the
   live volume from the claim; do not call the volume protected before a job
   is seen firing.
5. The two reciprocal items above are already wired in this slice: the qBit
   CNP ingress lane for `librarr:8080` and the Blocky `customDNS` mapping.
   Reading stays in Komga; a Komga scan trigger from Librarr would need its
   own CNP rule pair and is deferred.

## Non-goals

No direct-source drivers, no CSV import surface, no metadata-writer
authority inside library objects, no external exposure, no new namespace, no
new secret payload, no live-cluster mutation, no commit or push.
