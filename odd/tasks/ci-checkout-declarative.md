# CI checkout declarative — make the job container reach Forgejo

Plan for the fourth CI defect: job containers run on the host's podman, outside
cluster DNS and cluster CA trust, so `actions/checkout` cannot reach Forgejo.
Tracker: tasks T1-T6. Verification is by effect — `pr-gate` cannot validate its
own fix until this works.

## Specs

- **S1** — The operator chose the declarative path, verbatim: "ok, elijo 1, el camino declarativo". Concretely: a static ClusterIP on the Forgejo HTTP Service, a Blocky record pointing a stable name at it, the runner `--url` on that name, and the internal root CA available inside job containers. **Excluded by that choice**: `container.options --add-host` (hardcodes a cluster IP in the repo) and relaxing `REQUIRE_SIGNIN_VIEW` (opens every repo to anonymous view).
- **S2** — The goal is the CI actually executing its jobs: a `pr-gate` run whose jobs get past "Checkout" and produce real gate results. Measured by effect (run durations and per-job status), never by "the manifest looks right".
- **S3** — Nothing in the repo may hardcode a cluster IP or any secret value; names and lengths only. If a step needs an operator-held credential (OpenBao root token), it is handed to the operator, not executed by an agent.
- **S4** — Only two models may act in this feature: `openrouter-inference-net-1017/deepseek/deepseek-v4.1-flash-1017` (explore, verify, worker) or the configured `glm-5.3-flash` wafer. No other model may be delegated work.

## Tasks

- **T1** — Resolution matrix: for each candidate name (Service FQDN, Gateway VIP name, any new Blocky name) record whether it resolves and whether the port answers, from (a) the runner pod, (b) the host, (c) a throwaway job container. Read-only; establishes what is even possible. Route: delegated (explore). Commit: plan only (evidence lands in Log).
- **T2** — Static ClusterIP on the Forgejo HTTP Service, after checking the service CIDR for a free address; verify the Service keeps it across a reconcile. Route: delegated (worker) + inline verification. Commit: yes.
- **T3** — Blocky record for the chosen name → that ClusterIP, and verify resolution from every consumer identified in T1. Depends on T1/T2. Route: delegated (worker).
- **T4** — Internal root CA available inside job containers (baked into the CI image at build, or mounted through act), so `git` inside the job trusts Forgejo. Mode chosen from T1 evidence. Route: delegated (worker).
- **T5** — Runner `--url` on the chosen name; prove by effect that the daemon still declares and polls, then that a `pr-gate` run executes its steps. Route: inline (delicate, needs live judgement).
- **T6** — Docs update and cleanup of the artefacts this incident left: draft PRs #93/#96, branches `chore/verify-ci-local-actions` and `ci/verify-local-actions`, `/tmp/acm.git`, the unused `actions/checkout` mirror, and the KV property `mirror_read_token`. Nothing deleted without operator order. Route: inline.

## Log

- **L1** — Operator, verbatim: "ok, elijo 1, el camino declarativo. Entonces, tenes la data suficiente para crear el ODD? crees que deberías hacer 'save engram' del contexto 'curando' que venis construyendo? mi idea es crear el worktree y que ejecutes el ODD plan de mini-feature con un 'gentle-ai worker' y sub-agents, asi vos no te llenas de contexto pero seguis orquestando el flujo principal, te parece? aun asi, NO quiero usar 'muse-spark' como worker ni explorer, me gustaria usar TODOS 'deepseek/deepseek-v4.1-flash-1017'."
- **L2** — Operator, verbatim: "Listo, commiteá el plan y arranca a ejecutar con un worker deepseek 1017. Y TODOS los sub-agents tienen que ser o deepseek 1017 worker o glm 5.3 flash wafel configurado".
- **L3** — Prior evidence, from Engram obs 1024 (`homelab/ci-checkout-four-defects`): the four stacked defects, the `act` extraHeader/job-token finding, `git` ignoring `SSL_CERT_FILE`, `subPath` + Helm checksum not propagating a live ConfigMap patch, and the local validator baselines (`PASS 133 | FAIL 8 | SKIP 3`; `FAIL overlays 18 | PASS 115`).
- **L4** — Already merged before this branch: #92 (`DEFAULT_ACTIONS_URL` → local instance), #94 (`GIT_SSL_CAINFO`), #95 (vendored `actions/checkout` + PAT removal). Jobs now run 25-90s instead of dying at 1s. This plan starts where that stopped: `Could not resolve host: forgejo-forgejo-http.forgejo.svc.cluster.local`.
