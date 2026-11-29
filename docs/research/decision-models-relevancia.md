# Decision models: relevancia y qué cambió (modo mentor)

Fecha: 2026-11-19. Para: entender por qué importan y dónde enchufarlos. Método: mentoria (vos defendés, yo corrijo).

## 1. Qué es un decision model (en 5 líneas)

No es un chat. No genera texto libre: devuelve una **decisión** (choice/score/noul/box). Le pasás hasta 400–1000 preguntas en un solo forward pass y te dice hard/easy, qué tool usar, si pasa la policy, cómo rankear. Billing input-only ($0 out) y 10x más rápido que Responses API. Idea: **decidir barato antes de gastar caro**.

## 2. Por qué Jev revolucionó

Jev (`typesafe/jev-1.13.0`, 2026-09-15) fue el primero en volverlo commodity: classifier SystemOne a $0.042/1M (free en OpenCode), 92.5% de acuerdo medido por nosotros (`docs/research/jev-alternatives-roi.md` §3: 50/50 twin + 24/30 border, p50 0.278s, $0). El insight: el 80% del routing no necesita un LLM de 500B — necesita un juez barato y calibrado. Papers que lo estudian: 2609.37647 (wording-sensitive, infraconfiado), 2609.29769 ("más barato, más rápido, y equivocado en los mismos sitios" que LLMs como judges).

## 3. Qué trajeron los grandes (y qué cambia)

| Modelo | Nuevo | Score AA | Precio | Latencia | Contexto |
|---|---|---|---|---|---|
| jev-1.14 | versión vigente, `box` primitive | 66.2 (#14) | $0.042 | 92 ms | 262k |
| gemini-decision-1 (2026-11-11) | audio+video+pdf, 1000 preguntas/pass | 66.0 (#15) | $0.10 | 211 ms | 262k |
| gpt-6-luna-decision (GA 2026-10-22) | 400 preguntas, caché implícita | 60.2 | $0.10 | — | 1050k |
| microsoft-decision-1.1 (GA 2026-11-17) | top score barato, linaje Gemma 4 26B-A4B [ext] | **67.8** | $0.042 | — | 32k |

Lectura: la categoría pasó de "un classifier" a **capa de control** — Gemini la mete en Notebook (40% menos latencia [ext: vendor]), OpenAI la GAfea como API, Microsoft la construye sobre Gemma y la regala barata. El ecosistema ahora routea primero y razona después.

## 4. Por qué importa en programación

1. **Costo:** un forward de decisión ($0.00000918/call drex medido, $0 jev-free) evita un chain-of-thought de miles de tokens.
2. **Velocidad:** 92–250 ms vs segundos de un chat con reasoning.
3. **Seguridad/policy:** choice/score como gate antes del tool call (kill-switch barato).
4. **Calidad del juez:** para rubric grading, un decision calibrado empata con un LLM juez y cuesta 1/13–1/20 (WorkIndex dixit en Hy4, mismo patrón).

## 5. Modo mentor: defendé vos (explain-back)

Pregunta 1: si `microsoft-1.1` saca 67.8 a $0.042 y `gemini` 66.0 a $0.10, ¿cuándo elegirías igual a Gemini? (L1: pensá en input. L2: mirá §3 columna "Nuevo". L3: audio/video/pdf solo lo tiene uno.)
Pregunta 2: OpenCode sirve jev-1.13 pero OR ya va en 1.14 al mismo precio — ¿qué harías con el titular? (L1: ¿qué cambia de precio? L2: `box` solo existe en 1.14. L3: el titular medido es 1.13-free $0; 1.14 no tiene free en OR.)
Pregunta 3: ¿dónde pondrías el gate en tu workflow: antes del plan, antes del write, o antes del push? Defendelo con costo/latencia.

Escribime tus 3 respuestas y te corrijo con tradeoffs (formato mentoria: qué está bien, qué está mal, qué es mejorable y por qué de plataforma).

## 6. Propuesta de integración (para cerrar el loop)

- **Homelab gentle workflow:** gate `choice` antes del worker fan-out (easy→worker barato, hard→modelo titular). Empezar en `feat/jev` como shadow (loggea sin decidir), luego enforcing. Requiere autorización remota fresca para probes (destino `/api/alpha/decisions` + GO systemone, keys existentes, ~160 calls como L8).
- **Sysadmin:** candidate-check con `gemini-decision-1` donde haya adjuntos (logs con imagen/pdf), resto `jev-1.14`/`microsoft-1.1` por precio.
- **PKM:** triage de notas (noul/choice) con el más barato que quepa en 32k → `microsoft-1.1` o `jev-1.14`.
- **No hacer:** swap del titular sin re-medir (L9 sigue vigente: Jev 92.5% vs parallel 75%). `feat/jev` contiene 6b7aca72 pero su tip driftó a alerts-pipeline (d3c3fb5e9) y no está en main — rebase + PR antes de enchufar nada.

## 7. Estado y next

- T1 re-verify: titular vigente pero branch sin landear; frees colapsados (mammoth/elephant/mercury muertos confirman 2026-11-09); `parallel/decisions-fast` pasó de free a $0.001/request.
- T2 audits: 5 informes en `docs/models/audits/` (hy4 + 4 decision). Comparables por 9 secciones.
- Next: tus 3 respuestas mentor → corrección → autorización fresca de probes → ronda 2026-11 con `jev-1.14` vs `microsoft-1.1` vs `gemini-decision-1` (80 ítems heredados) → PR `feat/jev`.

`Risk: none` — solo docs, sin probes con key en este turno, sin secretos.
