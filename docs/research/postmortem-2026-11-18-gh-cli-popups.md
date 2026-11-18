# Postmortem: pop-ups KeePassXC por cada comando `gh` (2026-11-18, lane `fix/gh-cli`)

Tres o cuatro worktrees de secret-management después, `gt` no pedía pop-ups pero cada `gh` sí. Veredicto: el harness nunca estuvo roto — estaba implementado y simétrico con `gt`; lo que faltaba era la superficie que lo esquivaba (ejemplos y formularios que enseñaban el camino del keyring). TIL de una idea: [2026-11-18-gh-secret-tool-inline-per-command](../til/2026-11-18-gh-secret-tool-inline-per-command.md).

## Timeline

| Cuándo | Qué |
| --- | --- |
| Lane `agent-credential-popups` (previo, PR #433/#434) | Hijo OpenBao 6h (`bao-session.sh`, policy `agent-session-reader`), `bao-auth` ruidoso + fail-closed, batching en skills. Declarado done. |
| Reporte usuario (L1 `odd/tasks/fix-gh-cli-popups.md`) | `gt` sin pop-ups, `gh` con Allow por comando. Sospecha: implementación incompleta. |
| Explorer `mwmlixnb-1-92qt` (read-only) | Harness simétrico (`gh-harness.sh:128-145` ≡ `gt-harness.sh:130-147`, gate fail-closed `:412-415`). Leaks fuera del harness: `gh-core:299` + `github-broker-audit:50,67` (`secret-tool` inline), `update-tracker:44,46` (bare `gh`), `gh-issues:96,135` (`--profile human`), sin suite gh-harness, sin bloque canónico `gh:agent` en AGENTS.md. |
| T1–T3 inline | `gh-core` cache-first + `auth status` human-only; broker-audit + tracker a harness; gh-issues never-agent + vault-batch cache-first + AGENTS.md S12. |
| Verify `mwmlu31b-2-7big` | S1–S3/S5–S6 met, T1/T3 met; **bloqueador T2**: `github-broker-audit.md:76-77` conservaba *"an agent shell must inline the substitution"* — contradecía el lane. Corregido, re-verificado cero (`rg` sale 1). |
| Proof live (hijo live, expiraba en 3h51m) | `gh:agent -- api user` → `aner-dev` 1.4s cero diálogos; `gh:whoami` → origen OpenBao + perfil agente 0.9s; `gt:agent -- auth status` exit 0 (2.8s warm; primer run 23s = warmup de ruta, no pop-up); broker fail-closed correcto (`private key not found`, 0.5s, cero diálogos). |

## Hipótesis y veredictos

| # | Hipótesis | Veredicto |
| --- | --- | --- |
| H1 | El harness `gh` no adoptaba el hijo 6h (código roto) | **Descartada**: `adopt_session_token` idéntica a `gt`, gate fail-closed presente; proof live adopta sin `BAO_TOKEN` en env |
| H2 | `default_credential_class *) human` mandaba al keyring por defecto | **Descartada como causa**: solo aplica a subcomandos no listados y `gh:agent` fija `--credential c1a` explícito; quedó documentado igual |
| H3 | Los pop-ups venían de invocaciones que esquivan el harness | **Confirmada**: `secret-tool` inline = una conexión D-Bus = un Allow por comando (KeePassXC autoriza por conexión, #7464); bare `gh` y `--profile human` leen el keyring por proceso |
| H4 | `gt` estaba mejor implementado que `gh` | **Parcial**: el código era simétrico; la diferencia era doctrinal (AGENTS.md S11 solo para `gt`, `doctor` prohibía `auth status` en `gt`, guías `gt` sin `secret-tool`) |

## Lo que NO se hizo (y por qué)

- Suite `tests/scripts/test-gh-harness.sh`: gap conocido, querido para el siguiente slice (el verifier dejó los regression tests propuestos). No bloquea: la invariante se verifica hoy con `rg` (cero inline) + proof live.
- Broker App (`github_app_private_key`): nunca provisionado en el vault — el broker falla fail-closed nombrando lo que falta. Lane humano, fuera de scope.
- Research separada del mecanismo D-Bus: ya vive en `agent-credential-popups.md` L8 + skills; se linkea, no se duplica.

## Lecciones

1. Cuando el fix "ya estaba hecho" pero el síntoma sigue, auditar los **ejemplos** antes de reescribir el **código** (TIL arriba).
2. Cada worktree re-descubrió el mecanismo D-Bus por conexión; faltaba el TIL grep-able — ahora existe.
3. Un verifier independiente con la frase `Risk: item 2` en el launch encontró el bloqueador que el autor dejó (línea 76-77 preexistente en un archivo tocado por T2).
