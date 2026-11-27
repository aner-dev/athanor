# ODD: fix homepage flux real — dashboard existe, bookmarks rotos

Branch: `fix/homepage-flux-real`. Status: Active. Lane: fix lane off `forgejo/main`.

## Specs

- S1: el Web Dashboard de Flux SÍ existe (`web.enabled: true`, `serverOnly: false` en el chart; verificado por efecto: 200 + HTML en `:9080`). La card de Servicios pingueaba el 8080 (métricas) y la ruta pública va al 9080. Fix: ping a `flux-system-flux-operator.flux-system:9080` (nombre exacto del backendRef de la ruta; el svc `flux-operator` sin sufijo es un resto huérfano, no se toca).
- S2: `bookmarks.yaml` tenía 2 hrefs muertos: `Flux → forgejo.athanor.local` y `Authelia → authelia.athanor.local` (la ruta real es `auth.athanor.local`). Fix: ambas al hostname real.

## Tasks

- [x] T1 (S1,S2): ping 9080 + 2 bookmarks corregidos — este commit
- [ ] T2: gates, PR + merge, verify (card Flux verde, bookmarks abren bien)

## Log

- L1: "veo a 'forgejo.athanor.local' con 'flux' name. Y el icon no es ninguno de los 2! 2: hay una flux web dashboard UI?" (era el bookmark viejo, no la card)
- L2: "flux TIENE un WEB dashboard, lee si esta el code, y crea un lane... integra ambos en un solo lane" (verificado: web.enabled + HTML 200 en 9080)
