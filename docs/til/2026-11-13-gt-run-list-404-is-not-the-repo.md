---
tags: [forgejo, gt, ci, 404, misleading-error]
---

# `gt run list` dice "repository not found" y el repo existe: mira el endpoint, no el token

## Contexto

2026-11-13, Forgejo 15, `gt` 0.2.0. Dos sesiones reportaron que `gt run list -R
forgejo_admin/athanor` falla con `Error: repository forgejo_admin/athanor not
found`. La hipótesis natural era el token: se había rotado ese mismo día y
faltaba un scope. La segunda hipótesis era que Actions estuviera deshabilitado a
nivel repo. Ninguna de las dos era.

## La sorpresa

`--debug` muestra tres requests y dónde muere:

```
GET /api/v1/user                                     -> 200 OK
GET /repos/{o}/{r}/actions/runs?limit=2&page=1        -> 200 OK   (los runs vienen)
GET /repos/{o}/{r}/actions/workflows                  -> 404 Not Found
Error: repository forgejo_admin/athanor not found
```

`/actions/workflows` no está implementado en esta versión: devuelve un
`404 page not found` pelado (no un JSON de error de API). `gt` traduce **cualquier**
404 a "repository not found", así que el mensaje señala al repo cuando el que no
existe es la ruta.

Descartado con medición, no con razonamiento:

- **Scope:** `/actions/runs` y `/actions/runs/958/jobs` responden **200** con la
  credencial estándar. No falta scope de actions.
- **Actions apagado:** `repo view` devuelve `actions_enabled: true`.

El skill `forgejo-ci-self-healing` ya conocía el síntoma, pero afirmaba que
`.../runs/{id}/jobs` también 404ea — falso: ese endpoint responde 200 y trae
`name` + `status` por job (array plano, sin wrapper `.jobs`). Esa creencia hacía
que un agente concluyera "no puedo leer jobs" cuando sí puede.

## Qué hacer la próxima vez

1. Ante un error de resolución (`repository X not found`) con otro comando del
   mismo binario funcionando, correr **`--debug`** antes de tocar credenciales.
   Comparar las URLs: la que 404ea es el diagnóstico.
2. Un `404 page not found` sin cuerpo JSON es ruta inexistente, no permiso. Un
   permiso se ve como `403` o `401` con mensaje de la API.
3. Caminos que sí funcionan hoy, sin `fj-ex`:
   `mise run ci:watch -- --latest`, `gt api "repos/<o>/<r>/actions/runs?limit=100"`
   y `gt api "repos/<o>/<r>/actions/runs/<id>/jobs"`.
4. Fix de fondo: subir `gt` a 1.0.0 (estable; 0.2.0 lo precede) en su propio
   lane, porque está pinneado en `mise.toml` y todos los consumidores se mueven
   con él.

## Operator's words

[ ]
