# T4 handoff — clase de 1 minuto: opción (b) record-only, ejecutada

## Decisión (delegación explícita del dueño)
- Owner verbatim 2026-11-11: "elegi la mas optima para T4 y ejecutá vos" — levanta la
  restricción original ("Decisión del dueño... no elegir por vos"). La elección y su
  fundamento quedan registrados acá; el dueño puede revertirla en review del PR #384.

## Elegida: (b) record-only
- (a) panel-only repite el miss original (el evento de ~1 min del 2026-11-11 pasó
  inadvertido; un panel que nadie mira no es detección).
- (c) bajar ventana/for pagina en CADA `rollout restart ds/cilium` (burst EDS ~60 s):
  cada rollout sería una falsa alarma y entrena a ignorar el paging.
- (b) anota el evento como serie consultable con cero notificaciones: ni ruido ni miss.
  Costo = una regla más que mantener; promoción a alerta solo con datos medidos (T3).

## Implementación
- `.../alerts-rules/envoy-upstream-rules.yaml` (al final del grupo
  `cilium.envoy.upstream.rules`): `record: envoy_gateway_upstream_none_healthy_1m`,
  `rate(...none_healthy...[1m]) > 0`, label `job: cilium-envoy`. Ventana 1m a propósito:
  captura la clase sub-`for` que las 4 alertas dejan pasar por diseño. `> 0` la hace
  event-only (sin series en idle). Vehículo `record` soportado por C6 de `check-vmrules.sh`.

## Evidencia
- `check-vmrules`: 126 rules (125+1), 0 NEW, 0 stale → PASS.
- `validate-changed.sh` (incluye el scope del VMRule): L2+L3 PASS, 0 fallos.

## Qué NO cambia
- Umbrales y `for` de las 4 alertas intactos (T3 sigue pendiente de datos).
- Dashboard sin cambios (la serie grabada es consultable; panel dedicado solo si el dueño
  lo pide — no agrego paneles por deporte).
