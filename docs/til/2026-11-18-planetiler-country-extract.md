# TIL 2026-11-18 — first real planetiler extract: five failures, one wrong hypothesis

Building a country vector-tile archive looked like "run the container with a pbf".
It took five runs, each failing for a different reason, and one of my diagnoses
was wrong until the evidence contradicted it.

## The five causes, in discovery order

1. **A country pbf is not enough input.** The OpenMapTiles profile also needs
   three *global* datasets (`lake_centerline`, `water_polygons`,
   `natural_earth`). Without `--download` the build dies on
   `data/sources/lake_centerline.shp.zip does not exist` — after the 436 MB
   download already succeeded, which makes it look like a network problem.
2. **5 Gi of PVC is not enough either.** pbf 436 MB + unpacked sources 1.3 Gi +
   planetiler's `tmp` (README: 5-10× the pbf) + a 743 MB output. `15Gi` on
   `longhorn-distributed` (`allowVolumeExpansion: true`) is the working size.
3. **The rebuild is not idempotent by itself.** planetiler refuses an existing
   output unless `--force` — and `--force` *also* disables its disk/RAM
   preflight, which is exactly the guard worth keeping on a volume this tight.
   The init container deletes the previous artifact instead.
4. **A size heuristic for "partial" is not enough.** An OOM run left a partial
   large enough to escape a `<1 MiB` check and block the next attempt. A Job
   that exists to produce the artifact should delete it unconditionally.
5. **`-Xmx1g` OOMs.** planetiler's README says heap ≈ 0.5× the `.osm.pbf`; that
   is a floor, not a fit. Argentina (436 MB pbf) died with
   `java.lang.OutOfMemoryError: Java space` in the `osm` stage; `-Xmx2g` with a
   6 Gi limit finishes in ~7 min. The limit must cover heap + off-heap
   (`sparse_array`/mmap) + page cache for the tmp store.

## The wrong hypothesis, and why it is written down

Run 2 died with `IOException: Input/output error` reading a source zip, while
the serving pod also had the RWO volume mounted. I concluded "never share an RWO
between a writer and a live reader" and was ready to redesign around separate
volumes. It never reproduced after the PVC went to 15 Gi with the serving pod
still active: it was **disk capacity**, not co-mounting. The divergent directory
view I saw in the serving pod (empty `ls` while the volume held 1.9 GB) was a
stale mount view that a pod restart cleared — real, but not the cause of the EIO.

Recorded because a confident architecture lesson from the wrong cause is worse
than no lesson: it would have justified a redesign that the evidence does not
support.

## Serving side (independent of the build)

nginx gives HTTP Range by default but **no CORS**. A PMTiles frontend on another
origin fails after the first range request. The archive needs
`Access-Control-Allow-*` on responses, an `OPTIONS → 204` preflight, and
`application/octet-stream` (no built-in `pmtiles` MIME). Verified by effect:
`200` with the right type, `206` with `Content-Range: bytes 0-1023/743520191`,
`204` on `OPTIONS`.

## Reuse

For the next country: copy `apps/tiles/base/extract/cronjob-argentina.yaml`,
change the Geofabrik path, the pbf/output names, and keep heap ≥ 2g and the PVC
sized from the table above before the first run.
