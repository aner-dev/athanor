# Decisión de alcance de gost: ¿proxy de `media` o del cluster?

**Veredicto (2026-11-22): media-only.** El gost existente ya es el proxy HTTP/SOCKS5 de la familia `media` y no debe ampliarse a todo el cluster. La pregunta "¿deberíamos desplegarlo?" tiene dos respuestas: **el despliegue media-only ya existe y está probado**; **un proxy cluster-wide no debe desplegarse hoy**. Recién se reevalúa con un consumidor real fuera de `media` y un ADR de seguridad.

## Nota post-merge (2026-11-23)

El resto de este documento conserva el razonamiento **histórico de 2026-11-22**, anterior al PR #822. PR #838 mergeó la rama de la human guide en `forgejo/main` (`e01c4ed58547d05425bab77459444b41bd06580c`; 16/16 checks del PR en verde antes del merge). Desde ese merge `apps/media/gost/base/helm-release.yaml` pinnea `docker.io/gogost/gost:3.3.3@sha256:f266f957…`: la pin v2 era el estado de la fecha de la decisión; hoy solo aplica al sidecar `miniflux-gost` y al rollback documentado. El veredicto media-only y el rechazo a cluster-wide/Tor no cambian; la evidencia live y los gates se registran en `docs/guides/gost-egress-proxy-human-guide.md`.

## Pregunta del operador

> "cual era el intent original de la session y woirkflow? media only? y porque deberiamos pensar en cluster-wide? me hiciste pensar.."

> "creo que clusterwide es muy broad y requiere myucho mas workload, hagamos el media-only, PERO, necesito un .md informe sobre PORQUÉ siquiera debería pensar en un cluster-wide o NO, quizas ni siquiera hay que desplegarlo, o si."

## Quick path

1. Mirá la descripción del CNP: dice `from the media family only` (`apps/media/gost/base/networking/cnp.yaml:7`).
2. Mirá el consumidor: Chaptarr está pinneado a `media/gost:8888` (`apps/media/chaptarr/base/networking/cnp.yaml:91-101`).
3. Conclusión: el intent original fue **arr-forward-proxy S1/S2**, no plataforma cluster-wide.
4. ADR-122 hace genérico el *mecanismo* (proxy interno), pero no obliga a ampliar el *perímetro*.

## 1. Cuál era el intent original

| Evidencia | Qué dice |
|---|---|
| `apps/media/gost/base/networking/cnp.yaml:7` | "ingress on :8888 (HTTP) + :1080 (SOCKS5) **from the media family only**" |
| `apps/media/gost/base/networking/cnp.yaml:25-41` | ingress pinneado a `k8s:io.kubernetes.pod.namespace: media`; egress `world:80/443` solo de gost |
| `apps/media/chaptarr/base/networking/cnp.yaml:91-101` | único egress de Chaptarr es `media/gost:8888` |
| `apps/media/gost/base/helm-release.yaml:39-58` | **Histórico 2026-11-22:** `ginuerzh/gost:2.12.0`, `-L http://:8888`, `-L socks5://:1080`, Nano class, uid 568; ver nota post-merge para la pin v3 actual |
| `docs/adr/122-l7-dns-egress-standard.md:97-101` | decisión de forma: proxy interno por defecto para workloads con APIs HTTP(S) externas |

El nombre "arr-forward-proxy" en la descripción del CNP es la respuesta corta: se creó para metadata de Lidarr/Beets/Radarr/Chaptarr. No hay ningún consumidor fuera de `media`.

## 2. Por qué siquiera pensar en cluster-wide

ADR-122 no dice "proxy solo para media"; dice que el **proxy interno es la forma por defecto** cuando un workload debe alcanzar una API HTTP(S) externa, porque `toFQDNs` no funciona acá (canary rojo). Esa regla es universal dentro del cluster.

Si mañana Renovate, Forgejo, ntfy u otro namespace necesita salir, tres caminos son posibles:

1. Cada namespace arma su propio proxy → N instancias, N políticas, drift.
2. Un proxy compartido → un punto de enumeración y auditoría.
3. Cada workload pide `world` directo → más ancho y más difícil de auditar; ADR-122 lo desaconseja.

Por eso cluster-wide es **pensable**: centraliza, reduce duplicación y preserva la doctrina proxy-first. Pero "pensable" no significa "autorizado".

## 3. Por qué NO hacerlo ahora

| Riesgo | Media-only | Cluster-wide |
|---|---|---|
| Selector de ingress | `namespace: media` | debe incluir otros namespaces; se ensancha |
| Blast radius | arr family | todos los consumidores comparten un egress |
| Auditoría | dueño único (`media`) | Dueño compartido,都需要 ADR y selects explícitos |
| Evidencia de consumo | probada en W1/W2/W4/W5/W6 | ninguna fuera de `media` |
| Cambio reversible | bajo | CNP + Service + ADR, mayor costo |

