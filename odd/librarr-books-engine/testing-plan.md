# Workload conformance plan — librarr books acquisition writer

- **Feature:** `odd/tasks/librarr-books-engine.md`
- **Engine / pinned version:** librarr `v1.5.0`, image `ghcr.io/jeremiahm37/librarr:v1.5.0` (digest `sha256:adab7505c58dcbc536f66b23bf30cd02e3bd4abf8ae10875ab793c8b6536bfaf`)
- **Lane:** `L2-L3 local` — manifests, schema and namespace gates only; no live cluster, CNP datapath or ESO proof in this lane.
- **Intake:** deployment-intent block absent; evidence chain is the operator request in the feature doc L1–L3 and the upstream facts in §1.
- **Phase:** `post-exec full` — 2026-11-24 (written after the local gates were executed; no pre-exec skeleton is backfilled)

> Provenance: every assertion below was executed from this worktree on 2026-11-24. Results are transcribed from the recorded gate output; no live cluster, provider, credential or deployment result is claimed. `FILLED` is a shape verdict only.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | https://github.com/JeremiahM37/librarr (README, env table) | L1 | 2026-11-24 | `LIBRARR_SOURCES_PATH` takes precedence over URL/default/cache; default registry ships direct-source drivers; AA search blocked upstream since Aug 2026; auto-import to Calibre/ABS/Kavita/Komga. |
| F2 | https://api.github.com/repos/JeremiahM37/librarr/releases/latest | L1 | 2026-11-24 | `v1.5.0`, published 2026-11-05, MIT, non-prerelease. |
| F3 | https://github.com/gotson/komga (README + release 1.8.0) | L1 | 2026-11-24 | Komga reads CBZ/CBR/EPUB/PDF with an EPUB web reader; it is the reader, librarr is not. |
| F4 | `docs/adr/130-two-representations-per-work.md`, `docs/adr/133-acquisition-writers-and-read-only-readers.md`, `docs/guides/arr-stack-topology.md` (repo-local) | L2 | 2026-11-24 | Writer/reader split, shared `/data` hardlink contract, `books` library shape. |
| F5 | `apps/media/mylar3/**`, `apps/media/chaptarr/**`, `docs/conventions/kustomize-overlays.md`, `docs/conventions/namespace-contract.md` (repo-local) | L2 | 2026-11-24 | Envelope, overlay wiring, namespace-prefixed CNP mold used by this slice. |
| F6 | `docs/conventions/workload-conformance-standard.md` + `tests/conformance/workload-plan-TEMPLATE.md` (repo-local) | L2 | 2026-11-24 | Plan shape, class vocabulary and envelope decoupling rules. |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| Manifest render (base and production) | present | F4, F5 |
| Schema validation of rendered resources | present | F5, F6 |
| Namespace-label and canonical-selector contract | present | F5 |
| Family overlay wiring (single registration per layer) | present | F5 |
| Sources registry restriction (no direct-source drivers) | present | F1, F4 |
| Credential surface (no values in git) | present | F4, F5 |
| app-template chart value compatibility | present | F5 |
| Live CNP datapath (reciprocal qBit lane) | absent | F5 — needs a cluster; CNP preflight binary unavailable locally |
| ESO sync and live DNS resolution | absent | F4 — post-merge attestation |
| Hardlink behaviour on the shared claim | absent | F4 — needs the live node and real data |
| Longhorn snapshot actually firing | absent | F4 — post-merge attestation |
| Real grab, import and reader visibility | absent | F1, F3 — needs indexer, VPN and library content |

### Unverified surfaces

- Nothing here proves a torrent grab, a provider release, a hardlink, an ESO projection, a DNS answer or a Komga scan.
- The reciprocal qBit CNP lane and the Blocky mapping are authored in git; their live effect is a post-merge attestation.

## 3. Decoupling check

- **Fix locus of every assertion below:** rendered manifests, schema validators and static source inspection — never the live cluster envelope.
- **Envelope probes this plan is not repeating:** P1 `vmservicescrape`, P2 `vmprobe`, P3 `data-sources`, P4 `cnp-connectivity`, P5 `storage`, P6 `backup`, P7 `secrets`. None is claimed here.
- **Confirmed:** no row in §4 proves a cluster, CNP datapath, PVC binding, secret projection, backup or reader behaviour.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Do the base manifests render into a valid object set? | `kustomize build apps/media/librarr/base` | exit 0 | log-assert | L2-L3 local | F4, F5 | that the workload starts or that any value is correct at runtime. |
| W2 | Does the standalone production overlay render with its backup jobs? | `kustomize build apps/media/librarr/production` | exit 0 | log-assert | L2-L3 local | F5 | that a snapshot job ever fires. |
| W3 | Is librarr registered exactly once per layer in the family overlay? | `kustomize build apps/media/production` | exit 0 | log-assert | L2-L3 local | F5 | that Flux reconciles it or that the namespace pin lands as intended. |
| W4 | Are the rendered resources schema-valid? | `scripts/validate-kubeconform.sh apps/media/librarr apps/media/production` | PASS, 0 invalid | log-assert | L2-L3 local | F5 | CRD-level acceptance by a live API server. |
| W5 | Do the app-template values render against the pinned chart? | `helm template` with the HelmRelease `spec.values` and the cached 5.3.0 chart | exit 0, ConfigMap + PVC + Service + Deployment | log-assert | L2-L3 local | F5 | that the chart's runtime accepts the same keys (schema reviewed manually). |
| W6 | Is the diff free of whitespace errors? | `git diff --check` | exit 0 | log-assert | L2-L3 local | F6 | nothing about behaviour. |
| W7 | Are direct-source drivers absent from the authored registry? | hidden-aware grep over `apps/media/librarr` and `docs/research/librarr-integration.md` | 0 matches | log-assert | L2-L3 local | F1, F4 | that upstream cannot re-add them through a cached registry. |
| W8 | Is the credential surface free of values? | inspect authored diff for literal credentials/tokens | names and refs only | log-assert | L2-L3 local | F4, F5 | that ESO later projects them correctly. |
| W9 | Do the namespace labels satisfy the contract? | `scripts/check-namespaces.sh` | PASS | log-assert | L2-L3 local | F5 | that the live namespace carries them. |
| W10 | Is the reciprocal qBit ingress lane present and symmetric? | `rg` over both CNP files for the `librarr` peer on `:8080` | both ends name `librarr` | log-assert | L2-L3 local | F5 | that any packet is admitted (CNP preflight unavailable). |

**Run state:** W1–W10 were executed on 2026-11-24. W1–W3 exit 0; W4 `Valid 145 / Invalid 0 / Errors 0 (3 skipped)` over 8 overlays; W5 exit 0; W6 exit 0; W7 exit 1 (no matches); W8 no values; W9 PASS over 42 namespaces; W10 both ends present. W9's CNP-preflight half is unavailable locally (`cilium-dbg` missing).

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 10 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | live CNP datapath, ESO sync, DNS resolution, hardlink behaviour, Longhorn snapshot, real grab/import/reader visibility |
| Blocked assertions | no further assertion authored; live rows are post-merge attestations owned by the operator |
| Envelope verdict | `scripts/check-testing-contract.sh` → `INCOMPLETE` expected offline (2 PASS / 5 SKIP / 0 FAIL) |
| Pre-PR phase | `unverifiable + INCOMPLETE` → **INCOMPLETE, not a pass** |

The local slice is proven. That is not a deployment approval: librarr is authored, not reconciled.