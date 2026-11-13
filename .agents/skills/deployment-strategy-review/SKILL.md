---
name: deployment-strategy-review
description: "Trigger: deployment strategy audit, Recreate vs RollingUpdate, ¿está bien esta estrategia?, stateful rollout, auditar strategies del clúster, HA de un workload stateful, puedo usar RollingUpdate acá. Clasifica el estado de un workload y emite veredicto de estrategia con evidencia, sin cambiar nada."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Activá cuando haya que **juzgar la estrategia de deployment** de un workload o de varios:
«¿está bien `Recreate` acá?», «¿puedo pasar esto a `RollingUpdate`?», auditoría
cluster-wide, o cuando un rollout stateful se traba. También al onboardear un workload
stateful: la estrategia es parte de la decisión de storage, no un detalle del chart.

No actives para autorar el `HelmRelease` (`helmrelease-baseline`), ni para elegir storage
(`storage`), ni para dimensionar impacto (`production-impact-sizing`: ese mide, este
clasifica). Este skill **lee y emite veredicto**; los cambios van por el lane que
corresponda.

## Hard Rules

- **La estrategia sigue al estado, no a la topología.** La cantidad de nodos no cambia el
  modelo de concurrencia: convertir corrupción en `Multi-Attach` no es una mejora de
  diseño, es otro modo de falla.
- **Nunca proponer `RollingUpdate` para un workload de un solo escritor** con volumen
  `RWO` y estado en disco (datadir, colas, archivos que se reescriben).
- **Nunca proponer `RWX` como solución sin el análisis escrito** de `git`/locks sobre el
  filesystem compartido (`docs/guides/stateful-ha-storage-tradeoffs.md` §3).
- **Leer la estrategia efectiva del render**, no del `values`: un chart puede fijarla
  (`forgejo` lo hace) y un `postRenderer` puede cambiarla.
- **Veredicto con evidencia**: cada fila cita la ruta del manifiesto y el hecho que la
  sostiene (volumen, clase, escritor único, colas). Sin evidencia es opinión.
- Reportar como `deuda` toda estrategia que contradiga la clasificación, con la ventana
  de indisponibilidad estimada — no se cambia nada desde este skill.

## Clasificación (el paso que decide todo)

Responder, por workload, desde el manifiesto y el render:

| Pregunta | Dónde se mira | Consecuencia |
|---|---|---|
| ¿Tiene volúmenes persistentes? | `spec.template.spec.volumes` en el render | sin volumen → stateless → `RollingUpdate` |
| ¿Qué clase de acceso? | el PVC (`ReadWriteOnce`/`ReadWriteMany`) | `RWO` + escritor único → `Recreate` |
| ¿Cuántos procesos pueden escribir? | el software: DB propia, colas en disco, archivos de config reescritos | 1 escritor → `Recreate` |
| ¿Hay DB compartida fuera del pod? | Postgres/CNPG, S3 para objetos | permite separar «estado compartible» de «datadir» |
| ¿La app tolera dos instancias? | docs de la app, no intuición | sólo con evidencia, y aun así exige storage concurrente real |
| ¿Probes? | readiness/startup en el render | sin readiness real, `RollingUpdate` no protege nada |

## Árbol de decisión

```
¿volumen persistente en el pod?
├── no  → RollingUpdate, maxUnavailable: 0, maxSurge ≥ 1, readiness real
└── sí → ¿más de un escritor concurrente es seguro PARA ESTA APP?
         ├── no (lo normal: DB propia, colas, datadir) → Recreate
         │     └── y si se pide HA → cambio de arquitectura de datos, no de estrategia
         └── sí, y el storage lo soporta (RWX verificado)  → RollingUpdate posible
               └── exige análisis de locks/mmap/semántica del FS (§3 del guide)
```

## Execution Steps

1. **Enumerar** los workloads del alcance (`rg -l 'kind: HelmRelease'` + overlays) y
   quedarse sólo con los que tienen volumen persistente.
2. **Renderizar** cada uno (`kustomize build <overlay>` o `helm template` con los values
   del HR) y leer `strategy`, `volumes` y `probes` del resultado, no del values.
3. **Clasificar** con la tabla de arriba; anotar la evidencia por fila.
4. **Emitir veredicto** por workload: `correcta` / `deuda` (con qué habría que hacer) /
   `no concluyente` (y qué falta para concluir: docs de la app, prueba en k3d).
5. **Estimar la ventana** de `Recreate` (arranque + detach/attach) y registrarla; es el
   número que se usa para hablar de costo, no «un par de segundos».
6. **No cambiar nada**: cualquier cambio va a un lane ODD con su propia verificación.

## Output Contract

```
## Auditoría de estrategia — <alcance> — <fecha>

| Workload | Estado | Volumen | Escritores | Estrategia efectiva | Veredicto | Ventana est. |
| --- | --- | --- | --- | --- | --- | --- |
| <ns>/<name> | stateful-1w | RWO (longhorn-x) | 1 (datadir + colas) | Recreate | correcta | ~60 s + arranque |

Deuda (si hay): <lista con la acción y el lane propuesto>
No concluyente: <qué falta y cómo se obtendría>
```

## References

- `docs/guides/stateful-ha-storage-tradeoffs.md` — multi-nodo, `Multi-Attach`, NFS/RWX,
  GitLab/Gitaly. Es el análisis que sostiene cada regla de acá.
- `docs/til/2026-11-13-recreate-es-la-estrategia-honesta.md` — caso medido y costos.
- `docs/guides/k8s-active-recall.md` — mecánica en tarjetas (A1–A7, B1–B2).
- `.agents/skills/storage/SKILL.md` — dueño de PVC/clase/backup (este skill no elige storage).
- `.agents/skills/helmrelease-baseline/SKILL.md` — dueño del envelope del HR.
- `.agents/skills/production-impact-sizing/SKILL.md` — costo de la ventana medida.
