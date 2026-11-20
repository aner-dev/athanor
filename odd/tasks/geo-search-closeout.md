# fix/geo-search-closeout — recover tiles search and close the geo feature

Status: Active. Date: 2026-11-20 (last Status change).
Branch `fix/geo-search-closeout` off `forgejo/main` (`416004c32`), worktree `~/workspaces/homelab.fix-geo-search-closeout`.
Lane: disposable-full (HTTPRoute response-header change plus viewer ConfigMap; Cilium + Flux bootstrap validation per k3d-local-dev).
Parent track: odd/tasks/decloud-geo-cal.md (architecture SSOT: docs/adr/132-decloud-geo-stack.md).

## Specs

- **S1** — "prefiero que vos seas esa session y que empieces a ejecutar todo lo que resta de esa de ese work tree y feature ya que claramente no está completo ni funcionando me sale el mapa de argentina en la UI pero al poner ciudad edita en la search bar me sale esto:"
- **S2** — "Tiles — archivo local
  zoom 0–14 · 1,951,240 tiles · vector (MVT)
  archivo /argentina.pmtiles
  Ir

  Ruta
  búsqueda no disponible: NetworkError when attempting to fetch resource."
- **S3** — "Puedo hacer zoom y ver bastantes localidades. Aunque realmente tendría que comparar con otro Google Maps quizás en un web browser para ver si es tan granular y optimizado como se puede. Pero eso sí parece bastante bueno. Pero insisto, la search bar no está disponible. Y también me gustaría analizar si hay otras features que ya están pensadas e implementadas o no. Es decir, puedo ver la ruta más cercana y todas las rutes para llegar de un punto A a un punto B al igual que ofrece Google Maps. O es solo una feature posible para Google. Y qué tal OpenStreetMaps. Ese proyecto Foss Público que es una alternativa de Open Software para Google Maps. Tiene esas funcionalidades. ¿O no?"

## Tasks

- T1 [x] Lane abierta + este ODD como commit #1 — S1-S3 — Route: inline — commit: 2685add37
- T2 [x] Matar el `NetworkError` de búsqueda: dejar un solo `Access-Control-Allow-Origin` en la HTTPRoute de geocode + test estructural determinista — S1-S2 — Route: inline — commit: c2310d22b
- T3 [x] Reconciliar el slice de `fix/tiles-service-probe` (no-cache para `app.js`/`index.html` + botón “Probar servicios”) sin perder Photon autosuggest — S1,S3 — Route: inline — commit: e93104e9a
- T4 [x] Cablear `alternates=2` de Valhalla y render de rutas alternativas + maniobras en el viewer; subir cache-buster — S3 — Route: inline — commit: 1da0d5a5d
- T5 [x] Cerrar docs/ADR: comparación OSM vs Google, estados de features, deuda de lanes residuales — S3 — Route: inline — commit: d5836d318
- T6 [x] Gates L1-L4 + base-integrity/ADR, commits por work unit, push y PR a `forgejo`; merge queda sujeto a review fresca + token humano — S1-S3 — Route: inline — commit: PR #755 (bookkeeping en este slice)

## Log

- L1 — user 2026-11-20 verbatim:

> prefiero que vos seas esa session y que empieces a ejecutar todo lo que resta de esa de ese work tree y feature ya que claramente no está completo ni funcionando me sale el mapa de argentina en la UI pero al poner ciudad edita en la search bar me sale esto:
>
> Tiles — archivo local
> zoom 0–14 · 1,951,240 tiles · vector (MVT)
> archivo /argentina.pmtiles
> Ir
>
> Ruta
> búsqueda no disponible: NetworkError when attempting to fetch resource.
>
> Puedo hacer zoom y ver bastantes localidades. Aunque realmente tendría que comparar con otro Google Maps quizás en un web browser para ver si es tan granular y optimizado como se puede. Pero eso sí parece bastante bueno. Pero insisto, la search bar no está disponible. Y también me gustaría analizar si hay otras features que ya están pensadas e implementadas o no. Es decir, puedo ver la ruta más cercana y todas las rutes para llegar de un punto A a un punto B al igual que ofrece Google Maps. O es solo una feature posible para Google. Y qué tal OpenStreetMaps. Ese proyecto Foss Público que es una alternativa de Open Software para Google Maps. Tiene esas funcionalidades. ¿O no?

