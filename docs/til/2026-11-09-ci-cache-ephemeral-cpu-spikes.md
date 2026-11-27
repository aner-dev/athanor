# CI hacía ruido de nuevo: el caché nunca existió y el schedule lo delató

## Contexto

Workstation silenciosa por días corriendo muchos CI jobs, de golpe spikes de CPU al 99% con cada run.
Inspección en vivo: run #337 `Success` 2026-11-09T11:16:24-03:00, 0 contenedores
`FORGEJO-ACTIONS-TASK` al medir (los spikes eran durante el run, nada colgado).
`pr-gate.yaml` tiene 13 jobs, runner `capacity: 3`, jobs como contenedores podman
en el host (fuera del cgroup del runner).

## Sorpresa

El caché que sospechaba desperdiciar **nunca existió**: cero `actions/cache` en
todos los workflows (diferido a propósito en `odd/tasks/ci-perf-cache.md` D2),
`cache: dir: /tmp/actcache` sin ningún step que lo use, y `XDG_CACHE_HOME=/tmp/mise-cache`
efímero por contenedor (`apps/forgejo-runner/Containerfile:29-31`).
Cada job paga `mise install --locked` desde cero. El matiz: lo de `pr-gate` está
bakeado en la imagen y hoy matchea `mise.lock` (casi no-op), pero `src-build-verify`
re-descarga `podman-static/zola/oras/cosign/trivy` siempre. Dos jobs
(`diagrams-drift`, `toolchain-falsification`) instalan ANTES del path gate:
aunque se skipeen, pagan el install. Y "días callado → ruidoso" no era un bug:
era el nightly `17 3 * * *` (fuerza `changed=true` en schedule) más el batch
horario de Renovate (hasta 5 PRs × 13 jobs × `synchronize`), con `capacity: 2 → 3`
(`a1eb46aa`) subiendo la carga concurrente ~50%.

## La próxima vez

Ante "CPU hace ruido en CI": primero `ci-watch --latest` + `podman ps | grep -c
FORGEJO-ACTIONS-TASK` para atar el spike al run (no asumir fuga). Después comparar
el digest vivo de `debian-slim` contra el `Containerfile` actual: si la imagen
está vieja vs `mise.lock`, el Setup deja de ser no-op y todo se descarga de
verdad (`ci-runner-images.md:267-271`). Follow-up registrado en
`odd/tasks/ci-cache-waste.md` (T3): Setup después del path gate + evaluar
`actions/cache` vendoreado vs volumen para `/tmp/mise-cache`.
