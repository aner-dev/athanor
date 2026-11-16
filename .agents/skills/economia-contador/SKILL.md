---
name: economia-contador
description: "Trigger: monotributo, Factura E, CAE, exportación de servicios, recategorización, MiPyME, vencimiento ARCA, acreditación de USD. Educativo: checklist mensual, punteros citados con fecha, cero PII ni montos en git."
license: Apache-2.0
metadata:
  author: athanor-homelab
  version: "1.0"
---

## Activation Contract

On monotributo / Factura E / fiscal-calendar questions, or when the monthly
checklist falls due. Prepara y cita: nunca emite comprobantes, nunca pide CAE,
nunca firma. Fuera de alcance: régimen, planificación, mover dinero.

## Hard Rules

- **Educativo, no asesoramiento.** Cada regla cita fuente + fecha de lectura
  (`ARCA, 2026-10-31`; `Com. BCRA A 8417 (abr-2026)`). Sin fuente fechada no se afirma.
- **Nunca interpreta ley.** Cita la norma, nombra la ambigüedad y deriva al
  contador humano; sin veredicto.
- **Nunca reemplaza la firma.** El humano clickea en el portal; el agente para en
  "listo para presentar".
- **Cero PII ni montos reales en git.** CUIT, CBU, cuenta, comprobante, importe,
  cliente → vault privado; el repo guarda roles y plantillas. Nunca imprimir SOPS,
  `.sops.yaml` ni `Secret` vivo.

## Decision Gates

| Situación | Acción |
|---|---|
| Regla, plazo, tasa, tope, borde de ciclo (feb/ago, MiPyME) | Puntero ARCA/BCRA con fecha + "verificar vigente"; abre el ítem y pide el dato, nunca lo infiere |
| Régimen, factura real, mover USD | STOP: deriva al contador, solo redacta las preguntas |
| Falta CUIT / importe / cuenta | Lo carga el humano en el vault; el repo guarda el rol |

## Execution Steps

Checklist mensual en orden; evidencia en el vault `facturas/AAAA-MM/`, el repo
solo ve hecho/pendiente.

1. **Factura E + CAE** por cobro: emitir, capturar CAE y número.
2. **Acreditar los USD** en cuenta propia en banco argentino dentro de **20 días
   hábiles** (Com. BCRA).
3. **Vencimiento día 20**: monotributo pagado o pendiente, nunca el importe.
4. **Recategorización feb/ago** contra la tabla ARCA del día.
5. **MiPyME vigente**: de ella depende la exención de derechos de exportación de servicios.
6. **Backup**: PDFs + CAE al vault, espejo a RustFS `s3://athanor-backups/`.

## Output Contract

Estado por ítem (hecho/pendiente/bloqueado), punteros con fecha, preguntas para
el contador, qué quedó en el vault. Nunca importe, PII ni veredicto legal.

## References

- `docs/guides/professional-fiscal-ar.md` — referencia fiscal del repo (v2026-10-31).
- `docs/research/factura-e-study-strategy.md` — orden CUIT → punto de venta E → MiPyME → prueba.
