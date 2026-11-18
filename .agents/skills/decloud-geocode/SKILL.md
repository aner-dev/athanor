---
name: decloud-geocode
description: >
  Trigger: photon, nominatim, geocode self-host, import job, country search.
  Owns the geocoder WHAT: photon vs nominatim por clase de query, import shape, RAM budget.
license: Apache-2.0
---

# Decloud Geocode

WHAT: Photon país (ES/OpenSearch RAM) vs Nominatim full
(Postgres+osm2pgsql, el más pesado). Fase 2 casa fija solamente.
Procedimiento capacity `capacity-analyst:24-40` contra
`docs/conventions/hardware-limits.md:26-31` (≤8000m/28Gi).
Self-host elimina el leak de *qué ciudades comparás*.

HOW molds: import-job references por escribir (`references/photon-vs-nominatim.md`
+ `references/import-job.md` en lane grande), impacto `production-impact-sizing`.
Fase 1 nómada: NO desplegar, tiles+files planos alcanzan.
