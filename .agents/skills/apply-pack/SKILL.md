---
name: apply-pack
description: "Trigger: apply pack, tailor CV, cover letter draft, pre-submit checklist, assisted apply. Turn one shortlisted role into drafts: tailored CV bullets with posting keywords, 3-paragraph cover letter, pre-submit checklist. Drafts only — the human submits."
license: Apache-2.0
allowed-tools: "read-only role inspection (`linkedin jobs get -o json`) · markdown drafting · tracker reads (Obsidian, never git)"
metadata:
  author: athanor-homelab
  version: "1.0"
---

# Apply-Pack — posting → drafts (human submits)

You prepare the pack. The human submits. Feeds the assisted-apply loop in
`docs/guides/linkedin-assisted-apply.md` (ficha → paquete → STOP → humano
submitea → registro) and sources roles read-only via
`.agents/skills/linkedin-harness/SKILL.md`.
Doctrine: `docs/guides/professional-reference.md` (identity, solo-rol).

## Input (the 3 pieces, all required before drafting)

1. **Job post:** `linkedin jobs get <id> -o json` (`applyMethod`,
   `workRemoteAllowed`, `listedAt`, description) or the employer URL for
   external applies. Extract: hard requirements (2–3 max), keywords (stack
   nouns), work mode (remote-real vs in-country vs hybrid/onsite), salary
   band if posted.
2. **CV base (template con placeholders, nunca valores):** the human's real
   CV base lives in their private vault, NOT in git. In-session the human
   pastes the relevant block or points at the vault path; the agent never
   writes vault values into repo files. Placeholders look like `{{PHONE}}`,
   `{{EMAIL}}`, `{{LOCATION}}`.
3. **Mapa de evidencia:** claim → link. Homelab: `athanor` repo paths, status
   page, postmortems in `/writing`; data-eng: the 2 repos with estado
   (Completed vs Paused-pivoted). No link, no claim.

## Output (the pack, then STOP)

### 1. Bullets CV tailoreados (5–8, 1 línea c/u)

- Mirror the posting's keywords (exact stack nouns: k8s, GitOps, CI, CNPG,
  Cilium…) mapped to real evidence.
- Seniority honesta, fórmula fija: **0 empleo formal + N años homelab
  productivo** (N = tiempo operando el homelab, nunca inflar a "YOE
  profesional").
- Cada bullet termina en evidencia: link o métrica verificable. Sin link →
  el bullet se corta.

### 2. Cover letter draft (3 párrafos, nada más)

1. **Porqué esta empresa (específico):** 1 producto/equipo/posting concreto,
   nunca plantilla genérica. Si no hay nada específico que decir, decirlo y
   no inventar.
2. **Mapeo 2–3 requisitos → evidencia con links:** requisito citado → qué
   parte del homelab/data-eng lo prueba → link.
3. **Cierre:** disponibilidad (inicio, full-time/part-time según lane),
   vehículo de contratación (EOR vs contractor — ver checklist), constancia
   de submit humano. Sin promesas de seniority, sin dirección de contacto
   en el draft (el portal la pide).

### 3. Checklist pre-submit (todo ☑ antes de que el humano clickee)

- [ ] Banda salarial: ¿publicada? ¿entra en $22–35k LATAM entry (T6)? Si no
  hay banda, anotar supuesto.
- [ ] Vehículo: ¿EOR o contractor/directo? (ver
  `docs/guides/professional-fiscal-ar.md`). Sin vehículo claro → preguntar
  antes de firmar, nunca después.
- [ ] Remoto-real vs in-country: ¿acepta AR-remoto o exige residencia /
  presencia? EU "remoto" in-country no cuenta.
- [ ] Tracker: registrar fila (`observado` → `dry-run` → `aplicado`) en
  `aplicaciones.csv` (Obsidian, nunca git).

## Boundaries (hard)

- **Drafts solamente.** Cero submits, cero Easy Apply clicks, cero
  formularios completados, cero mensajes. El humano submitea.
- **Cero años inventados.** Fórmula fija de arriba; "producción" = homelab
  operado, nunca empleo.
- **Cada claim con link o se corta.** Sin excepciones para métricas, fechas
  o títulos.
- **Datos personales NUNCA en git.** Nombre, teléfono, dirección,
  email-address: solo vault del humano + portales de apply. Cualquier CV
  base en repo es template con placeholders.
- Recruiter-spam y scam: aplican los filtros de
  `linkedin-assisted-apply.md` antes de armar el pack.

## Registro (tracker obligatorio)

- **Cada submit humano = una fila el mismo día** en
  `docs/guides/apply-tracker.md` (Tabla 1 applys, Tabla 2 networking).
  Vía preferida: `scripts/apply-add.sh job|contact ...` (auto-ID + fecha,
  ver `--help`); fallback: decírselo al agente. IDs secuenciales (`A-NNN`,
  `N-NNN`). Fila inventada = dato corrupto.
- Anotar la variante usada (`cv`, `msg`), `stage: applied`,
  `response_type: none`. El resto lo actualiza el review semanal.
- Personas con iniciales o rol, nunca nombre completo (boundary tracker).

## Apéndice — conocidos vs TO-FILL (el humano completa lo segundo)

**Conocidos (ya en git, no re-debatir):** 20 años, AR, inglés B1/B2 hablado
con confianza para calls; homelab k8s single-node GitOps (Cilium, CNPG, CI,
status page honesto); 2 repos data-eng (`stocks-analytics-elt-pipeline`
Completed + `aws-silicon-intel-lakehouse` Paused-pivoted-to-platform);
AI/agentic flows de uso diario; vía fixed-primero, freelance lane 2; geo
LATAM-remoto primero.

**TO-FILL por el humano (vault privado, nunca git):** educación formal y
fechas exactas; fecha exacta de inicio del homelab (para N); métricas
homelab verificables (uptime, SLOs, incidentes con link); certs (CKA u
otros, con ID verificable o nada); wording de ubicación/timezone por apply
(el humano elige por caso); teléfono, email-address, dirección; banda
salarial mínima aceptada.
