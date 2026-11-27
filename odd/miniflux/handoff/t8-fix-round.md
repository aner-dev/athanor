# T8-T11: review-fix round

Covered specs: S5, S6, S7, S9. Same branch `feat/miniflux`, same live tracker `odd/tasks/miniflux.md`.

## What changed

- `apps/miniflux/base/helm-release.yaml`: `HTTPS_PROXY` now matches `HTTP_PROXY` and targets `http://miniflux-gost:8888`, so Go sends both http and https feed GETs through the CONNECT proxy.
- `apps/miniflux/base/networking/cnp.yaml`: comment records that both proxy variables use the single gost egress peer; no world or FQDN lane was added.
- `apps/miniflux/base/namespace.yaml`: restores `athanor.io/metrics-scrape: "true"`. The baseline `ccnp-metrics-target-ingress` still gates VMAgent scrape ingress on this namespace key; the old comment calling it dead was wrong.
- `apps/miniflux/base/storage/cluster-postgresql.yaml`: adds `athanor.io/scrape-target: "pod"` to `inheritedMetadata.labels` per ADR-051.
- `apps/miniflux/base/README.md`: removes the contradiction about adoption, describes both proxy variables and the scrape labels, and keeps the live proof explicitly deferred.
- `tests/scripts/test-miniflux-fetch-and-scrape.sh`: new static guard for proxy variables, proxy-only CNP shape, gost 80/443, namespace opt-in and CNPG label.

## Evidence

- New test first ran RED: `PASS 1 | FAIL 3` (missing `HTTPS_PROXY`, namespace label and CNPG label), then GREEN `PASS 6 | FAIL 0` after the fix. yq expressions were corrected before the fix so the RED was not a syntax artifact.
- `scripts/validate-changed.sh forgejo/main`: 175 overlays PASS, 1235 resources, 0 invalid.
- `scripts/check-namespaces.sh`: PASS, 39 namespaces.
- `scripts/check-scrape-labels.sh`: PASS, 16 pre-existing UNKNOWN bindings, 0 failures.
- `tests/scripts/test-ccnp-dns-l7-absent.sh`: PASS.
- `scripts/check-odd-plan.sh odd/tasks/miniflux.md`: PASS after adding this handoff envelope.
- `git diff --check`: clean.
- `mise run testing:contract`: still `INCOMPLETE` (exit 2). P1/P2 PASS; P3 data-sources and P6 backup require a live cluster, P4/P5/P7 require a declared k3d lane. This verdict is unchanged by a static-only fix and is not claimed as a pass. No k3d cluster was recreated.
- Fix commit: `52d752cf0c4e7bb1a301ddb0e9fa74261cedabf6` (%G?=G, signed off).
- Tracker commit: `d81a3c4e5cd0b8e3f624ef971ed40733bffea9ea` (%G?=G, signed off).

## Still deferred (not introduced by this round)

Image digest (`PENDING_DIGEST`), Barman/S3 payload, Tor chain / leak proof, app-level OIDC, live CONNECT proof for HTTPS feeds, live `/metrics` proof and SSRF-deny proof. All were already explicit in PR #792.
