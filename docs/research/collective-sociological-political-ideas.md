# Collective / sociological / political ideas — reference

Status: ideas, not decisions. Nothing here is binding; an idea graduates only when it becomes an ADR, a skill, or a measured pilot. New entries copy the template at the bottom. Zero PII, zero amounts, zero client data.

## 1. Paper → digital + baseline linux/programming literacy as collective savings

**Status:** idea (argued below, not yet proposed anywhere).

**Tesis:** si todo el papel administrativo pasara a digital con formato plano (PDF + índice) y toda la población tuviera alfabetización base en linux y fundamentos de programación, el ahorro colectivo en tiempo, dinero, ecología y seguridad sería enorme gracias al software.

**Por qué escala (lo medido en este homelab):**
- Un hogar pierde ~2.5 h/mes buscando papeles y ~150 €/año en documentos perdidos (guía francesa 2026, citada en el research de document-management). Con formato plano + convención de nombres, la búsqueda de 3.000 documentos (una década personal) tarda menos de 1 segundo con herramientas que ya existen (`rg`, `mlr`).
- El costo de operar un archivo personal digital serio es ~0 en RAM (261 MB medidos para papra; 0 para carpeta + CLI) y unas 4–6 h/año de disciplina. El costo del papel es impresión, guardado físico, traslado, pérdida y re-emisión — todo multiplicado por cada hogar y cada oficina.
- Seguridad: un PDF firmado + hash + backup versionado es auditable; un papel en un cajón no. La trazabilidad que este repo exige a sus manifiestos (pins exactos, base integrity verificada a máquina) aplicada a comprobantes elimina clases enteras de fraude por "se perdió el comprobante".
- Ecología: menos impresión, menos traslado físico de papeles, menos re-emisión. Menor efecto por persona, masivo agregado.

**Qué faltaría para que sea verdad (no solo deseo):**
1. Formatos planos y abiertos por ley para comprobantes (PDF + CSV, no portales que solo muestran pantalla).
2. Educación base: terminal, archivos, backups 3-2-1, firmas — no "programar", sino operar la propia burocracia como se opera este homelab.
3. Infra pública que acepte esos formatos sin re-.digitalizarlos del otro lado (el equivalente a que el pipeline no rompa el contrato).

**Conexión con este repo:** ADR-005 (pins exactos), ADR-007 (pathing), ADR-047 (taxonomía de backups), ADR-087 (base integrity verificada a máquina), ADR-128 (documentos personales en formato durable). La tesis es que estas cinco disciplinas, aplicadas a nivel poblacional, componen el ahorro.

## Template para la idea N+1

```md
## N. Título en una línea

**Status:** idea.

**Tesis:** una o dos frases.

**Por qué escala:** evidencia medida o citada, con fecha. Sin evidencia es opinión y se marca como tal.

**Qué faltaría:** lista corta y falsable.

**Conexión con este repo:** ADRs/skills/pilotos que ya prueban la pieza.
```
