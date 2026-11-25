---
name: economia-contador
description: "Trigger: monotributo, Factura E, CAE, exportación de servicios, recategorización, MiPyME, vencimiento ARCA, acreditación de USD. ADR-143/144: borrador self-service CANDIDATE_ONLY, emisión y CAE humanos, escalada al contador. Checklist mensual, punteros con fecha, cero PII ni montos en git."
license: Apache-2.0
metadata:
  author: athanor-homelab
  version: "1.0"
---

## Activation Contract

On monotributo / Factura E / fiscal-calendar questions, or when the monthly
checklist falls due. Bajo ADR-143/144 prepara y valida borradores self-service
`CANDIDATE_ONLY`; el humano emite en ARCA Comprobantes en línea, captura el CAE
y confirma la emisión; el agente archiva PDF + CAE recién después. Nunca emite,
pide CAE, firma, envía ni presenta. El contador es escalada para actos con
matrícula, clasificación legal, IIBB complejo, defensa/firma y triggers del
SSOT privado, no un gate por defecto. Fuera de alcance: planificación,
mover dinero.

## Hard Rules

- **Educativo, no asesoramiento.** Cada regla cita fuente + fecha de lectura
  (`ARCA, 2026-10-31`; `Com. BCRA A 8417 (abr-2026)`). Sin fuente fechada no se afirma.
- **Nunca interpreta ley.** Cita la norma, nombra la ambigüedad y deriva al
  contador humano; sin veredicto.
- **Nunca reemplaza la firma ni el acto fiscal (ADR-144 §2/§5).** El humano
  emite en el portal y registra el CAE; el agente prepara, guía y archiva, y se
  detiene en "listo para presentar". Nunca llama `FEXAuthorize` (homologación
  ni producción), nunca firma ni submit, nunca toca clave fiscal, certificado,
  Token/Sign ni material de credenciales. WSFEX queda desactivado: cualquier
  emisión programática futura exige nuevo ADR que Superseda ADR-144,
  verificador independiente y autorización humana por operación.
- **Contador por escalada, no por defecto (ADR-144 §4).** La preparación
  rutinaria de borradores es self-service; deriva al contador matriculado los
  actos con matrícula, la clasificación legal (`régimen`, falso
  monotributista, RI/sociedad), IIBB complejo, defensa/firma y los triggers del
  SSOT privado. Sin veredicto legal propio.
- **Cero PII ni montos reales en git.** CUIT, CBU, cuenta, comprobante, importe,
  cliente → vault privado; el repo guarda roles y plantillas. Nunca imprimir SOPS,
  `.sops.yaml` ni `Secret` vivo.

## Decision Gates

| Situación | Acción |
|---|---|
| Regla, plazo, tasa, tope, borde de ciclo (feb/ago, MiPyME) | Puntero ARCA/BCRA con fecha + "verificar vigente"; abre el ítem y pide el dato, nunca lo infiere |
| Borrador de Factura E, cálculo `CANDIDATE_ONLY`, guía de campos | Self-service, sin gate de contador: el agente prepara y valida; el humano emite y captura el CAE; el agente archiva tras la confirmación (ADR-144) |
| Homologación, WSFEX, `FEXAuthorize`, certificado/clave ARCA | STOP: sin ruta de emisión por agente. Exige nuevo ADR que Superseda ADR-144, verificador y autorización por operación; sin lectura de credenciales |
| Régimen, clasificación legal, falso monotributista, RI/sociedad, IIBB complejo, defensa/firma, triggers del SSOT privado | Escalada al contador matriculado (ADR-144 §4): el agente sólo redacta preguntas y checklist, sin veredicto |
| Mover USD, pagos, altas/bajas en el portal | Humano con su clave fiscal; el agente redacta pasos y reporta estado, sin credenciales ni submit delegado |
| Falta CUIT / importe / cuenta | Lo carga el humano en el vault; el repo guarda el rol |

## Execution Steps

