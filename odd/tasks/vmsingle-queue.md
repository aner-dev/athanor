# vmsingle queue saturation: 37 restarts, evicted under alert-query load

Objective: parar los restarts de `vmsingle` (37 en 27d, `lastReason=Unknown exit=255`) sin tocar datos. Branch `fix/vmsingle-queue` from `forgejo/main@e12b1ec85`. Delivery: single-pr (slice chico). Test runner: L1-L4 locales + `check-base-integrity.sh --base forgejo/main --all`; sin `k3d`, sin writes live (el rollout lo hace Flux post-merge).

## Specs

- S1: "tenés suficiente información para investigar los restarts de vmsingle read only y que ese subagente cree un odd worktree para mejorarlo y fixiarlo?"
- S2 (evidencia heredada, medida 2026-11-19, no re-probar): pod `vmsingle-athanor-metrics-db-85d769d6b5-s8p25`, 37 restarts por contenedor, start 2026-10-22, `lastReason=Unknown exit=255` (eviction, no OOMKilled). `--previous` log: `maxConcurrentRequests=2`, queries `or absent(...)` con `step=300s` sin arrancar en 10s, slow queries 5-11s (origen: reglas de alerta `up{job}==0 or absent(...)` evaluadas cada 30s). Working set live 640Mi. Hipótesis de trabajo: vmselect se ahoga en la cola de queries de alerta → memoria → eviction → restart → repeat (~1.4/día).
- S3 (alcance autorizado): tuning de manifests únicamente — (a) recursos del statefulset (requests/limits con headroom medido), (b) `maxConcurrentRequests`/`maxQueueDuration` con razón, (c) triage de las reglas más caras (las `or absent()` de rango largo) SIN silenciar alertas: reescribir o reprogramar, nunca borrar cobertura. Fuera de alcance: tocar datos/retención, reinicios manuales, cambiar el intervalo global de scrape.
- S4 (cierres): verifier independiente del diff (riesgo: reglas compartidas) antes del PR; post-merge: 72h sin restarts + `top_queries` sin >10s como prueba.

## Tasks

- T1 (S1; route: inline; status: done): worktree `fix/vmsingle-queue` off `forgejo/main` + este doc como commit #1 — commit: `2724604b` (base-integrity PASS).
- T2 (S2, S3; route: delegated writer + verifier; status: done): tuning worker + verifier PASS-tras-fix (3 grupos self-rule a 30s por `for<5m`; TIL corregido a 4 grupos/31 reglas) — commit: este slice. `Risk: item 3 (reglas compartidas; con verificador antes del PR)`.
- T3 (S2-S4; route: inline; status: in_progress): verifier + síntesis + checks + push + PR — commit: pendiente.
- T4 (S4; route: inline; status: pending): CI verde + merge con token + post-merge (72h sin restarts) — commit: pendiente.

## Log

- L1 (verbatim, 2026-11-19): "tenés suficiente información para investigar los restarts de vmsingle read only y que ese subagente cree un odd worktree para mejorarlo y fixiarlo?"
- L2 (evidence, 2026-11-19): diagnose read-only del padre — `kubectl get pod -l app.kubernetes.io/name=vmsingle` (37 restarts/contenedor), `lastState.terminated` Unknown/255 sin OOM, `--previous --tail` con `maxConcurrentRequests=2` saturado por queries `or absent()` step=300s cada 30s + slow queries 5-11s; working set 640Mi (`kubectl top`). Causa probable: cola de vmselect, no falta de CPU.
