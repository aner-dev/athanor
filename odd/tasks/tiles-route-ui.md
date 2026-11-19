# feat/tiles-route-ui — botón de ruta en el viewer

Status: Active
Lane: ~/workspaces/homelab.feat-tiles-route-ui — branch feat/tiles-route-ui off forgejo/main

## Specs

S1 — El operador pidió "proseguí con fase 2a y fase 2b": la fase 2b (Valhalla) ya está desplegada y verificada, pero sin UI queda como una API suelta. Este slice la vuelve usable desde el mapa.
S2 — Interacción: un botón `Ruta` arma el modo; primer click = origen (pin verde), segundo click = destino (pin rojo), tercer click reinicia. Desarmar el botón limpia pines, línea y texto.
S3 — Se dibuja la geometría devuelta por Valhalla (`legs[].shape`, polyline6) decodificada en el cliente, porque el vendor del viewer no incluye una librería de polyline.
S4 — El resumen usa `trip.summary.length` (km) y `trip.summary.time` (s) formateados en h/min.
S5 — CORS ya estaba resuelto en la fase 2b: `Allow-Methods` incluye POST y `Allow-Headers` incluye `content-type`, origen `https://tiles.athanor.local`.

## Tasks

- T1 [x] Botón + estado armado/desarmado con limpieza de capa y pines
- T2 [x] POST a `/route` con `costing: auto`, `units: kilometers`, `language: es-ES`
- T3 [x] Decodificador polyline6 propio
- T4 [x] Verificado contra respuesta real de Valhalla: 2084 puntos, primer punto = origen, último = destino
- T5 [x] Gates: `node --check` OK, kustomize build OK, L2+L3 PASS
- T6 [ ] Push + PR + merge

## Log

L1 — 2026-11-19: el decodificador no se validó por inspección sino decodificando un `route` real (Córdoba → Jesús María, 316.7 km) y comparando extremos.
