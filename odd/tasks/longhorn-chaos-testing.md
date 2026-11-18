# longhorn-chaos-testing — romperlo a propósito, con red

Branch `test/longhorn-chaos` desde `forgejo/main`. Probes live descartables (prefijo `chaos-`, 1 GiB), cero restos verificados al final de cada probe. Nada toca volúmenes reales. Patrón precedente: probe 2026-11-13 (1 GiB, 2 min, verificado `0` leftovers).

## Specs

- **S1** Loop de rotura. Usuario verbatim: "no, ahora tira testing deeply. Crea un testing pod y volume corruption o alguno o varios mecanismos para testear si esto anda y es resiliente. Intenta romperlo, anota y documentá el fix si se rompe, y fixea de nuevo, loop".
- **S2** Gate de seguridad: solo probes descartables en live; si `faulted>0` o `unschedulable>0` o headroom < 10 GiB, no se empieza. Reboot físico de la máquina fuera de scope (requiere ventana + auth separada).
- **S3** Cero restos: cada probe termina con namespace + job + PVC + PV + volume CR + snapshots verificados en `0`. Un leftover es un FAIL del probe, no un detalle.

## Tasks

- P1 [ ] S1+S2+S3 — Cadena backup en vivo: ns chaos-test + PVC 1 GiB + pod writer (seed + sha) + RecurringJob `chaos-test` cron */2 + label; snapshots del job ≤5 min; restore a volumen nuevo vía VolumeSnapshot + checksum match.
- P2 [ ] S1+S3 — Corrupción: overwrite del seed (checksum mismatch = detección), reparación vía restore, re-verificación.
- P3 [ ] S1+S3 — Reattach (delete pod → reattach + datos intactos) + control negativo (delete job → no más snapshots del grupo).
- P4 [ ] S1+S3 — Cleanup total verificado + TIL si hay regla + fix-docs triage. Commit: docs.

## Log

- L1 (user, verbatim, 2026-11-18): "no, ahora tira testing deeply. Crea un testing pod y volume corruption o alguno o varios mecanismos para testear si esto anda y es resiliente. Intenta romperlo, anota y documentá el fix si se rompe, y fixea de nuevo, loop"
- L2 (gate 2026-11-18, parent): health SNAPSHOT-STALE (faulted=0, unschedulable=0, headroom 208 GB) — STALE ≠ inseguro para probes nuevos; se procede. strict-local es WaitForFirstConsumer (el pod dispara el bind). Snapshots vivos: 4 en 4 vols (qbittorrent 2h11m = mechanism proof de jobs con miembros).
