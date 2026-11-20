# Workload conformance plan — Mylar3 cómics

- **Feature:** `odd/tasks/mylar3-comics-acquisition.md` (S4; T4 plan half)
- **Engine / pinned version:** LinuxServer `lscr.io/linuxserver/mylar3:0.11.0`, OCI index digest `sha256:1964a63fbb7f95e45923e74cf5174e78c8fda92f567f261e51bf8de535418a15` (`apps/media/mylar3/base/helm-release.yaml`; F9)
- **Lane:** `disposable-full` — declared as the pre-PR k3d moment for the port-forward reads below; not exercised while writing this plan
- **Intake:** deployment-intent block absent; evidence chain is `odd/tasks/mylar3-comics-acquisition.md` L1–L4, the F1–F8 targets fixed in the earlier skeleton, and the implemented repo-local files read as F9
- **Phase:** `post-exec full` — 2026-11-20 (filled after implementation, before `pr create`)

> **Provenance.** This is the post-exec fill of the plan committed in `16de8b1d`; the earlier skeleton phase remains that commit's history, not a retroactive run record. No live cluster, no kubeconfig, no provider tick, no VPN and no qBit/Prowlarr credentials were available or used. No W# was executed: every command below is a declaration, and no probe, pod, CNP, PVC or backup state was observed. The declared `disposable-full` and `live` lanes are future moments, not evidence of a run.

## 1. Fetch log

Every assertion below cites a row here. No row, no assertion.

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | https://docs.linuxserver.io/images/docker-mylar3/ | L1 | 2026-11-20 | Image `lscr.io/linuxserver/mylar3`, WebUI 8090, `/config`, `/comics`, `/downloads`, `PUID/PGID/UMASK`. |
| F2 | https://api.github.com/repos/MylarComics/mylar3/releases/latest | L1 | 2026-11-20 | Maintained fork `MylarComics/mylar3`, release `v0.11.0` published 2026-08-17. |
| F3 | https://hub.docker.com/v2/repositories/linuxserver/mylar3/tags/0.11.0 | L1 | 2026-11-20 | OCI index digest for the `0.11.0` tag; digest is index-level, not an authenticated manifest fetch. |
| F4 | https://raw.githubusercontent.com/Prowlarr/Prowlarr/develop/src/NzbDrone.Core/Applications/Mylar/Mylar.cs | L1 | 2026-11-20 | Prowlarr syncs indexers into Mylar as Torznab for torrent protocols. |
| F5 | https://raw.githubusercontent.com/MylarComics/mylar3/stable/mylar/torrent/clients/qbittorrent.py | L1 | 2026-11-20 | Mylar talks to qBittorrent WebUI API v2 using host/username/password; no qBit API key setting was observed. |
| F6 | https://mylar.nerdfirehurricane.com/docs/api/endpoints | L1 | 2026-11-20 | API is `GET /api?cmd=` followed by an endpoint name; no dedicated health/readiness route verified. |
| F7 | `tests/conformance/workload-plan-TEMPLATE.md` + `docs/conventions/workload-conformance-standard.md` (repo-local) | L2 | 2026-11-20 | Plan shape, W#/fetch rules and the envelope/application decoupling boundary. |
| F8 | `apps/media/lidarr/base/helm-release.yaml` + `apps/media/radarr/base/networking/cnp.yaml` (repo-local) | L2 | 2026-11-20 | Repo pattern for app-template config PVC, shared `/data` mount and manager egress CNP. |
| F9 | `apps/media/mylar3/base/helm-release.yaml` + `apps/media/mylar3/base/networking/cnp.yaml` + `apps/media/production/kustomization.yaml` + `apps/media/mylar3/base/README.md` (repo-local) | L2 | 2026-11-20 | Implemented shape: tag+digest pin, `PUID/PGID/UMASK`, `ENABLE_META=false`, declared root `GET /` httpGet probes, `/config` plus one `/data` mount with no `subPath`, egress peers qBit `:8080` / Prowlarr `:9696` / gost `:8888`, and the `../mylar3/base` adoption in the production Kustomization. Declaration only: no probe execution or app state was observed. |

