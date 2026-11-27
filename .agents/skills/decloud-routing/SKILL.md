---
name: decloud-routing
description: >
  Trigger: valhalla, osrm, routing self-host, isochrones, offline route.
  Owns the routing WHAT: valhalla país en 6c/32G, scope un país, fallback offline.
license: Apache-2.0
---

# Decloud Routing

WHAT: Valhalla país en casa fija, NO en VPS nómada (disco/RAM).
Mismo par capacity que geocode. Stateful Recreate, PVC+backup par
`apps/linkding/base/storage/`. Valhalla licencia `NOASSERTION`
(revisar términos AGPL antes de fase 2).

Fase 1: NO desplegar. Tiles + geocode plano alcanzan para scouting países.
