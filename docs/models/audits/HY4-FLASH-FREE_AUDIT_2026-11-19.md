# HY4-FLASH-FREE_AUDIT_2026-11-19

Model: `opencode/hy4-flash-free` (también `opencode-go/hy4-flash-free`, `opencode-zen/hy4-flash-free`). Fecha: 2026-11-19. Método: `model-audit` v1.0.

> `hy4-free` no existe. El ID real es `hy4-flash-free`.

## 1. Identidad

- ID: `hy4-flash-free`, name "Hy4 flash Free", `owned_by: opencode`, `type: chat`, `family: Hy`
- `canonical_id: tencent/hy4-flash`, `release_date: 2026-11-16`, `last_updated: 2026-11-16`
- Evidencia live: `curl https://opencode.ai/inference/v1/models` → objeto con `description: "Tencent's lower-cost Hy4 tier for everyday agent and productivity tasks, with image understanding and a 1M-token context window."`
- Open weights: `false` en catálogo inference, pero pesos abiertos en HF: `tencent/Hy4-flash`, `Hy4-flash-FP8`, `Hy4-flash-base` ([ext] https://huggingface.co/tencent/Hy4-flash, https://aiholics.com/tencent-hy4-flash-base-open-weights-hugging-face/)

## 2. Procedencia / País

- Creador: Tencent, familia Hunyuan (Hy). País: China (Tencent).
- Fuentes: https://www.tencent.com/tencent-launches-hy4-flash-to-power-high-speed-cost-efficient-ai-deployment-for-everyday-workflows/ (2026-11-16), https://hy.tencent.ai/research/hy4-flash, https://github.com/Tencent-Hunyuan/Hy4-flash
- Servido por: OpenCode inference (`https://opencode.ai/inference/openai/v1`, `.../go/openai/v1`). Hosting Zen US+EU según `llmperks.com/blog/opencode-zen-go-free-models-explained` [ext] — el modelo es chino, el gateway es US/EU. Jurisdicción dual: términos Tencent + términos OpenCode.

## 3. Modalidad

- Input: `text`, `image/jpeg`, `image/png`, `image/webp`, `image/gif`. Output: `text` solo.
- `tools.supported: true`, `reasoning.supported: true` (`effort: none/high`), `temperature/top_p/top_k: true`
- No audio in/out, no image generation. Chat-completions (`recommended_api: chat-completions`).
- Evidencia: objeto live `modalities` + `capabilities` (ver §1).

## 4. Orientación

- Tencent lo posiciona para: deep search, document processing, slide creation, simple frontend demos, computer use. "Most everyday productivity tasks".
- No para: long-horizon software engineering compleja — ahí recomienda Hy4 full ("higher intelligence ceiling").
- O sea: agente productivo generalista, no code-SOTA. Útil en ODD para drafting/docs/slides/demos simples, no como executor principal de SWE largo.

## 5. Contexto técnico

- `limit.context: 1048576` (1M), `limit.input: 983040`, `limit.output: 65536`
- Arquitectura (HF card): MoE 42 capas (1 dense + 41 MoE), 155.5B + 63.5B Engram + 0.43B ViT + 0.85B DFly2 ≈ 220B total, activos 12B (11.3B texto + 0.43B visión). 512 routed experts, 16 activos + 1 shared. Hybrid attention sparse:SWA 1:3, MLA, iHC 4 streams, Engram bigram/trigram, visión SigLIP2-So400m, drafter DFly2 0.85B, decoding >150 tok/s con megakernels + 4-bit.
- Fuente: https://huggingface.co/tencent/Hy4-flash (secciones Model Introduction, Practicality).

## 6. Benchmarks

Vendor (base, few-shot, HF card — no son del tier free chat, son del base):

| Bench | Hy4-flash-Base | Hy4-Base | DeepSeek-V4-Pro-Base |
|---|---|---|---|
| MMLU 5-shot | 88.7 | 91.6 | 91.1 |
| MMLU-Pro | 71.1 | 73.9 | 73.4 |
| MBPP-plus (code) | 73.7 | 74.0 | 79.1 |
| MMMU-Pro | 52.0 | 59.6 | — |

WorkIndex (interno Tencent, 8 sets productividad): Hy4-flash 42.1 vs Hy4-preview 39.7 vs Hy4 51.4. Costo/tarea: 1/13 preview, 1/20 Hy4, 1/8 DeepSeek-V4.1-Flash-1017. Blind 85 usuarios/259 tareas: satisfacción 2.79/4 (Claude Haiku 5.5: 2.81), mediana 6.7 min, RMB 0.26/tarea.

Independientes: `benchlm.ai/models/hy4-flash` = unranked, 11 filas sin score global (2026-11-19). Sin SWE-bench/Terminal-Bench públicos verificados para el tier free. [ext] Todo lo de arriba es vendor excepto benchlm.

## 7. Privacidad / Retención

- Regla OpenCode: "Your data and information is only stored when you use our free models." (https://opencode.ai/product)
- Policy: prompts se pasan al upstream y aplican términos del tercero; no se almacenan salvo hosted agents (30 días sin actividad). (https://opencode.ai/legal/privacy-policy)
- Go/Zen: downstream zero-retention con excepciones listadas para free models; issue abierto pide aclarar qué hace el proxy OpenCode con el uso. [ext] https://github.com/anomalyco/opencode/issues/35102
- Paid hermanos (`hy4`, `hy4-preview` en endpoint go) declaran `training: false, zdr: true` — eso NO aplica al tier free. Para `hy4-flash-free` asumí fail-closed: loguea 30d, puede entrenar, sin ZDR. No apto para sensible/secreto homelab.

## 8. Límites / Región / Costo

- Costo inference free: $0/$0 in/out (objeto live `cost.text`). Hermanos paid: $0.834 in / $2.501 out. Precio oficial Tencent API: ~$0.070 in / $0.281 out / $0.003 cache.
- Free = por tiempo limitado, roster cambia sin aviso (precedente: 12→10 en 5 min), error típico `Free usage limit reached`, no es ilimitado.
- Región: Zen declara hosting US+EU; los free tipo Pulse estaban bloqueados en EU/IS/NO/LI/CU/IR/KP/RU/UA/VE — asumí restricción análoga hasta verificar para hy4. [ext]
- Disponibilidad: ya en `opencode`, `opencode-go`, `opencode-zen` (`enabledModels` 58 entradas tras sync 2026-11-19). `/reload` no recarga, hace falta ventana nueva.

## 9. Veredicto ODD

- Qué es: tier barato de Tencent Hy4 para tareas agentivas cotidianas, texto+imagen→texto, 1M contexto, tools+reasoning.
- Sirve para: drafting, docs, slides, deep-search, demos frontend simples, computer-use corto. Buen default barato donde Beam/Pulse eran stealth.
- Riesgo principal: privacidad fail-closed del free + procedencia CN con gateway US/EU + benchmarks vendor sin independiente + roster free inestable.
- Usalo cuando: trabajo no sensible, necesita imagen+contexto largo barato, tolera varianza.
- No lo uses cuando: secreto homelab, credencial, SOPS, root token, SWE largo/hard — ahí Hy4 paid o deepseek-1017 pineado.

---
Comparabilidad: este archivo es el baseline. El próximo audit del mismo u otro modelo usa idénticas 9 secciones; el diff entre archivos es la comparación.
