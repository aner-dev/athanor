# ODD: agent-churn-guards — guards contra churn concurrente de sesiones

Branch `fix/agent-churn-guards`
Status: Active | Date: 2026-11-13
Lane: L2-L3 local
Authorized by: user 2026-11-13 (S7 crea el feature; S8 delega las decisiones A/B).

## Objective

Evitar spikes de CPU y ralentización del host por churn concurrente de sesiones agénticas, sin cerrar sesiones del usuario y sin borrar el k3d protegido.

Problem: load ~20, swap 3.2G, 14 `pi` vivos + k3d rootful + loops de validación paralelos. Why: sin single-writer entre sesiones ni serialización de loops pesados. Scope: harness homelab (skills + AGENTS boundaries). Fuera de scope: runner CI, cluster prod.

## Specs

- **S1**: "estoy teniendo spikes en CPU y ralentizacion de mi host, y NO parece ser por mi forgejo-runner CI infra, ya que estuvo corriendo durante estos dias sin ralentizar NADA de qutebrowser o gentle-shell sessions."
- **S2**: "Podes averiguar porque sucede?"
- **S3**: "quiza tengo muchas gentle-shell sesions abiertas? investigá, esto no tiene que pasar."
- **S4**: "primero, asegurate, tengo 13 sesiones abiertas, y no quiero cerrar alguna o varias o todas por una confusion, asegurate al 100% de los pi stale processes."
- **S5**: "2: asegurate tambien del k3d cluster, ya que hay un k3d cluster AHORA MISMO ejecutando, que NO debe ser borrado."
- **S6**: "3: CI duplicado? lee el harness del homelab, no tendria que hacer eso el agente, quiza debemos para el loop y corregir el harness! agentic skills + AGENTS.md y system prompt!"
- **S7**: "asegurate con el mismo criterio anterior de esos 2 churns, si pasan la valdiation, frenalos. Luego crea el fix del harness como feature ODD"
- **S8**: "de todas esas 'A o B', tene sque decidir vos lo mas optimo, racionalizarlo deeply y dar la recomendaicon final, si NO es muy obvia la diferencia, dame el rationale a mi, pero si es claro, anotalo como task y ejecuta el plan"

## Tasks

- T1 (S1-S4): Mapa 1:1 de 14 `pi` = 13 sesiones + 1 daemon, cero stale — Route: inline — commit: evidencia en sesión, sin commit — done
- T2 (S5): Identificar k3d rootful protegido (`*fix-ccnp-dns-clusterip-lane*`) como intocable — Route: inline — commit: n/a — done
- T3 (S7): Frenar churns validados (waiter 4887 SIGTERM, 19911 ya idle) preservando SPEC=1 y sesiones padre — Route: inline — commit: n/a — done
- T4 (S6): Diagnosticar gaps del harness (single-writer, live-patch, loops paralelos, telemetría) — Route: inline — commit: e8345c11 — done
- T5 (S6): Parchear skills + AGENTS boundaries con guards — Route: inline — DROPPED (superseded by T7: alcance mínimo, un skill, sin tocar AGENTS.md)
- T6 (S1-S7): Validación L1-L4 + base-integrity + PR contra forgejo — Route: inline — commit: base-integrity PASS + push OK; PR bloqueado (edge 503, ver L7)
- T7 (S8): G1+G2+G3 como convención en `worktree-lifecycle` (sin lockfile script, sin wrapper kubectl, veredicto lockfile: need not proven) — Route: inline — commit: pendiente — in_progress
- T8 (S8): G4 telemetría: sin toggle soportado en gentle-pi instalado → solo registro upstream, sin cambio en repo — Route: inline — commit: n/a — done

## Log

