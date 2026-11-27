# CI Workflow Standard (mise Phase 2)

**Status:** doctrine. **Decided:** 2026-10-12 (CI red investigation + mise experiments).
**Enforces:** the contract in [tooling-mise](tooling-mise.md) for CI. That document is
the workstation standard; THIS document is the CI enforcement it announced.
**Audience:** any agent editing `.forgejo/workflows/*.yaml` or baking CI images.
Read this whole file before touching either.

## WHY enforce mise in CI (the rationale, not the ritual)

1. **Hermetic jobs.** The old Setup steps `curl`ed kustomize/kubeconform from
   github.com on EVERY job. That is per-job egress, per-job latency, and per-job
   failure surface. Baked tools + lockfile = jobs that download nothing.
2. **Dev↔CI parity or loud failure.** `mise.toml`/`mise.lock` is the single source
   of truth both environments read. A version skew fails the job instead of passing
   with different tools than the developer ran. "En mi máquina anda" becomes
   structurally impossible for toolchain causes.
3. **Drift fails visible.** `--locked` refuses to install anything without a recorded
   checksum/URL. An unpinned bump breaks the job at Setup with a clear message,
   never silently.
4. **Auditability.** The lockfile (versions + checksums + URLs + backends) is reviewed
   in the PR like code. The 2026-10-12 yamllint incident proved the value: the lock
   was missing the pypi/uv dependency graph and `--locked` said so by name.
5. **One throat to choke.** Toolchain questions end at `mise.toml`. No "the comment
   says 5.7.0 but the curl fetched otherwise" ever again.

## Normative rules

- **MUST:** `runs-on: debian-slim` for every toolchain job (engine doctrine:
  [CI runner images](../guides/ci-runner-images.md)). `ubuntu-*` only with recorded
  debian-failure evidence. NOTHING schedules on `docker` (matches no label),
  `alpine-latest`, or `wolfi-base` unless its scope doc allows the job.
- **MUST:** the sentinel `ATHANOR_CI_GATE=1` is set at **workflow level**
  (`env:` at the top of the workflow), and every mise step also starts with
  `export ATHANOR_CI_GATE=1`. Both halves are load-bearing. The step export keeps
  `mise.toml [env]` off workstation key material inside that shell; the workflow
  env is what reaches processes the step shell never spawns — every `uses:` action
  is invoked as `node …/dist/index.js`, `node` is a **mise shim** in the CI image
  (`/opt/mise/shims` precedes `/usr/bin`), and an action's **post** step runs with
  the workspace already populated. Proven 2026-10-21: with only the step export,
  every job reported `🏁 Job succeeded` and the run still failed at
  `Post Checkout` with `mise ERROR failed to parse template: … read_file(…/flux-operator-athanor.txt)`
  and exit 1 — the main checkout step survives only because it starts from an
  empty workspace.
- **MUST:** `mise trust` once per job after checkout (mise auto-trusts in CI, but the
  explicit call costs nothing and survives runner behavior changes).
- **MUST:** `mise install --locked <gate tool list>` with the EXACT scoped list below.
  NEVER bare `mise install [--locked]` in CI: bare also resolves dev-only repo tools
  (~100 downloads per job) and baked-global tools outside the repo lock.
- **MUST:** run scripts via `mise exec -- <cmd>`. NEVER via shims-on-PATH assumptions
  or direct binaries (exec is what loads project env + resolves versions).
- **NEVER:** `curl`/download toolchains inside jobs. If a tool is missing, the fix is
  rebaking the image or repairing the lock — not a setup script.
- **NEVER:** `mise lock --bump` in jobs. Lock changes are deliberate local commits.
- **NEVER:** tofu, flux apply, or any cluster-mutating command in CI. CI is L1–L4
  (render/schema/lint); L6 never runs here.

## Canonical pattern (copy-paste)

```yaml
# workflow level, not only inside the step shells. NO `permissions:` block:
# Forgejo does not implement it (it warns and ignores it — see
# odd/tasks/ci-permissions-warnings.md)
env:
  ATHANOR_CI_GATE: "1"

jobs:
  gate:
    runs-on: debian-slim
    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Setup mise toolchain
        run: |
          export ATHANOR_CI_GATE=1
          mise trust
          mise install --locked kustomize kubeconform yamllint kube-linter "github:home-operations/yayamlls@0.3.2" yq jq python

      - name: <gate step>
        run: |
          export ATHANOR_CI_GATE=1
          mise exec -- bash scripts/<gate>.sh
```

Four load-bearing details (each proven by experiment, do not "simplify"):

0. **The sentinel belongs to the workflow, not just the step.** See the MUST rule
   above: action post steps run `node`, which is a mise shim, and they see the
   workspace *after* checkout. A step-only sentinel leaves them exposed.

