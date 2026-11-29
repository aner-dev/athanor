# Postmortem — caída de plataforma 28→29 Nov: CSI + OpenBao voltean Postgres y dejan a Ente en CrashLoop (2026-11-29)

**Estado:** cerrado. Arreglado en vivo, sin cambios en git. Fix: `force-sync` de los 4 `ExternalSecret` de `ente` + `delete pod` del museum. Post-fix verificado por efecto: pod nuevo `1/1 Running`, `/ping` 200 in-cluster y por el Gateway.
**Severidad:** outage de datos de ~15h para Ente (DB inaccesible); degradación de plano de control (capas Flux `layer-02..05` en `False`, `ClusterSecretStore` no listo, backups con retention fallando).
**Regla reusable (una idea):** [TIL ente-recovery-order](../til/2026-11-29-ente-recovery-order.md).

## 1. Resumen para el que tiene 60 segundos

Entre la noche del 28 y el mediodía del 29, el nodo perdió el driver CSI de Longhorn (`driver.longhorn.io not found in the list of registered CSI drivers`) y OpenBao se reinició (6 restarts en `openbao-openbao-0`). Con el storage sin montar, `ente-db-1` cayó — Postgres registra `last known up at 2026-11-28 22:10:36 UTC` y recién `ready to accept connections` el 29 a las `13:18:38Z`. En la misma ventana, el `ClusterSecretStore openbao-store` quedó no listo y los 4 `ExternalSecret` de `ente` llevaban 15h en `SecretSyncedError`. El museum, sin retry de arranque, hizo `panic` en `main.go:1215` (`dial tcp 10.43.54.119:5432: connect: connection refused`) a las `13:17:43Z` — un minuto antes de que la DB volviera — y el backoff lo dejó quieto. Cuando la plataforma volvió (DB sana 13:18, store `Ready` 13:21), Ente seguía caído por dos restos: secretos sin sincronizar y pod en backoff. El fix fue forzar el sync y borrar el pod. Nada del workload estaba roto: `HelmRelease ente` siempre estuvo en `True`.

## 2. Impacto

| Plano | Estado durante el incidente |
|---|---|
| `ente` museum (`ente-5cdddd9df-lgrln`) | `0/1 CrashLoopBackOff`, 43–44 restarts, `panic` por `connection refused` a `ente-db-rw:5432` |
| `ente-db` (CNPG 1 instancia) | Caída ~15h; recovery con `redo` + `checkpoint end-of-recovery`; luego `Cluster in healthy state`, WAL archiving OK, backup diario completado |
| ESO (`ente-db`, `ente-s3`, `ente-secrets`, `ente-backup`) | 15h en `SecretSyncedError False`, `could not get secret data from provider` |
| `openbao-store` / `openbao-openbao-0` / `openbao-transit` | Store no listo durante la ventana; `openbao-0` con 6 restarts, `readiness probe failed: seal-status connection refused`; transit reiniciado |
| Flux `layer-02..05` | `False` (dependencia de `layer-02-controllers-core`: `ExternalSecret`, `ClusterIssuer openbao-pki-issuer`, `ClusterSecretStore` en `InProgress`) |
| Backups Barman | Backup completó, pero `RetentionPolicyFailed`: `barman-cloud-backup-delete` → `InvalidArgument on ListObjectsV2` |
| Resto del cluster | Afectado a nivel plataforma (CSI + OpenBao), no solo Ente; miniflux y otros con Postgres pasaron por lo mismo el 28 (ver postmortem del 28) |

## 3. Línea de tiempo (UTC; local -0300 = UTC-3)