F1–F8 are the targets fixed before execution and fetched for the feature on 2026-11-20; F9 is the repo-local read of the implemented paths in this fill. No external source was re-fetched and no new URL is claimed here.

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| dedicated health / readiness endpoint | absent | F6 — no dedicated route verified; F9 declares only a root `GET /` httpGet probe, which is an HTTP answer, not an application-health surface. |
| authenticated status/version endpoint (`getVersion` via `/api`) | present | F6 — the command API is `GET /api?cmd=` plus an endpoint name; `getVersion` is the upstream evidence named for this slice. |
| self-hosted API surface (`/api?cmd=...`) | present | F6 — command-style API documented for this build; no OpenAPI/Swagger document is asserted. |
| LSIO env + volume contract (`PUID`/`PGID`/`UMASK`, `/config`, `/comics`, `/downloads`) | present | F1 — image docs name the env and paths; F9 records which of them this slice actually mounted and set. |
| Prowlarr Torznab indexer sync | present | F4 — Prowlarr's Mylar application syncs Torznab indexers for torrent protocols. |
| qBit WebUI API v2 download-client integration | present | F5 — Mylar speaks WebUI API v2 to qBit with host/username/password configured in the app. |
| implemented WebUI-root probe/env wiring in the repo | present | F9 — `GET /` liveness/readiness and `ENABLE_META=false` are declared in the manifests; the declaration exists, but no probe has run in this plan. |

### Unverified surfaces

- **Structured logs and a settable level.** No fetched source names a log format, field or level knob for this pin. No `log-assert` row is authored.
- **A self-describing data model reachable over the API.** F4 and F6 establish the Torznab sync and the command API, not an enumerable providers/comics/issues resource. No such path is guessed.
- **An observable scan/refresh trigger.** No fetched source names a command or endpoint whose effect can be read from outside the process. No `lane-mutation` row is authored.
- **An upstream test suite or CI job asserting the same behaviour.** F2 is a release record, not a test suite; no upstream `tests/` tree was fetched for this plan, so a red row has no upstream authority to compare against.
- **The exact `getVersion` response body and any auth requirement.** F6 names the command form, not the payload or a gate. W2 checks a 2xx and a version string only.
- **UI field labels and the direction of Torznab sync.** F4/F5 describe the integration, not the build's settings labels or whether Prowlarr pushes or Mylar pulls. Operator attestation is used; no env var or URL is guessed from it.
- **Dedicated health route existence beyond F6's negative finding.** `absent` above means no fetched source names one, not that every possible route was probed.

## 3. Decoupling check

- **Fix locus of every assertion below:** Mylar3's own configuration, data, UI entries or docs — an app-side qBit/Prowlarr setting, a comic location typed into the UI, or an upstream API behaviour. None is fixed by editing a chart value, CNP, PVC/StorageClass, scrape shape, `ExternalSecret` or backup lane.
- **Envelope probes this plan is not repeating:** P1 `vmservicescrape` (no scrape surface here), P2 `vmprobe` (probe wiring), P3 `data-sources` (no series from this app), P4 `cnp-connectivity` (policy admission and route to qBit/Prowlarr/gost), P5 `storage` (claim binding and mounts), P6 `backup` (snapshot freshness), P7 `secrets` (no projected secret in this slice). Where an assertion names `:8080` or `:9696`, P4 owns whether the packet is admitted; W3/W4 own only the application-visible result.
- **Confirmed:** no row asserts a pod `Running` status, an IP address, a probe's green result, CNP admission, PVC binding, storage/backup state or secret projection. A red W# would not be repaired in the `k8s-envelope`; if it were, it would belong to P1–P7 and would be deleted from this plan.

## 4. Assertions

All rows are declarations from the fetches above. None has been executed; §5 records each as `not-run`.

