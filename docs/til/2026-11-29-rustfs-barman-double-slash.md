# TIL: trailing slash en `destinationPath` rompe la retention de Barman en RustFS ≤1.0.4

**Regla:** en CNPG+Barman contra RustFS, `destinationPath` va **sin `/` final** y el chart debe ser ≥1.0.5. Con `s3://bucket/ente/`, Barman concatena el nombre del server y pide `prefix=ente//ente-db/base/`; RustFS ≤1.0.4 responde `400 InvalidArgument` en `ListObjectsV2` y el podaje de retention muere con `exit 4` en cada ciclo — aunque el backup y el WAL archiving funcionen.

**Evidencia (2026-11-29):**
- `barman-cloud-backup-delete` → `An error occurred (InvalidArgument) when calling the ListObjectsV2 operation: Invalid argument`, idéntico en `ente-db-1` (13:19:56Z) y `forgejo-db-1` (13:12:35Z); `Applying backup retention policy` seguido del error, `RetentionPolicyFailed`.
- Upstream `rustfs/rustfs#8591` reproduce `prefix=foo//foo/base/` → 400 y documenta que el fix `#8605` llegó en **1.0.5**, no en 1.0.4 (aunque el milestone del PR dijera 1.0.4). `#8605` hace que el prefijo con `//` devuelva página vacía: **no** reescribe el path, por eso hay que quitar el slash igual.
- Fix mergeado en PR #1108: `version: "1.0.5"` + `destinationPath` sin slash en ente, forgejo y miniflux; `retentionPolicy: "30d"` intacto.
- Efecto verificado: backups manuales `completed` en los 3 clusters, `Applying backup retention policy` sin `InvalidArgument` después, backup de forgejo de 43 días conservado como base de la cadena de WAL.

**Costo de no verlo:** el WAL de forgejo acumuló 15,7 GB en 20 Gi en 74 días sin poda; la presión resultante puso al nodo en `disk-pressure:NoSchedule` y dejó `miniflux-db-1` en `Pending`.

**Para la próxima:** ante `RetentionPolicyFailed` con `InvalidArgument`, mirá primero la forma del prefijo y la versión del backend — no las credenciales ni el endpoint (el WAL archiving con el mismo secret prueba que ambos andan). No bajar la ventana de 30d: es profundidad de PITR. Ver `odd/tasks/rustfs-barman-retention.md`.
