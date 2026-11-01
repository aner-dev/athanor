# ci-setup-timing — `time -p` al Setup de pr-gate (instrumentar antes de cachear)

Micro-slice de medición (opción A elegida por el humano): el setup ~10-12s/job no tiene desglose — los gate steps llevan `time -p` pero el Setup no. Agregar `time -p` a la línea `mise install` en los 9 bloques Setup verbatim de `pr-gate.yaml` deja el costo real en los logs (grepeable vía `fj-ex`), para leer 2–3 runs post-merge y decidir `actions/cache` con datos. Sin cambio funcional.

## Specs

- S1: "agregar `time -p` a la línea `mise install --locked` en los 9 bloques Setup verbatim de `pr-gate.yaml`"
- S2: "Sin cambio funcional: misma lista de tools, mismo orden, mismo flag `--locked`; solo prefijo `time -p`"
- S3: "NO tocar: listas de tools, checkout blocks, retry blocks, gates L1→L4, otros workflows"
- S4: "PR único contra `forgejo/main`; 1 commit work-unit"

## Decisions

- D1: solo `mise install` lleva `time -p` (`mise trust` es despreciable y el step ya mide el resto en la UI por-step). 9/9 líneas idénticas → reemplazo mecánico con `sd` (repo-pinned), imposible con Edit por no-uniqueza.
- D2: alcance = solo `pr-gate.yaml` (el loop de feedback del dolor). `publish-crds.yaml`/`src-build-verify.yaml` quedan fuera (otra cadencia).
- D3: la lectura de datos (2–3 runs) y la decisión de caché son post-merge, fuera de este slice.

## Tasks

- [ ] T1 (S1/S2/S3, route: direct-inline, evidencia: 1 área `.forgejo/workflows/`, 1 archivo): `sd` de las 9 líneas + `yq` parse + `git diff` review línea por línea. Commit: work-unit.
- [ ] T2 (S4): `check-base-integrity.sh --base forgejo/main --all`, push `forgejo`, PR con template. Commit: doc close.

## Log

- L1 (2026-11-01, request verbatim): "A" (respuesta a: instrumentar-primero con `time -p` al Setup vs aceptar ~139s y cerrar).
- L2 (2026-11-01, explore): PR #265 sigue `open` (merge-ready: main 59d12eb4 + 8 schemas de #265 → coverage PASS cero gaps, verificado en throwaway removido). 9/9 líneas `mise install` idénticas en `pr-gate.yaml@forgejo/main`. Worktree `feat/ci-setup-timing` sobre `forgejo/main` (`59d12eb4`).
