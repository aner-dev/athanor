# Render once: el merge de L2+L3 que sí era seguro fusionar

## Context

El triple render (validate-kustomize + validate-kubeconform + check-schema-coverage ≈ 660 builds/run) era el costo #1 del CI. El miedo a fusionarlos era romper paridad de veredictos o resucitar el OOM del 2026-10-12 (materializar el bundle completo en memoria tumbó 27G).

## Surprise

Tres cosas que el explore reveló y cambiaron el diseño:

1. **kubeconform ya renderizaba una vez** (bundle en disco + fase 2 per-overlay solo en falla). El desperdicio real eran los OTROS dos renders, no ese.
2. **Los walkers discrepan en edge files**: `is_parked` (semántico) vs `[ ! -s ]` (tamaño). Un overlay comments-only es SKIP-empty en L2 pero SKIP-build-fail en L3 — ambos SKIP, exit 0. El merge lo reproduce exacto: clasifica con `is_parked` para las líneas L2, pero prueba 0-byte vs build para los contadores L3. Sin esa distinción, los contadores diferían (0/4 vs 1/3).
3. **La prueba de paridad costó 4 pasadas locales** (~1 min total, no horas): baseline de los 3 scripts + merged. Unión de líneas de veredicto idéntica, summaries byte-idénticos (L2 219/0/4, kubeconform 2135/1928/0/0/207 + 219/1/3, coverage 45/42/3-aceptados/0-huérfanos), fixture-tests verdes. Sin esa comparación, el `set -e + pipefail` + scanner suelto que metí (y corregí) hubiera abortado el gate en silencio.

## Next time

- Antes de fusionar gates: inventario de semánticas (walkers, exit codes, SIGNAL vs GATE) + prueba de paridad baseline-vs-nuevo con diff, nunca "se ve igual".
- `[skip ci]`: propuesto para pushes solo-docs/tracker (cada push a un PR dispara 13 jobs; los 3 pushes de bookkeeping de fix/ci-cache quemaron ~40 ejecuciones). Verificación pendiente y barata: el próximo push solo-docs lleva `[skip ci]` en el head commit y se observa cero runs en 3 min; si aparece run, se descarta el bullet.
- Push discipline (ya en ci-workflow-standard.md): local-gates-before-first-push + bookkeeping bacheado en work-unit commits.
