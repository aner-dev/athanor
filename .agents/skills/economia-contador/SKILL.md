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
- `docs/research/post-job-operations.md` — qué corre el día que se firma la oferta (antes del mes 1).

### Vault privado (ADR-128): cómo se prepara y cómo se llena

El vault vive **fuera del repo** (`~/finances`, por ejemplo); el repo nunca ve un
PDF, un CUIT ni un importe. Se prepara una sola vez con
`scripts/document-vault-init.sh`, que crea la estructura vacía y verifica las
herramientas (`pdftotext`, `qpdf`, `mlr`, `tesseract`, …):

```bash
# una vez, desde la raíz del repo; el argumento es el vault, nunca un path del repo
scripts/document-vault-init.sh "$HOME/finances"
```

Qué deja en el vault:

```text
<vault>/facturas/index.csv            # header: fecha,tipo,origen,archivo,sha256,notas
<vault>/facturas/AAAA-MM/             # una carpeta por mes de emisión
```

Convención de cada documento (la misma que usa el checklist de arriba):
`<vault>/facturas/AAAA-MM/AAAA-MM-DD-<tipo>-<origen>-<n>.pdf` y **una fila por
archivo** en `index.csv` (`mlr` mantiene el CSV; `sha256sum` da la columna
`sha256`). `tipo` es rol del documento (`factura-e`, `constancia-mipyme`,
`comprobante-acreditacion`), `origen` la entidad emisora — nunca una persona.

`facturas/` **debe estar git-ignored** donde viva el vault. El script trae un guard
que se rehúsa con exit 2 y no escribe nada si el vault cae dentro de un worktree
git y `facturas/` no aparece en su `.gitignore` (medido 2026-11-17: rehúsa con
exit 2 cuando el path existe y `.gitignore` ignora sólo `*.pdf`, y pasa con exit 0
cuando ignora `facturas/`).

Ese guard resuelve el ancestro existente más cercano (normaliza con `realpath -m`), así que también rehúsa con exit 2 un vault nuevo cuyo directorio todavía no existe dentro de un repo (medido: path inexistente en worktree sin ignore → exit 2, nada creado; en `/tmp` fuera de todo repo → exit 0). Regla práctica: el vault va **fuera de todo repo** (el caso normal); si por excepción vive dentro de uno, `facturas/` debe estar en su `.gitignore`, verificable con `git check-ignore -v <vault>/facturas/` antes de emitir el primer comprobante.

Separación de planos, para no confundirlas: el **vault** guarda documentos y sus
filas; el **repo** guarda esta skill, la convención y las plantillas; el
**backup** es una copia de carpeta entera a `s3://athanor-backups/documents/`
(ADR-047). Si el vault pide una base de datos para seguir adelante, eso es un DMS
y entra por pilotaje con gates (ADR-128), no por deriva.
