# Handoff — miniflux-gost-v3

Spec: `odd/tasks/miniflux-gost-v3.md`, T1–T4, S1–S6. Read the tracker until `## Log`.

## Coverage

| Task | Specs | Outcome |
|---|---|---|
| T1 | S1,S3,S4 | RED contract first (`53 assertions, 3 FAIL`), then only three image fields patched; durable assertions extended to the sidecar and OIDC bypass |
| T2 | S4,S5 | Offline gates green: kustomize, kustomize validator, kubeconform 10/10, doc-links, check-odd-plan, shellcheck, diff-check |
| T3 | S5 | Independent verifier first NO-GO (false-green env assertion + comment drift), both fixed inline, recheck GO |
| T4 | S5 | Runtime proof: k3d instant could not start in this host lane (no delegated cgroup controllers); equivalent disposable rootless podman container proved single listener + CONNECT 200/200. Limitation recorded, not hidden |

## Evidence

- **RED:** before the manifest edit, `bash tests/gost-v3-contract.sh` → `gost-v3 contract: 53 assertions, 3 FAIL` (`miniflux-gost v3 repository/tag/digest`). After the edit and the assertion hardening, `57 assertions, 0 FAIL` (exit 0).
- **Manifest delta:** `apps/miniflux/base/helm-release-gost.yaml` differs from base `b57715163` only in `repository`, `tag` and `digest` at `:34-36`. Comment restored byte-identical after the verifier flagged drift. Args `-L http://:8888`, Service `8888/TCP`, Nano resources, uid/gid 568, read-only rootfs, probes and label are unchanged.
- **Contracts:** `assert_env_value` now checks HTTP_PROXY, HTTPS_PROXY, uppercase NO_PROXY and lowercase no_proxy separately, plus absence of v2 repository/digest. Mutation of only uppercase `NO_PROXY` → `FAIL ... (got value: "localhost,127.0.0.1")`, `57 assertions, 1 FAIL`, exit 1; the unmodified tree is 57/0.
- **Offline gates, all exit 0:** `kubectl kustomize apps/miniflux/base`; `scripts/validate-kustomize.sh apps/miniflux/base` → `PASS: 1 | FAIL: 0 | SKIP (empty): 0`; `scripts/validate-kubeconform.sh apps/miniflux/base` → `10 resources ... Valid: 10, Invalid: 0, Errors: 0, Skipped: 0` and `PASS: 1 overlays`; `scripts/check-doc-links.sh docs/guides/gost-egress-proxy-human-guide.md apps/miniflux/base/README.md odd/tasks/miniflux-gost-v3.md` → `3 file(s) scanned | findings 0 | baseline 0 | NEW 0 | stale 0`; `scripts/check-odd-plan.sh odd/tasks/miniflux-gost-v3.md` → `PASS 1 | FAIL 0`; `shellcheck tests/gost-v3-contract.sh` clean; `git diff --check` clean.
- **Independent verifier:** first pass NO-GO for a false-green OIDC-bypass assertion and one comment drift; both fixed. Recheck: **GO**, with real-worktree 57/0, kustomize 10 objects, mutation probe caught, and only the three image fields changed.
- **Runtime:** `mise run k3d:instant up` created the network and nodes but the server exited before readiness; k3d rolled the cluster back cleanly. Host has no delegated cgroup controllers at `user.slice/user-1000.slice/user@1000.service`, so the bare-k3s lane is unavailable here. Equivalent disposable proof ran with `podman run --rm --network=host docker.io/gogost/gost@sha256:f266f957… -L http://:18888`: log line `listening on [::]:18888/tcp`, then CONNECTs to `api.lidarr.audio:443` and `api2.chaptarr.com:443`, both HTTP **200**, with matching `<->` log lines. Container removed after evidence; no live cluster touched.

## Boundary

No manifest other than the three image fields, no CNP, no app env, no live cluster mutation, no secret access, no Tor/cluster-wide claim. PR and live rollout remain gated: T5, fresh review, operator merge token, then Flux reconciliation and post-merge feed poll proof.
