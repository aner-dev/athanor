# ODD — Slice 2 piloto ocr SIGNAL: cerrar deuda + N=10

Time-boxed: llevar el piloto de 3 datapoints a 10 y cerrar la deuda registrada en la sesión de verificación 2026-11-28. Report-only hasta el PR; el merge lo ordena el humano.

## Specs

- S1 (autorización): "ok dale, ejecuta todas las oepraicones para cerrar deuda, slices, etc" — vale como autorización de ejecución del slice (push de ramas `test/*` + `docs/*`, apertura y cierre unmerged de PRs sonda). El merge del PR de deuda queda pendiente de token separado.
- S2 (diseño del slice): "Propón el próximo slice para llegar a 10 datapoints (faltan 8): qué PRs con qué diffs conviene revisar (mezcla de rojo/amarillo/verde), y cómo medir precisión sin ensuciar el tronco." — sondas en ramas `test/*`, se cierran unmerged; la precisión la dictamina el humano finding por finding.
- S3 (gate de merge): "el merge o el cierre lo ordeno yo después" — ningún merge sin token explícito posterior.
- S4 (break-even, de `odd/tasks/ocr-signal-pilot.md` S5): el piloto continúa iff sobre N>=10 PRs representativos: `P >= 0.5 accionable` AND `R <= +10 min p95` AND `M <= 2 h/mo`.

## Tasks

- T1 deuda docs [route: parent, surfaces: `odd/tasks/ocr-signal-pilot.md`, `docs/audits/OCR_PILOT_MEASUREMENTS.md`, `docs/conventions/ocr-review-activation.md`] — L25 ya existe como commit huérfano 7824f7076 (adoptado por cherry-pick, no reescrito); crear el harness T2 que falta; corregir `/ocr` muerto en el semáforo; sale como PR verde (datapoint G1).
- T2 adoptar D3 [route: parent] — PR #1074 (abierto por la sesión anterior, review 11 de ocr-bot ya posteada): registrar como datapoint 3, cerrar unmerged al final del slice.
- T3 sondas rojas R1/R2 [route: parent, branches `test/ocr-slice2-*`] — R1: comment-only en `tofu/` (negativo correcto en rojo); R2: flaw sembrado en CNP per-app (over-permissive). Cerrar unmerged.
- T4 sondas amarillas Y1/Y2/Y3 [route: parent] — Y1: low genuino sembrado en `scripts/` (prueba el ruteo `OCR_ROUTE_SEVERITY_BELOW=low` a summary); Y2: medium sembrado (false-clean `| head`, relevante al homelab); Y3: comment-only en values (negativo correcto en amarillo). Cerrar unmerged.
- T5 sonda verde G2 [route: parent] — scratch en `odd/` (verde por classifier): verificar skip sin llamada LLM (run success + cero reviews). Cerrar unmerged.
- T6 tabla N=10 [route: parent] — precisión por datapoint, latencia p95, costo; veredicto humano de accionabilidad finding por finding; veredicto vs S4; registrar en plan + measurements.
- T7 cierre — sondas cerradas, PR deuda verde listo para token de merge, worktree retirado con `limpia`.

## Log

- L1 (2026-11-28): S1 + S2 + S3 como autorización y diseño del slice. Estado heredado: D1 #1068 (review 10, 0 findings, 9663 tok, 9s), D2 #1076 (review 13, 2 findings, fail-open probado, 23058 tok, 19s, L25 asentado), D3 #1074 (abierto, review 11, 1 inline high, 14545 tok, 11s). L2+L3 falla también en el PR docs #1075 (run 1883): baseline, no lo causan las sondas.

- L2 (2026-11-28): slice ejecutado punta a punta. Adoptados sin duplicar: L25 huérfano (cherry-pick 7824f7076) y D3 (#1074, review 11). 6 sondas abiertas (#1078-#1083) + PR deuda #1077; 7 runs ocr success; reviews leídos por job NAME; 7 PRs cerrados unmerged. Deuda cerrada: measurements creado, semáforo corregido (/ocr muerto, triggers reales, files-API), L2+L3 dictaminado baseline (run 1883 en PR docs #1075 también falla). Pendiente humano: veredicto finding por finding + merge #1077 + limpia de lanes.

- L3 (2026-11-28): humano confirma P=8/8 accionables finding por finding; ordena merge #1077 y limpia total de lanes del piloto.
