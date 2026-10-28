# ODD Fix Round — PR #78 (CI engine image): review defects + accepted decisions (a)(d)(e)

**Locator:** `odd/tasks/ci-engine-image-fix-round.md` · **Worktree:** `~/workspaces/homelab.fix-runner-image-pins` · **Branch:** `fix/runner-image-pins` (base `forgejo/main` d96f66c9, HEAD 3e4f43dc, 7 commits, 11 files) · **PR:** forgejo_admin/athanor#78.
**Authorized by:** user 2026-10-20 — verbatim: "toma a-d-e como aceptados! y crea el ODD de fix round para si lo ejecuto en otra session fresca ahora, en este worktree".
**Route:** inline only. Every task is a doc edit or one CNP line; ≤2 non-trivial files per task. No subagents.
**TDD:** disabled — docs + one CNP egress entry; verification = the existing gates + yamllint, not unit tests.
**Delivery:** 2 work-unit commits — (1) docs, (2) doctrine + CNP — on this branch; record the ids in the Log. No push, no PR, no merge without the user.
**Scope:** the 11 files of PR #78 plus the two doctrine files named below. Do NOT start the app-template 5.x migration here — it has its own doc (`odd/tasks/app-template-5x-migration.md`).

## Specs

**S1 — W2, wrong digest in the SSOT guide.** `docs/guides/ci-runner-images.md:27-28` says, verbatim: "`ubuntu-latest` and `ubuntu-noble` currently resolve to the SAME digest (`sha256:1af954b2…`); two labels, one image." That digest is ALPINE's. Registry-verified (`oras manifest fetch --descriptor`): `ubuntu-runner:noble` = `sha256:40855cec2b9c603213835a3ad7c55185fb728fb529417d552a278f4006fe9070`; `alpine-runner:latest` = `sha256:1af954b263c7f6ec166379b5147e608183282f6be17fb78a1001a3a2e937995e`. Fix: `1af954b2…` → `40855cec…`.

**S2 — W1, false "no checksum / restart required" claim.** `docs/guides/ci-runner-images.md:119-121` and `odd/tasks/ci-image-node.md:57-61,80` state the `subPath` mount "does not refresh the running pod" and "nothing rolls it automatically (no checksum annotation)". Live-verified false: the pod carries `checksum/configMaps` from app-template 3.7.3, so a ConfigMap data change rolls the Deployment automatically; the v5 common library still computes `checksum/configMaps`. Fix (version-agnostic wording): "app-template computes `checksum/configMaps` (3.7.3 and ≥5.x) → the digest change rolls the Deployment; verify with `kubectl rollout status`; keep the manual restart only as an explicit fallback."

**S3 — S1, blocker list misnumbered.** `odd/tasks/ci-image-node.md`: blockers numbered `1` (:32), `2` (:41), `4` (:63) — the mise-sentinel blocker `3` is missing.

**S4 — S2, stale task-doc metadata.** `odd/tasks/ci-image-node.md:3` "no Dockerfiles in repo" (a Containerfile now exists at `apps/forgejo-runner/Containerfile`); `:7` "Delivery strategy: 2 work-unit commits" (7 exist); `:84` Acceptance "git status shows only helm-release + README touched" (11 files); `:71-73` Evidence "current pr-gate engine" carries dead digests `008173c2…` / `3783cc01…`.

**S5 — S5, wrong auth mechanism.** `odd/tasks/ci-image-node.md:32-40` says the host fix was `podman login` in "both authfiles" and names `/run/user/1000/containers/auth.json` as the default. Verified now: that file is ABSENT and pulls still authenticate (`podman login --get-login forgejo.athanor.local:9443` = `forgejo_admin`; `podman pull` by digest rc=0). Correct the mechanism and state durability.

**S6 — S3, spec ≠ recipe.** `docs/conventions/ci-workflow-standard.md:106` lists "World-readable (`chmod -R a+rX`)" but the Containerfile does not chmod.

**S7 — S4, README contradicts the SSOT.** `apps/forgejo-runner/README.md:7-8` "Order of preference: `wolfi-base` / `alpine-latest` first" vs `docs/guides/ci-runner-images.md` "`debian-slim` by default".

**S8 — (a) accepted, root carve-out.** `docs/conventions/container-build-standard.md:25-26` MUST `USER` non-root / "NEVER run reviewed workloads as root". Accepted: the CI engine image runs root on purpose (jobs `mise install --locked` write into the baked mise tree). The deviation lives only in a Containerfile comment. Fix: an explicit executor-image carve-out in the standard.

**S9 — (d) accepted, narrow the runner egress.** `apps/forgejo-runner/base/networking/cnp.yaml:31-32` adds `github.com` + `api.github.com`. Analysis: this CNP governs the runner daemon's own egress; job containers run on the HOST via the podman socket, so a job's `mise install` does not traverse it, and the engine bakes the toolchain. Only `data.forgejo.org` (:28) is required. Fix: remove the two github entries; leave a comment that they are bake-time hosts.

**S10 — (e) accepted, registry exception.** `docs/conventions/container-build-standard.md` (NEVER bullet: "pushing to any registry/owner outside `registry.athanor.local/athanor/*`") vs `docs/guides/ci-runner-images.md:94-97` pushing to `forgejo.athanor.local:9443`. Accepted as interim (same backing store; `oci-artifact-standard.md` allows host differences for the same store). Fix: record the sanctioned exception in the standard.

**S11 — W3 remainder.** `docs/guides/ci-runner-images.md:94-97` build/push lacks `--reproducible` + `org.opencontainers.image.*` labels (`container-build-standard.md:29-31` MUST); the Containerfile sits at `apps/forgejo-runner/` while the standard's canonical layout is `src/<app>/` (:44-52). Covered by the S8 carve-out plus adding the flags/labels to the guide command.

