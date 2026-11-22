# Komga — comics/manga reader (`media` namespace)

Self-hosted comics/mangas/BDs server (API, OPDS, Kobo Sync, KOReader Sync) over
the homelab library. **Reader only**: this slice serves `media/comics` and
`media/manga` read-only. No acquisition and no enrichment — both are phase 2.

- ODD: `odd/tasks/manga-comics-reader.md` (S1–S4, T1–T5).
- Verdicts and upstream evidence: `docs/research/manga-comics-lane.md`.

## Shape

| Piece | Value | Why |
|---|---|---|
| Vehicle | bjw-s `app-template` 5.3.0 via shared OCI pin | ADR-113: no upstream chart exists |
| Image | `gotson/komga:1.30.1` + index digest | re-read with `crane ls` / `crane digest` at authoring (2026-11-16); never `:latest` |
| Identity | `568:568`, `fsGroup 568`, `runAsNonRoot: true` | the image ships no `User:` and its docs say to pass `--user 1000:1000`; pod-level 568 IS the identity |
| Strategy | `Recreate` | RWO `/config` sqlite + RWO `qbittorrent-data` claim; a surge cannot attach either |
| `/config` | `longhorn-strict-local` 2Gi, `keep`, group `komga` | `database.sqlite` (libraries, read progress, users/API keys, thumbnails), `sessions.sqlite`, `tasks.sqlite`, Lucene index, logs |
| `/data/media/comics`, `/data/media/manga` | `subPath media/{comics,manga}` of `qbittorrent-data`, **read-only** | producer-owned volume (`storage-management.md` Q2); a reader that writes there breaks the *arr hardlink contract |
| Probes | `GET /` on 25600 | actuator exists upstream but every endpoint is role-gated (`health: roles: ADMIN`) → 401/403 unauthenticated; `GET /` is the honest "listener up" signal |
| Exposure | `komga.athanor.local` → `internal-gateway/websecure` only | family-internal service, no external gateway parent, no ExternalAuth (Komga has its own users and API keys; the reference client authenticates directly) |
| Egress | none | no komf/comictagger/Mylar in this slice; DNS inherited from the cluster-wide CCNP |

## Libraries: API-declared, not manifest-declared

Komga has no "declare libraries in config" surface (`komga.libraries-scan-startup`
only seeds a DB default on migration), but version 1.30.1 exposes
`POST /api/v1/libraries` (ADMIN). `mise run komga:bootstrap libraries` declares
the two libraries below once each, with `scanCbx: true`, `scanInterval: DAILY`
and `scanOnStartup: true`; a second run reports `library exists` and does not
mutate state. No UI clicking is needed.

| Library | Root folder (in-pod) | Claim path |
|---|---|---|
| `comics` | `/data/media/comics` | `qbittorrent-data` → `media/comics` |
| `manga` | `/data/media/manga` | `qbittorrent-data` → `media/manga` |

Two siblings, never nested: upstream forbids libraries whose root paths overlap
(any part), and a root of `media/` would also swallow `media/music`.

## Precondition (blocks the deploy, not the PR)

`media/comics` and `media/manga` must exist **inside** the `qbittorrent-data`
claim and be owned `568:568` **before** the first start. They are not created by
qBit's `init-data-dirs` (that only makes `torrents/{incomplete,complete}` and
`media`) and not by this manifest (a reader must not chown the library — the
writer owns it). With a missing dir the kubelet creates it `root:root` for the
subPath bind and uid 568 sees an empty, unreadable library. Seeding is a
human/ops step (T0): real comics/manga only, no placeholder files.

## Bootstrap credential and secrets

The first-run admin is claimed through `POST /api/v1/claim` (headers
`X-Komga-Email` and `X-Komga-Password`, no body) by
`mise run komga:bootstrap all`. The credential lives in the host-plane OpenBao
record `secret/data/host/agent/komga` (properties `email`, `password`),
inventoried in `docs/conventions/host-credential-standard.md` §6. It is a host
record, not a cluster payload: no `ExternalSecret`, no `security/` directory,
no entry in `contracts/contract.yaml` (ADR-111 D6), so
`validate-secrets-contract.sh` still expects zero references from this app.

The script reads the record with the cached 6h session child, passes headers to
curl over `--config -` on stdin and never prints, logs or stores the value.
The hash still lives in `database.sqlite`; a future API key for a mobile client
can be minted through the API with the same credential handling, not by clicking
in the UI.

## Backups

Longhorn daily snapshot + weekly S3 backup for the `komga` group, plus
`helm.sh/resource-policy: keep` on the claim. **The membership step is
imperative and not automated**: Longhorn does not copy a PVC label onto the
Volume, so after the first start

```sh
kubectl label volumes.longhorn.io <volume> -n longhorn-system \
  recurring-job-group.longhorn.io/komga=enabled
```

(resolving `<volume>` live from the claim) is what actually enrolls the volume.
Until that line runs, the jobs exist and protect nothing — the navidrome lane
learned this the hard way (`docs/conventions/longhorn-recurring-jobs.md` §Wiring).

## Observability

**Sin métricas por diseño.** Komga's actuator is exposed upstream
(`management.endpoints.web.exposure.include: "*"`) but every endpoint is
role-gated (`health: roles: ADMIN`, `configprops`/`env` too) and there is no
Prometheus registry — so no `/metrics` is expected, no `VMServiceScrape`, no
`athanor.io/metrics-scrape` on the Service and no `athanor.io/gateway` label.
Readiness/liveness go to `GET /`.

## Sizing / open items

- Resources are the **Pequeño** tier (200m/256Mi requests, 500m/512Mi limits).
  The container-aware JVM derives a small heap from the 512Mi limit; if the
  first real scan reports `OutOfMemoryError`, the knob is
  `JAVA_TOOL_OPTIONS=-Xmx<limit>` (upstream's own advice) or a Mediano bump —
  decided from metrics, not guessed here.
- `/config` at 2Gi carries the database **and** its thumbnails; re-check after
  the first full scan of both libraries.

## Phase 2 (out of this slice, recorded not forgotten)

komf (metadata fetcher, manual-first), comictagger (Job that writes tags), Mylar3
fork (acquisition), Suwayomi (manga acquisition). Verdicts, evidence dates and
the reasons for every rejection live in `docs/research/manga-comics-lane.md`.