| Cuándo | Qué | Evidencia |
|---|---|---|
| 2026-11-28 22:10:36 | Último up conocido de Postgres | `logs ente-db-1 -c postgres`: `database system was interrupted; last known up at 2026-11-28 22:10:36 UTC` |
| 2026-11-29 11:19:35 | `ente-db` ES pasa a `False` | `get externalsecret ente-db -o jsonpath conditions`: `lastTransitionTime 2026-11-29T11:19:35Z`, `could not get secret data from provider` |
| ~13:17:43 | Último crash del museum | `logs --timestamps`: `panic: dial tcp 10.43.54.119:5432: connect: connection refused`, `main.go:1215`; `lastState.terminated.finishedAt 2026-11-29T13:17:43Z`, `restartCount 44` |
| 13:18:38 | Postgres listo | `database system is ready to accept connections`; `get cluster ente-db` → `healthy`, `1/1`, `ente-db-1` primary |
| 13:19:51–13:19:55 | WAL + backup diario OK | `WAL archiving is working`, `barman-cloud-backup ... Completed`, `restore point barman_20261129T131951 created` |
| 13:19:56 | Retention falla (no bloqueante) | `Error invoking barman-cloud-backup-delete ... InvalidArgument when calling ListObjectsV2`, `RetentionPolicyFailed` |
| 13:21:25 | Store vuelve | `get clustersecretstore openbao-store`: `Ready True`, `lastTransitionTime 2026-11-29T13:21:25Z`, `store validated` |
| ~13:23 | `force-sync` manual | `annotate externalsecret ente-db ente-s3 ente-secrets ente-backup force-sync=<ts>` → 4× `SecretSynced True`, `LAST SYNC 14s/15s` |
| ~13:24 | `delete pod` museum | `delete pod ente-5cdddd9df-lgrln` → `ente-5cdddd9df-bl4rd 1/1 Running`, `Listening and serving HTTP on :8080`, `GET /ping status_code=200` |
| ~13:25 | Verificación punta a punta | `exec wget localhost:8080/ping` → `{"message":"pong"}`; `curl -sk https://ente-api.athanor.local/ping` → `{"message":"pong"}`; `get helmrelease ente` → `True` |

## 4. Mediciones (comando + salida, resumida)

- `kubectl -n ente get pods,svc,httproute,helmrelease,externalsecret,cluster` → museum `0/1 CrashLoopBackOff 43`, `ente-db-1 1/1 Running`, `svc ente 8080/2112`, `httproute ente-api ["ente-api.athanor.local"]`, `helmrelease True (app-template@5.3.0)`, 4× ES `SecretSyncedError False 15h`, `cluster healthy 1/1`.
- `kubectl -n ente get events --sort-by=.lastTimestamp` → `FailedMount ... driver.longhorn.io not found`, `BackupPending`, `FindingPod ... will retry`, `SuccessfulAttachVolume`, `UpdateFailed ... ClusterSecretStore "openbao-store" is not ready`.
- `kubectl -n ente describe pod <museum>` → env `ENTE_*` por `secretKeyRef` (`Optional: false`), probes `GET /ping:8080`, `runAsUser 1001`, mounts `/tmp` + bundle CA; `Back-off restarting failed container museum (x591 over 122m)`.
- `kubectl -n openbao get pods` → `openbao-openbao-0 1/1 Running 6 restarts`, `openbao-transit-... 1/1 Running`; eventos previos: `Readiness probe failed: seal-status connection refused`, `Back-off restarting`, imagen nueva `2.6.2` tras pull de `2.6.1`.
- `kubectl -n ente get endpoints ente-db-rw` → `10.42.213.129:5432`; `get pod ente-db-1 --show-labels` → `athanor.io/db-engine=postgresql`, `cnpg.io/podRole=instance,role=primary` (peers del CNP intactos).
- Negativos: no se leyó ningún valor de secreto (solo nombres/estados); `kubectl -n ente get secrets` fue bloqueado por policy y no se reintentó — los `describe` + estados `Ready` alcanzaron. No se montó ningún PVC para comparar.

## 5. Hipótesis ordenadas (veredicto con evidencia)

- (a) **Config de Ente rota (env/CNP/route/probes) — REFUTADA.** `helm-release.yaml` con probes `/ping` (no `/health`), `ENTE_S3_B2_EU_CEN_REGION=us-east-1`, `SSL_CERT_FILE` + bundle, `runAsUser 1001`, CNP con ingress `:8080` + egress `:5432` + VIP `:443`, route `ente-api → svc ente:8080`, `HelmRelease True` todo el tiempo. Nada cambió en git.
- (b) **Postgres caído por storage — SOSTENIDA.** `FailedMount/FailedAttachVolume` con CSI ausente + `last known up 22:10` + `not properly shut down; automatic recovery` + `ready 13:18`. El `panic dial ... connection refused` del museum es la firma exacta de DB inaccesible, no de auth (auth daría `password authentication failed`, nunca se vio).
- (c) **ESO/OpenBao caído deja secretos viejos — SOSTENIDA como causa del resto.** 15h en `SecretSyncedError`, `store not ready` en eventos, store `Ready` recién 13:21, `force-sync` manual lo lleva a `True` en segundos. Sin ese paso, el pod nuevo habría arrancado con copias de 15h.
- (d) **Backoff oculta la recuperación — SOSTENIDA.** Último crash 13:17:43, DB lista 13:18:38: el pod nunca reintentó solo en la ventana medida (`restartCount` quieto). El `delete` manual fue el que rompió el backoff.
- (e) **Trigger inicial (reboot, power, cordón, upgrade OpenBao 2.6.1→2.6.2) — NO PROBADO.** Los eventos viejos ya rotaron; `openbao-0` muestra pull de `2.6.2` sobre `2.6.1` pero no se probó si fue causa o consecuencia del reinicio. Declarado unknown; no bloquea el fix porque el fix es agnóstico al trigger.

