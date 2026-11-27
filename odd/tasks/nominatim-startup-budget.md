# fix/nominatim-startup-budget — el killer era el startupProbe, no la memoria

Status: Active
Lane: ~/workspaces/homelab.fix-nominatim-startup-budget — branch fix/nominatim-startup-budget off forgejo/main

## Specs

S1 — Medición que cierra el caso: `startedAt 2026-11-19T12:37:31Z` → `finishedAt 13:08:00Z` = **30m29s**, idéntico al presupuesto del startupProbe `periodSeconds 20 × failureThreshold 90 = 1800s`. Evento del kubelet: `Container nominatim failed startup probe, will be restarted`.
S2 — `exitCode 137` es SIGKILL: el kubelet lo manda al agotar el presupuesto del probe. Se ve igual que un OOMKill, y por eso el diagnóstico previo (memoria) fue **incorrecto**.
S3 — Fix: `periodSeconds 30 × failureThreshold 180 = 90 min`.
S4 — El límite de 10Gi se queda como headroom real de un nodo de 27 Gi; no era la causa del bucle.

## Tasks

- T1 [x] Presupuesto del startupProbe a 90 min con la medición en el comentario
- T2 [ ] Gates + push + PR + merge + verificar import completo y búsqueda

## Log

L1 — 2026-11-19: corrección de dos diagnósticos previos (OOM en #664) — la serie de reinicios fue siempre el mismo probe de 30 min.
