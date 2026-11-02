# fix/forgejo-cnp-l4 — Forgejo Ready via CNP L7->L4

Status: Active
Lane: live post-merge single-writer (incident fix, no k3d lane — CNP change validates via Flux reconcile + kubelet readiness + endpoints)

## Specs

S1: Forgejo pod `forgejo-forgejo-*` must become Ready (1/1) with kubelet `GET /api/healthz` succeeding consistently.
S2: Endpoints `forgejo-forgejo-http` and `forgejo-forgejo-ssh` must be populated (Gateway + SSH VIP recover).
S3: No change to allowed sources: `ingress`, `world`, `host` on TCP 3000 remain allowed (pure L4, same L3/L4 scope as before).

## Tasks

- [ ] T1 (S1-S3): Remove L7 `rules: http: - {}` from rule 3 in `apps/forgejo/base/networking/cnp.yaml`, keep comment updated; commit as work-unit.
- [ ] T2 (S1-S2): Verify via Flux reconcile: pod Ready, endpoints populated, kube-probe logs succeeding.
- [ ] T3: Open PR against `forgejo/main` with `type:bug`, record gate results; do NOT merge from execution session.

## Log

L1: User 2026-11-02: "Forgejo esta caido, explorá y fixeá" + later: long-term root cause, document, learn, evaluate networking design change; authorized host debug + cilium-agent restart.
L2: Evidence: pod 0/1, readiness timeout to podIP:3000/api/healthz; BPF CT shows L7 `ProxyRedirect` stuck (Tx 0) for host+ingress, L4 works; Envoy `ingress-cluster` cx_connect_fail; Gateway 503 global (all services); live L4 patch restored 1/1 + endpoints, Flux reverted.

L3: 2026-11-02 push OK: `git push forgejo fix/forgejo-cnp-l4` (SSH via .243 after live L4 patch restored endpoints). Commits: 178d937f (docs plan), b98c0817 (fix CNP). Base integrity PASS vs forgejo/main 058c38e7. L2+L3 scoped validation PASS. PR creation BLOCKED: `gt doctor` HTTPS :443 000000 (gateway 503 global, same incident) — PR to be opened once gateway API recovers; branch is pushed and safe.

L4: 2026-11-02 pre-reboot handoff — live L4 re-applied, pod 1/1, endpoints http+ssh populated, kube-probe 200, SSH VIP .243:2222 OPEN. All 4 commits pushed to `forgejo/fix/forgejo-cnp-l4` (178d937f, b98c0817, bb573cc4, 5fb299f5). PR creation still blocked by gateway HTTPS 503 → open after node reboot via normal `gt pr create`. Flux will revert the live patch within minutes (pod back to 0/1 until PR merges); the durable fix is the pushed branch. Human runs `doas reboot` next.