1. **The tool list is explicit and quoted as shown.** `yayamlls` bare does NOT resolve
   (not in the tool registry); only the full `github:home-operations/yayamlls@0.3.2`
   specifier matches the lock entry. `node` is DELIBERATELY absent: it is not a repo
   tool, it arrives via the baked global config (checkout needs the binary on PATH,
   not a lock entry).
2. **The sentinel is workflow `env:` plus a per-step `export`, never `$GITHUB_ENV`.**
   Deterministic under any runner, immune to step-shell isolation quirks, and — the
   part that is easy to lose — it also covers the action post steps, which run
   outside every step shell.
3. **`mise trust` stays even though CI auto-trusts.** One line, zero cost, no
   dependence on the runner setting `CI=true`.

## Checkout retry (ci-flake-hardening, ADR-101)

Runner DNS flaps (~25 %/job, `Could not resolve host`, death in ~1 s).
Every `uses:` checkout step is followed by ONE verbatim retry step with the
job's SAME `with:` block (`ref`, `fetch-depth`, comments included — the
retry must measure the same tree) and nothing else changed:

```yaml
      - name: Checkout
        uses: forgejo_admin/athanor/.forgejo/actions/checkout@main # vendored v4.4.0 (11d5960a...)
        with:
          persist-credentials: false

      # Flake retry (ci-flake-hardening): runs only when the checkout above
      # failed; one verbatim retry takes 25% -> ~6%/job (fj-ex failed-only
      # rerun covers the rest). Verbatim on purpose; do NOT factor into a
      # reusable workflow.
      - name: Checkout (retry on infra flake)
        if: failure()
        uses: forgejo_admin/athanor/.forgejo/actions/checkout@main # vendored v4.4.0 (11d5960a...)
        with:
          persist-credentials: false
```

Rules: `if: failure()` and nothing else gates the retry (no
`continue-on-error` on the first checkout — a content failure in checkout
is indistinguishable at this layer and the runbook classifies it, the
workflow does not). One retry, not two (ADR-101: the second retry is the
documented escalation, decided by evidence, not improvised). The retry
covers checkout-time infra death only; jobs that run >10 s and fail on
assertions are content failures — see
[forgejo-ci-self-healing](forgejo-ci-self-healing.md) §7.

## Bake spec (the image behind `debian-slim`)

Reproduce exactly; record the new digest + mise version per bake in
`odd/tasks/ci-image-node.md`. The recipe is `apps/forgejo-runner/Containerfile`
— build it, do not re-materialize the steps by hand. A hand-typed build is how
the 2026-10-19 rot happened: the image in the registry was the bare upstream
base, not the engine this spec describes.

- Base: `docker.io/library/debian:bookworm-slim` (digest-pinned in the
  Containerfile). Tag stays `bookworm-slim`; the **digest pin** in
  `helm-release.yaml` + runner README is what moves.
- apt (no recommends): `bash git curl ca-certificates python3 xz-utils gawk`
  (`gawk`, not mawk — the repo scripts use interval regexes mawk lacks).
- mise: installed to `/usr/local/bin/mise` via install script with **`MISE_VERSION`
  pinned** (current bake: `2026.10.8`; never float — skew already observed).
- Env: `MISE_DATA_DIR=/opt/mise`, `MISE_CONFIG_DIR=/opt/mise-config`,
  `HOME=/root`, `XDG_CACHE_HOME=/tmp/mise-cache`, `XDG_STATE_HOME=/tmp/mise-state`,
  `PATH=/opt/mise/shims:...` (shims first: checkout finds `node`),
  `MISE_AUTO_INSTALL=false` (no implicit installs inside a job).
- Global tools (mirror `mise.toml` pins; `uv` FIRST — required backend for pypi
  — and the mise-managed `python` right after it, because the pypi backend
  resolves its dependency graph with an interpreter):
  `uv@0.12.22`, `python@3.13.16`, `node@20.20.2`, `kustomize@5.7.0`,
  `kubeconform@0.8.0`, `yamllint@1.38.0`, `kube-linter@0.8.3`, `yq@4.52.2`,
  `jq@1.8.1`, `github:home-operations/yayamlls@0.3.2`. World-readable is an
  emergent property of the root install with the default `umask 022` — the
  recipe (`apps/forgejo-runner/Containerfile`) implements NO explicit `chmod`
  step; do not add one unless a file is proven unreadable to the job user.
- Bake-time needs egress + a GitHub token ideally (aqua/github backends hit
  api.github.com rate limits fast unauthenticated). Job-time needs NO egress when
  pins match (proven: second-run install is instant no-op).

## Lock contract (CI-relevant subset)

