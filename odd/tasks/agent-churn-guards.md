## Objective

Evitar spikes de CPU y ralentización del host por churn concurrente de sesiones agénticas, sin cerrar sesiones del usuario y sin borrar el k3d protegido.

Problem: load ~20, swap 3.2G, 14 `pi` vivos + k3d rootful + loops de validación paralelos. Why: sin single-writer entre sesiones ni serialización de loops pesados. Scope: harness homelab (skills + AGENTS boundaries). Fuera de scope: runner CI, cluster prod.

## Specs

- S1: "estoy teniendo spikes en CPU y ralentizacion de mi host, y NO parece ser por mi forgejo-runner CI infra, ya que estuvo corriendo durante estos dias sin ralentizar NADA de qutebrowser o gentle-shell sessions."
- S2: "Podes averiguar porque sucede?"
- S3: "quiza tengo muchas gentle-shell sesions abiertas? investigá, esto no tiene que pasar."
- S4: "primero, asegurate, tengo 13 sesiones abiertas, y no quiero cerrar alguna o varias o todas por una confusion, asegurate al 100% de los pi stale processes."
- S5: "2: asegurate tambien del k3d cluster, ya que hay un k3d cluster AHORA MISMO ejecutando, que NO debe ser borrado."
- S6: "3: CI duplicado? lee el harness del homelab, no tendria que hacer eso el agente, quiza debemos para el loop y corregir el harness! agentic skills + AGENTS.md y system prompt!"
- S7: "asegurate con el mismo criterio anterior de esos 2 churns, si pasan la valdiation, frenalos. Luego crea el fix del harness como feature ODD"

## Tasks

- T1 (S1-S4): Mapa 1:1 de 14 `pi` = 13 sesiones + 1 daemon, cero stale — route: inline — commit: evidencia en sesión, sin commit
- T2 (S5): Identificar k3d rootful protegido (`*fix-ccnp-dns-clusterip-lane*`) como intocable — route: inline — commit: n/a
- T3 (S7): Frenar churns validados (waiter 4887 SIGTERM, 19911 ya idle) preservando SPEC=1 y sesiones padre — route: inline — commit: n/a
- T4 (S6): Diagnosticar gaps del harness (single-writer, live-patch, loops paralelos, telemetría) — route: inline — commit: pendiente
- T5 (S6): Parchear skills + AGENTS boundaries con guards — route: inline — commit: pendiente
- T6 (S1-S7): Validación L1-L4 + base-integrity + PR contra forgejo — route: inline — commit: pendiente

## Log

- L1 (verbatim, 2026-11-13): "estoy teniendo spikes en CPU y ralentizacion de mi host, y NO parece ser por mi forgejo-runner CI infra, ya que estuvo corriendo durante estos dias sin ralentizar NADA de qutebrowser o gentle-shell sessions. \nPodes averiguar porque sucede? \nquiza tengo muchas gentle-shell sesions abiertas? investigá, esto no tiene que pasar."
- L2: Usuario corrige: 13 sesiones abiertas, no cerrar por confusión; k3d AHORA MISMO NO debe ser borrado; posible CI duplicado → leer harness (skills + AGENTS.md + system prompt).
- L3: Usuario autoriza condicional: validar los 2 churns con el mismo criterio 100% y frenarlos si pasan; luego crear el fix como feature ODD.
- L4: Evidencia 2026-11-13 — 14 pi mapeados por PID/PPID/CWD (5872 = gentle-dot daemon); worktrees verificados; k3d rootful (root, /run/podman-init, sock sin permiso) correlacionado con `fix-ccnp-dns-clusterip-lane` (kubeconfig mtime 17:10); churn soulseek (4887: scale SPEC=1 hecho, solo waiter `sleep 10` → SIGTERM, padre 17998 vivo, SPEC=1 preservado); churn CCNP ya idle (sin hijos, artefactos 17:18, CCNP `True` intacta).
