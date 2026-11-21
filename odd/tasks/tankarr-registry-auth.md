# ODD: tankarr-registry-auth — secretRef, pilot closeout and lane hygiene

Status: Open. Date: 2026-11-21.
Branch `fix/tankarr-registry-auth`. Base: `forgejo/main@ac4cfbb19`.
Lane: disposable-full. Scope: chart-source auth, media seed tooling, lane retirement. No workload HelmRelease, no 17-app migration.

## Specs

- **S1**: `me confundiste un poco con eso del spec secret ref` — explain and execute the full `spec.secretRef` chain, not a lone YAML field.
- **S2**: `si queda más workflow pendiente para hacer los pilotos` — close the comics/manga and Tankarr pilot workflow that is still executable.
- **S3**: `limpiar` — retire remaining lanes with evidence, never force.
- **S4**: `empezá a planearlo y ejecutarlo de punta a punta en esta sesión ahora` — plan and execute end-to-end in this session, stopping only at real human gates.

## Tasks

- T1 (S1, S4): write `/tmp` contract proposal for the Forgejo registry pull secret, run `contract:apply --dry-run`, show the unified diff. Route: parent. Commit: pending.
- T2 (S1, S4): add `ExternalSecret` in `flux-system` and `spec.secretRef` to `OCIRepository/tankarr-oci-chart`, with kustomize wiring and validation. Route: parent. Commit: pending.
- T3 (S2, S4): add a media seed task so CBZ bytes can be tested without ad-hoc pod chains; verify through the public interface. Route: parent. Commit: pending.
- T4 (S3, S4): resolve the three remaining worktrees by PR state and content evidence; retire only those proven safe. Route: parent. Commit: n/a (lane hygiene).
- T5 (S1-S4): docs, full validation, signed work-unit commits, PR, Engram save. Route: parent. Commit: pending.

## Log

- L1: usuario 2026-11-21: "me confundiste un poco con eso del spec secret ref y ya hice compactation en esta sesión así que si queda más workflow pendiente para hacer los pilotos limpiar ejecutar eso del secret ref etc empezá a planearlo y ejecutarlo de punta a punta en esta sesión ahora"
- L2: corrección de evidencia — el scout leyó el checkout principal stale (`main` 38146a2f0, 39 líneas dirty) y afirmó que `forgejo/main` no tenía los archivos Tankarr/bridge. Verificación con `git cat-file` contra `forgejo/main@ac4cfbb19` refutó eso: `apps/media/tankarr/base/repository-oci.yaml` y `docs/research/tankarr-manga-pilot.md` están presentes; `docs/research/comics-manga-acquisition-lane.md` no (PR #762 abierto).
- L3: puerta humana real — `.agents/skills/secret-contract-proposal/SKILL.md:22-27` exige propuesta en `/tmp`, dry-run, aprobación humana del diff, apply humano, `bao:converge`, `validate` + `bao:audit`. El agente no aplica el contrato por su cuenta.
- L4: naming derivado de `scripts/contract-apply.sh:178-188` — `path: k8s/flux-system/tankarr-registry`, `responsibility: secrets`, `target.secretName: tankarr-registry-secrets`.
