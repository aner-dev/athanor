# fix/route-ui-preflight — el botón de ruta nunca iba a funcionar

Status: Active
Lane: ~/workspaces/homelab.fix-route-ui-preflight — branch fix/route-ui-preflight off forgejo/main

## Specs

S1 — Medición en el gateway: `OPTIONS https://routing.athanor.local/route` con `Origin: https://tiles.athanor.local` devuelve **HTTP/2 405** (Valhalla no implementa OPTIONS). El gateway sí pega los headers CORS, pero el status no es 2xx.
S2 — Un preflight no-2xx aborta el request en el browser. `application/json` **no** es un content-type safelisted, así que TODO POST a Valhalla dispara preflight ⇒ el botón de ruta de #671 no podía funcionar.
S3 — Medición que habilita el arreglo: el mismo POST con `Content-Type: text/plain;charset=UTF-8` devuelve **200** en Valhalla y un payload `trip` completo. `text/plain` sí es safelisted ⇒ sin preflight.
S4 — Verificado end-to-end por el gateway: `POST https://routing.athanor.local/route` con `Origin` y `text/plain` → `HTTP/2 200` + `access-control-allow-origin: https://tiles.athanor.local`.
S5 — La búsqueda de direcciones no estaba afectada: usa GET con header `Accept`, que es safelisted.

## Tasks

- T1 [x] POST con `text/plain;charset=UTF-8` y la razón medida en el comentario
- T2 [x] Verificado contra el gateway real (200 + ACOO)
- T3 [ ] Gates + push + PR + merge + verificar el botón en el navegador

## Log

L1 — 2026-11-19: la UI se mergeó (#671) sin probar el preflight; se detectó sondeando el gateway después del deploy, no antes.
