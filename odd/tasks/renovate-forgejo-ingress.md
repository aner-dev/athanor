# Feature: renovate-forgejo-ingress

Status: Active — fix lane for R4 blocker (renovate CronJob cannot reach Forgejo).
Lane: `k3d-local-dev` disposable validation per repo mandate (CNP change);
  fast local gates (kustomize build + kubeconform) before push; PR CI gates
  after push. Merge stays human.

## Objective

Allow the renovate CronJob (`renovate` ns, label `app.kubernetes.io/name:
renovate`) to reach the Forgejo server (`forgejo` ns, `:3000`) by adding the
missing ingress rule to `forgejo-server-app-cnp`. Unblocks R4 (renovate
re-verification with the proven-good token).

## Specs

- S1 (evidence): `cilium-dbg monitor --type drop` node-wide during pod curl:
  `Policy denied ... identity 118266->79189: 10.42.101.83:51222 ->
  10.42.91.65:3000 tcp SYN` at EP 3504 (forgejo ingress). Egress map of EP 555
  allows :3000 (1110B/15p flowed); monitor --related-to showed nothing (death
  at destination ingress, not source egress). DNS resolves in-pod (gateway VIP
  192.168.100.241 + ClusterIP 10.43.122.247); both TCP legs time out (exit 28).
- S2 (cause): `apps/forgejo/base/networking/cnp.yaml`
  (`forgejo-server-app-cnp`) ingress covers flux SAs, runner ns, gateway
  ingress/world — no renovate rule.
- S3 (fix): add rule 2b (namespace pin, ADR-040 style, same as rule 2 for the
  runner — namespace holds only the CronJob):
  `- fromEndpoints: [k8s:io.kubernetes.pod.namespace: renovate] → :3000/TCP`.
- S4 (not this lane): gateway :443 leg dead for pods (Envoy epic, documented),
  snapshot no-route (separate lane), renovate token (proven good by hash match
  + API 200s), Forgejo 500 (fixed via secret table cleanup).
- S5 (validation): kustomize build + kubeconform (fast, local); disposable k3d
  loop per `k3d-local-dev` if the runner lane demands it; PR CI gates (L2/L3)
  already green-capable.

## Tasks

- [ ] T1 Add rule 2b to `apps/forgejo/base/networking/cnp.yaml`.
- [ ] T2 Fast gates: kustomize build + kubeconform + base-integrity.
- [ ] T3 Commit (`fix(forgejo): ...`, signed) + push (non-force) + PR
  (`type:bug`, filled body).
- [ ] T4 Merge (human) → verify renovate manual job Complete → close R4.

## Log

- L1 (2026-11-09, user verbatim): "si, abri, pushea y crea PR, todo. fixeemos
  de punta a punta".
- L2: Worktree `fix/renovate-forgejo-ingress` from `forgejo/main` (private,
  no upstream until push). Explicit user order covers open + push + PR create;
  merge stays human per repo policy.
