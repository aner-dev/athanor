# Publicador del corpus de juegos — handoff `verified/` → `media/games`

Writer único de `/data/media/games/<platform>/` (T5 de
`odd/tasks/games-acquisition-ingest-lane.md`, S1/S3/S6). El engine SDRL deja
bytes verificados en `~/roms/verified/<platform>/` sobre el host; este CronJob
cruza la frontera host → cluster y los publica en el PVC `qbittorrent-data`.
No hay segundo escritor: RomM sigue siendo consumer RO con `subPath` y
`readOnly: true` (`apps/media/romm/base/helm-release.yaml`), con los flags de
export (`gamelist.xml`, Pegasus) apagados. Este slice no modifica ese workload.

## Forma

| Pieza | Valor | Razón |
|---|---|---|
| Vehicle | CronJob + ConfigMap raw | ADR-113: no hay chart ni PVC nuevo; el estado es el corpus ya existente |
| Disparo | `suspend: true` + schedule 31 febrero | publicar es una acción del operador, nunca un cron automático |
| Writer | `qbittorrent-data` montado entero en `/data`, **sin `subPath`** | mount contract de `docs/guides/arr-stack-topology.md`; un `subPath` rompe hardlinks con EXDEV |
| Staging | `~/roms` del host por `hostPath` **RO** | un solo nodo; el publisher nunca escribe en la zona del engine |
| Identidad | `568:568`, `runAsNonRoot`, `drop: [ALL]`, rootfs RO | dueño de `/data/media`; sin `fsGroup` para no chown el hostPath |
| Red | ninguna | sin Service, sin CNP, sin token de API, sin DNS de workload |

## Contrato del manifiesto

La compuerta es una entrada **verificada** en `~/roms/incoming/manifest.jsonl`
(se acepta también `~/roms/manifest.jsonl` por compatibilidad con versiones
anteriores). Una línea JSON con, como mínimo:

```json
{"platform":"psx","file":"Game.cue","size":123,"sha256":"<64 hex>","verification":"VERIFIED"}
```

- `platform` es el slug del reader y `file` un nombre de archivo sin
  separadores; `sha256` y `size` identifican los bytes ya promovidos.
- `verification` es el veredicto de `verify(candidate, verifier_ref)`. DAT es
  la instancia de juegos; el mismo molde sirve para FLAC o un perfil de calidad
  sin tocar este código (S6). `verifier_ref` / `dat_ref` son informativos.
- La **última** entrada por `(platform, file)` manda: un `VERIFIED` viejo no
  revive un artefacto corregido después. `kind: firmware` nunca se publica.
- Los derivados `.chd` entran igual: son entradas del manifiesto con su propio
  `sha256` y `chdman verify` ya ejecutado por la etapa de conversión.

Antes de copiar, el publicador vuelve a medir sha256 y tamaño sobre
`/staging/verified/<platform>/<file>`. Si el staging o el manifiesto faltan
(exit `3`), el manifiesto está mal formado o los bytes de staging divergen
(exit `8`), o no hay veredicto `VERIFIED` (exit `9`), termina sin escribir nada
en la biblioteca.

## Idempotencia

- Si `/data/media/games/<platform>/<file>` ya existe **con los mismos bytes**,
  imprime `skip` y no lo toca (mismo inodo, mismo `mtime`).
- Si existe con otros bytes, sale con conflicto y **no sobrescribe**: un cambio
  de corpus es una decisión del operador, no un efecto colateral de un reintento.
- Si no existe, copia a un temporal en el mismo directorio y hace `os.replace`
  atómico; vuelve a medir el hash publicado antes de reportar éxito.

Códigos de salida: `0` ok · `2` uso inválido · `3` staging o manifiesto
ausente · `8` manifiesto inconsistente / bytes de staging divergentes · `9`
sin entrada `VERIFIED` · `10` conflicto en destino.

## Operación

```sh
# 1) el engine SDRL ya dejó manifest.jsonl y verified/<platform>/ en ~/roms
# 2) lanzar un Job desde el CronJob suspendido
kubectl -n media create job games-publish-<lote> --from=cronjob/games-publish
kubectl -n media logs job/games-publish-<lote>
```

Para publicar una sola plataforma, agregar `--platform <slug>` al `command` del
Job clonado. `--dry-run` comprueba manifiesto y bytes sin escribir (útil con
fixtures locales, nunca puesto en el CronJob).

## Validación local

```sh
kustomize build apps/media/games/base
kustomize build apps/media/games/production
bash scripts/check-doc-links.sh docs/guides/arr-stack-games-enveloping.md apps/media/games
```

La verificación funcional es un dry run manejado por manifiestos: se apunta
`GAMES_PUBLISH_STAGING` y `GAMES_PUBLISH_DATA` a un directorio temporal y se
ejecuta `publish.py` con entradas VERIFIED / UNVERIFIED / divergentes. No
necesita cluster, red ni secretos.

## Adopción

`apps/media/games/production` es passthrough (ADR-072) y no está en el
agregador `apps/media/production/kustomization.yaml`, así que este base es
autónoma pero **todavía no desplegada**. Conectarla al agregador, crear
`~/roms` en el host con permisos legibles por 568 y lanzar el primer Job son
decisiones de despliegue del operador.
