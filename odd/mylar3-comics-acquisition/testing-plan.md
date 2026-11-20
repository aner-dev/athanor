# Workload conformance plan — Mylar3 cómics

- **Feature:** `odd/tasks/mylar3-comics-acquisition.md`
- **Engine / pinned version:** LinuxServer `lscr.io/linuxserver/mylar3:0.11.0`, index digest `sha256:1964a63fbb7f95e45923e74cf5174e78c8fda92f567f261e51bf8de535418a15` (`apps/media/mylar3/base/helm-release.yaml`, pending)
- **Lane:** `disposable-full` — CNP and Flux aggregator changes need the k3d disposable lane before merge; live remains post-merge.
- **Intake:** deployment-intent block absent; evidence chain is `odd/tasks/mylar3-comics-acquisition.md` L1–L4 plus the upstream/source links in §1.
- **Phase:** `T0 skeleton` — 2026-11-20 (written in the plan commit, before app execution).

## 1. Fetch log

Every assertion below will cite a row here. No row, no assertion.

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | https://docs.linuxserver.io/images/docker-mylar3/ | L1 | 2026-11-20 | Image `lscr.io/linuxserver/mylar3`, WebUI 8090, `/config`, `/comics`, `/downloads`, `PUID/PGID/UMASK`. |
| F2 | https://api.github.com/repos/MylarComics/mylar3/releases/latest | L1 | 2026-11-20 | Maintained fork `MylarComics/mylar3`, release `v0.11.0` published 2026-08-17. |
| F3 | https://hub.docker.com/v2/repositories/linuxserver/mylar3/tags/0.11.0 | L1 | 2026-11-20 | OCI index digest for the `0.11.0` tag; digest is index-level, not an authenticated manifest fetch. |
| F4 | https://raw.githubusercontent.com/Prowlarr/Prowlarr/develop/src/NzbDrone.Core/Applications/Mylar/Mylar.cs | L1 | 2026-11-20 | Prowlarr syncs indexers into Mylar as Torznab for torrent protocols. |
| F5 | https://raw.githubusercontent.com/MylarComics/mylar3/stable/mylar/torrent/clients/qbittorrent.py | L1 | 2026-11-20 | Mylar talks to qBittorrent WebUI API v2 using host/username/password; no qBit API key setting was observed. |
| F6 | https://mylar.nerdfirehurricane.com/docs/api/endpoints | L1 | 2026-11-20 | API is `GET /api?cmd=<endpoint>`; no dedicated health/readiness route verified. |
| F7 | `tests/conformance/workload-plan-TEMPLATE.md` + `docs/conventions/workload-conformance-standard.md` (repo-local) | L2 | 2026-11-20 | Plan shape, W#/fetch rules and the envelope/application decoupling boundary. |
| F8 | `apps/media/lidarr/base/helm-release.yaml` + `apps/media/radarr/base/networking/cnp.yaml` (repo-local) | L2 | 2026-11-20 | Repo pattern for app-template config PVC, shared `/data` mount and manager egress CNP. |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint | unknown | F6 |
| authenticated status/version endpoint (`getVersion` via `/api`) | unknown | F6 |
| self-hosted API schema (`/api?cmd=...`) | unknown | F6 |
| structured logs + settable level | unknown | F1, F6 |
| data model reachable over the API (providers/comics/issues) | unknown | F4, F6 |
| observable scan/refresh trigger | unknown | F6 |
| upstream test suite asserting the same thing | unknown | F2 |

## 3. Decoupling check

- **Fix locus of every future assertion:** Mylar3 configuration, data or docs — never the `k8s-envelope`.
- **Envelope probes this plan is not repeating:** P1 `vmservicescrape` (no scrape surface), P2 `vmprobe` (probe wiring), P3 `data-sources`, P4 `cnp-connectivity` (policy admission and route), P5 `storage` (PVC binding/mounts), P6 `backup` (Longhorn group membership), P7 `secrets` (no projected secret in this slice).
- **Confirmed:** no assertion will be placed here that belongs to P1–P7.

## 4. Assertions

_none yet (T0 skeleton). Full W# rows need the post-exec fetch pass and a lane that can reach the app: k3d `disposable-full` for pre-merge shape or `live` post-merge for real qBit/Prowlarr integration. No live result is claimed here._

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 0 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | all of §2 (T0 skeleton) |
| Blocked assertions | none authored yet |
| Envelope verdict (not this plan's) | `scripts/check-testing-contract.sh` → `INCOMPLETE` expected offline until a lane is declared |
| Pre-PR phase | `unverifiable + INCOMPLETE` → **INCOMPLETE, not a pass** |

> Next: after implementation, convert to `post-exec full` with fetched rows, answered census, W# assertions and an explicit verdict before `pr create`. `FILLED` is shape only; it never proves the app works.
