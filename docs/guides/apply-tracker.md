# Apply tracker — funnel fixed + networking (diseño cerrado 2026-11-01)

**Status:** live. **ODD:** `odd/tasks/professional-infra.md` T6 (trigger "revisar a
los 20+ applys") + T9 (apply-pack). **Vía:** fixed-only 1–2 años (decisión
2026-11-01, deriva de L3/T6: sin historial el freelance compite por precio).
**Formato:** tabla markdown en repo, cómputo del agente, Obsidian solo
cualitativo. **Trigger de migración:** si el reporte semanal patina en aritmética
o las tablas superan ~100 filas, migrar el store a CSV/SQLite sin cambiar el ritual.

## Reglas fijas (no re-debatir sin datos)

1. **Cada submit humano = una fila el mismo día** (applys) o el mismo día del
   contacto (networking). Fila inventada = dato corrupto: prohibido.
2. **Response estricta:** solo cuenta como respuesta un avance real de etapa
   (`screen`, `assessment`, `interview`, `offer`). "Vieron tu perfil", "vieron tu
   apply" y silencios NO cuentan. El booleano se **deriva**
   (`response_type != none`), nunca se almacena.
3. **Stop rule (experimento, no ruido):** no cambiar una variable (CV, mensaje o
   canal) hasta **≥20 applys con esa variante O 14 días**, lo que ocurra primero.
   El review flaggea cambios prematuros.
4. **Stale = 14 días sin avance.** Review cada **lunes** (alineado con la métrica
   applys/semana; 14 días = 2 ciclos; procesos LATAM tardan 1–3 semanas).
5. **PII boundary:** empresas y roles sí (actos propios); personas con iniciales o
   rol, NUNCA nombre completo, teléfono ni email. Lo cualitativo con terceros
   (nombres, feedback textual) va a Obsidian linkeado por ID de fila.
6. **Los umbrales del review son semáforo inicial**, a calibrar con datos propios
   a los 40–50 applys. No son ley.

## Tabla 1 — funnel de applys

`stage`: vocabulario abierto — `applied → response → screen → interview → offer /
reject / ghost`. Arranca grueso; se subdivide (`interview-1`, `technical`, `final`)
sobre la primera entrevista real, no antes. `response_type`: `none / screen /
assessment / interview / offer`. `cv`/`msg`: versión usada (ej. `cv-v1`,
`msg-v1-homelab`). `next_step`: fecha `YYYY-MM-DD` o `-`.

| id | date | company | role | channel | cv | msg | stage | response_type | notes | next_step |
|---|---|---|---|---|---|---|---|---|---|---|
| A-001 | | | | | | | applied | none | | - |

`channel`: `linkedin-assisted / getonboard / vc-board / torre / referral / directa`
(`vc-board` cubre portales Lever de boards VC; networking suma `linkedin-dm /
email / comunidad`). Ver `scripts/apply-add.sh --help` (la lista del script manda). `notes`: una línea, el "porqué"
(ej. "pidieron Terraform, no está en CV", "banda explícita 38–48k") — alimenta la
iteración, no los números.

## Tabla 2 — networking

| id | date | contact | context | channel | msg | response | notes |
|---|---|---|---|---|---|---|---|
| N-001 | | | | | | no | |

`contact`: iniciales o rol (boundary regla 5). `context`: dónde apareció (post,
comunidad, referido...). `msg`: variante de mensaje usada. `response`: `no / sí`.

Ejemplo de fila real (formato, no dato):

```md
| N-001 | 2026-11-03 | Recruiter fintech (AR) | comentó mi post de Cilium | linkedin-dm | v1-homelab | sí | pidió CV, derivó a hiring manager |
```

## Review semanal (bloque computado, lo genera el agente cada lunes)

- Período + applys totales y por canal; contactos nuevos y por canal.
- **Application → Interview** = interviews / applys. <10% = falla CV/targeting;
  10–20% = sano.
- **Outreach Response** = replies / contacts. <10% = falla mensaje/hook;
  10–30% = sólido.
- **Interview → Next Round** = avances / primeras entrevistas (cuando haya datos;
  bajo = prep de entrevista, no CV).
- Stale >14 días (applys sin avance + contactos sin respuesta) + sugerencia de
  pivote (UNA variable por vez, regla 3).
- Sample check por variante (applys con ese `cv`/`msg` vs stop rule) + flag si se
  propone cambiar antes de tiempo.
- Foco de la semana que viene (una línea).

## Historial de reviews

_(El agente appendea un bloque por semana bajo este header. Semana 1 = primer lunes
con ≥1 fila en alguna tabla.)_
