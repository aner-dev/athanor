# media-rbac-baseline — narrow RBAC/exec contract for the media namespace

Kubernetes good practice is least-privilege declarative RBAC plus audit, not a giant markdown matrix for every namespace. This slice creates one ADR-governed baseline for `media` only: identities, verbs, subresources, exec ceremony, owner and gate. It does not change manifests or touch the cluster.

Status: Closed. Date: 2026-11-22 (last Status change).

Branch `refine/media-rbac` from `forgejo/main` `940637f1d`. Delivery: `single-pr`. Test runner: `bash scripts/check-media-rbac.sh --self-test` plus `bash scripts/check-adr.sh --base forgejo/main`.
Lane: none (docs, ADR, checker script and local shell test only; no Kubernetes manifests, no cluster or live access).

## Problem

A `pods/exec` grant or a standing human credential can bypass CNP, gateway auth and app auth, and reach the single shared `/data` claim. ADR-115 defines verb-level discipline but no `media` instance; ADR-117 compensators and its promised gate are unwired. A cluster-wide baseline would answer this one namespace at disproportionate maintenance cost.

## Specs

- **S1** "creemos esa baseline para el media namespace" — an ADR-governed baseline must exist for `media`: identities, verbs, subresources, exec ceremony, owner and gate. Check: `scripts/check-odd-plan.sh` and `scripts/check-adr.sh` pass; checker + local test pass.
- **S2** "un RBAC contract para todos los namespaces de todo el cluster es una práctica normal o si quizás estoy haciendo un over engineering" — the research verdict must be recorded in `## Log`; cluster-wide baseline is a non-goal with a concrete generalization trigger. Check: Log entry cites Kubernetes RBAC good practices, OWASP 2025 K02 and `docs/testing/security-cadence.md:45-68`.
- **S3** "mapear verbos sub resources gates y tests" — matrix names `get/list/watch`, `pods/exec`, `pods/portforward`, `pods/attach`, `secrets`, `create/token` where applicable; one checker script and one test script. Check: test proves clean fixture accepted and `pods/exec` fixture rejected.
- **S4** "no deberíamos establecer una baseline markdown documentation file que sirva como standard del RBAC para todos los namespaces" — no loose markdown-only cluster-wide standard. Check: artifact is ADR + convention doc; no `docs/conventions/*rbac*all-namespaces*` path in diff.
- **S5** "no deberíamos tener ningún pod pudiendo ver Data y que solo pueda Longhorn, por ejemplo?" — baseline states the correct invariant: only declared writers mount whole claim, readers use RO `subPath`, no standing `pods/exec`; "only Longhorn" recorded as unattainable (ADR-114). Check: no mount/PVC manifest changes; limitation in ADR Consequences.
- **S6** "ese pod y Q config no está siendo aplicado el estándar o disciplina de seguridad que tenemos upon Data Volume" — baseline applies ADR-115 to `media`, records ADR-117 C1-C5 as compensating-but-unwired and `scripts/check-media-namespace.sh` as follow-up. Check: baseline names ADR-115, ADR-117, ADR-120 and the absent gate.

## Tasks

- T1 [x] S1,S2,S4,S5 — record research verdict, lane and scope in the plan. Route: inline. Commit: tracker commit.
- T2 [x] S1,S4,S5,S6 — author new ADR + atomic INDEX row/chain. Route: delegated. Commit: ba2a765a2.
- T3 [x] S1,S2,S3,S6 — author `docs/conventions/media-rbac-baseline.md` verb/subresource matrix. Route: delegated. Commit: ba2a765a2.
- T4 [x] S3 — author `scripts/check-media-rbac.sh` + `tests/scripts/test-media-rbac.sh`. Route: delegated. Commit: ba2a765a2.
- T5 [x] S1-S6 — run check-adr, check-odd-plan, checker self-test, base integrity. Route: inline. Commit: ba2a765a2 code + evidence entry in final tracker commit.

## Log

- L1 (user, verbatim, 2026-11-21): "Ok, pero hacer el explore necesario para ver si en production environments de Kubernetes un RBAC contract para todos los namespaces de todo el cluster es una práctica normal o si quizás estoy haciendo un over engineering y una maintenance demand muy grande al mapear verbos sub resources gates y tests y demás ya que no sé si un baseline Airbac para todo el cluster es una implementación muy buena a long term o caigo en el over engineering innecesariamente y ni siquiera sé si es usado a tal punto en production environments o al menos recomendado mejor en best practices de cubernetes pero bueno creemos esa baseline para el media namespace"
- L2 (decision, 2026-11-21): Kubernetes RBAC good practices, CIS-aligned hardening and OWASP Kubernetes Top Ten 2025 K02 recommend least privilege, namespace-scoped Role/RoleBinding, no wildcard verbs/resources, RBAC drift audits and API audit logging. They do not prescribe a single document mapping every verb/subresource for every namespace. The repo records that shape in `docs/testing/security-cadence.md:45-68` (K02 Overly Permissive Authorization, K04 policy-engine gap, K10 logging). Cluster-wide markdown baseline is therefore high-maintenance and not evidence-backed; the proportionate slice is one ADR-governed `media` baseline with a checker, generalized when a second namespace needs the same matrix.
- L3 (state, 2026-11-21): T1 handoff `odd/media-rbac-baseline/handoff/plan.md` — `refine/media-rbac` opened from `forgejo/main` @ 940637f1d with `wt switch --create --base forgejo/main --no-cd`; worktree `/home/aner/workspaces/homelab.refine-media-rbac`. Slug validated against `docs/conventions/branch-worktree-naming.md`: `refine/` is the closed-set prefix for polish over a deployed area with no new workload; `media-rbac` is lowercase, hyphenated and under 30 chars.
- L4 (scope, 2026-11-21): no ROMM/games retirement, no cluster-wide RBAC baseline, no Kubernetes manifest changes, no push or PR. Those remain separate decisions.
- L5 (state, 2026-11-21): T2 handoff `odd/media-rbac-baseline/handoff/implementation.md` — ADR-135 + atomic INDEX committed in ba2a765a2 as ADR-134, renumbered after `forgejo/main` #797 allocated 134 to Vaultwarden; `check-adr.sh` PASS 7/7.
- L6 (state, 2026-11-21): T3 handoff `odd/media-rbac-baseline/handoff/implementation.md` — `docs/conventions/media-rbac-baseline.md` committed in ba2a765a2; media-only matrix, no cluster-wide file.
- L7 (state, 2026-11-21): T4 handoff `odd/media-rbac-baseline/handoff/implementation.md` — checker + test committed in ba2a765a2 after RED/GREEN; 6/6 assertions and 2/2 self-test cases pass.
- L8 (state, 2026-11-21): T5 handoff `odd/media-rbac-baseline/handoff/implementation.md` — real fixture gate PASS on 166 manifests, `diff --check` exit 0, base integrity PASS (ancestry + tree drift), tracker check PASS.
- L9 (state, 2026-11-22): closeout handoff `odd/media-rbac-baseline/handoff/closeout.md` — PR #798 merged at `01ac79097` after fresh review; local gates PASS; live lane P3 PASS / P6 SIGNAL; k3d lane P4 PASS / P5 PASS / P7 SIGNAL; combined P1-P5 PASS, P6/P7 SIGNAL, zero FAIL. Harness verdict stays INCOMPLETE because no single lane covers all seven probes. ADR-134 collision after base move was fixed by renumber to ADR-135.