El argumento en contra no es ideológico: **no hay trigger**. No existe hoy un workload fuera de `media` que necesite este proxy. Ampliar sería scope creep con riesgo de seguridad.

## 4. Opciones evaluadas

| Opción | Veredicto | Por qué |
|---|---|---|
| **Media-only (elegida)** | SÍ | Mínimo privilegio, evidencia existente, sin ADR nueva, contrato estable |
| Cluster-wide | NO hoy | Requiere consumidor real fuera de `media` + ADR de seguridad |
| Dos instancias | Diferible | Aísla dominios, pero duplica operación; útil si aparece un consumidor con política distinta |
| `world` directo por workload | NO | ADR-122: más ancho y no auditable en un punto |
| `toFQDNs` | NO | Canary rojo; ADR-122 decisión 1 lo prohíbe |

## 5. ¿Deberíamos desplegarlo?

- **Media-only**: ya desplegado en `forgejo/main`. No hay nada nuevo que desplegar en este slice; lo que falta es documentar y endurecer el contrato.
- **Cluster-wide**: no desplegar. El informe no autoriza manifests ni cambios de CNP.
- **Tor/SOCKS5**: el listener `:1080` ya existe, pero no hay daemon Tor ni Service `privacy` en el cluster; `PROXY_URL` de Forgejo está colgado (`docs/research/rss-reader-selection.md:228`). Eso es un feature separado, no una razón para ampliar gost.

## 6. Contrato estable para hacerlo extensible

No acoplar los clientes a la implementación:

```
HTTP_PROXY=http://gost.media.svc.cluster.local:8888
HTTPS_PROXY=http://gost.media.svc.cluster.local:8888
CNP egress -> toEndpoints { namespace: media, app.kubernetes.io/name: gost } :8888
```

Si mañana cambia el engine (v3, tinyproxy, otro forward proxy), se cambia el Deployment/Service detrás de ese nombre y etiqueta; los clientes y sus CNPs quedan intactos. Esa es la extensibilidad útil: **interfaz estable, backend reemplazable**.

## 7. Triggers para reevaluar cluster-wide

Abrir el ADR solo si se cumple al menos una:

1. Existe un workload real fuera de `media` que necesita API HTTP(S) externa y no puede usar su propia lane angosta.
2. Aparecen dos o más proxies duplicados en namespaces distintos con drift operativo medido.
3. La auditoría demuestra que la enumeración de destinos está fragmentada y necesita un punto único.
4. El ADR de seguridad aprueba explícitamente el nuevo selector, dueño, monitoreo y rollback.

Si el trigger es solo "arquitectónicamente prolijo", no alcanza.

## 8. Versión: corrección de la sucesión

La sucesión correcta es **v2 → v3**:

- `ginuerzh/gost` v2 está en mantenimiento; su README dice que fue reemplazado.
- `go-gost/gost` v3 es el proyecto activo; no está deprecado.
- En la decisión de 2026-11-22 se mantenía v2 pinneada con digest porque la lane estaba probada; desde 2026-11-23 `apps/media/gost` pinnea v3 (PR #838, nota post-merge). Para nuestros listeners v3 conserva la CLI `-L`; YAML es opcional y las features avanzadas (`Routes`/`ServeNodes`) sí requieren conversión.
- Rechazar v3 "porque está deprecated" sería falso. Migrar es un slice separado con su propio risk.

## 9. Verificación y rollback

- Verificación de este slice: solo documental — `check-odd-plan` y `check-doc-links` scoped.
- No se tocó ningún manifiesto, cluster live ni host/VPS.
- Rollback de una futura ampliación: borrar el bloque de ingress ampliado del CNP; vuelve el selector `namespace: media`. No se requiere datos ni migración.

## Checklist de decisión

- [x] El intent original era media-only, con evidencia en CNP y HelmRelease.
- [x] ADR-122 explica por qué el mecanismo proxy es genérico, no el perímetro.
- [x] Cluster-wide tiene beneficios, pero ningún trigger hoy.
- [x] La respuesta a "¿desplegar?" es: media ya desplegado, cluster-wide no.
- [x] El contrato es estable y el backend es reemplazable.
- [x] Histórico: en 2026-11-22 v2 era la pin; desde 2026-11-23 `apps/media/gost` pinnea v3 (sucesor activo, no el deprecated).

## Fuentes

- Locales: `apps/media/gost/base/networking/cnp.yaml`, `apps/media/gost/base/helm-release.yaml`, `apps/media/chaptarr/base/networking/cnp.yaml`, `docs/adr/122-l7-dns-egress-standard.md`, `docs/research/proxy-engine-map.md`, `docs/research/rss-reader-selection.md`.
- Upstream: `https://github.com/ginuerzh/gost` (banner de mantenimiento), `https://github.com/go-gost/gost` (v3 activa).

## Next step

T2-T4 del tracker: codificar el contrato media-only, derivar los slices de implementación sin ejecutarlos y registrar el gate de v3. Ninguno autoriza cambio de cluster.
