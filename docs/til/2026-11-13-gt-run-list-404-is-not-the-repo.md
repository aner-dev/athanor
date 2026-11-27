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
4. Fix de fondo: **hecho el 2026-11-13** — `gt` subió de 0.2.0 a 1.2.0
   (`mise.toml` + `mise.lock` refrescado) en su propio lane, porque está
   pinneado en `mise.toml` y todos los consumidores se mueven con él.

## Epílogo: el bump a 1.2.0 y qué cambió (medido)

Re-probado el 2026-11-13 sobre `17.0.1+gitea-1.22.0` con `gt` 1.2.0: el 404 de
`/actions/workflows` ya no aborta el listado. `gt run list -R
forgejo_admin/athanor -L 2` sale **0**, imprime la tabla en stdout y avisa en
**stderr**:

```
! workflow listing is unsupported: the server does not provide GET /repos/{owner}/{repo}/actions/workflows
```

`gt workflow list` falla con ese mismo mensaje explícito (exit 1) — ya no
reporta `repository ... not found`, así que el fingerprint mentiroso
desapareció de esa ruta. Lo que **no** se arregló: `gt run view <id>` y `gt run
logs <id>` siguen rotos, pero distinto — `Gitea returned an invalid JSON
response` — así que logs y reruns siguen en `fj-ex`, y el `gt api` de arriba
sigue siendo el camino para JSON de runs/jobs.

Cambio de contrato 1.x que sí importa a los consumidores: `GITEA_TOKEN` exige
`GITEA_CLI_HOST` (o `GITEA_INSTANCE_URL`) y falla rápido sin él
(`Error: GITEA_TOKEN requires GITEA_CLI_HOST or GITEA_INSTANCE_URL naming its
instance`, exit 2). `scripts/gt-harness.sh` exporta los dos, así que el
harness queda cubierto; una invocación cruda con el token solo, no.

## Operator's words

[ ]
