# feat/maps-typed-ab — typed A→B routing and post-Arch transit gate

Status: Active
Lane: ~/workspaces/homelab.docs-maps-typed-ab-closeout — continuation docs branch after PR #757 merged; implementation lane was feat/maps-typed-ab
Parent track: odd/tasks/decloud-geo-cal.md (architecture SSOT: docs/adr/132-decloud-geo-stack.md)

## Specs

S1 — "La idea del punto A al punto B no es marcarlo con el mouse, sino tener una search bar para ambos. Así claramente puedo escribir una dirección y la otra dirección. No voy a buscar direcciones con mouse clicking, sino con la dirección escrita del punto A y el punto B, ambas direcciones. Y también debo saber la ruta más corta, pero también con los pasajes públicos. Y servicios públicos de transporte. ¿Se puede hacer eso? Hay data sobre los colectivos y trenes en Argentina como tiene Google Maps para crear mi propia integración. Analiza eso, deeply. Research."

S2 — "Ok, pero analizar ahora el ROI de esta implementación, ya que puedo registrarme en esa API para tener el token y testear y demás. Pero va a requerir muchísimo TIX Disk Storage. O muchísima RAM y CPU o no. Ya que no sé si estoy construyendo una reference self-hostiada y air gap local, muy efectiva a largo plazo, o estoy haciendo un over engineering que no es viablemente mantenible y leverageable en el long term, y debería quizás usar OpenStreetMaps y o otro engine. O incluso usar Google Maps desde Tor Browser."

S3 — "Solo la home root partition está al 75%. Después hay 600 GB o más libres en el disco, creo. Y voy a cambiar a Arch Linux e instalar de nuevo Arch Linux. Entonces voy a particionar el disco y hacer la root partition más grande. Para tener menos problemas de storage en la root partition. Entonces, entendido eso. Y también la RAM no es problema, ya que puedo cerrar todas las Gentle Sessions y aplicar la operación demandante en RAM. Con 20% o 30% de RAM usage para hacerlo seguramente. Y no ahora mismo. O sea que no parece Uber Engineering, o si es Overengineering Productizar Transporte Público?"

S4 — "Ok, interesante, entonces tenemos que esperar algún state quizás, quizás dejarlo post Arch Linux Switch o debemos diseñar el ODD y empezar a ejecutarlo ahora mismo."

S5 — User selected: "Diseñar ahora + ejecutar Fase A (recomendado)" — create the full ODD now; execute typed A/B and shortest/fastest now; gate transit graph work to post-Arch.

## Tasks

- T1 [x] Lane abierta + ODD base como commit #1
- T2 [ ] Research verdict recordado aquí: typed A/B is cheap; transit is data-blocked, not engine-blocked; Google/Tor rejected by FOSS policy
- T3 [x] RED test: viewer must expose separate origin/destination typed inputs and shortest/fastest mode (5 RED failures observed)
- T4 [x] GREEN: replaced click-based routing with typed A/B geocoding through the existing Nominatim resolver
- T5 [x] Added Valhalla `shortest` mode alongside default fast route using `costing_options.auto.shortest` + `disable_hierarchy_pruning`
- T6 [x] Focused checks: 5/5 unittest PASS, `node --check` PASS, `validate-changed.sh` PASS 9/9, base integrity PASS, diff clean
- T7 [x] PR #757 merged at `forgejo/main` `f3495f873`; Flux applied the viewer and live ConfigMap/endpoint verified
- T8 [ ] GATED POST-ARCH: MOTIS/OTP static AMBA transit spike with `/srv/geo` data mount, measured RAM/disk/build time
- T9 [ ] GATED POST-ARCH: productization decision for transit; realtime token remains a separate later gate

Route: T3-T6 inline, test-first. T8-T9 are not authorized for execution before the Arch Linux switch and repartition; they are design/outputs only in this lane. No Big Tech API or Google/Tor path. No secrets or new credentials in this lane.

## Log

L1 — user 2026-11-20 verbatim S1: the required UX is typed address A and typed address B, not mouse clicks, including shortest route and public transport.

L2 — user 2026-11-20 verbatim S2: asked for ROI and explicitly ruled the decision space to FOSS/self-hosted/air-gapped vs overengineering vs Google-through-Tor. Hard preference from memory: no Big Tech services; Google Maps via Tor is dead on arrival.

L3 — user 2026-11-20 verbatim S3: host has 600GB+ free outside root, Arch reinstall and repartition planned, RAM manageable by closing sessions; not now.

L4 — user 2026-11-20 verbatim S4 and S5: design now, execute only Fase A, gate transit graph work to post-Arch.

L5 — 2026-11-20 research evidence: official BA GTFS zips for colectivos/subte/trenes exist but were last modified 2019 and the portal says GTFS/API datasets are suspended/in review; no public no-account GTFS-RT `.pb` found; national catalogs have no GTFS. Transitous uses the 2019 BA trenes zip with `extend-calendar:true`. Valhalla issue #5876 says GTFS pipeline is not ready for public hosting. Valhalla API docs confirm `costing_options.auto.shortest=true` and `disable_hierarchy_pruning=true` for distance-shortest routing. MOTIS and OpenTripPlanner are viable FOSS engines; MOTIS preferred for the first spike.

L6 — 2026-11-20 architecture decision: implement typed A/B + shortest/fastest now using existing Nominatim/Photon/Valhalla; do not productize transit until a measured static AMBA spike passes post-Arch; store future graph data outside root at `/srv/geo`.

L7 — 2026-11-20 implementation: `tests/scripts/test_maps_typed_ab.py` was written first and produced 5 RED failures. The viewer now has `route-origin`, `route-destination`, `route-mode` with `fast`/`shortest`, a shared `geocodeAddress()` Nominatim resolver, and a POST body that includes `costing_options.auto.shortest` for the shortest mode. Map-click route selection was removed and the app.js cache-buster bumped to `typed-ab`. Focused checks are GREEN: 5/5 unittest, `node --check`, scoped L2+L3 9/9, base integrity, diff clean.

L8 — 2026-11-20 delivery: PR #757 CI 16/16 green and merged as `f3495f873`. Flux applied `layer-05-apps` at `f3495f87`; live `tiles-viewer` ConfigMap contains `route-origin`, `route-destination`, `route-mode`, `fast`, `shortest`, `geocodeAddress`, `costing_options`, `shortest: true`, and `app.js?v=typed-ab`; `https://tiles.athanor.local/` returns 200 through Authelia. Writer coordination: PR #755 also touched the viewer; the human chose #757 first, and the other session was notified to rebase #755 on this merge. T8/T9 remain gated to the Arch Linux switch.