- L1 (verbatim, 2026-11-13): "estoy teniendo spikes en CPU y ralentizacion de mi host, y NO parece ser por mi forgejo-runner CI infra, ya que estuvo corriendo durante estos dias sin ralentizar NADA de qutebrowser o gentle-shell sessions. \nPodes averiguar porque sucede? \nquiza tengo muchas gentle-shell sesions abiertas? investigá, esto no tiene que pasar."
- L2: Usuario corrige: 13 sesiones abiertas, no cerrar por confusión; k3d AHORA MISMO NO debe ser borrado; posible CI duplicado → leer harness (skills + AGENTS.md + system prompt).
- L3: Usuario autoriza condicional: validar los 2 churns con el mismo criterio 100% y frenarlos si pasan; luego crear el fix como feature ODD.
- L4: Evidencia 2026-11-13 — 14 pi mapeados por PID/PPID/CWD (5872 = gentle-dot daemon); worktrees verificados; k3d rootful (root, /run/podman-init, sock sin permiso) correlacionado con `fix-ccnp-dns-clusterip-lane` (kubeconfig mtime 17:10); churn soulseek (4887: scale SPEC=1 hecho, solo waiter `sleep 10` → SIGTERM, padre 17998 vivo, SPEC=1 preservado); churn CCNP ya idle (sin hijos, artefactos 17:18, CCNP `True` intacta).
- L5: Diagnóstico (T4). El loop `validate-*` de 17327 es L1-L4 obligatorio (AGENTS.md) — NO es duplicado de CI, no se toca. Gaps reales: (a) `implementation-lanes.md:22` dice live = human writer/agent read-only y mutación solo bajo ceremonia ADR-115 §4, pero nada serializa ni registra mutaciones live entre sesiones — 17998 hizo patch+scale en prod mientras 19911 cicla CCNPs, 17327 valida en loop y el runner corre un GATE; (b) `worktree-lifecycle` SKILL:31/47/62 deja single-writer como convención explícita sin lockfile ("hasta que un incidente lo justifique"); (c) telemetría `gentle-ai telemetry` al 28-37% es upstream, no fixeable en este repo. Propuesta al usuario: G1 serializar loops pesados (convención vs `scripts/heavy-loop-guard.sh` con lockfile) / G2 prohibir kubectl contra default context sin KUBECONFIG explícito (convención vs guard script) / G3 veredicto sobre el lockfile del single-writer / G4 reportar telemetría upstream. Sin elección del usuario no hay T5.
- L6: Usuario delega (verbatim 2026-11-13): "de todas esas 'A o B', tene sque decidir vos lo mas optimo, racionalizarlo deeply y dar la recomendaicon final, si NO es muy obvia la diferencia, dame el rationale a mi, pero si es claro, anotalo como task y ejecuta el plan". Veredictos: G1 convención (un script tendría la misma adhesión voluntaria y suma modos de fallo stale-lock/deadlock para un primer incidente; reevaluar ante un segundo spike); G2 convención acotada (las mutaciones live de 17998 quedaron en SPEC=1 correcto pero sin registro; un wrapper de kubectl es frágil y bloquea diagnóstico legítimo); G3 need NOT proven (el incidente fue contención CPU/IO, no conflicto de escrituras — un lockfile no lo habría evitado); G4 sin toggle soportado en el runtime instalado (grep en gentle-pi: sin flags/env de opt-out) → registro upstream, cero cambios en repo.
- L7: Usuario (verbatim): "dale". Un solo batch con una aprobación KeePassXC: `pr create` falló con `Gitea API 503 GET /api/v1/user`; edge medido 3/3 con curl (0.3s y 2×5s timeout) = outage sostenido, no la ventana de 60s de settling. Sin fallback verificado (skill gt-pr-workflow): la rama sobrevive en el remoto por SSH; el PR se crea cuando el edge vuelva. Causa probable: saturación del propio host (este incidente) matando upstreams del gateway.
- L8: Edge y SSH sanos de nuevo (fetch OK, base 5442d3a5, integrity PASS), `gt:check-scopes` gate exit 0 (cubre read:organization, ruta a), pero `pr create` falla 2/2 con `token does not have read:organization` en `GET /api/v1/user` pasando `-R` explícito. Contradicción: el remedio del skill gt-pr-workflow ("-R explícito, nunca más scopes") queda falsificado en este caso — el token materializado no porta el scope que la matriz mide. Como read:organization está fuera del ceiling de host-mint.manifest, el agente no puede mintear salida (ruta c: humano vía UI). Opciones: (i) el humano crea el PR desde su shell (keyring, body en /tmp/agent-churn-guards-pr-body.md); (ii) rota el token por UI y el agente reintenta.
- L9: Reintentos 2026-11-13 tras "intentalo de nuevo" (pares dicen que pudieron): 2× `pr create` (con y sin `--assignee`) → mismo `read:organization` en `GET /api/v1/user` (4/4 total). Sin `--assignee` también falla ⇒ el `/user` es incondicional en el flujo de gt, no lo dispara el flag. Token materializado sin el scope en la API aunque la matriz lo mida como cubierto: drift entre matriz y token real, fuera del ceiling ⇒ ruta (c) confirmada, sin más reintentos con este token.
- L10: PR #472 creado 2026-11-13 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/472) tras aviso de token rotado (record v9+): merge de `forgejo/main` 88b2a143 (sin rebase, rama ya pusheada), base-integrity PASS + check-adr PASS (123 ADRs), body-file del template, label `type:bug` verificado, assignee forgejo_admin. Auto-merge NO armado (load del host); merge y revisión en fresco quedan al operador.
