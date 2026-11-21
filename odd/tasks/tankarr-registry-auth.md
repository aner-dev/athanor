# ODD: tankarr-registry-auth — secretRef, pilot closeout and lane hygiene

Status: Active. Date: 2026-11-21 (lane opened; last Status change).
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
- L5: T1 — propuesta `/tmp/tankarr-registry-secrets.proposal.yaml` con dos propiedades `human-ceremony` (`username`, `password`), `rotationClass: external`, `rotationOwner: operator`. `mise run contract:apply -- --proposal ... --dry-run` exit 0; ancla calculada en `victoriametrics`, diff de 24 líneas, `INFO ... nothing written`. Aprobación y apply del contrato siguen siendo puerta humana (`SKILL.md:22-27`).
- L6: T2 — `apps/media/tankarr/base/externalsecret-registry.yaml` (namespace `flux-system`, dockerconfigjson, remoteRef `k8s/flux-system/tankarr-registry`), `spec.secretRef.name: tankarr-registry-secrets` en el OCIRepository y wiring en `base/kustomization.yaml`. `kubectl kustomize` exit 0, 45 líneas; render conserva `namespace: flux-system` en ambos objetos y el `secretRef`.
- L7: T3 — `mise/tasks/cluster/media-seed` (alias `media:seed`) y `tests/scripts/test-media-seed.sh`. Fail-closed: sin `--yes` exit 2, `--dry-run` exit 0 con el conjunto exacto de archivos, `--kind` inválido exit 2, directorio ausente exit 1. `bash tests/scripts/test-media-seed.sh` → `media:seed interface tests PASS`, exit 0. El pod usa un solo volume entry + subPath `media/<kind>` (TIL 2026-11-17) y uid/gid/fsGroup 568.
- L8: T4 — retiro de 13 lanes en total. Los 9 iniciales más `feat/dashboard-komga` y `feat/manga-comics-reader` (PRs #587/#602 merged, ancestors). Los dos restantes se probaron por contenido: `fix/forgejo-registry-in-cluster-bridge` (7 archivos idénticos en `forgejo/main`; único commit local `7c7fd2512` con contenido ya mergeado por #780) y `pilot/tankarr-manga` (docs sustantivos idénticos; la versión de main es superconjunto). `wt remove --force-delete` creó ramas backup automáticas, nadie quedó inalcanzable. Queda `pilot/comics-manga-acquisition` porque PR #762 está abierto.
- L9: validación 2026-11-21: `validate-kustomize` PASS 272/0, `validate-kubeconform` PASS 272 overlays / 0 invalid, `check-base-integrity --base forgejo/main --all` PASS, `check-media` OK, `git diff --check` exit 0, test de interfaz PASS. `check-doc-links` reporta 6 findings NEW que no son de este slice (archivos intactos en forgejo/main); `check-odd-plan` es rojo de baseline (367/400) y el tracker de este lane pasa con alcance `scripts/check-odd-plan.sh odd/tasks/tankarr-registry-auth.md`.
- L10: deck de cierre — el contrato NO fue aplicado; el ceremony con valores humanos y `bao:converge` requieren la aprobación del diff por el operador. Sin eso no hay `ExternalSecret` Ready ni `OCIRepository` Ready en live. Risk: item 2 (credenciales de registry) — verificación independiente pendiente antes de merge.
