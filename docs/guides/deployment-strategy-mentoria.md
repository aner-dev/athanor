# Mentoría: deployment strategies y estado (rationale para futuros agentes)

Este documento no enseña «cuál es la respuesta». Documenta **cómo se razona** el tema,
los tres modelos mentales incorrectos que aparecieron en una sesión real (2026-11-13,
incidente de Forgejo) y la corrección, para que un agente futuro retome la enseñanza sin
volver a empezar de cero. Las tarjetas de repetición viven en
`docs/guides/k8s-active-recall.md`; acá va el *porqué*.

## El error que hay que esperar

El modelo mental inicial típico del usuario es:

> «`RollingUpdate` hace un rollout restart del pod cuando es actualizado, pero no lo
> mata; `Recreate` sí mata el pod. Pero el volume mounting en runtime es más riesgoso.»

Tres afirmaciones y las tres son corregibles, en este orden.

### Corrección 1 — ambas estrategias terminan pods

`RollingUpdate` **sí** mata pods viejos. Siempre. La pregunta útil no es «¿los mata?»
sino «**¿en qué orden y con cuánto solapamiento?**»:

```
RollingUpdate:  crea nuevo → espera Ready → termina un viejo → repite
Recreate:       termina TODOS los viejos → crea los nuevos
```

Y `kubectl rollout restart` no es una tercera estrategia: es un bump del template que
dispara la misma mecánica.

### Corrección 2 — el gate es la readiness probe, no la estrategia

La razón por la que `RollingUpdate` no deja caída **no** es que «no mate»: es que mata
**después** de que el pod nuevo pasó readiness. Si la readiness probe miente o no
existe, `RollingUpdate` mata el viejo igual y la caída ocurre igual. Enseñar esto en ese
orden evita que el alumno memorice nombres y no mecanismo.

### Corrección 3 — se invirtió el eje del riesgo

«El volume mounting en runtime es más riesgoso» mezcla dos cosas distintas: **montar** y
**compartir**. El riesgo no es el montaje; es el **acceso concurrente a estado no
compartible**. Y el dato que da vuelta la intuición:

> `ReadWriteOnce` no significa «un pod», significa **un nodo**.

En un clúster de un nodo, dos pods montan el mismo PVC RWO. Por eso `RollingUpdate`
sobre un workload de un escritor **funciona técnicamente y es peor**: convierte una
caída visible de minutos en corrupción silenciosa que se descubre semanas después.

## La re-pregunta socrática que funciona

No preguntar «¿cuál es más disponible?» (eso invita a la respuesta equivocada). Preguntar:

1. **¿Qué se rompe si el pod nuevo no arranca?**
2. **¿Qué se rompe si el viejo y el nuevo conviven un rato?**

Las dos respuestas salen de leer el workload, no el YAML: mirar si hay volumen, de qué
clase, si hay un escritor único, si hay colas o locks en disco. Para Forgejo: (1) con
`Recreate`, caída; (2) con `RollingUpdate`, dos escritores.

## Lo que hay que hacer decir al alumno (explain-back)

Con la respuesta tapada, en voz alta:

> `Recreate` termina todos los pods viejos **antes** de crear el nuevo, así que no hay
> solapamiento ni red de seguridad: si el nuevo no arranca, hay caída. `RollingUpdate`
> termina los viejos **después** de que el nuevo está `Ready`; por eso no hay caída —
> siempre que la readiness probe diga la verdad. En un workload de un solo escritor con
> volumen RWO, `RollingUpdate` sería más peligroso porque en un nodo los dos pods montan
> el mismo volumen y escriben lo mismo: corrupción. Se prefiere la falla visible.

Si el alumno agrega «y en multi-nodo, el segundo pod se queda en `Multi-Attach`», el
concepto está cerrado de verdad. Análisis completo de eso:
`docs/guides/stateful-ha-storage-tradeoffs.md`.

## Cómo se conecta con la operación (lo que se hace después de entender)

Entender la mecánica no alcanza; cada pieza tiene su palanca:

| Pieza de la mecánica | Palanca operativa |
|---|---|
| El nuevo no arranca → caída con `Recreate` | `upgrade.remediation` de Flux: vuelve solo a la revisión sana |
| Nadie se enteró | alerta sobre el estado del `HelmRelease` / del rollout |
| El flag era inválido y el render no lo vio | validar el CLI de arranque ejecutándolo (contenedor o k3d) |
| «¿Cuánto costó?» | fórmula de costo + presupuesto de disponibilidad (`production-impact-sizing`) |

## Errores de enseñanza a evitar

- Enseñar la tabla de estrategias sin casos: se memoriza y se aplica mal.
- Aceptar «depende» como cierre: siempre hay que poder decir *de qué* depende y cómo se
  mide.
- Confundir disponibilidad con integridad: son objetivos distintos y a veces opuestos.
- Cerrar con la corrección sin pedir el explain-back: sin recuperación activa no hay
  aprendizaje, sólo lectura.

## Referencias

- `docs/guides/k8s-active-recall.md` — las tarjetas (A1–A7, B1–B2, C1–C3, E1–E3).
- `docs/guides/stateful-ha-storage-tradeoffs.md` — multi-nodo, NFS/RWX, GitLab/Gitaly.
- `docs/til/2026-11-13-recreate-es-la-estrategia-honesta.md` — el caso medido con costos.
- `.agents/skills/production-impact-sizing/SKILL.md` — dimensionar el impacto.
