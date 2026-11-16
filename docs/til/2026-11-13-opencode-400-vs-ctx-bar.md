---
tags: [harness, opencode-go, ctx-bar, 400, rebase]
---

# El 400 no era contexto lleno y el 31% no mentía: dos contadores distintos más un conflicto real

## Contexto

2026-11-13, worktree `/home/aner/workspaces/homelab.fix-agent-credential-popups` (HEAD detached, rebase a mitad de camino). El worker murió con `opencode-go API error (400): invalid_request_error` justo después de un `grep -n "<<<<<<<\|=======\|>>>>>>>"` que encontró marcadores en `docs/adr/INDEX.md`. La ctx bar de gentle-shell decía `31%` mientras la línea TPS del worker decía `total 971,531, 162.8s`. Pregunta natural: ¿no debería decir 100%?

Último request humano antes del 400 (sesión `...fix-secrets-contract.../2026-11-13T12-04-35-290Z_*.jsonl:632`):

> `#433 mergeado, pero #434 tiene CI roja y conflictos :: This pull request has changes conflicting with the target branch. docs/adr/INDEX.md — fetchea forgejo CI y fixea`

Después solo hubo dos `proseguí` (`:739`, `:741`), cada uno muerto en 1.4–2.5 s con `stopReason:"error"` y usage en 0.

## La sorpresa

Son tres hechos independientes que parecían uno solo:

1. **La ctx bar (31%) es de la sesión padre Pi: fill actual de la ventana.** El `total 971k` del worker es **contabilidad acumulada** de su corrida (in + out + relecturas de cache sumadas en cada paso, 162 s). El request previo al 400 tenía `cacheRead 320881 + input 697 ≈ 322k` — tokens reprocesados, no retenidos. Compararlos es mezclar stock con flujo.
2. **Un 400 `invalid_request_error` no es "contexto lleno".** Lleno sería `context-exceeded` / 413 o similar. El 400 con usage todo en 0 y muerte en ~2 s significa **el body de ese paso se rechazó antes de inferir**: tool-call malformado, resultado de herramienta gigante en un solo mensaje, o output raro que rompió el schema. Reintentar `proseguí` en la misma sesión repite el payload roto — por eso falla igual.
3. **El conflicto del INDEX es real pero no es la causa del 400.** Es la última salida exitosa antes de morir (`:737` grep, `:738` error): `UU docs/adr/INDEX.md`, colisión del número 123 (`HEAD`: `123-soulseek-lane-engine-choice.md` vs `d93892c3`: `123-agent-credential-session-cache.md`, líneas 131–135). El worker además estaba a mitad de un `git rebase forgejo/main` (onto `480fa8a0`, `REBASE_HEAD=d93892c3`, 1 pick hecho + 6 pendientes incluyendo `1d06d877 "renumber 120->123->124"`). Commitear el slice 2 ahí habría roto el rebase.

## Qué hacer la próxima vez

1. Ante un 400 con usage en 0 y muerte en ~2 s: no reintentar en la misma sesión. Abrir sesión fresca con scope acotado (el doc, el task, la evidencia `path:línea`), no todo el historial.
2. Ante `UU` + `rebase-merge/` presente: resolver primero, commitear después. Orden: unión del INDEX (conservar fila de main `[123] soulseek` + fila del lane tal como está, porque el renumber a `124` es el último pick de la cola) → `git add` → `git rebase --continue` → dejar replayar los 6 picks → recién entonces `check-base-integrity`, `check-adr`, suite `test-bao-session.sh`, y push/PR.
3. Para distinguir stock de flujo: la ctx bar responde "¿cuánto tengo cargado ahora?"; la línea TPS responde "¿cuánto procesé en total?". Un `cacheRead` alto con `31%` no es contradicción, es relectura acumulada.
4. Mecanismo a re-racionalizar después: qué forma exacta del request rechazó `opencode-go` (¿límite por mensaje único? ¿carácter de control del grep? ¿schema del tool-call?). Evidencia ancla: sesión `2026-11-13T12-04-35-290Z`, entradas `:729` (cacheRead/input), `:735` (estado rebase), `:737-:742` (grep → 400 → dos proseguí muertos).

## Operator's words

[ ]
