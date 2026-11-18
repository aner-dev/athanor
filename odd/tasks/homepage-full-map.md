# ODD: fix homepage full map — todas las UIs

Branch: `fix/homepage-full-map`. Status: Active. Lane: fix lane off `forgejo/main`.

## Specs

- S1: Homepage cubría 8/27 rutas. Mapa 1:1 con `kubectl get httproute -A`: 24 cards en 4 grupos (Media 7, Sistema 8, Observabilidad 6, Sitios 2 + Jellyfin placeholder). gost/soularr sin ruta = backend puro, no van. Puertos verificados live por svc/namespace; ambas rutas Victoria apuntan al mismo vmsingle:8428 (verificado en el backendRef).
- S2: iconos best-effort (nombre del servicio); si el set de Homepage no lo trae, cae en fallback — cosmético, no bloquea.

## Tasks

- [x] T1 (S1,S2): services.yaml completo — este commit
- [ ] T2: gates, PR + merge, verify por efecto (cards verdes en browser)

## Log

- L1: "perfecto, mucho mejor. Pero aun faltan bastantes UI no? hace 'k get httproute -A', creo que todas esas UI o al menos el 95%+ tiene que estar ahi"
- L2: "dale"
