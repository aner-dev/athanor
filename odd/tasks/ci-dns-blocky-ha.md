# CI DNS: Blocky HA + Quad9-poison note

**Status:** EXECUTING (2026-10-28). Orden del operador: "fixear CI al 100% en
este worktree". Branch: `fix/ci-flake-hardening` (ya mergeada #188; nuevos
commits = PR follow-up). Push/PR/merge: órdenes del operador.

## Objective

Eliminar la capa-A del flake CI (fetch pre-step del runner muere con
`Could not resolve host` ~25 %/job): Blocky con 1 réplica + fallback a
Quad9 (que responde NXDOMAIN para `*.athanor.local`) = muerte en ~1 s.

## Evidence (medido, no opiniones)

- E1 — Host: 20/20 `getent` → 192.168.100.241; 10/10 `curl :443` → 403
  (vivo). Host 100 % estable.
- E2 — Contenedor de job vivo: resolv.conf = SOLO `nameserver 10.89.16.1`
  (forwarder pasta); `--dns=192.168.100.242` de container.options NO aparece
  (pasta lo overridea; comentario T4-L9 stale). Resolución OK en ese momento.
- E3 — Quad9 responde NXDOMAIN (vacío) para `forgejo.athanor.local` y
  `athanor.local`. Único NXDOMAIN confirmado de la cadena.
- E4 — Blocky: `replicas: 1`, 1 restart hace ~7 h; CoreDNS 17 restarts;
  runner pod 6 restarts (~11:30, ventana del saga). 1 réplica = cualquier
  restart/rollout = outage total de DNS interno.
- E5 — Error exacto `Domain name not found` = NXDOMAIN (RCODE 3), no
  SERVFAIL/timeout. Lado daemon (pod, solo CoreDNS, sin Quad9) daría
  SERVFAIL. Conclusión: el fetch corre lado contenedor (pasta → host
  resolv.conf [Blocky, Quad9]); blip de Blocky → Quad9 → NXDOMAIN → muerte.
- E6 — Cilium DESCARTADO como causa: :443 (Gateway Envoy) 10/10 estable;
  el fallo es etapa DNS, pre-TCP. Cilium solo transporta el LB .242
  (TCP/UDP); un drop ahí daría timeout, no NXDOMAIN.

## Decision

1. Blocky `replicas: 1 → 2` + PDB (`maxUnavailable: 1`). In-repo, Flux.
2. Corregir comentario stale de `--dns` en runner helm-release (E2).
3. Runbook: mecanismo Quad9-poison + acción operador (host resolv.conf:
   sacar Quad9 o aceptar fallback con su veneno documentado). Sin tocar el
   archivo del host desde este ODD (fuera del repo).
4. ADR-102 (decisión DNS HA, descarta: add-host, host-network, Cilium).

## Tasks

- T1 — replicas 2 + PDB en blocky helm-release. Commit con render L1-L4.
- T2 — comentario `--dns` stale en runner helm-release (E2).
- T3 — ADR-102 + fila INDEX (check-adr.sh PASS).
- T4 — runbook §10 (Quad9-poison, acción host) + TIL.
- T5 — push + PR; Flux aplica post-merge; verificación por efecto
  post-merge (0 muertes capa-A en ≥5 runs).

## Log

- L1 — Operador, verbatim: "no seria config de cilium quizas? y con este
  contexto que tenes, no podes hacer el circuito operativo para averiguar y
  fixearlo? quiero fixear CI al 100% en este worktree".
- L2 — Docs completadas pre-merge (orden operador): ADR-102 + INDEX (check-adr
  PASS 99 rows), runbook §10 + checklist, 2 TILs (Quad9-poison + Blocky-HA-
  por-CI) + índice README al día. Formato verificado contra ADR-053 (Status
  Proposed) y contrato TIL (fecha/H1/tres secciones).
- L3 — Run 315 (SHA cf1fd060, 18:29–18:32): 8/11 muertes capa-A; attempt-1
  recuperó 6; jobs 7 (SIGNAL) y 8 (rule-contract GATE) muertos 3/3 con firma
  idéntica → STOP (presupuesto 2/2 agotado, sin 3er intento). Racha 18:29–
  18:32 sugiere burst, causa no determinada: Blocky pod estable (restart hace
  7 h, sin eventos). PR #188-mergeado + #189 con 9/9 GATEs en 310/311/312/313
  salvo este round. Falta: orden del operador para ronda nueva (close+reopen)
  o merge con GATE rojo (no recomendado).
