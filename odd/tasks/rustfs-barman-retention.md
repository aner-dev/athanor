# rustfs-barman-retention — fix completo retention Barman vs RustFS

Status: Closed. Lane: `fix/rustfs-barman-retention` off `forgejo/main` (merge PR #1108, `d2be498d5`). T5 cerrada en `chore/closeout-audit-skill`: TIL + índice, ver abajo L5.
Un cambio, una rama: bump RustFS al primer release con el fix `//` + corrección del trailing slash en los 3 destinationPath CNPG. Sin el bump, el 400 persiste; sin la corrección, el listado post-fix devuelve página vacía.

## Specs

- S1 (bump): chart `rustfs` en `infrastructure/controllers/extended/storage/rustfs/base/helm-release.yaml:12` pasa de `"1.0.4"` a `"1.0.5"` — el menor release cuyo changelog incluye `fix(listing): accept literal prefixes with repeated slashes (#8605)`. Fallback: `1.0.7` solo si la retention sigue roja tras S1+S2. Verbatim usuario: "Fix completo".
- S2 (destinationPath): quitar el `/` final en las 3 líneas exactas — `apps/ente/base/storage/cluster-postgresql.yaml:53` (`s3://athanor-backups/ente/`), `apps/forgejo/base/storage/database-postgres.yaml:83` (`s3://athanor-backups/forgejo/`), `apps/miniflux/base/storage/cluster-postgresql.yaml:30` (`s3://athanor-backups/miniflux/converged/`). Sin tocar credenciales, schedules ni retentionPolicy (`30d` intacto). Verbatim usuario: "dale, deja el postmortem y revisa el barman".
- S3 (verificación por efecto, dueña del parent, sin writes del worker): tras el merge, forzar un `Backup` manual por cluster (o esperar el ciclo 10:00) y exigir `Completed` + `barman-cloud-backup-delete` sin `InvalidArgument` en el siguiente ciclo; los backups viejos deben seguir listados (no huérfanos). El worker no hace mutaciones live.

## Tasks

- T1 (S1–S3, doc): lane + este documento como commit #1. Hecho en el commit que abre la rama.
- T2 (S1–S2, worker): implementa los 4 edits + validaciones L2/L3 locales. Sin commits, sin mutaciones live. Cubre S1, S2.
- T3 (S3, parent): verificación live post-merge (Backup manual + log de retention). Cubre S3.
- T4 (parent): push + PR + CI verde + merge + retire del lane. Cierra el fix.
- T5 (parent): Engram closeout + decidir TIL/research solo si el fix enseña regla reusable. **Cerrada**: Engram guardado (`barman-rustfs-double-slash-2026-11-29`) y TIL `docs/til/2026-11-29-rustfs-barman-double-slash.md` con su fila en `docs/til/README.md`.

## Log

- L1 (verbatim usuario): "dale, deja el postmortem y revisa el barman".
- L2 (decisión usuario vía ask): "Fix completo" (value `full`): bump chart 1.0.4→1.0.5+ más corrección del trailing slash en los 3 clusters, con verificación.
- L3 (evidencia, 2026-11-29): `barman-cloud-backup-delete` → `InvalidArgument on ListObjectsV2` idéntico en `ente-db-1` (13:19:56Z) y `forgejo-db-1` (13:12:35Z); upstream `rustfs/rustfs#8591` documenta `prefix=foo//foo/base/` → 400; `#8605` lo arregla pero el changelog `1.0.3...1.0.4` no lo trae y el `1.0.5` sí; pin local sin renovate; WAL archiving OK (no es credencial ni endpoint).
- L4 (riesgo): item 5 (bump de dependencia de plataforma compartida) + item 3 (cambio de destinationPath puede huérfanar catálogo si las keys guardadas tuvieran `//`; PUTs normalizan por #4228 → se asume single-slash, a probar en T3). Verificación independiente al cierre si T3 deja dudas.
- L5 (cierre, 2026-11-29): T3 verificado por efecto en los 3 clusters — backups manuales `completed`, `Applying backup retention policy` sin `InvalidArgument`, backup de forgejo de 43d conservado; el WAL sin podar (15,7 GB) disparó `disk-pressure`, levantado con `rm -rf /var/lib/docker` (daemon muerto) ejecutado por el operador. Decisión fix-docs: un TIL, no research (mecanismo upstream ya documentado en #8591/#8605) y no postmortem (el postmortem del outage ya está en #1105). Estado → Closed.
