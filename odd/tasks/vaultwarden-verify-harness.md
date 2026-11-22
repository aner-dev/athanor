# vaultwarden-verify-harness — close the open verification gates with a reusable skill and verifier

PR #797 merged and the OpenBao payload was converged, but `odd/vaultwarden/testing-plan.md` still records 5 passed / 11 not-run and the post-merge evidence lives only in chat. This lane turns the remaining Vaultwarden checks into repeatable evidence: a repo skill for read-only live verification, a lane-local verifier with an honest registry row, and one authorized operation at a time for the live mutations. Owner-only browser gates stay last, with a guide.

Status: Active. Date: 2026-11-22 (last Status change).
Parent track: odd/tasks/vaultwarden-integration.md (PR #797 merged; that tracker reached terminal state before this new track opened).

Branch `feat/vaultwarden-verify-harness` from `forgejo/main` `0a4801dc59561792cd5d600e154eba32fbf6b6b9`. Delivery: `single-pr`. Test runner: `bash tests/scripts/test-vaultwarden-live-verdicts.sh` + `mise run testing:contract` + `mise run testing:workload` + `bash scripts/check-odd-plan.sh`.
Lane: live

Lane rationale: read-only probes and one-at-a-time live mutations against the merged workload; code slices stay L2-L3 local and use k3d `disposable-full` where a cluster is needed.

## Specs

- **S1** — Complete the remaining work, verbatim user request: "todo lo de que lo que está abierto quiero ejecutar todos los tests agenti skill creation harness extension etc etcétera sobre bot orden tiene que ser todo completo así que como proseguimos?" Acceptance: every open item from the PR #797 post-merge report is either closed with measured evidence or explicitly marked as an owner-only/deferred gate; no SKIP is reported as PASS.

- **S2** — Extension shape, verbatim selected option: "Skill + verificador (recomendado)". Acceptance: one new `.agents/skills/<name>/SKILL.md` registered in `AGENTS.md`, plus one executable verifier under `tests/scripts/` with a `docs/conventions/verifier-registry.md` row. The verifier stays outside `testing:contract` because that runner declares a fixed seven-probe list; no eighth probe is added.

- **S3** — Live mutations, verbatim selected option: "Sí, con gate por operación". Acceptance: Longhorn Volume label, `IP_HEADER` measurement/change, break-glass W10/W11/W14/W16 and the restore drill are each preceded by a scoped authorization naming the exact operation and a rollback; no blanket permission is inferred from this selection. Each executed operation is recorded in this document's Log with its evidence.

- **S4** — Owner-only gates, verbatim selected option: "Guía al final (recomendado)". Acceptance: real web-vault fill, WebAuthn registration and the KeePassXC→Vaultwarden cutover stay last; the agent supplies a step-by-step guide with guard rails, never performs them, never asks for credentials.

- **S5** — Post-merge truth in the conformance plan. Acceptance: `odd/vaultwarden/testing-plan.md` records the measured post-merge state (ESO Ready, Secret exists by name only, Pod Running/Ready, HelmRelease Ready/Released, HTTPRoute Accepted + ResolvedRefs, DNS `192.168.100.241`, anonymous edge `302`, in-pod native API `401`), separates "code only" from "redirect target verified", and keeps W7/W10-W16 honest about what remains. No secret value appears.

- **S6** — Hubble evidence discipline. Acceptance: W12 is PASS only with a bounded `policy-verdict` window showing the allowed ingress identity during real edge traffic; without Relay or verdicts it is `UNAVAILABLE`, never inferred green. The CNP is not widened to make a probe pass.

- **S7** — Repeatability boundary. Acceptance: the new verifier exits 0 only when read-only probes succeed, exits nonzero on a real FAIL, and uses an explicit UNAVAILABLE exit/status when a required tool or access is missing. It never writes to the cluster, never reads secret material, and is registered as `behavioral` + lane-local, never wired into Forgejo CI.

- **S8** — Measured ingress identity for the Vaultwarden CNP. Evidence: four policy-verdict lines to `10.42.0.200:8080` with `remote ID host`, `action allow`, and `reserved:ingress 8080/TCP` at 0 packets (L5). Acceptance: the workload CNP names both `ingress` and `host` on the same port-pinned rule, with the measurement in a comment; the k3d `cilium-dbg preflight validate-cnp` gate is green; no `world` peer and no port widening.

- **S9** — Longhorn enrollment of the Vaultwarden volume. Acceptance: `volumes.longhorn.io/pvc-dde3e00e-f1a6-4502-ad89-bb12439a010c` carries `recurring-job-group.longhorn.io/irreplaceable=enabled`, verified after the authorized label mutation; snapshot/backup firing remains a scheduled-window observation, not an immediate claim.

## Tasks

- T1 [ ] S1-S4 — Open lane, write this tracker and Engram mirror, commit as branch commit #1. Route: parent inline. status: done; evidence: signed commit `cbc90d75e`, plan PASS 1/0 after fixing header shape.
- T2 [ ] S2 — Author `.agents/skills/vaultwarden-live-verification/SKILL.md` and register it in `AGENTS.md`. Route: gentle-ai-worker. status: done; evidence: signed commit `101c2c23d`, 48 lines, structural check passed (six sections, quoted one-line description, 330 words), `git diff --check` exit 0.
- T3 [ ] S2, S5, S7 — Author `tests/scripts/test-vaultwarden-live-verdicts.sh`, add its `verifier-registry.md` row, and update `odd/vaultwarden/testing-plan.md` with measured post-merge evidence. Route: gentle-ai-worker. status: done; evidence: signed commit `fd001f324`, offline fixture 3/3 paths PASS (exit 0/1/2), `testing:workload` FILLED 8/8, `testing:contract` honest INCOMPLETE 2 PASS/5 SKIP, plan PASS 1/0, `git diff --check` exit 0.
- T4 [ ] S1, S6 — Run W8 `Location` capture and W12 bounded Hubble verdict window; record PASS/UNAVAILABLE with evidence. Route: parent inline. Evidence: pending.
- T5 [ ] S1 — Close `testing:contract` INCOMPLETE with a declared disposable-full cluster, or keep the five SKIPs explicit. Route: parent inline. Evidence: pending.
- T6 [ ] S1, S3 — Longhorn Volume label and recurring-job firing evidence, with one scoped authorization and rollback. Route: parent inline. Evidence: pending.
- T7 [ ] S1, S3 — Measure client-IP propagation and decide `IP_HEADER`/trusted-proxy change with one scoped authorization. Route: parent inline. Evidence: pending.
- T8 [ ] S1, S3 — Break-glass W10/W11/W14/W16 drill with per-operation authorization, rollback and timings. Route: parent inline. Evidence: pending.
- T9 [ ] S1, S3 — Restore drill from a verified snapshot with per-operation authorization and recorded RTO. Route: parent inline. Evidence: pending.
- T10 [ ] S1, S4 — Produce the owner-only guide for fill, WebAuthn and cutover; human executes last. Route: parent inline. Evidence: pending.
- T11 [ ] S1, S2, S5 — Run local gates + RED/GREEN for the new verifier, push, open PR, fresh review, merge. Route: parent inline. Evidence: pending.
- T12 [ ] S1 — Close this tracker with terminal evidence and route follow-ups. Route: parent inline. Evidence: pending.
- T13 [ ] S8 — Correct `apps/vaultwarden/base/networking/cnp.yaml` to name `host` alongside `ingress` on port 8080, with measured evidence in the comment. Route: parent inline with `design-cilium-policy`. Evidence: pending.
- T14 [ ] S9 — Apply and verify the Longhorn Volume label on the Vaultwarden PVC's volume. Route: parent inline. Evidence: signed label mutation verified in L7.

## Log

- L1 (user, verbatim, 2026-11-22): "todo lo de que lo que está abierto quiero ejecutar todos los tests agenti skill creation harness extension etc etcétera sobre bot orden tiene que ser todo completo así que como proseguimos?"
- L2 (decision, 2026-11-22, verbatim selected options): "Skill + verificador (recomendado)"; "Sí, con gate por operación"; "Guía al final (recomendado)". Scope fixed: skill + executable verifier, live mutations only with a per-operation gate, owner-only browser gates last with guidance.
- L3 (state, 2026-11-22): lane opened with `wt switch -c feat/vaultwarden-verify-harness --base forgejo/main` from `0a4801dc59561792cd5d600e154eba32fbf6b6b9`; branch slug 26 characters, inside the ≤30 convention. The earlier candidate `feat/vaultwarden-verification-harness` was rejected at 31 characters before creation.
- L4 (evidence, 2026-11-22): two independent writer units completed with disjoint edit surfaces. T2 produced `.agents/skills/vaultwarden-live-verification/SKILL.md` + one `AGENTS.md` entry (commit `101c2c23d`); T3 produced the read-only eight-probe verifier, its three-path offline fixture, one `behavioral` lane-local registry row, the rule-5 status note in `docs/guides/testing-and-validation.md`, and the post-merge evidence in `odd/vaultwarden/testing-plan.md` (commit `fd001f324`). Parent re-ran every gate: fixture 3/3, `bash -n` both scripts, `testing:workload` FILLED 8/8, `testing:contract` INCOMPLETE 2/5/0 (never PASS), `check-odd-plan` PASS 1/0, `git diff --check` 0. Slice boundary recorded: three signed commits on this branch, three smaller work units, no live cluster call in T2/T3. Next is T4 (W8 `Location` + W12 bounded Hubble verdict) and T5 (`testing:contract` cluster half), both parent-owned.
- L5 (measured finding, 2026-11-22): W8 `Location` captured — `https://auth.atanor.local/?rd=https%3A%2F%2Fvaultwarden.athanor.local%2F&rm=GET`, so the redirect target is now proven, not just the 302 code. W12 bounded 25 s `cilium-dbg monitor --type policy-verdict` on `pod/cilium-d62r8` with three concurrent edge curls (all 302) produced four verdict lines to `10.42.0.200:8080`: `local EP ID 403, remote ID host, ingress, action allow, match L3-Only`. `cilium-dbg bpf policy get 403` shows `Allow Ingress reserved:host + reserved:kube-apiserver ANY` with 2017 packets, and `Allow Ingress reserved:ingress 8080/TCP` with **0 packets**. The CNP's `fromEntities: ingress` lane is loaded but inert; the real gateway hop arrives as `reserved:host` and is allowed by a separate baseline. The W12 expectation as written (peer is `ingress`) therefore FAILS; `world` was not observed and no policy was widened. Fix direction: evidence-backed CNP change to name `host` on 8080, via the Cilium policy authoring skill and a disposable gate, subject to the per-operation gate.
- L6 (state, 2026-11-22): `CONFORMANCE_CLUSTER=live mise run testing:contract` produced `PASS 3 | SKIP 3 | FAIL 0 | SIGNAL 1`, verdict `INCOMPLETE — 3 probe(s) need a cluster`. P3 data-sources became PASS; P6 backup is a RED signal (0/12 enrolled volumes fresh, 37 unenrolled, including `pvc-dde3e00e...` = the Vaultwarden volume); P4/P5/P7 still require k3d. A full 7/7 PASS is unreachable from the `live` vehicle alone; the k3d half needs a rootful-podman host gate. No SKIP was reported as PASS.
- L7 (authorized mutation, 2026-11-22): owner selected "Sí, aplicar label (recomendado)" for Longhorn. Read before: volume `pvc-dde3e00e-f1a6-4502-ad89-bb12439a010c` had only `recurring-job-group.longhorn.io/default=enabled`. Command: `kubectl -n longhorn-system label volumes.longhorn.io pvc-dde3e00e-f1a6-4502-ad89-bb12439a010c recurring-job-group.longhorn.io/irreplaceable=enabled --overwrite` → `volume.longhorn.io/... labeled`. Read after: both `default=enabled` and `irreplaceable=enabled` present; no other label changed. Rollback (not executed): `kubectl -n longhorn-system label volumes.longhorn.io pvc-dde3e00e-f1a6-4502-ad89-bb12439a010c recurring-job-group.longhorn.io/irreplaceable-`. T14 evidence.
- L8 (decision, 2026-11-22): owner selected "Corregir CNP a host (recomendado)" and "Sí, abrir k3d (recomendado)". S8/T13 opened on this same branch as a fix round; the disposable k3d gate plus a fresh PR review are required before the CNP change reaches main.
