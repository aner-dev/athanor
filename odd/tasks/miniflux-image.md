# Miniflux image ref fix

Post-merge follow-up for PR #792: replace the nonexistent Docker Hub repository with the verified Miniflux image and pin its digest. One file plus its static guard.

Status: Active. Date: 2026-11-22.
Branch `fix/miniflux-image` from `forgejo/main` `f4f5fe66d70f48077b7d4e22dca41e64717aa395`. Delivery: `single-pr`. Test runner: `tests/scripts/test-miniflux-fetch-and-scrape.sh`, `scripts/validate-changed.sh`.
Lane: L2-L3 local. Live image pull is proven after this PR merges, not in this lane.

## Specs

- **S1** User decision, verbatim from the selected option: "Abrir follow-up PR: fix/miniflux-image: miniflux/miniflux:2.3.5 con el digest verificado y prueba que lo fije." Check: branch opened, PR created, no merge without the approval token.
- **S2** Post-merge evidence, verbatim: `Failed to pull image "miniflux/v2:2.3.5": failed to resolve reference "docker.io/miniflux/v2:2.3.5": pull access denied, repository does not exist or may require authorization: server message: insufficient_scope: authorization failed`. Check: values no longer reference `miniflux/v2`.
- **S3** Verified reference, verbatim: `crane digest miniflux/miniflux:2.3.5` returned `sha256:8fd6c3c434ecc3d4083306f83e03c0bb74c632e0f8378da5ead7e1773b0b89c9`. Check: image repository is `miniflux/miniflux`, tag `2.3.5`, digest pinned to that value, static test asserts all three.
- **S4** Repo constraints: signed commits, `Signed-off-by`, base integrity, no secret values, PR body from template. Check: all commits `%G?=G`, `check-base-integrity.sh --base forgejo/main --all` PASS.

## Tasks

- T1 [x] S1-S4 — Open lane and write this tracker plus Engram mirror. Route: inline. Commit identity: `1663fcf6609f947c6c90a51b8b8bb345dd6b7d01`.
- T2 [x] S2-S3 — Change the image reference and digest in `apps/miniflux/base/helm-release.yaml`; extend the static guard. Route: delegated writer. Commit identity: `2e59c899ac3eae263bedb3511e2001505aa96c0d`.
- T3 [x] S1,S4 — Run L2+L3 gates, static test and base integrity. Route: inline. Commit identity: `2e59c899ac3eae263bedb3511e2001505aa96c0d`.
- T4 [ ] S1 — Push `forgejo` and open PR with template body; do not merge. Route: inline. Commit identity: pending (this slice).

## Post-merge (pending — PR #800)

- PR: https://forgejo.athanor.local/forgejo_admin/athanor/pulls/800. Merge token given 2026-11-22; this slot is written before the merge.
- [ ] Prove the merge by effect: `git fetch forgejo && git branch -r --contains 4e6f0b87bc276f3f91c1f2ada17cb0efb8ca3e03` names `forgejo/main`; PR state prints `merged`; `git rev-parse forgejo/main` is the merge commit.
- [ ] Flux at the merge revision: `flux get kustomizations -A` and `kubectl -n flux-system get gitrepository flux-system -o jsonpath='{.status.artifact.revision}'`; apps layer Ready at the new sha.
- [ ] Image fixed live: `kubectl -n miniflux get deploy miniflux -o jsonpath='{.spec.template.spec.containers[0].image}'` shows `miniflux/miniflux:2.3.5@sha256:8fd6c3c434ecc3d4083306f83e03c0bb74c632e0f8378da5ead7e1773b0b89c9`; HR `miniflux` Ready and pod Ready, with no `ImagePullBackOff` event.
- [ ] Metrics target healthy: port-forward `svc/vmagent-vmagent` and curl `/api/v1/targets`; the `miniflux` target on `:8080/metrics` reports `health=up`.
- [ ] Testing: `CONFORMANCE_CLUSTER=live mise run testing:contract`; record the exact verdict. P1/P7 baseline debt is expected to remain FAIL; P3/P4/P5/P6 remain SKIP because behavioural halves are unwired.
- Close: tick each box with observed output, then flip the header to `(done YYYY-MM-DD)` in a later docs commit. Worktree retirement needs the separate `limpia` token.

## Log

- L1 (user, verbatim, 2026-11-22): "mergeá, tira post-merge y testing". The post-merge run found the broken image reference; the user then selected "Abrir follow-up PR".
- L2 (evidence, 2026-11-22): PR #792 merged as `f4f5fe66d`. In cluster `athanor`, namespace `miniflux`, the pod entered `ImagePullBackOff` with the S2 error; HR stayed `Unknown` while `miniflux-gost` and CNPG were Ready and both CNPs `Valid=True`.
- L3 (evidence, 2026-11-22): `crane digest` succeeded for `miniflux/miniflux:2.3.5` and `ghcr.io/miniflux/miniflux:2.3.5` with the same digest, and failed with UNAUTHORIZED for `miniflux/v2:2.3.5`. The old `PENDING_DIGEST` comment was a symptom of the unverified repository name.
- L4 (decision, 2026-11-22): `main` is a read-only mirror, so the correction needs this new branch and PR. No live cluster mutation is performed in this lane.
- L5 (evidence, 2026-11-22): Writer added the image assertion first and observed RED (`PASS 6 | FAIL 1`, `got miniflux/v2:2.3.5@null`), then fixed the values and observed GREEN (`PASS 7 | FAIL 0`). Parent re-ran the test inline with the same GREEN. `validate-changed.sh forgejo/main` PASS (1 overlay, 8 resources, 0 invalid); `check-base-integrity.sh --base forgejo/main --all` PASS; `git diff --check` clean.
- L6 (state, 2026-11-22): T1, T2 and T3 done — handoff `odd/miniflux-image/handoff/t2-image.md` records the RED/GREEN evidence, both signed commit identities and the post-merge live gate that remains outside this lane. Live `ImagePullBackOff` resolution is only provable after this PR merges.
