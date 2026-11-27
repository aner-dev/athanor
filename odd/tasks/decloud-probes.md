# fix/decloud-probes — tiles probes a tcpSocket

Status: Active
Lane: ~/workspaces/homelab.fix-decloud-probes — branch fix/decloud-probes off forgejo/main

## Specs

S1 — Post-merge #623: pod tiles CrashLoop (restart 1). nginx arranca bien pero `GET /` → 403 (directory index forbidden, /data vacío sin index.html) → kubelet mata el container (shutdown graceful, exit 0). Lección: probes httpGet contra static-root vacío mienten.
S2 — Fix: liveness+readiness a tcpSocket :8080 (listener garantizado, mismo patrón que radicale). El contenido lo valida el primer extract, no la probe.

## Tasks

- T1 [x] Probes tcpSocket en tiles
- T2 [ ] Gates + push + PR + merge + verificar pod 1/1

## Log

L1 — 2026-11-18: radicale 1/1 Running 0 restarts (OK). Tiles: 403 en / por dir vacío → tcpSocket.
