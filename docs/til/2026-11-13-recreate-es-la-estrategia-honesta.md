---
tags: [RSS]
---

# `Recreate` no es un descuido en Forgejo: es la estrategia honesta

**Resumen (para RSS):** un merge dejó Forgejo caído 3m20s. La causa fue un CLI de
arranque rechazado, no la estrategia de deployment — pero `Recreate` convirtió un
rollout degradado en una caída. Aun así, cambiarla por `RollingUpdate` sería peor:
este workload es single-writer sobre estado que no se puede reconstruir.

## Qué pasó

PR #430 agregó el bloque `gitea.oauth`. El init container `configure-gitea` murió con
`Command error: auth source is not activated` y el pod nunca llegó a `Ready`. Como
`apps/forgejo/base/helm-release.yaml` fija `strategy: {type: Recreate,
rollingUpdate: null}`, el pod viejo ya estaba terminado cuando el nuevo falló:
**caída total**, 13:16:36 → 13:19:18.

## Qué hace cada estrategia (mecánica, no intuición)

| | `RollingUpdate` | `Recreate` |
|---|---|---|
| Orden | crea pods nuevos, espera `Ready`, **después** termina los viejos | termina **todos** los viejos **primero**, después crea |
| Solapamiento | hasta `maxSurge` pods extra; nunca baja de `replicas - maxUnavailable` | cero |
| ¿Mata pods? | **sí**, pero recién cuando el nuevo pasó readiness | sí, y antes de saber si el nuevo puede arrancar |
| Falla del pod nuevo | rollout trabado, servicio intacto | servicio caído |
| Requisito | 2 procesos concurrentes son seguros | 1 proceso por vez |

Errores comunes sobre esta tabla: «RollingUpdate no mata el pod» (lo mata: el
`rollout restart` y cualquier cambio de template terminan pods viejos), y «`Recreate`
es más riesgoso por el montaje de volúmenes» (el montaje no es el riesgo; el riesgo es
**acceso concurrente a estado no compartible**).

## Por qué acá `Recreate` es lo correcto

El estado de Forgejo es un directorio de repos git, colas `[queue] TYPE=level` y
`app.ini`, sobre un PVC `ReadWriteOnce` en un clúster de **un nodo**. `ReadWriteOnce`
es semántica *por nodo*: dos pods en el mismo nodo pueden montar el mismo volumen. Es
decir que `RollingUpdate` **funcionaría técnicamente** y sería peor: dos procesos
Forgejo escribiendo el mismo datadir, corrupción silenciosa o split-brain,
descubierta semanas después.

Ese es el trade-off explícito: **una caída visible de 3 minutos contra una corrupción
invisible**. Se elige la visible. La estrategia no es la palanca para la
disponibilidad acá; es la palanca para la consistencia.

## Lo que sí hay que arreglar (y no es la estrategia)

1. **Auto-remediación.** Otros HRs del repo la tienen
   (`apps/observability/grafana/base/helm-release.yaml`: `upgrade.remediation.retries: 3`);
   el de Forgejo no. Con `remediation.strategy: rollback`, Flux vuelve solo a la
   revisión sana.
2. **Detección.** Nadie se enteró: no hay alerta sobre `HelmRelease Ready=False` ni
   sobre `Init:CrashLoopBackOff`. El MTTD fue «que un humano estuviera mirando».
3. **Validación en el lugar correcto.** El cambio se validó con `helm template`. Un
   script de arranque se valida ejecutándolo (contenedor o k3d), no renderizándolo.

## Qué costaría en un entorno de producción

```
costo ≈ minutos × personas bloqueadas × costo cargado/minuto
      + minutos de ingenieros en el incidente
      + créditos de SLA
```

- Este homelab: 3m20s × 1 persona ≈ cero dinero; el costo es confianza y tiempo.
- 50 ingenieros a USD 80/h cargado (≈ USD 1,33/min): **≈ USD 220** por el corte, más
  el costo de los deploys y la CI que quedaron esperando.
- Presupuesto de disponibilidad: 99,9% = 43,8 min/mes; 99,99% = 4,3 min/mes. Una
  caída de 3m20s consume **7,5%** del mes de 99,9% y **agota** el de 99,99%.

Las caídas de segundos son normales y casi nunca el problema. El problema es que
ocurran **sin red de seguridad** y **sin detección**: ahí 10 segundos se vuelven 30
minutos porque nadie mira.

## Postura

`Recreate` se queda en Forgejo. Si alguna vez se quiere un forge sin ventana de
indisponibilidad, la respuesta **no** es `RollingUpdate`: es una arquitectura con dos
réplicas y almacenamiento compartido (RWX u object storage para los repos) o el forge
fuera de este clúster. Cambiar la estrategia sola cambiaría un síntoma visible por un
riesgo de datos que nadie va a ver a tiempo.

## Operator's words

[ ]