Checklist mensual en orden; evidencia en el vault `facturas/AAAA-MM/`, el repo
solo ve hecho/pendiente.

1. **Factura E + CAE** por cobro: el agente prepara el borrador; el humano emite
   y captura CAE y número; el agente archiva el PDF + CAE tras la confirmación.
2. **Acreditar los USD** en cuenta propia en banco argentino dentro de **20 días
   hábiles** (Com. BCRA).
3. **Vencimiento día 20**: monotributo pagado o pendiente, nunca el importe.
4. **Recategorización feb/ago** contra la tabla ARCA del día.
5. **MiPyME vigente**: de ella depende la exención de derechos de exportación de servicios.
6. **Backup**: PDFs + CAE al vault, espejo a RustFS `s3://athanor-backups/`.

### Factura E (ADR-143/144): borrador self-service, emisión humana y archivo

El gate por defecto es self-service: la preparación rutinaria no requiere
contador, y todo cálculo del borrador se etiqueta `CANDIDATE_ONLY`.

1. `scripts/factura-e.sh draft --draft <archivo>` valida el borrador fuera del
   repo y sin imprimir valores: `exit 0` + `READY`, `exit 1` + `NOT READY` con
   el campo inválido, `exit 2` por uso/IO. El archivo de borrador vive en el
   vault local, nunca en el repo ni en el chat.
2. El humano emite en **Comprobantes en línea** con su clave fiscal nivel 3,
   teclea el formulario y registra el CAE. El agente guía campo por campo,
   nunca hace submit y nunca pide ni lee el CAE antes de la confirmación.
3. Recién con la confirmación explícita del humano de que la emisión fue
   completada, `scripts/factura-e.sh archive --pdf <pdf> --cae-file <archivo> \
   --vault <dir> --tipo <rol> --origen <entidad> --fecha YYYYMMDD` copia el PDF
   al nombre canónico, escribe el CAE en un sidecar `0600` y agrega una fila
   exacta a `index.csv` con `sha256sum`. Re-run idempotente. El repo ve sólo
   estado hecho/pendiente, nunca el PDF ni el CAE.
4. No hay paso de homologación ni cliente WSFEX: `FEXAuthorize`, WSAA, firma y
   submit están desactivados en todo camino del agente (ADR-144 §2/§5). No se
   leen certificados, claves, Token/Sign ni material de credenciales. Una futura
   emisión programática exige nuevo ADR que Superseda ADR-144, verificador
   independiente y autorización humana por operación.
5. Si aparece un acto con matrícula, clasificación legal, IIBB complejo,
   defensa/firma o un trigger del SSOT privado: STOP, escalada al contador
   matriculado; el agente prepara preguntas y checklist, sin veredicto.

## Output Contract

Estado por ítem (hecho/pendiente/bloqueado), gate (`SELF_SERVICE_CANDIDATE_ONLY`
o `CONTADOR_ESCALATION`), punteros con fecha, preguntas para el humano o para el
contador sólo cuando hay escalada, qué quedó en el vault. Nunca importe, PII ni
veredicto legal.

## References

- `docs/guides/professional-fiscal-ar.md` — referencia fiscal del repo (v2026-10-31).
- `docs/research/factura-e-study-strategy.md` — orden CUIT → punto de venta E → MiPyME → prueba.
- `docs/research/post-job-operations.md` — qué corre el día que se firma la oferta (antes del mes 1).
- `docs/adr/143-factura-e-emission-channel.md` — mecánica asistida por PC y custodia de credenciales; su fase WSFEX no es camino del agente.
- `docs/adr/144-factura-e-self-service-gate.md` — gate vigente: borrador `CANDIDATE_ONLY`, emisión y CAE humanos, escalada al contador.
- `.agents/skills/contaduria-router/SKILL.md` — enrutamiento de la lane contaduría; no resuelve doctrina fiscal.
- `scripts/factura-e.sh` — validación offline de borrador y archivador de PDF + CAE.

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
