# LinkedIn assisted-apply — procedimiento (0 submits autónomos)

**Status:** procedure. **ODD:** `odd/tasks/professional-infra.md` T5 (S3).
**Principio:** el agente prepara, el humano submitea. NINGÚN submit sale del
agente: el CLI adoptado (T4) es read-only y no existe comando de apply.
**Privacidad:** roles en git; el tracker real (`aplicaciones.csv`) vive en
Obsidian, nunca en git.

## El loop (por cada rol shortlisteado)

1. **Agente — ficha:** `linkedin jobs get <id> -o json` → extrae `applyMethod`
   (Easy Apply vs apply-externo), `workRemoteAllowed`, `listedAt`, descripción.
   Si `applyMethod` es externo: abre la URL del empleador, anota qué pide
   (CV, carta, preguntas filtro) sin completar nada.
2. **Agente — paquete:** prepara CV + respuestas a preguntas filtro como
   BORRADOR citando la ficha; marca qué falta (ej. "piden 2 años: declarar 0
   + homelab como evidencia, no inflar").
3. **STOP.** El humano revisa la ficha + paquete.
4. **Humano — submit:** click en LinkedIn o formulario externo, con su sesión.
5. **Humano o agente — registro:** fila en `aplicaciones.csv`
   (fecha, empresa, plataforma, rol, estado, link, notas). Estados:
   `observado` → `dry-run` → `aplicado` → `entrevista` / `rechazo` / `silencio`.

## Filtros anti-agencia/scam (antes del paso 2, cualquiera frena el loop)

- Reclutador sin empresa verificable (web + dominio propio + LinkedIn company
  page con empleados reales) → descartar.
- Piden dinero, "fee de proceso", o acceso a cuentas → scam, descartar y anotar.
- "Test" que es trabajo gratis (deploy real, acceso prod, sin contrato) → no.
- Descripción genérica + salario fuera de banda + respuesta inmediata → agencia
  de volumen: aplicar solo si el rol es exacto, nunca dar datos sensibles.
- Verificar el dominio del mail del recruiter contra la web de la empresa.

## MCP / browser-driven apply (condicional, post-audit 2026-10-31)

El loop de arriba no necesita browser automation: el CLI read-only + humano
cubre todo. Solo si un apply EXIGE interacción browser que el humano no puede
repetir a mano, se evalúa `mcp-server-linkedin` (solo herramientas read) o la
propuesta Easy Apply (#175) si llega a shippear — siempre human-gated por tool,
sin sesiones persistentes del agente, y nunca la clase autónoma AURA
(auto-submit, CAPTCHAs, credenciales en CSV: rechazada, ver SKILL
linkedin-harness). Por defecto: NO MCP.

## Rate-limits + ToS/ban (límites duros)

- CLI: ban-safety default (delays 3–15s, 1 request en vuelo, tope ~30
  `jobs get`/día, sin retry ante throttle/999/challenge). No se sube
  `--daily-cap`, no se scriptea el pacer.
- Búsquedas guardadas se re-ejecutan a mano, sin daemon ni polling.
- STOP ante 999/soft-block/challenge: se avisa al humano, no se reintenta.
- Misma disciplina en UI: sesiones humanas normales, nada de auto-clickers ni
  extensiones de mass-apply (queman la cuenta más rápido que el CLI).

## Checks T5

- [x] Procedimiento + filtros + límites documentados (este archivo).
- [ ] Dry-run trace live: pendiente de auth T4 (sin sesión no hay `jobs get`
  real; el mecanismo `--dry-run` está probado en T4).
- [x] 0 submits autónomos: por construcción (CLI read-only) + por procedimiento.
