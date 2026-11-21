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

HOW molds: el molde de import-job y la comparación photon/nominatim todavía no
tienen archivo propio — viven como evidencia en `odd/tasks/decloud-geo-cal.md` y
se escriben cuando exista el workload (fase 2, casa fija). Impacto:
`production-impact-sizing`.
Fase 1 nómada: NO desplegar, tiles+files planos alcanzan.
