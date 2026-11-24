# Local testing plan — third Komga library (`ebooks`)

- **Feature:** `odd/tasks/komga-ebooks-library.md`, S1–S5, T1–T3.
- **Engine / pinned version:** existing Komga deployment in `apps/media/komga/base/helm-release.yaml` (bjw-s app-template `5.3.0` envelope); no new engine introduced.
- **Lane:** `L2-L3 local` — manifests, bootstrap suites and schema gates only; no live API scan or Kubernetes API in this lane.
- **Coverage:** S3 (consumer `subPath` + `readOnly: true`), S4 (ADR-130 EPUB working / PDF archival, no conversion), S5 (reuse existing Komga workload; docs and bootstrap declaration). S1/S2 remain parent-owned `## Log` decisions (T4); this file does not rewrite that Log.
- **Evidence class:** local deterministic gates only. No k3d/live cluster, no Kubernetes API, no secret read, no credential value, no commit/push/PR.
- **Phase:** `post-exec full` — 2026-11-24. Bootstrap suites and kustomize/kubeconform were executed after implementation; live API scan and real EPUB readability stay deferred post-merge.

## Contract under test

1. `apps/media/komga/base/helm-release.yaml` keeps ONE `qbittorrent-data` entry (`media-library`) and appends a third RO mount: `/data/media/books/ebooks` → `subPath: media/books/ebooks`. No second duplicate volume entry (TIL 2026-11-17).
2. `scripts/komga-bootstrap.sh` declares `comics`, `manga` and `ebooks` idempotently through the existing `POST /api/v1/libraries` function. `ebooks` scans EPUB and PDF; comics/manga keep CBZ-only flags; `convertToCbz` stays `false` everywhere (ADR-130: no conversion/manufactured object).
3. `apps/media/komga/base/README.md` and `docs/guides/arr-stack-topology.md` declare the books consumer, keep Kavita rejected, and scope the ebook reader decision to the already deployed Komga (no new workload/network object).
4. Backup membership is unchanged: the existing `komga` RecurringJob group already protects the single `/config` database that now holds the third library registration.
5. `apps/media/komga/base/networking/**` is untouched: CNP preflight is not applicable to this slice.

## TDD evidence

- **RED:** after changing `tests/scripts/test-komga-bootstrap.sh` to expect three libraries/roots and EPUB/PDF flags, `bash tests/scripts/test-komga-bootstrap.sh` failed with `AssertionError` showing the fake API state still contained only `comics` and `manga` (exit 1).
- **GREEN:** after extending `library_payload`/`cmd_libraries`, both bootstrap tests pass. Interface test output: `fake API state OK` + `komga-bootstrap interface tests PASS`. Credential-source test output: `fake API state OK` + `komga-bootstrap credential-source tests PASS`.
- **PRESERVE:** `tests/scripts/test-komga-bootstrap-credential-source.sh` initially failed at its own two-library assertion (`:207-208`); after the approved edit it passes and still proves the fixed BAO record, override refusals and second-run idempotency. `bash -n scripts/komga-bootstrap.sh` passes.

## Local gates (run from repo root)

| # | Exact command | Expected | Observed |
|---|---|---|---|
| G1 | `kustomize build apps/media/komga/base >/dev/null` | exit 0 | exit 0 |
| G2 | `kustomize build apps/media/komga/production >/dev/null` | exit 0 | exit 0 |
| G3 | `kustomize build apps/media/production >/dev/null` | exit 0 | exit 0 |
| G4 | Structural gate below | one `qbittorrent-data` entry and exactly three RO mounts in comics/manga/ebooks order | `{"claim_entries":1,"mounts":["/data/media/comics|media/comics|true","/data/media/manga|media/manga|true","/data/media/books/ebooks|media/books/ebooks|true"]}` |
| G5 | `bash scripts/validate-kubeconform.sh apps/media/komga apps/media/production` | no invalid resources | `5 overlays`, `127 resources`, `Valid: 127, Invalid: 0, Errors: 0, Skipped: 0`, exit 0 |
| G6 | `bash -n scripts/komga-bootstrap.sh` | exit 0 | exit 0 |
| G7 | `bash tests/scripts/test-komga-bootstrap.sh` | PASS | PASS (exit 0) |
| G8 | `bash tests/scripts/test-komga-bootstrap-credential-source.sh` | PASS | PASS (exit 0) |
| G9 | `git diff --exit-code -- apps/media/komga/base/networking` | no diff; CNP/HTTPRoute untouched | PASS (exit 0, no output) |
| G10 | `git diff --check` | no whitespace errors | PASS (exit 0, no output) |

G4 exact command:

```sh
set -euo pipefail
expected='{"claim_entries":1,"mounts":["/data/media/comics|media/comics|true","/data/media/manga|media/manga|true","/data/media/books/ebooks|media/books/ebooks|true"]}'
actual="$(kustomize build apps/media/komga/production | yq e 'select(.kind == "HelmRelease" and .metadata.name == "komga") | .spec.values.persistence | {"claim_entries": (to_entries | map(select(.value.existingClaim == "qbittorrent-data")) | length), "mounts": (.["media-library"].globalMounts | map([.path, .subPath, (.readOnly | tostring)] | join("|")))} | @json' -)"
[ "$actual" = "$expected" ] || { printf 'unexpected: %s\n' "$actual"; exit 1; }
printf '%s\n' "komga mount shape: $actual"
```

## Deliberately not run

- **CNP preflight:** no CNP or HTTPRoute changed (G9); `cilium-dbg` was not present in PATH. The preflight is conditional in this task and has no touched policy to test.
- **Live API/UI assertions:** the bootstrap suite uses a local fake API; it proves declaration payloads and idempotency, not a live Komga database. No port-forward, credential, API key or secret value was used.
- **`mise run testing:contract`:** needs a Kubernetes cluster; out of scope for this local-only slice.

## Log

- L1: parent approved adding exactly `scripts/komga-bootstrap.sh`, `tests/scripts/test-komga-bootstrap.sh` and `mise.toml` to the edit surfaces so the third library could be declared through the existing bootstrap function instead of a duplicate inline mechanism.
- L2: `tests/scripts/test-komga-bootstrap-credential-source.sh:207-208` also asserted the old two-library state and failed the required bootstrap suite. Parent approved adding that exact path; its assertions now expect three names/roots and an `ebooks` creation line.
- L3: RED observed on the interface test before implementation; GREEN observed on both bootstrap tests after implementation. No test was authored to agree with itself without first failing.
- L4: all ten local gates above passed; no live-cluster, secret or release action was performed.