- `mise.lock` + `.mise/locks/*` sidecars are ONE unit — commit together (pypi
  backends resolve through sidecars; a missing sidecar breaks `--locked`).
- After ANY lock change: `mise install --locked` must pass locally before push
  (this is the workstation simulation of the CI Setup step).
- Symptom → fix table:
  - `... has no uv dependency graph; run mise lock` → `mise lock`, commit lock+sidecars.
  - `... is not in the lockfile` for a `@latest` tool → personal global config
    leaking into the test (check `XDG_CONFIG_HOME`); in CI it means the tool list
    drifted from the lock — fix the list, not the lock.
  - `Failed to read file ... age/...` → sentinel missing; every mise step needs it.
  - `yayamlls not found in mise tool registry` → use the full backend specifier.
  - `Python graph installs require an installed interpreter` → the engine image
    has no mise-managed python: bake it (`mise use -g python@<lock version>`)
    and keep `python` in the repo toolchain + lock.
  - `mise install --locked` resolving the repo's whole tool list → auto-install
    leaked into the job: the engine must set `MISE_AUTO_INSTALL=false`.
  - gate failures that do not reproduce on the workstation → check `awk`: the
    image ships mawk, the workstation ships gawk, and the scripts use `{1,6}`.

## Verification

1. **Workstation simulation** (no cluster, no push): fresh dir + isolated HOME/XDG,
   copy `mise.toml`/`mise.lock`/`.mise`, fake baked-global with node, sentinel on —
   `trust → install --locked <list> → exec -- <real gate script>` must be green.
   This recipe caught all three 2026-10-12 blockers before they reached CI.
2. **Real PR run**: after push + digest bump, a PR must show GATE jobs green
   end-to-end (scoped-gate doctrine still applies on known-red base).

## Push discipline (fewer synchronizes per PR)

Every push to a PR branch runs the full gate (13 jobs pre-render-once,
11 after) — three bookkeeping pushes burn ~40 job executions. So:

- Local gates before FIRST push: `yq` parse + the touched gate script(s) +
  `check-base-integrity.sh --base forgejo/main --all` must pass in the
  worktree. Never push to discover a failure the workstation could catch.
- Batch bookkeeping into work-unit commits: tracker checkoffs, TILs and
  convention notes ride the behavior commit, they never get their own push.
  (Precedent: fix/ci-cache burned 3 pushes on tracker churn alone.)
- `[skip ci]` is **VERIFIED on Forgejo 17.0.1** (probe PR #724, 2026-11-19:
  docs-only head commit with `[skip ci]` produced **0 checks** at 20 s and 50 s,
  and the PR stayed `mergeable`). For inert-docs lanes, classify first with
  `scripts/ci-docs-only.sh --base forgejo/main`; if it prints `docs-only`
  (exit 0), put `[skip ci]` in the **head commit message** of the docs PR.
  Never use it for `docs/adr/**`, `docs/til/**`, workflows, scripts or
  manifests — the helper returns `mixed` for those.
- Superseded runs: Forgejo Actions cancels prior invocations automatically
  for `push` and `pull_request(synchronize)` when the workflow has no
  `concurrency:` block. `pr-gate.yaml` intentionally has none; do not add one
  without evidence of a difference (parent plan T5(a)).

## Explicitly out of scope

- `publish-crds.yaml` rewrite (broken by design: nonexistent `flux run login`,
  producer/consumer OCI paths disagree) — needs a canonical-OCI-path decision first.
- tofu/flux/apply anywhere in CI, now or ever.
- Caching `installs/` across jobs (unnecessary while pins match the bake; revisit
  only with evidence of job-time downloads).

## References

- Workstation contract: [tooling-mise](tooling-mise.md) (selector policy, checklist)
- Engine doctrine: [CI runner images](../guides/ci-runner-images.md)
- Upstream: https://mise.jdx.dev/continuous-integration.html (same-config principle,
  `--locked`, mise pinning, trust-in-CI)
- Bake evidence: `odd/tasks/ci-image-node.md` (D-series)

## GATE / SIGNAL read procedure (2026-11-23)

A combined commit status is not sufficient evidence. Read the workflow run,
then the job list:

- Merge requires every applicable GATE to be `success`.
- SIGNAL jobs never block, but a red or pending SIGNAL must be reported.
- A monitor that prints an auth line or an empty state is a blind monitor:
  stop it, re-authenticate in one bounded shell and read the job list directly.
- `base-integrity` `stale` is SIGNAL when ancestry and tree-drift pass; do not
  rebase a shared branch to chase every base movement. Merge-catch up only for
  conflicts or a required fresh head.
- Fresh review of a stacked PR must name both the PR head and the current base;
  stale base drift alone is not a NO-GO when base-integrity is green.
