# T1-T3: image reference fix

Covered specs: S2, S3, S4. Branch `fix/miniflux-image` from `forgejo/main` `f4f5fe66d`.

## Change

`apps/miniflux/base/helm-release.yaml` now uses `miniflux/miniflux:2.3.5` with digest `sha256:8fd6c3c434ecc3d4083306f83e03c0bb74c632e0f8378da5ead7e1773b0b89c9`. The nonexistent `miniflux/v2` repository and its `PENDING_DIGEST` comment are gone. `tests/scripts/test-miniflux-fetch-and-scrape.sh` gained a sixth static check pinning repository, tag and digest, and rejecting `miniflux/v2` in this HelmRelease.

## Evidence

- Test-first RED: `PASS 6 | FAIL 1`, exit 1, with `image must be miniflux/miniflux:2.3.5@sha256:8fd6... with no miniflux/v2 reference (got miniflux/v2:2.3.5@null)`.
- GREEN after the fix: `PASS 7 | FAIL 0`, exit 0. All six pre-existing checks stayed green in both runs.
- `scripts/validate-changed.sh forgejo/main`: 1 overlay PASS, 8 resources, 0 invalid.
- `scripts/check-base-integrity.sh --base forgejo/main --all`: PASS, 0 commits behind.
- `git diff --check`: clean.
- Lane commit: `1663fcf6609f947c6c90a51b8b8bb345dd6b7d01` (%G?=G).
- Fix commit: `2e59c899ac3eae263bedb3511e2001505aa96c0d` (%G?=G).

## Still open

Live image pull and `ImagePullBackOff` resolution are post-merge checks on cluster `athanor`; this lane only proves the manifest now names a pullable, digest-pinned image.
