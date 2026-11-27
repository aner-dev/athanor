# Workload conformance plan — third Komga library (`ebooks`)

- **Feature:** `odd/tasks/komga-ebooks-library.md`
- **Engine / pinned version:** existing Komga deployment in `apps/media/komga/base/helm-release.yaml` (bjw-s app-template `5.3.0` envelope); no new engine introduced.
- **Lane:** `L2-L3 local` — manifests, bootstrap suites and schema gates only; no live API scan or Kubernetes API in this lane.
- **Intake:** deployment-intent block absent; evidence chain is the operator request in the feature doc L1–L2 and the upstream/local facts in §1.
- **Phase:** `post-exec full` — 2026-11-24 (written after the local gates were executed; no pre-exec skeleton is backfilled)

> Provenance: every assertion below was executed from this worktree on 2026-11-24. No live cluster, Komga API, credential or reader result is claimed. `FILLED` is a shape verdict only.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | https://github.com/gotson/komga (README, release 1.8.0) | L1 | 2026-11-24 | Komga reads CBZ/CBR/EPUB/PDF with an EPUB web reader; a third library needs no new workload. |
| F2 | https://komga.org/docs/introduction/ | L1 | 2026-11-24 | Libraries are declared per content type; the reader is shared across libraries. |
| F3 | `docs/adr/130-two-representations-per-work.md` (repo-local) | L2 | 2026-11-24 | EPUB is the working representation, PDF archival; no conversion is introduced. |
| F4 | `docs/til/2026-11-17-komga-double-volume-entry.md`, `docs/guides/arr-stack-topology.md` (repo-local) | L2 | 2026-11-24 | Single `qbittorrent-data` volume entry; consumer mounts are `readOnly: true` subPaths. |
| F5 | `scripts/komga-bootstrap.sh`, `tests/scripts/test-komga-bootstrap*.sh`, `mise.toml` (repo-local) | L2 | 2026-11-24 | Libraries are API-declared; scan flags are per library; the suite asserts exact library state. |
| F6 | `docs/conventions/workload-conformance-standard.md` + `tests/conformance/workload-plan-TEMPLATE.md` (repo-local) | L2 | 2026-11-24 | Plan shape, class vocabulary and envelope decoupling rules. |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| Manifest render with three read-only mounts in one volume entry | present | F4, F5 |
| Bootstrap declaration of the third library | present | F5 |
| Scan-flag shape per library (EPUB/PDF on, CBZ off) | present | F5 |
| No-conversion invariant | present | F3, F5 |
| Family overlay wiring and backup group comment | present | F4 |
| Schema validation of rendered resources | present | F6 |
| Live Komga API registration | absent | F2, F5 — bootstrap suite runs against a fake API |
| Real EPUB/PDF readability in the web reader | absent | F1 — needs content and a browser |
| Seeded `media/books/ebooks` at 568:568 | absent | F4 — operator/writer step |

### Unverified surfaces

- Nothing here proves that Komga accepted the third library, that a book renders, or that the directory exists with the right ownership.
- The fake API proves declaration payloads and idempotency only.

## 3. Decoupling check

- **Fix locus of every assertion below:** rendered manifests, bootstrap script behaviour against a fake API, and static source inspection — never the live cluster envelope.
- **Envelope probes this plan is not repeating:** P1 `vmservicescrape`, P2 `vmprobe`, P3 `data-sources`, P4 `cnp-connectivity`, P5 `storage`, P6 `backup`, P7 `secrets`. None is claimed here.
- **Confirmed:** no row in §4 proves a cluster, CNP, PVC, secret, backup or reader behaviour.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Do the Komga base manifests still render? | `kustomize build apps/media/komga/base` | exit 0 | log-assert | L2-L3 local | F4, F5 | that the pod starts. |
| W2 | Does the production overlay render? | `kustomize build apps/media/komga/production` | exit 0 | log-assert | L2-L3 local | F4 | that Flux reconciles it. |
| W3 | Is the family overlay still green with the new library? | `kustomize build apps/media/production` | exit 0 | log-assert | L2-L3 local | F4 | that the namespace pin lands live. |
| W4 | Are the rendered resources schema-valid? | `scripts/validate-kubeconform.sh apps/media/komga apps/media/production` | PASS, 0 invalid | log-assert | L2-L3 local | F6 | CRD acceptance by a live API server. |
| W5 | Is there exactly one `qbittorrent-data` entry with three read-only mounts? | `kustomize build apps/media/komga/production` piped to `yq` mount-shape assertion | one claim entry; three mounts, all `readOnly: true` | log-assert | L2-L3 local | F4 | that the claim is bound or the paths exist. |
| W6 | Does the bootstrap declare three libraries idempotently? | `bash tests/scripts/test-komga-bootstrap.sh` | PASS | log-assert | L2-L3 local | F5 | that a real Komga accepts them. |
| W7 | Does the credential-source suite still hold with three libraries? | `bash tests/scripts/test-komga-bootstrap-credential-source.sh` | PASS | log-assert | L2-L3 local | F5 | that the live credential path works. |
| W8 | Is the script syntactically valid? | `bash -n scripts/komga-bootstrap.sh` | exit 0 | log-assert | L2-L3 local | F5 | runtime behaviour. |
| W9 | Is the diff free of whitespace errors? | `git diff --check` | exit 0 | log-assert | L2-L3 local | F6 | nothing about behaviour. |
| W10 | Are no CNP/HTTPRoute changes hidden in this slice? | `git diff --exit-code -- apps/media/komga/base/networking` | exit 0 | log-assert | L2-L3 local | F4 | that the existing policy is correct live. |

**Run state:** W1–W10 were executed on 2026-11-24. W1–W3 exit 0; W4 `Valid 129 / Invalid 0 / Errors 0`; W5 one claim entry with comics/manga/ebooks read-only; W6 and W7 PASS; W8 exit 0; W9 exit 0; W10 exit 0.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 10 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | live Komga API registration, real EPUB/PDF readability, seeded directory ownership |
| Blocked assertions | no further assertion authored; live rows are post-merge attestations owned by the operator |
| Envelope verdict | `scripts/check-testing-contract.sh` → `INCOMPLETE` expected offline |
| Pre-PR phase | `unverifiable + INCOMPLETE` → **INCOMPLETE, not a pass** |

The manifest and bootstrap slices are proven. That is not a deployment approval: the third library is authored, not yet visible in a running Komga.