## Tasks

| ID | Spec | Route | Task | Commit |
|---|---|---|---|---|
| T1 | S1 | inline | Fix the ubuntu digest in `docs/guides/ci-runner-images.md:27-28`. ✅ `4fa90330` | docs |
| T2 | S2 | inline | Rewrite the checksum/restart claim in `docs/guides/ci-runner-images.md:119-121` and `odd/tasks/ci-image-node.md:57-61,80`. ✅ `4fa90330` | docs |
| T3 | S3,S4,S5 | inline | Task-doc hygiene in `odd/tasks/ci-image-node.md` (add blocker 3, refresh delivery/acceptance/evidence, correct the authfile mechanism). ✅ `4fa90330` | docs |
| T4 | S6 | inline | Align `docs/conventions/ci-workflow-standard.md:106` with the recipe. ✅ `4fa90330` | docs |
| T5 | S7 | inline | Align `apps/forgejo-runner/README.md:7-8` with the SSOT selection rule. ✅ `4fa90330` | docs |
| T6 | S8,S11 | inline | Add the executor-image carve-out to `docs/conventions/container-build-standard.md` (root + `apps/` layout + `--reproducible`/OCI labels) and add the flags/labels to the guide's build/push command. ✅ `7159f5f3` | doctrine |
| T7 | S9 | inline | Remove `github.com`/`api.github.com` from `apps/forgejo-runner/base/networking/cnp.yaml:31-32`; add the bake-time comment. ✅ `7159f5f3` | doctrine |
| T8 | S10 | inline | Record the same-backing-store registry exception in `docs/conventions/container-build-standard.md`. ✅ `7159f5f3` | doctrine |
| T9 | all | inline | Checks: `mise exec -- bash scripts/validate-kustomize.sh` (expect `PASS: 133 \| FAIL: 8 \| SKIP (empty): 3`), `check-adr.sh` (expect PASS 6/6), `yamllint` on the changed YAML (no NEW warnings vs base), `git diff --stat` within the 11 files + the 2 doctrine files. ✅ all green (see L4) | — |

## Log

**L1 (user, 2026-10-20, verbatim):** "LUEGO: con respecto a la 'ronda fix ODD' en este worktree, toma a-d-e como aceptados! y crea el ODD de fix round para si lo ejecuto en otra session fresca ahora, en este worktree"

**L2 (review evidence, 2026-10-20, read-only, this worktree @ 3e4f43dc):** all four registry digests match the tags (`oras manifest fetch --descriptor`); `podman pull` by digest rc=0; engine image content node v20.20.2 / mise 2026.10.8 / git 2.39.5 / python 3.13.16 / GNU Awk 5.2.1 / uid 0:0 / `MISE_AUTO_INSTALL=false`; `mise install --locked <gate list>` = INSTALL_OK inside the image; `validate-kustomize` `PASS: 133 \| FAIL: 8 \| SKIP: 3`; `validate-kubeconform` `FAIL 18 \| PASS 115 \| SKIP 8 \| SKIP 3`; `check-adr` PASS 6/6; yamllint on helm-release = 5 warnings identical to base; `git diff -- .mise/` empty.

**L3 (decision, 2026-10-20):** user accepted (a), (d), (e) as stated in the review — (a) root carve-out; (d) drop the github egress entries; (e) record the registry exception. No functional defect was found in the PR; this round is docs + doctrine + one CNP line.

**L4 (execution, 2026-10-20, this worktree):** DONE — 2 work-unit commits: `4fa90330` docs(ci) T1–T5 (4 files, +35/−25); `7159f5f3` docs(build) T6–T8 (3 files, +27/−9, includes the CNP egress narrowing). Verification (T9): `validate-kustomize.sh` → `PASS: 133 | FAIL: 8 | SKIP (empty): 3` (FAIL 8 identical to base L2 — cert-manager/infrastructure pre-existing); `check-adr.sh` → PASS all 6 checks over 86 ADR files; `yamllint cnp.yaml` rc=0 new AND base (0 new warnings); `|diff --stat|` = 7 files, all within scope. S5 mechanism re-verified live this round: `/run/user/1000/containers/auth.json` ABSENT, `~/.config/containers/auth.json` EXISTS, containers.conf has no credential keys, `podman login --get-login` → `forgejo_admin`. Status: N3 of `ci-image-node.md` (green PR-gate run) still pending — needs merged pins + the auto-roll from the ConfigMap change. No push; PR update is the user's call.

**L5 (same session, 2026-10-20):** post-check correction `53576696` — the guide's OCI `source` label used `git config --get remote.origin.url`, but `origin` is the CODEBERG mirror in this repo (mirror-only doctrine); it now names the canonical Forgejo remote (`forgejo.athanor.local:9443/forgejo_admin/athanor`). T9 re-run green: kustomize `PASS: 133 | FAIL: 8 | SKIP (empty): 3` (FAIL 8 = base), check-adr 6/6, yamllint cnp rc=0; fix-round delta `3e4f43dc..HEAD` = 6 files, all within the approved scope.

**L5 (receipt-driven development, 2026-10-20):** `gentle-ai review mode status` → **off** (decided by clone_local; global on). Native review NOT started per the user-owned switch; delivery state `disabled/unmanaged` under ordinary repository policy. (The read-only `review assess` probe at `--base-ref 3e4f43dc --committed-only` additionally reports unassessable/untracked-declaration-required — artifact, not acted on since the mode is off.)
