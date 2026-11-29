# model-audit — skill de auditoría de modelos + estreno hy4-flash-free
Status: Active
Lane: docs/model-audit

Skill agnóstica que dado un model ID devuelve informe completo comparable y documentado.

## Specs

- S1: "saber para qué está orientado, si coding o image, generation o audio, etc."
- S2: "De qué país proviene, si hay benchmarks asociados, etc."
- S3: "Busca en Engram y Harness, Documentation y Skills, si existe un harness así."
- S4: "crear una agentic skill de model Audit. O el nombre que elijas."
- S5: "básicamente cargar la skill y no tirar ningún comentario más. Y que la gente me devuelva un informe completo de todos los aspectos relevantes a analizar. De el modelo que le pase como argumento."
- S6: "Que quede documentada. Así puedo después lo capearla de nuevo."
- S7: "si, creala y ejecuta de punta a punta" — estreno obligatorio con hy4-flash-free.

## Tasks

- T1 [S4,S5] Crear `.agents/skills/model-audit/SKILL.md` (route: inline, commit: pendiente)
- T2 [S1,S2,S5,S6] Ejecutar audit `hy4-flash-free` y guardar `docs/models/audits/HY4-FLASH-FREE_AUDIT_2026-11-19.md` (route: inline + web_search/fetch, commit: this lane)
- T3 [S6] Verificar informe completo y comparable, cerrar (route: inline)
- T4 [S4] Landear `.agents/skills/model-audit/SKILL.md` en lane separado (no-docs: el prefijo `docs/` es solo docs/ADRs/guides/conventions; commit: pendiente)

## Log

- L1: "perfecto, lo tengo. Y ahora me gustaría hacer como un audit de ese modelo. Es decir, saber para qué está orientado, si coding o image, generation o audio, etc. De qué país proviene, si hay benchmarks asociados, etc. Y esto creo que ya lo he hecho en Gentle Shell. Busca en Engram y Harness, Documentation y Skills, si existe un harness así. Y si no, lo que me parece la mejor idea es crear una agentic skill de model Audit. O el nombre que elijas. Pero básicamente cargar la skill y no tirar ningún comentario más. Y que la gente me devuelva un informe completo de todos los aspectos relevantes a analizar. De el modelo que le pase como argumento. Y que pendoré esa research. Que quede documentada. Así puedo después lo capearla de nuevo. ¿Qué opinas?"
- L2: "si, creala y ejecuta de punta a punta"
- L3: Gap confirmado 2026-11-19 — no existe harness (65 skills homelab + 15 globales + 5 sysadmin revisadas, Engram solo observaciones sueltas beam-vs-pulse/pulse-alpha-free). Reusable: openrouter-provider-economics (costo/staged), anonymity-audit (privacidad E0-E2), pi-openrouter-pin (proveedor real).
