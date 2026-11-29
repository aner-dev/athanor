# TIL: orden de recuperación Ente tras caída de plataforma (DB + ESO)

**Regla:** cuando Ente queda en `CrashLoopBackOff` tras una caída de plataforma, el orden es DB sana → `ClusterSecretStore` `Ready` → `force-sync` de los 4 `ExternalSecret` → recién ahí borrar el pod museum. Borrar el pod antes es un retry inútil.

**Por qué:** el museum hace `panic` en `main.go:1215` (`setupDatabase`) si el primer `dial` a `ente-db-rw:5432` da `connection refused`. Si ese intento cae dentro de la ventana donde la DB todavía se recupera, el backoff lo deja quieto justo cuando la DB vuelve. Y aunque la DB esté sana, los `secretKeyRef` (`ente-db`, `ente-s3`, `ente-secrets`) pueden llevar 15h sin sincronizar si OpenBao estuvo caído — el pod arranca con copias viejas.

**Evidencia (2026-11-29, ver postmortem hermano):**
- `kubectl -n ente logs ente-5cdddd9df-lgrln --timestamps` → `Booting up ... commit #c2e571c599222ef6f8349dcc638bf23e0d885e21`, `Connected to DB`, `panic: dial tcp 10.43.54.119:5432: connect: connection refused` a las `2026-11-29T13:17:43Z`.
- `kubectl -n ente logs ente-db-1 -c postgres` → `last known up at 2026-11-28 22:10:36 UTC`, `database system is ready to accept connections` a las `2026-11-29T13:18:38Z` (un minuto **después** del último crash del museum).
- `kubectl get clustersecretstore openbao-store` → `Ready True` recién a las `2026-11-29T13:21:25Z`; `kubectl -n ente get externalsecret` seguía en `SecretSyncedError False` (último sync 15h).
- Fix: `kubectl -n ente annotate externalsecret ente-db ente-s3 ente-secrets ente-backup force-sync=<timestamp> --overwrite` → 4× `SecretSynced True`; `kubectl -n ente delete pod <museum>` → pod nuevo `1/1 Running`, `wget localhost:8080/ping` → `{"message":"pong"}`, `curl -sk https://ente-api.athanor.local/ping` → `{"message":"pong"}`.
- Lo que NO se hizo: no se tocó `museum.yaml` (no existe, el contrato es `ENTE_*` env), no se cambió el CNP, no se rotó ningún secreto, no se leyó ningún valor (solo nombres/estados `Ready`).

**Para la próxima:** ante `0/1 CrashLoopBackOff` en museum, mirá primero `get cluster ente-db`, `get clustersecretstore` y `get externalsecret` antes de tocar el workload. Ver postmortem `docs/research/postmortem-2026-11-29-ente-platform-outage.md`.
