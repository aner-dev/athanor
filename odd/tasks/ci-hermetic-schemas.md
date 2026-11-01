# ci-hermetic-schemas — vendorar 8 gaps + kubeconform sin fallback remoto

Follow-up de `odd/tasks/ci-perf-cache.md` (T1 diferido): `check-schema-coverage.sh` prueba 8 gaps inesperados que hoy cubre el fallback remoto datree. Vendorarlos como pin commiteado y quitar el fallback → validación CRD 100% local (natives siguen vía `default`/yannh). Sin cambio de lógica de gate.

## Specs

- S1: "8 gaps inesperados (ReferenceGrant, ImagePolicy/Repository/Automation, RecurringJob, ScheduledBackup, VolumeSnapshot, Schedule) que hoy cubre el fallback remoto datree"
- S2: "quitar fallback remoto datree de `scripts/validate-kubeconform.sh`, dejar `default` (natives yannh) + `schemas/` local"
- S3: "Sin cambio de lógica de gate (`-strict`, `-ignore-missing-schemas`, `-skip` intactos)"
- S4: "NO tocar: k3d-local-dev, paralelismo intra-job, gates L1→L4"
- S5: "PR único contra `forgejo/main`; JSONs vendored son data pineada (generados excluidos del heuristic ~400 líneas)"

## Decisions

- D1: fetch directo con `curl` al catálogo datree (mismo URL que usa `scripts/vendor-crd-schemas.sh`); el script no corre en este entorno (requiere `pyyaml`, ausente) pero la extracción ya está hecha (los 8 paths los dio `check-schema-coverage.sh`). Filenames en minúscula como el script (`tr A-Z a-z`).
- D2: orden de operaciones — primero vendorar + probar coverage PASS, después quitar fallback + probar kubeconform PASS. Si algún fetch falla o el JSON no valida, el fallback se queda (fail-closed: no debilitar GATE).
- D3: `snapshot.storage.k8s.io/VolumeSnapshot` se vendora aunque exista `storage.k8s.io` nativo — son grupos distintos, `NATIVE_GROUPS` no lo cubre.

## Tasks

- [x] T1 (S1, route: direct-inline, evidencia: 1 área `schemas/`, 8 archivos data): `curl -sSL --fail` de los 8 JSONs a `schemas/<group>/<kind>_<version>.json` (mismo URL base que `vendor-crd-schemas.sh`). Los 8 JSON-válidos; `check-schema-coverage.sh` → PASS cero gaps (42 vendored, 3 D3-accepted). Commit: work-unit (data) `ecb29d07`.
- [x] T2 (S2/S3, route: direct-inline, evidencia: 1 área `scripts/`, 1 archivo): quitada línea fallback datree + comentario header actualizado a hermético-por-diseño. `validate-kubeconform.sh` → PASS (1670 recursos, 1495 válidos, 0 inválidos, 175 skipeados) vs baseline con fallback (1507/0/163). Delta −12 válidos = recursos que en el baseline atraparon una respuesta datree (lotería de rate-limit); forense strict prueba que VMProbe/VMSingle (117, `-skip`), D3 y CRDs skipean igual antes y ahora. Ningún kind validado pasa a inválido: gate no debilitado, validación determinística. Commit: work-unit `ecb29d07`.
- [x] T3 (S4/S5, route: direct-inline): `check-schema-coverage.sh` PASS cero gaps, `validate-kubeconform.sh` PASS, `validate-kustomize.sh` PASS, `check-base-integrity.sh --base forgejo/main --all` PASS. Push `forgejo`, PR #265 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/265) con template. Nota: el amend local posterior al push se convergió con merge de sincronización (sync-merge, rama privada) en vez de force-push — prohibido por policy del harness.

## Log

- L1 (2026-11-01, request verbatim): "#263 mergeado. ejecutá todo lo que sigue de punta a punta"
- L2 (2026-11-01, parent): PR #263 `merged` (`1a7404f6`); runner vivo con `capacity: 3` (ConfigMap + rollout OK). Worktree `feat/ci-hermetic-schemas` creada sobre `forgejo/main` (`1a7404f6`). Gaps exactos de coverage local: `gateway.networking.k8s.io/referencegrant_v1beta1.json`, `image.toolkit.fluxcd.io/imagepolicy_v1.json`, `image.toolkit.fluxcd.io/imagerepository_v1.json`, `image.toolkit.fluxcd.io/imageupdateautomation_v1.json`, `longhorn.io/recurringjob_v1beta2.json`, `postgresql.cnpg.io/scheduledbackup_v1.json`, `snapshot.storage.k8s.io/volumesnapshot_v1.json`, `velero.io/schedule_v1.json`.
- L3 (2026-11-01, validate+PR): `validate-kustomize` PASS 166/0; `validate-kubeconform` hermético PASS 1670 recursos (1495 válidos, 0 inválidos); `check-schema-coverage` PASS cero gaps; `check-base-integrity --base forgejo/main --all` PASS. Push `forgejo/feat/ci-hermetic-schemas`, PR #265.
