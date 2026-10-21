# CI checkout declarative — make the job container reach Forgejo

Branch `feat/ci-checkout-declarative`. Plan for the fourth CI defect: job
containers run on the host's podman, outside cluster DNS and cluster CA trust,
so `actions/checkout` cannot reach Forgejo at all.

Tracker: T1-T6. Verification is by effect — `pr-gate` cannot validate its own fix
until this works.

## Specs

- **S1** — The operator chose the declarative path, verbatim: "ok, elijo 1, el camino declarativo". Concretely: a static ClusterIP on the Forgejo HTTP Service, a Blocky record pointing a stable name at it, the runner `--url` on that name, and the internal root CA available inside job containers. **Excluded by that choice**: `container.options --add-host` (hardcodes a cluster IP in the repo) and relaxing `REQUIRE_SIGNIN_VIEW` (opens every repo to anonymous view).
- **S2** — The goal is the CI actually executing its jobs: a `pr-gate` run whose jobs get past "Checkout" and produce real gate results. Measured by effect (run durations and per-job status), never by "the manifest looks right".
- **S3** — Nothing in the repo may hardcode a cluster IP or any secret value; names and lengths only. A step needing an operator-held credential (OpenBao root token) is handed to the operator, never executed by an agent.
- **S4** — Only two models may act in this feature: `openrouter-inference-net-1017/deepseek/deepseek-v4.1-flash-1017` (explore, verify, worker) or the configured `glm-5.3-flash` wafer. No other model may be delegated work.

## Tasks

- **T1** — Resolution matrix: for each candidate name (Service FQDN, Gateway VIP name, any new Blocky name) record whether it resolves and whether the port answers, from (a) the runner pod, (b) the host, (c) a throwaway job container. Read-only; establishes what is even possible. Links S1, S3. Route: delegated (explore). No commit (evidence lands in Log).
- **T2** — Static ClusterIP on the Forgejo HTTP Service, after checking the service CIDR for a free address; verify the Service keeps it across a reconcile. Links S1, S2. Route: delegated (worker) + inline verification. Commit: yes.
- **T3** — Blocky record for the chosen name → that ClusterIP, and verify resolution from every consumer identified in T1. Links S1, S2. Route: delegated (worker). Depends on T1/T2.
- **T4** — Job containers must be able to resolve DNS at all: T1 measured their `/etc/resolv.conf` as `169.254.1.1, 192.168.100.242, 9.9.9.9` and **no name resolves**, while IP connectivity works. Establish what controls that config (podman network on the host vs act's container options) and make it resolve the chosen name. Links S1, S2. Route: delegated (worker).
- **T5** — Internal root CA available inside job containers (baked into the CI image at build, or mounted through act), so `git` inside the job trusts Forgejo. Links S2. Route: delegated (worker).
- **T6** — Runner `--url` on the chosen name; prove by effect that the daemon still declares and polls, then that a `pr-gate` run executes its steps. Links S1, S2. Route: inline (delicate, needs live judgement).
- **T7** — Docs update and cleanup of the artefacts this incident left: draft PRs #93/#96, branches `chore/verify-ci-local-actions` and `ci/verify-local-actions`, `/tmp/acm.git`, the unused `actions/checkout` mirror, the KV property `mirror_read_token`. Links S3. Route: inline. Nothing deleted without operator order.

## Log

- L1 — Operator, verbatim: "ok, elijo 1, el camino declarativo. Entonces, tenes la data suficiente para crear el ODD? crees que deberías hacer 'save engram' del contexto 'curando' que venis construyendo? mi idea es crear el worktree y que ejecutes el ODD plan de mini-feature con un 'gentle-ai worker' y sub-agents, asi vos no te llenas de contexto pero seguis orquestando el flujo principal, te parece? aun asi, NO quiero usar 'muse-spark' como worker ni explorer, me gustaria usar TODOS 'deepseek/deepseek-v4.1-flash-1017'."
- L2 — Operator, verbatim: "Listo, commiteá el plan y arranca a ejecutar con un worker deepseek 1017. Y TODOS los sub-agents tienen que ser o deepseek 1017 worker o glm 5.3 flash wafel configurado".
- L3 — Prior evidence, Engram obs 1024 (`homelab/ci-checkout-four-defects`): the four stacked defects, the `act` extraHeader/job-token finding, `git` ignoring `SSL_CERT_FILE`, `subPath` + Helm checksum not propagating a live ConfigMap patch, and the local validator baselines (`PASS 133 | FAIL 8 | SKIP 3`; `FAIL overlays 18 | PASS 115`).
- L4 — Merged before this branch: #92 (`DEFAULT_ACTIONS_URL` → local instance), #94 (`GIT_SSL_CAINFO`), #95 (vendored `actions/checkout` + PAT removal). Jobs now run 25-90s instead of dying at 1s. This plan starts where that stopped: `Could not resolve host: forgejo-forgejo-http.forgejo.svc.cluster.local`.
- L8 — T1 evidence (resolution matrix, measured from pod / host / job-like container): pod resolves the Service FQDN and the VIP name; host resolves the VIP name and answers 200 on `:9443`, which contradicts ADR-083 and marks it stale; the job container resolves NOTHING (its resolv.conf lists `169.254.1.1, 192.168.100.242, 9.9.9.9`) though IP connectivity works, so `host → VIP :9443` now answers 200 by IP. CoreDNS already forwards `athanor.local` to Blocky (`forward . 192.168.100.242`), so a new Blocky record resolves from pod and host alike. The Service ClusterIP is a single allocated `10.43.122.247`, not a declared static address. Consequence for the plan: the DNS defect is a prerequisite independent of which name is chosen, so it becomes T4 and the CA moves to T5.
- L5 — Model alignment for this feature: `gentle-ai-worker` frontmatter moved from `glm-5.3-flash` to `deepseek-v4.1-flash-1017`; explore and verify already were. `jd-*` and `review-*` agents remain on their own models and are not delegated work in this feature (S4).
