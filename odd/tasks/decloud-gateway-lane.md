# fix/decloud-gateway-lane — lane ingress→world para Gateway (Cilium#49297)

Status: Active
Lane: ~/workspaces/homelab.fix-decloud-gateway-lane — branch fix/decloud-gateway-lane off forgejo/main

## Specs

S1 — Post-merge #628: `curl https://radicale.athanor.local/` → 503 `upstream connect error ... connection timeout`. Diagnóstico: ruta aplicada (Accepted/ResolvedRefs True), endpoints sanos (10.42.92.175:5232), pod responde 302 en localhost, VIP responde 302 en 1.2 ms, CNP aplicado con lane cilium-envoy. Nada de eso alcanza.
S2 — Causa: falta el lane workaround Cilium#49297 (el hop gateway→backend llega con identidad `ingress`/`world`/`host`, no solo con el pod de Envoy). Precedente vivo: `apps/observability/ntfy/base/networking/cnp.yaml:90-108` regla 5/6, y el propio `ccnp-entity-ingress-gateway-envoy` lo documenta. Radicale y tiles (nuevos) no lo tenían; tiles quedaba enmascarado por el filtro Authelia (302 del filtro, backend nunca probado).
S3 — Fix: agregar el lane `fromEntities: [ingress, world, host]` con el puerto propio en ambos CNPs.

## Tasks

- T1 [x] Lane en radicale/cnp.yaml (:5232) y tiles/cnp.yaml (:8080)
- T2 [x] Gates locales
- T3 [ ] Push + PR + merge + verify (302/401 del backend real)

## Log

L1 — 2026-11-18: lección — un 302 de Authelia NO prueba el backend. Probar el backend real (sin filtro o tras una ruta app-login) antes de declarar verde.
