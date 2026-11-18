# ODD: fix homepage ping ports + resources widget

Branch: `fix/homepage-ping-ports`. Status: Active. Lane: fix lane off `forgejo/main` (7656f5ea, post-#581).

## Specs

- S1: Homepage `ping` es TCP al puerto declarado (default 80). Los backends escuchan en puertos propios (svc `media`: navidrome 4533, prowlarr 9696, radarr 7878, lidarr 8686, qui 7476 — verificado live `kubectl get svc -n media`). Sin `port:` → refused → API Error en las 5 cards. Fix: `port:` por servicio.
- S2: widget `resources` (cpu/mem/disco) se alimenta del socket Docker, inexistente en el pod → API Error permanente en Fase 1. Fix: quitarlo; vuelve con la lane del socket-proxy si se quiere.

## Tasks

- [x] T1 (S1,S2): `port:` en 5 pings + quitar `resources` — este commit
- [ ] T2: validación L1-L4, PR + merge, verify por efecto (cards verdes)

## Log

- L1: "ahora si lo veo, API Error / todo API error" — frontend carga (pod 1/1 post-#581, endpoints OK), pero 5 cards Media + resources en API Error.
- L2: "dale" (autoriza lane + fix + PR)
