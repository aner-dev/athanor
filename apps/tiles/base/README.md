# Tiles — PMTiles estático país (fase 1)

Internal: `tiles.athanor.local` → internal-gateway websecure → ClusterIP 8080.
Servidor: `nginx-unprivileged:1.31.7-alpine` pineado repo (mismo digest que authelia).
nginx sirve Range de forma nativa → `.pmtiles` funciona sin proceso extra.

Datos: PVC 5Gi `longhorn-distributed` (re-generable, sin backup), keep.
Build: `protomaps/go-pmtiles v1.31.2` (`sha256:06574f01…`) solo para el job de build,
no como runtime. Follow-up: job CronJob que baja extract país con planetiler y lo deja en /data.

Sin `/metrics` → NO scrape. Sin egress.
