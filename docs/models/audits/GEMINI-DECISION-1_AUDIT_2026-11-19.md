# GEMINI-DECISION-1_AUDIT_2026-11-19

Model: `google/gemini-decision-1` (OpenCode ID `gemini-decision-1`). Fecha: 2026-11-19. Método: `model-audit` v1.0.

## 1. Identidad

- ID: `gemini-decision-1`, `canonical_id: google/gemini-decision-1`, release 2026-11-11. Tipo `decision`.
- OpenCode y OpenRouter coinciden en ctx 262144. OR slug fechado: `google/gemini-decision-1-20261111` [ext: catálogo].

## 2. Procedencia / País

- Proveedor: Google (Gemini). País: US. [ext: catálogo no declara HQ; Google US es conocimiento general, marcar ext por regla].
- Servido por: OpenCode systemone + OpenRouter decisions. Vendor post: https://blog.google/innovation-and-ai/technology/developers-tools/gemini-decisions-api/ (fetch completo).

## 3. Modalidad

- La más amplia: text + imágenes (png/jpeg/webp/heic/heif/gif/bmp/tiff) + audio (wav/mp3/mpeg/aiff/aac/ogg/flac/m4a/opus/webm/l16/alaw/mulaw) + video (mp4/mpeg/mov/avi/webm/wmv/x-flv/3gpp) + pdf → decision.
- OpenCode: `tools/reasoning false/false`, `cache: false`, `compatibility.media_input: "state"`. Gemini exige keys `[A-Za-z0-9_-]{1,64}` (docs OR).

## 4. Orientación

- Declarada por vendor: tool selection, policy checks, model routing, context grading; hasta 1.000 preguntas por forward pass, un solo pass, 150–250 ms e2e.
- Prueba de dogfood: Gemini Notebook lo usa como router ("hasta 40% menos latencia") [ext: vendor claim]. QA/no-code tier en AI Studio.

## 5. Contexto técnico

- Ctx 262144, output $0 (billing input-only: $0.10/1M in, $0 out). OR suma `web_search $0.014` opcional [ext].
- Sin `output` pagado: el costo es puro input — ideal para batch de preguntas.

## 6. Benchmarks

- AA Decision Index v2: #15/25, score 66, 211 ms, $345/1M tasks (https://artificialanalysis.ai/decision-models/gemini-decision-1) [ext: snippet]. Empata con jev-1.14 en score (66 vs 66) pero más lento (211 vs 92 ms) y más caro ($345 vs $156).
- Sin medición propia homelab (no verificado en vivo, sin key).

## 7. Privacidad / Retención

- Términos Google + términos del gateway (OpenCode/OpenRouter). Retención/entrenamiento por endpoint no verificados — fail-closed para sensible. [ext]

## 8. Límites / Región / Costo

- $0.10/1M in, $0 out (ambos catálogos). Sin `:free` hoy.
- Región: no declarada en catálogo para este slug. Gemini free tiers suelen tener bloques regionales — asumir análogo hasta verificar. [ext]

## 9. Veredicto ODD

- Qué es: el decision multimodal (texto+imagen+audio+video+pdf) de Google.
- Sirve para: routing con adjuntos multimedia, context grading de notebooks, policy checks batch (1000/preguntas/pass).
- Riesgo principal: 2.3x latencia y 2.2x costo vs jev-1.14 por igual score; sin medición propia.
- Usalo cuando: tus preguntas traen audio/video/pdf o necesitas el ecosistema Gemini.
- No lo uses cuando: solo texto/imagen y te basta jev-1.14 (más rápido y barato) o necesitas free ($0).
