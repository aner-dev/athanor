# feat/decloud-tiles-cron — CronJob mensual + decisión documentada

Status: Active
Lane: ~/workspaces/homelab.feat-decloud-tiles-cron — branch feat/decloud-tiles-cron off forgejo/main

## Specs

S1 — "si borralo, y documenta la decision, ejecuta y testeá deeply" — el Job one-shot (que exigía `kubectl delete` manual para reconstruir) se reemplaza por un CronJob, y la decisión de cadencia queda escrita con su razón, no como default implícito.
S2 — Cadencia elegida: **mensual**, `0 4 1 * *` America/Argentina/Buenos_Aires, `concurrencyPolicy: Forbid`, `backoffLimit: 0` (el reintento es la próxima corrida programada, no un bucle sobre un archivo a medio construir), `activeDeadlineSeconds: 5400`.
S3 — Init: re-baja el pbf solo si tiene más de un día (`find -mtime -1`), así un rerun de depuración no re-descarga 436 MB; el archivo de salida previo se borra siempre.
S4 — Evidencia que sostiene la decisión: primer build real 743 MB / `features 2GB` / 6m49s con `-Xmx2g` y 15 Gi. El costo mensual es ~7 min de 4 CPU, y evita el modo de falla "nadie se acordó de reconstruir".

## Tasks

- T1 [x] Job → CronJob con la decisión en el manifiesto
- T2 [x] TIL con las cinco causas y la corrección de la hipótesis errada
- T3 [ ] Gates + push + PR + merge + borrar el Job one-shot completado
- T4 [ ] Test profundo: integridad del archivo, Range, CORS, preflight, autoindex, CronJob programado

## Log

L1 — 2026-11-18: "si borralo, y documenta la decision, ejecuta y testeá deeply. Decime cuando estoy able de testearlo yo mismo en UI".
