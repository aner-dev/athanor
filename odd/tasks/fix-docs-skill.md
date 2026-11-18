# ODD: fix-docs-skill — skill post-fix documentation triage

Status: Active. Date: 2026-11-17.
Lane: none (docs-only: skill + TIL + research INDEX row; no manifests, no cluster).
Branch `feat/fix-docs-skill`.

## Specs

- **S1**: usuario 2026-11-17 `repito este documentation research y operation después de cada fix. Y debe ser una skill, ya que es un conocimiento procedural que estoy repitiendo cada rato` → skill house `.agents/skills/fix-docs/SKILL.md`, keyword `documentá`.
- **S2**: usuario `¿Cómo sabe la gente dónde y cuándo poner toda la raw data del issue? Es decir, va a haber data de diferentes issues que requieren un docs til, otras que requieren un docs research, quizás solamente, y otras que requieren un postmortem, y otros issues que requieren los tres. Así que hay que cubrir todos esos casos con una demanda de análisis y audit de la raw information` → la skill trae matriz de triage TIL/research/postmortem + regla de auditoría de raw data, no solo plantillas.
- **S3**: skill-creator (normativo): skill = contrato runtime LLM, 180–450 tokens, secciones Activation Contract, Hard Rules, Decision Gates, Execution Steps, Output Contract, References; `description` con triggers primero; sin sección Keywords.
- **S4**: primera aplicación de la skill sobre el propio caso que la motivó: TIL `docs/til/2026-11-17-komga-double-volume-entry.md` + fila en `docs/research/INDEX.md` para el postmortem mergeado sin indexar (`postmortem-2026-11-17-komga-pod-stall.md`, PR #602).
- **S5**: cierre con `mem_save` del incidente y de la skill (engram vacío hasta hoy: `mem_search` sin hits).

## Tasks

- T1 (S1,S3): `.agents/skills/fix-docs/SKILL.md` nuevo (sin assets/references: el triage cabe en el contrato). Route: inline.
- T2 (S4): TIL komga + INDEX row (commits separados, docs-only). Route: inline.
- T3 (S1,S2,S3,S4): gates docs (`check-odd-plan.sh` sobre el tracker + `check-base-integrity.sh --base forgejo/main --all`) + commit `-S -s` + push + PR `type:feature`. Route: inline.
- T4 (S5): `mem_save` incidente + skill; reporte + `Risk`. Route: inline.

## Log

- L1: usuario 2026-11-17 `hace la correspondiente documentación del issue. Post mortem, docs til, si es necesario, un docs research incluso, y save en engram` + `debe ser una skill` + `diga documentá como keyword` + `Ejecuta esto, por favor` → lane `feat/fix-docs-skill` desde `forgejo/main@372b322d5`.
- L2: research previa: skill-creator leído (contrato+estructura); `docs/skill-style-guide.md` ausente en principal y pendiente en `forgejo/main`; TILs viejos listados pero ilegibles desde este checkout (stale); `docs/research/INDEX.md` leído (one-row-per-doc, chains en timeline, mirror Engram); engram vacío.
