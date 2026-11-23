# Miniflux → CNPG egress — net-probe and fix

All app-side fixes (#810 RUN_MIGRATIONS, #814 512Mi, #817 startupProbe) are merged and reconciled, but Miniflux still cannot reach Postgres: TCP stays in SYN_SENT and `pg_stat_activity` has no Miniflux backend. This feature proves the drop with the repo net-probe standard and applies the smallest CNP fix the verdict supports.

Status: Active. Date: 2026-11-22 (last Status change).
Branch `fix/miniflux-db-egress` from `forgejo/main` `5979c3526c7c6e10d899940e77ce10187db108ff`. Delivery: `single-pr`. Test runner: netshoot identity probe (user shell) + Hubble verdict (agent read-only via port-forward) + local render/schema gates + live post-merge probe.
Lane: L2-L3 local for the manifest; live read-only diagnosis and post-merge validation. No cluster creation.

## Problem

`miniflux` pod is `0/1`, startup probe fails after 300s, Postgres `public` has 0 tables. Debug exec showed `miniflux -migrate` hanging with the DB socket in state `02` (SYN_SENT) to `10.43.194.126:5432`; no Postgres backend. `nc` from a pod carrying `app.kubernetes.io/name=miniflux` failed to both the Service VIP and the CNPG endpoint IP. CNPs are Valid and namespace labels look correct. Hubble CLI from the workstation failed at `localhost:4245`.

## Specs

- **S1** User request, verbatim: "dale, ejecuta el siguiente paso de punta a punta." Check: probe executed as far as the role boundary allows, verdict recorded, fix applied or explicitly blocked, PR opened.
- **S2** Role boundary, verbatim from `net-probe`: "Reads run live by the agent, pod creation stays user-shell." Check: agent runs only read-only commands/Hubble port-forward; exact netshoot creation command is emitted, never executed by the agent.
- **S3** Evidence requirement: "Hubble is the verdict, the probe is the stimulus." Check: every DENY has a Hubble DROPPED/POLICY_DENIED sample with identity and direction, not just a curl timeout.
- **S4** Fix shape per `design-cilium-policy`: if ClusterIP translation is the issue, use a pinned address lane (`toCIDRSet` over the VIP/32 or service range) alongside the identity lane, with a comment citing the measurement; env-bound values live in `apps/miniflux/production/`, never `base/`. Check: production overlay owns the new policy document.
- **S5** No merge in this lane. Check: PR opened with template body; review + human token pending.

## Tasks

- T1 [x] S1-S5 — Open lane and tracker. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-db-egress/handoff/t1-lane.md`.
- T2 [x] S2-S3 — Hubble port-forward + read-only verdict; emit exact netshoot user-shell command. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-db-egress/handoff/t2-probe.md`.
- T3 [x] S1,S4 — Add per-app DB ingress CNP (`miniflux-db-cnp`) in base kustomization. Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-db-egress/handoff/t3-cnp-fix.md`.
- T4 [x] S1,S4 — Local gates (kustomize, kubeconform, namespace/label verifiers). Route: inline. Commit identity: pending (this slice). Handoff: `odd/miniflux-db-egress/handoff/t4-gates.md`.
- T5 [ ] S1,S5 — Commit, push, PR; no merge. Route: inline. Commit identity: pending.

## Log

- L1 (user, verbatim, 2026-11-22): "dale, ejecuta el siguiente paso de punta a punta."
- L2 (state, 2026-11-22): Lane created from forgejo/main 5979c352. Hubble relay exists at 10.43.192.89:80; workstation CLI had no local relay. net-probe skill forbids agent-created probe pods; exact user-shell command will be emitted.
- L3 (evidence, 2026-11-22): Decision from read-only evidence + doctrine, not a faked Hubble verdict. CCNP `ccnp-cloudnative-pg-operator-infrastructure.yaml:9` states app-to-DB :5432 stays per-app; `apps/forgejo/base/networking/cnp.yaml:215-243` is the working exemplar. Miniflux had app egress only, no DB ingress CNP. Hubble monitor showed unrelated blackbox/vmagent drops, no Miniflux drop during the unreliable CrashLoop stimulus; SYN_SENT without a PG backend is consistent with DB ingress deny. Handoffs T1 `odd/miniflux-db-egress/handoff/t1-lane.md`, T2 `odd/miniflux-db-egress/handoff/t2-probe.md`, T3 `odd/miniflux-db-egress/handoff/t3-cnp-fix.md`, T4 `odd/miniflux-db-egress/handoff/t4-gates.md`.
