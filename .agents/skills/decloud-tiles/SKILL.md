---
name: decloud-tiles
description: >
  Trigger: pmtiles, tileserver, planetiler, tile build, country extract,
  static tiles. Owns the tiles WHAT: qué extract país se sirve, cadencia rebuild.
license: Apache-2.0
---

# Decloud Tiles

WHAT: artefacto estático país (planetiler run → PMTiles), servido por
nginx-unprivileged repo-pineado (Range nativo), PVC `longhorn-distributed`
re-generable sin backup. Raw static/CronJob = excepción chart-vehicle
(`workload-decision-review:81`).

HOW molds: build `protomaps/go-pmtiles v1.31.2`
(`sha256:06574f01…`), runtime `nginxinc/nginx-unprivileged:1.31.7-alpine`
(`sha256:b5047b9b…`, mismo digest que authelia), size/backup lane `:104-110`.

Live: `apps/tiles/` en este lane. `tiles.athanor.local`.
Follow-up: CronJob que baja extract + planetiler → /data.