- L2 — 2026-11-20 scout evidence (read-only, no live probes). Search: `apps/tiles/base/networking/viewer-config.yaml:303,365-373,439,462` emite el mensaje de S2; `GEOCODE = "https://geocode.athanor.local"` y el submit llama `/search?q=...&format=jsonv2&limit=...&addressdetails=1&accept-language=es`. El sospechoso principal es `apps/geocode/base/networking/route-http.yaml:25-27`: el filtro `add` agrega `Access-Control-Allow-Origin: https://tiles.athanor.local` mientras Nominatim 5.3.3 ya emite `*` por `NOMINATIM_CORS_NOACCESSCONTROL=yes`; Firefox convierte el ACAO duplicado en `NetworkError`. `apps/suggest/base/networking/route-http.yaml:18-23` evita deliberadamente ese patrón. Backend, DNS, TLS, CNP y puertos descartados como causa primaria por evidencia de config.
- L3 — 2026-11-20 scout evidence. Routing: el botón A→B existe y llama `POST https://routing.athanor.local/route` con `locations`, `costing: "auto"`, `directions_options` y `content-type: text/plain;charset=UTF-8` (`apps/tiles/base/networking/viewer-config.yaml:470,523-542`). Hoy dibuja un solo `trip.legs[0].shape` en `route-line` (`:505-517,567-568`) y no pide alternativas ni renderiza maniobras. Valhalla sí expone `alternates` (0..3, forzado a 0 con >2 waypoints) y devuelve `alternates[].trip` según `https://valhalla.github.io/valhalla/api/route/api-reference/` y el OpenAPI `docs/docs/api/openapi.yaml`. No hacen falta cambios en `apps/routing/**`, solo en el viewer.
- L4 — 2026-11-20 scout evidence. Lanes residuales: `fix/tiles-service-probe` tiene código funcional único — `Cache-Control: no-cache` para `/app.js`, `/index.html`, `/` en `apps/tiles/base/networking/nginx-config.yaml:66,71,75` y botón “Probar servicios” en `viewer-config.yaml:95,106,313,315` — pero no tiene Photon autosuggest. `feat/photon-suggest` no aporta código funcional nuevo: su task doc y adapter son idénticos a los de la lane más nueva, que además tiene el subcomando `import` y el retry de `serve` (`apps/suggest/base/helm-release.yaml:93,120,128`). Decisión: portar el slice de service-probe dentro de esta lane; declarar `feat/photon-suggest` como stale follow-up.
- L5 — 2026-11-20 OSM comparison evidence. `openstreetmap.org` ofrece búsqueda (Nominatim) y A→B con turn-by-turn mediante motores externos — GraphHopper, OSRM, Valhalla — pero la wiki de routing dice “Routing limited to simple A-B search, no via points” y el blog oficial explica que el sitio no es un one-stop-shop: los datos abiertos empoderan a otros (`https://wiki.openstreetmap.org/wiki/Web_front_end/Routing`, `https://blog.openstreetmap.org/2015/02/16/routing-on-openstreetmap-org/`). GraphHopper y OSRM documentan alternativas múltiples; Valhalla documenta `alternates`, maniobras narradas e isochrones. Conclusión para S3: la paridad con Google Maps no es una propiedad de OSM-the-website; es una decisión de producto de nuestro viewer, y las alternativas A→B sí son implementables con el Valhalla ya desplegado.
- L6 — 2026-11-20 lane decision. Branch `fix/geo-search-closeout` creada con `wt switch --create --base forgejo/main --no-cd`; worktree `~/workspaces/homelab.fix-geo-search-closeout`. Se trabaja inline: el cambio de CORS y el viewer son dos work units pequeños del mismo behavior, no dos writers. Sin push/PR/merge sin gates; el merge requiere además review fresca y el token humano `mergeá`/`apruebo`.
- L7 — 2026-11-20 T1/T2 handoff. `odd/geo-search-closeout/handoff/t1-feature-doc.md` registra la apertura de la lane y el commit `2685add37` (rebaseado desde `8326f7819`). `odd/geo-search-closeout/handoff/t2-cors-single-origin.md` registra el RED (`ACAO is under 'add'`, exit 1) y el GREEN (`one ACAO per origin`, exit 0) del fix en `apps/geocode/base/networking/route-http.yaml` y el guard `tests/scripts/test-geo-cors-single-origin.sh`. Decisión: `set` en el gateway, no desactivar el CORS de Nominatim, para no depender de un env del chart y mantener un solo origin pin.
- L8 — 2026-11-20 T3 handoff. `odd/geo-search-closeout/handoff/t3-cache-and-probe.md` registra el RED (9 fallos: sin `no-cache`, sin botón `probe`) y el GREEN (`mutable assets revalidate, probe exists, Photon and Nominatim intact`, exit 0) de `tests/scripts/test-tiles-viewer-cache-and-probe.sh`. Decisión: portar solo el slice funcional de `fix/tiles-service-probe` al viewer actual; no reemplazar el viewer porque eso habría borrado el autosuggest de Photon.
- L9 — 2026-11-20 T4 handoff. `odd/geo-search-closeout/handoff/t4-route-alternatives.md` registra el RED (13 fallos: sin `alternates`, sin `más rápida`) y el GREEN de `tests/scripts/test-tiles-route-alternatives.sh`, más los dos guards anteriores en verde y `node --check` limpio sobre el `app.js` embebido. Decisión: el writer editó solo `viewer-config.yaml`; el parent verificó los tres tests y el diff antes de commitear. Isochronas, vía-points y tráfico quedan fuera de alcance: son decisiones de producto, no regresiones.
- L10 — 2026-11-20 T5 handoff. `odd/geo-search-closeout/handoff/t5-adr-closeout.md` registra el cierre de ADR-132: contenido agregado mientras seguía `Proposed`, luego status `Accepted` + `Last Reviewed`, INDEX en una sola fila y `check-adr.sh --base forgejo/main` PASS 7/7 (130 ADR, 128 filas). Decisión: no editar el worktree `feat/photon-suggest`; queda declarado como stale en L4 porque sus commits funcionales ya están en la base.
- L11 — 2026-11-20 integration gate. `scripts/check-base-integrity.sh --base forgejo/main --all` PASS (ancestry + tree drift) but reported HEAD 3 commits behind `9d9e73b7f`. Upstream evidence: `git rev-parse @{u}` → `fatal: no upstream configured for branch 'fix/geo-search-closeout'`; branch classified `private`, so `docs/conventions/update-strategy.md` rule 4 allows rebase. `git rebase forgejo/main` completed with no conflicts; the five work-unit SHAs above are the post-rebase identities.
- L12 — 2026-11-20 T6 testing plan. `odd/geo-search-closeout/handoff/t6-testing-plan.md` registra el plan `post-exec full` y el scoped `mise run testing:workload -- odd/geo-search-closeout/testing-plan.md` → FILLED (PASS 1/FAIL 0/INCOMPLETE 0). El workload verdict es `unverifiable`: W6/W7 necesitan el momento browser k3d y W8 el momento live post-merge. El run repo-wide sigue INCOMPLETE por el plan T0 preexistente de `odd/manga-comics-reader`, fuera de este lane; se reporta como gap, no se repara acá. Tampoco hubo skeleton T0 previo en este lane: el plan se reconstruyó desde L1-L11 y los handoffs T1-T5.
- L13 — 2026-11-20 T6 gates. `odd/geo-search-closeout/handoff/t6-gates-and-push.md` registra el rebase privado limpio, `validate-changed.sh` PASS (2 scopes, 14 recursos válidos), los tres guards + ADR + ODD en verde y el push a `forgejo`. `testing:contract` quedó INCOMPLETE (5/7 probes requieren cluster) y el único intento de `k3d:up` abortó por `/sys/fs/cgroup` no writable (sin delegación para esta sesión). W6/W7 no ejecutados, W8 post-merge; no se inventa PASS de envelope.
- L14 — 2026-11-20 T6 publish. `odd/geo-search-closeout/handoff/t6-publish.md` registra el PR #755 (`https://forgejo.athanor.local/forgejo_admin/athanor/pulls/755`), título `fix(tiles): restore geo search and route alternates [fix/geo-search-closeout]`, label `type:bug`. Checklist de fresh-review queda sin tildar; el merge requiere sesión nueva + token humano `mergeá`/`apruebo`.