## 6. Barrido del resto (misma sesión, solo lectura)

- `ente-db-1`: sano ahora; WAL archiving y backup OK; retention con `InvalidArgument` — deuda aparte, no tocada.
- `openbao-*`: corriendo ahora; 6 restarts y cambio de imagen menor pendientes de explicar (unknown e).
- Flux: `flux-system` y `layer-01` en `True`; `layer-02..05` en `False` por la ventana ESO/OpenBao — se espera convergencia sola, no tocada.
- Familia del 28: miniflux/ente ya habían crasheado igual el 28 a la mañana por DNS (`connection refused` a Postgres, postmortem del 28). Este es otro trigger (storage + OpenBao), misma firma en la víctima.

## 7. Acciones

**Hechas (live, sin PR):** `annotate force-sync` en los 4 ES → `True`; `delete pod` museum → `1/1`, `/ping` 200 por `exec` y por Gateway (`curl -sk`). TIL hermano + este postmortem + saves Engram.
**Propuestas (no hechas, dueñas del operador):** (1) aclarar el trigger inicial con `journalctl`/uptime del nodo y `get events` frescos ante la próxima caída (los de esta ya rotaron); (2) alerta de `SecretSyncedError > N min` y de `probe_success{job="ente-api"} == 0` con firing que sí despierte (el TIL `slow-restart-loops-evade-15m-alerts` ya avisa que los loops lentos evaden alertas de 15m); (3) revisar `barman-cloud-backup-delete InvalidArgument` contra RustFS; (4) decidir si Ente merece retry de arranque en vez de `panic` o documentarlo como conocido (misma familia que miniflux/HAProxy del 28); (5) vigilar convergencia de `layer-02..05`.

## 8. Observability gap

Nadie se enteró por monitoreo: 15h de `SecretSyncedError` y ~15h sin Postgres no generaron ningún firing que llegara al operador — se reconstruyó a posteriori cruzando `logs` de Postgres, `conditions` de ES/store y `finishedAt` del museum. El evento verdadero (CSI + OpenBao) no tiene ningún firing propio; la víctima (Ente) sí tiene probe (`ente-api/ping`) pero su `probe_success == 0` no alertó o no llegó. El backoff lento del museum (un intento cada varios minutos) cae justo en el agujero que describe el TIL `slow-restart-loops-evade-15m-alerts`.

## 9. Declared unknowns

- Qué tumbó `driver.longhorn.io` + OpenBao a las ~22:10 UTC del 28 (reboot/power/cordón/upgrade a 2.6.2). Evidencia rotada; no se afirma causa.
- Por qué ESO no re-sincronizó solo tras el `Ready` del store a las 13:21 (necesitó `force-sync` manual a las ~13:23). ¿El controller no hace watch del store, o el intervalo de 1h lo tapó?
- Si la password de `ente-db` u otras claves rotaron durante la ventana (las copias viejas alcanzaron para arrancar, pero no se comparó contenido — y no se hará sin autorización explícita por secreto).

## 10. Referencias

- TIL hermano: `docs/til/2026-11-29-ente-recovery-order.md` (el orden que sí revive).
- Precedentes: `postmortem-2026-11-26-cordon-csi-outage.md` (CSI por cordón, control 11-24 sin cordón OK), `postmortem-2026-11-28-haproxy-dns-crashloop.md` (misma firma `connection refused` a Postgres en miniflux/ente a las ~09:30).
- TIL vigilante: `2026-11-26-slow-restart-loops-evade-15m-alerts.md` (los loops lentos evaden alertas).
- Contrato operador: `.agents/skills/ente-operator/SKILL.md` (rutas `/ping` vs `/`, lanes S3, onboarding con llaves humanas).
- No-PR: no hay SHA ni rama; Flux sigue en `refs/heads/main@sha1:19b07c6b`.