| W# | business question | command | expected | class | lane | fetch | cannot prove |
|---|-------------------|---------|----------|-------|------|-------|--------------|
| W1 | Does the Mylar3 WebUI answer over the stable in-cluster Service at the documented root? | `kubectl -n media port-forward svc/mylar3 18090:8090 >/dev/null 2>&1 & pf=$!; sleep 3; curl -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18090/; kill "$pf"` | HTTP `200` or an acceptable `3xx` login redirect; no other status code | api-read | disposable-full | F1,F6,F9 | Only that an HTTP answer exists at `/`; not application state, not the declared probe's result, and not the CNP or claim half (P4/P5) |
| W2 | Does the pinned build report its version through the documented command API? | `kubectl -n media port-forward svc/mylar3 18090:8090 >/dev/null 2>&1 & pf=$!; sleep 3; curl -fsS -w '\n%{http_code}\n' 'http://127.0.0.1:18090/api?cmd=getVersion'; kill "$pf"` | curl exit 0, a body naming `0.11.0`, and trailing status `200` | api-read | disposable-full | F6 | Not the exact schema of the response, any auth gate on that endpoint, or that the image digest matches the tag without a registry check (F3) |
| W3 | Does the qBit download client configured in the UI actually create a comics grab through WebUI API v2? | `kubectl -n media port-forward svc/mylar3 18090:8090` (operator keeps the session open while recording the attestation) | `attested (who, when)`: one test grab created through qBit WebUI API v2 on `:8080` is visible in qBit; no credential value is pasted or printed | human-attest | live | F5 | No qBit credentials or provider tick exist in this slice; the UI entry and qBit-side result are operator-observed, never agent-observed green, and P4 owns the `:8080` policy admission |
| W4 | Does Prowlarr's Mylar application expose Torznab indexers to this Mylar3 instance? | `kubectl -n media port-forward svc/mylar3 18090:8090` (operator keeps the session open while recording the attestation) | `attested (who, when)`: the app shows Torznab indexers synced for torrent protocols with the comics category mapped to Prowlarr `:9696` | human-attest | live | F4 | No Prowlarr credentials or ticked indexer exist in this slice; the sync is operator-observed, never an agent green, and P4 owns the `:9696` policy admission |
| W5 | Does the app's own comic location and completed-download setting match the paths this slice declared? | `kubectl -n media port-forward svc/mylar3 18090:8090` (operator keeps the session open while recording the attestation) | `attested (who, when)`: Mylar3 settings show comic location `/data/media/comics` and completed folder `/data/torrents/complete`; no secret value is displayed | human-attest | live | F1,F9 | Not that the paths resolve to one filesystem or that a hardlinked import happened (P5 holds mounting); exact UI field labels were unverified in §2, so the comparison is the operator's |

## 5. Run state

No command in §4 was run while writing this plan. Every assertion below is `not-run`; no `attested (who, when)` record exists yet.

- W1: `not-run` — no cluster or kubeconfig in this slice.
- W2: `not-run` — no cluster; the `getVersion` payload and auth behaviour remain unverified (§2).
- W3: `not-run` — no qBit credentials and no provider tick; operator attestation outstanding.
- W4: `not-run` — no Prowlarr credentials and no indexer ticked; operator attestation outstanding.
- W5: `not-run` — no cluster and no operator UI session; operator attestation outstanding.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Pre-PR phase | `unverifiable` + `INCOMPLETE` → **INCOMPLETE, not a pass** |
| Assertions | 0 passed / 0 failed / 5 not-run |
| Unverifiable surfaces | structured logs and settable level, API-visible data model, observable scan/refresh trigger, upstream test suite, `getVersion` payload/auth, UI field labels and Torznab sync direction; all listed in §2's Unverified surfaces |
| Blocked assertions | W1–W5: no lane ran, so all five are `not-run`; W3/W4 additionally need operator-configured qBit/Prowlarr credentials and a provider decision, and W5 needs an operator UI session |
| Envelope verdict | `scripts/check-testing-contract.sh` → not run in this plan-only slice; `INCOMPLETE` expected offline until the parent declares a lane |

`FILLED` is shape only. `scripts/check-workload-plan.sh` exit 0 means this file is in `post-exec full`, has answered census cells and filled, consecutive W# rows with valid fetch citations; it does **not** prove that a command runs, that an `expected` value is right, that the rows are decoupled from P1–P7, or that any assertion was executed. The workload verdict stays `unverifiable` and the pre-PR pair stays `INCOMPLETE` regardless of that shape verdict.
