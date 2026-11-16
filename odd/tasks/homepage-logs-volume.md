# ODD: fix homepage logs volume

Branch: `fix/homepage-logs-volume`. Status: Active. Lane: fix lane off `forgejo/main` (cdde3ccd, post-#580).

## Specs

- S1: Homepage v2.3.0 hace `mkdir /app/config/logs` al arrancar; `/app/config` es ConfigMap `ro` + `readOnlyRootFilesystem: true` → `ENOENT`, readiness 500, pod 0/1, endpoints vacíos. Fix: emptyDir escribible en `/app/config/logs` que hace shadow del subpath ro. No PVC, efímero a propósito (logs no son estado).

## Tasks

- [x] T1 (S1): emptyDir `logs` en `/app/config/logs` — este commit
- [ ] T2: validación L1-L4 + k3d si aplica, PR + merge

## Log

- L1: "testeá / curl -I https://homepage.athanor.local → 302 a auth.athanor.local" — 302 es Authelia forward-auth (correcto). Live: pod nuevo post-#580 con Host headers presentes, pero `ENOENT mkdir /app/config/logs`, readiness 500.
- L2: "dale, segui y fixeá"
