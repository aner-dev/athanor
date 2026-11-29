---
name: model-audit
description: "Trigger: model audit, auditar modelo, audit hy4, benchmark modelo. Audita un model ID y devuelve informe completo comparable en docs/models/audits/."
license: Apache-2.0
metadata:
  author: "aner"
  version: "1.0"
---

# Model audit

Scope: cualquier model ID (`opencode/hy4-flash-free`, `openrouter/...`, etc.). Solo lee catálogos y docs públicas + escribe el informe. No edita config, no mintea tokens, no imprime valores secretos.

## Activation Contract

Use when: el usuario pide auditar un modelo por ID, compararlo después, o decidir si usarlo en ODD.
Do not use for: elegir default model global, pinear providers, o cambiar `enabledModels` (eso es `gentle-shell-config` + `gentle-shell-models-sync.sh`).

## Hard Rules

1. Un model ID = un informe. Nunca mezcles dos modelos en un archivo.
2. Verificá por efecto contra endpoints live antes que contra caché: `https://opencode.ai/inference/v1/models`, `.../inference/go/v1/models`, `.../zen/v1/models`. El caché `~/.gentle-shell/agent/models-store.json` es metadata-justified but availability-stale.
3. `hy4-free` no existe: el ID real es `hy4-flash-free`. Si el ID pedido no aparece en live, decilo en la primera línea y no inventes datos.
4. Privacidad con el molde `anonymity-audit`: policy = claim E2 nunca pass, extraé retención, terceros, jurisdicción, lenguaje legal. Marcá `[ext]` todo lo importado no verificado.
5. Benchmarks: separá reportados por el vendor, independientes y medición propia. `openrouter-inspector benchmark` está defectuoso para reasoning (`output_tokens: 0`) — no lo uses como pass.
6. Salida siempre al mismo path para capear: `docs/models/audits/<MODEL-SLUG>_AUDIT_YYYY-MM-DD.md`.

## Decision Gates

| Pregunta | Acción |
| --- | --- |
| ID no está en live ni en store | Informe corto: no encontrado + IDs cercanos, sin secciones inventadas |
| Modelo stealth (sin proveedor declarado) | Decilo explícito, privacidad = fail-closed, no lo recomiendes para sensible |
| Hay datos de costo por endpoint | Incluí tabla + cita `openrouter-provider-economics.md` §0–§5, no promedies |
| Pide comparación | No la hagas inline: un informe por modelo, la comparación lee dos informes |

## Execution Steps

1. Normalizá el ID: `provider/modelo` exacto, `canonical_id` si existe. Fecha el archivo `YYYY-MM-DD` de hoy.
2. Live-check: `curl -s` a los 3 endpoints opencode + `models.dev/providers/opencode` + `pi.dev/models/<provider>/<id>` si aplica. Guardá `release_date`, `context`, `output`, `input` (text/image/audio), `tools`, `reasoning`, `costo 0?`, `retención 30d?`.
3. Procedencia: proveedor declarado, país del proveedor y del endpoint que lo sirve, jurisdicción. Si es stealth, marcá desconocido.
4. Modalidad/orientación: qué acepta y para qué está orientado (coding/agentic/general/image/audio) con evidencia citada.
5. Benchmarks: tabla vendor vs independiente vs medición propia (si hay smoke local, con comando + tokens/s).
6. Privacidad/límites: retención, entrenamiento con input, ZDR, regiones bloqueadas, rate/free-limit, ventana free.
7. Escribí el informe con el Output Contract y devolvé solo el path + veredicto de 5 líneas.

## Output Contract

Return:
- Archivo `docs/models/audits/<MODEL-SLUG>_AUDIT_YYYY-MM-DD.md` con secciones fijas: Identidad, Procedencia/País, Modalidad, Orientación, Contexto técnico, Benchmarks, Privacidad/Retención, Límites/Región/Costo, Veredicto ODD (cuándo sí / cuándo no).
- Cada dato con fuente `url` o `file:line`. `[ext]` = no verificado.
- Veredicto de 5 líneas al final del turno: qué es, para qué sirve, riesgo principal, cuándo usarlo, cuándo no.

## References

- `~/sysadmin/docs/guides/openrouter-provider-economics.md` — costo y protocolo staged
- `~/sysadmin/skills/anonymity-audit/SKILL.md` — molde privacidad E0–E2
- `~/sysadmin/docs/guides/pi-openrouter-pin.md` — verificación de proveedor por efecto
- `docs/research/local-llm-privacy-threat-model.md` — tiering sensible-local vs cloud
