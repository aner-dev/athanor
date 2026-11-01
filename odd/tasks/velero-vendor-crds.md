# velero-vendor-crds — layer-01 owns the API, chart hook stays off

Branch `fix/velero-vendor-crds`, base `forgejo/main`. Status: Active. Lane: post-merge-live.

## Problem

The chart's `upgrade-crds` hook Job can never succeed: it pipes `velero install --crds-only --dry-run -o yaml` (a List WITHOUT `kind:`, verified live — 502 lines, empty stderr) into `kubectl apply -f -`, which strict kubectl (≥1.34 client) rejects with `kind not set`. Three fixes were burned on the wrong layer first: ordering split (#267), PSS privileged (#269), kubectl image pins (#271 distroless without `/bin/sh`, #272 alpine with shell — both irrelevant once the payload itself is invalid).

## Decision

Vendor the 13 `velero.io` CRDs into `infrastructure/crds/velero/` (byte-identical to chart 7.1.0 `crds/`, verified) wired into layer-01, and set `upgradeCRDs: false` (dropping the #272 kubectl pin as dead config). Same pattern as external-snapshotter: the controller plane needs the API, the chart must not own it. Server-side `kubectl apply --dry-run` of the vendored set passes.

## Tasks

| ID | Route | Risk | State |
| ---- | ---- | ---- | ---- |
| T1 | inline (CRDs + kustomizations + helm values) | **5** (delivery/environment) | pending |
| T2 | inline | none | pending — gates green |
| T3 | inline (live) | **1** (data) | pending — post-merge: CRDs established, hook gone, velero deploys, BSL Available; then T5 |

## Log

- L1 (2026-11-01): evidence chain per link — #267 deadlock → #269 PSS → #271 404 tag → #272 shell-less image → THIS: kind-less List payload. Each prior fix was necessary (deadlock/PSS/image were all real blockers) but insufficient; local repro (`podman run velero install`, `kubectl apply --dry-run`) isolated the payload as the terminal defect.
