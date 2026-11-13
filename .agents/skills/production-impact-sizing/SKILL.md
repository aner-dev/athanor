---
name: production-impact-sizing
description: "Trigger: how big is this, production size, impacto en producción, blast radius, cuánto cuesta un downtime, would this fly in prod, caso hipotético de producción, sizing de un incidente o de una decisión de diseño. Da el bloque de impacto (tamaño de entorno, blast radius, MTTD/MTTR, costo, veredicto) sin pedir el contexto de nuevo."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Activá cuando el humano pida **dimensionar**: cuánto pesa un incidente, si una decisión
de diseño aguanta producción, cuánto cuesta una caída, cuántos usuarios/ingenieros
estarían bloqueados, o pida «un caso hipotético de producción» para un issue, un
workload o un trade-off. También cuando cierre un incidente y haya que ponerle números
en vez de adjetivos.

No actives para «¿esto funciona?» (eso es verificación), ni para «¿esto respeta las
convenciones?» (eso es revisión). Esto mide **impacto**, no corrección.

## Hard Rules

- **Nunca inventar números.** Cada cifra es (a) medida en el repo/clúster con su
  comando, (b) derivada de una fórmula con supuestos explícitos, o (c) marcada como
  supuesto. Sin números inventados no hay bloque de impacto, hay opinión.
- **Separar siempre** lo medido de lo supuesto (`Medido:` / `Supuesto:`).
- **El tamaño del entorno se declara antes que el costo.** Un número de dinero sin
  tamaño de entorno es ruido.
- **Orden de magnitud, no contabilidad.** Redondear a dos cifras significativas y
  decirlo. Falsa precisión es peor que un rango.
- **Nunca imprimir valores de secretos** al medir; nombres y longitudes sí.
- El veredicto tiene que ser accionable (`aceptable` / `aceptable con condición` /
  `no aceptable`), no un adjetivo suelto.

## Contexto curado (usar tal cual, no re-explicar)

### Tamaños de entorno (elegí uno y declará el salto de escala)

| Tier | Forma | Personas bloqueadas típicas | Presupuesto de error realista |
|---|---|---|---|
| T0 homelab | 1 operador, 1 nodo, sin SLA | 1 | ninguno; medir tiempo propio |
| T1 startup | 10–50 ingenieros, 1–3 entornos | todo el equipo de producto | 99,9% (43,8 min/mes) |
| T2 escala media | 100–500 ingenieros, guardia | varios equipos + clientes | 99,95% (21,9 min/mes) |
| T3 empresa / regulado | miles de usuarios, SLA contractual | usuarios externos + soporte | 99,99% (4,3 min/mes) |

### Presupuesto de error por «nueve» (mensual)

99% → 7,2 h · 99,5% → 3,6 h · 99,9% → 43,8 min · 99,95% → 21,9 min · 99,99% → 4,3 min.
Consumo del incidente = duración / presupuesto. Decirlo en porcentaje: «se comió el
7,5% del mes».

### Fórmula de costo

```
costo ≈ minutos_caídos × personas_bloqueadas × costo_cargado_por_minuto
      + minutos_de_ingeniería_en_el_incidente × costo_propio_por_minuto
      + créditos_de_SLA (si hay contrato)
      + trabajo_en_cola (deploys/CI detenidos × espera media)
```

`costo_cargado_por_minuto ≈ salario_cargado_anual / (1800 h × 60)`. Si no hay dato,
usar un rango y decirlo (p. ej. USD 60–100/h cargado para ingeniería).

### Modelo de decisión «¿aguanta producción?»

Cuatro ejes, cada uno se contesta con evidencia, no con opinión:

1. **Blast radius** — ¿a quién alcanza? (1 workload / 1 namespace / clúster / usuarios
   externos).
2. **Reversibilidad** — ¿cuánto tarda volver atrás y qué se pierde en el medio?
   (rollback de release en segundos ↔ datos corruptos que no se reconstruyen).
3. **Detección (MTTD)** — ¿quién se entera y en cuánto? Manual = ilimitado hasta que
   alguien mira.
4. **Recuperación (MTTR)** — automática (remediation, health gate) o humana.

Regla de lectura: **blast radius × reversibilidad manda sobre la duración.** Un minuto
irreversible pesa más que una hora reversible con rollback automático. Preferir siempre
la falla visible a la invisible.

### Medidas de diseño que cambian el veredicto

| Medida | Baja | Qué compra |
|---|---|---|
| `upgrade.remediation` (Flux) | MTTR | vuelta sola a la última revisión sana |
| Alerta sobre `HelmRelease Ready=False` / estado de rollout | MTTD | te enterás antes que el humano |
| Validación en el lugar correcto (render → contenedor → k3d) | probabilidad | el cambio no llega a producción sin ejercitarse |
| Readiness probe real + `minReadySeconds` | blast radius de un rollout | «Ready» significa «puede servir» |
| Rollback documentado y probado | MTTR | no se improvisa en el peor momento |
| Estrategia de deployment acorde al estado | integridad | evita el peor caso (corrupción) |

## Execution Steps

1. **Declarar el objeto y el tier.** ¿Qué se está midiendo: un incidente, un workload,
   una decisión? ¿T0–T3? Declarar el salto si el caso es hipotético.
2. **Medir lo medible** en el repo/clúster: duración real del episodio (timestamps de
   pods/eventos/condiciones), cantidad de consumidores afectados (routes, jobs, SBOM de
   consumidores), dependencias (¿qué queda bloqueado?).
3. **Elegir el modo**: `incidente` (ya pasó) o `hipotético` (decisión a futuro). En
   hipotético, escribir el caso concreto en una línea antes de calcular.
4. **Calcular** con la fórmula, marcando `Medido:` / `Supuesto:`; convertir a % del
   presupuesto de disponibilidad.
5. **Veredicto + la medida más barata que lo cambia.** Nunca cerrar con «depende».

## Output Contract

Devolver este bloque, corto, listo para pegar en un issue, PR o postmortem:

```
## Impacto

- Objeto: <incidente|workload|decisión> — <nombre>
- Escala: T<n> — <forma del entorno>; personas bloqueadas: <n>
- Medido: <duración/blast radius/detección con su fuente>
- Supuesto: <lo que no se puede medir y por qué>
- Costo: <rango> (≈ <n>% del presupuesto de <99,x>%)
- Ejes: blast radius <..> · reversibilidad <..> · MTTD <..> · MTTR <..>
- Veredicto: <aceptable | aceptable con condición | no aceptable> — <condición>
- Medida más barata que cambia el veredicto: <una>
```

Si el humano pide el caso hipotético, agregar 3–5 líneas narrando el escenario
(«empresa de N ingenieros, M deploys/día, el merge del martes…») antes del bloque.

## References

- `docs/til/2026-11-13-recreate-es-la-estrategia-honesta.md` — caso trabajado con
  fórmula y presupuesto de disponibilidad.
- `docs/guides/k8s-active-recall.md` — la mecánica detrás de cada eje (strategies,
  probes, RWO, rollback).
- `docs/conventions/chart-vehicle.md` — validación de charts (render ≠ runtime).
- `.agents/skills/alerts-pipeline/SKILL.md` — dueño del diseño de las alertas que bajan MTTD.
- `.agents/skills/k3d-local-dev/SKILL.md` — el lane donde un cambio de arranque se prueba
  antes de producción.
