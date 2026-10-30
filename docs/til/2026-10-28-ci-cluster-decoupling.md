# CI Never Touches Any Cluster — Runner Decoupling

Date: 2026-10-28. Context: harness refine asks whether `forgejo-runner` / forgejo core need config updates to run CI for k3d or other clusters.

## Finding

No. CI is decoupled from clusters by design — neither prod nor k3d — so the refine adds a static gate, not a new runtime. No runner/core change required.

## Evidence

- `.forgejo/workflows/pr-gate.yaml` header: "No flux diff, no kubeconfig, no cluster access in any job — L6 never runs in CI."
- `docs/conventions/ci-workflow-standard.md`: MUST `runs-on: debian-slim` for every toolchain job; NEVER tofu, flux apply, or any cluster-mutating command in CI; sentinel `ATHANOR_CI_GATE=1` at workflow level + per-step export (covers action post-steps that run `node` via mise shim).
- `apps/forgejo-runner/base/helm-release.yaml`: `DOCKER_HOST=unix:///run/user/1000/podman/podman.sock` (rootless user socket); jobs run on host podman outside the pod, pod limits don't apply to jobs; daemon + job labels use Gateway `:443` lane; `GIT_SSL_CAINFO` set because `act`'s git binary ignores `SSL_CERT_FILE`.
- k3d loop (`mise/tasks/k3d/up|validate|down`, `.agents/skills/k3d-local-dev/SKILL.md`) runs only in workstation shells with a dedicated per-slug kubeconfig that aborts when missing — CI never invokes it.

## Why this holds under parallel worktrees

k3d clusters use distinct names (`<slug>`, `<slug>-inst`), distinct kubeconfigs (`.k3d-<slug>*.kubeconfig`, never default context), and distinct daemon storage. Runners don't see them. Past incidents prove the boundary matters: L32 launcher typo (`KUBECONFIG="$KUBECONFIG"` self-export) nearly targeted prod; the fix was launcher echo-verify + dedicated-file refusal, not a runner change.

## Rule for the refine

Adding `check-odd-plan.sh` (`lane:` + slug) as a GATE is allowed only scoped (changed plans vs base, same doctrine as `validate-changed.sh`) and only after proving it green in the mode CI runs it. A gate red at cut time blocks every PR. New jobs follow the canonical pattern: `debian-slim` + `timeout-minutes` + vendored `forgejo_admin/athanor/.forgejo/actions/checkout@main` + `mise trust` + `mise install --locked <scoped list>` + `mise exec --`. No `curl` toolchains, no cluster access.

## Gotchas retained

- Gateway `:9443`→`:443` cutover once broke pulls via stale `auth.json` (`unauthorized`); fix was re-running sanctioned `podman-login` with `REGISTRY_AUTH_FILE=~/.config/containers/auth.json` for reboot survival.
- `tea` has no rerun API — close+reopen retriggers via `reopened` event.
- Nightly schedule feeds only the toolchain-falsification SIGNAL; PR-only jobs (`branch-name`, `base-integrity`) carry `if: github.event_name == 'pull_request'`.
