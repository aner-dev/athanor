# El cache de mise en CI sigue sin cablearse: lo que falta es la descarga, no el cache

## Context

Slice T3/S3b de `odd/tasks/host-pressure-relief.md`: el spec pedía vendorar
`actions/cache` y cablearlo a `/tmp/mise-cache` con key sobre `mise.lock` **o una
alternativa evaluada con razón**. Evaluado el 2026-11-19 sobre
`perf/host-pressure-relief`, medido, no supuesto:

- `.forgejo/workflows/pr-gate.yaml`: **16 jobs**, **9** steps `Setup mise
  toolchain` + 2 installs inline (`aqua:d2lang/d2` en `diagrams-drift`,
  `aqua:aquasecurity/trivy@0.76.1` en `trivy-config-signal`) = **11**
  invocaciones `mise install --locked`. Cero steps `actions/cache`. Los **32**
  `uses:` resuelven a `.forgejo/actions/checkout` (nada sin vendorar).
- Engine `debian-slim` = `forgejo.athanor.local/athanor/ci/debian-runner@sha256:db03dace…`,
  y el digest del `README` coincide con el del `HelmRelease`: la capa bakeada
  (`MISE_DATA_DIR=/opt/mise`) ya trae el gate toolchain completo, así que el
  `mise install --locked` del job es casi no-op cuando los pins coinciden.
- `XDG_CACHE_HOME=/tmp/mise-cache` (`apps/forgejo-runner/Containerfile:37`), es
  decir efímero y **por contenedor de job**.
- El runner tiene servidor de cache (`apps/forgejo-runner/base/helm-release.yaml:244-247`:
  `cache.enabled: true`, `dir: "/tmp/actcache"`, `host: ""`), pero vive **dentro
  del pod del runner**; los jobs corren en el podman del **host**, fuera del pod
  (`DOCKER_HOST=unix:///run/user/1000/podman/podman.sock`).

## Surprise

1. **El techo del cache es ~0,5 s por job, no el setup entero.** La medición
   heredada (`2026-11-01-ci-setup-resolving-not-downloading.md`, run 502)
   atribuye 2,4-4,5 s/job al Setup: 2-4 s son *resolving* de backend
   (`yayamlls resolving 3.0s`) y lo único que se instala de verdad es el venv de
   `yamllint` (~0,5 s). `actions/cache` no cachea resolución de versiones. El
   veredicto `no-build` del 2026-11-01 sigue en pie y esta es su tercera
   recurrencia (2026-11-09, 2026-11-14, hoy).
2. **El transporte no está probado, y no se puede probar desde acá.** El cache
   del runner guarda en `/tmp/actcache` dentro del pod (el propio `README`
   admite "container-ephemeral. No S3/RustFS backup") mientras los jobs ejecutan
   en contenedores del podman del host; con `cache.host: ""` la URL que el
   runner inyecta no está demostrada alcanzable desde esa netns. Y
   `actions/cache` degrada un fallo de transporte a **warning en el post step**:
   cablear sin probar produce un step verde que no cachea nada — exactamente la
   ganancia falsa que la regla del lane prohíbe.
3. **Todo lo que lo haría real cae fuera del workflow.** `cache.host`/`port`, un
   volumen para `/tmp/actcache` o un directorio compartido para
   `/tmp/mise-cache` viven en `apps/forgejo-runner/base/helm-release.yaml`, no en
   `.forgejo/`. Y la variante de volumen persistente (b) es además **insegura**:
   un único directorio RW compartido por contenedores concurrentes de PRs
   distintos es superficie de corrupción y de envenenamiento cruzado (mise
   escribe en su cache sin disciplina de lock documentada entre procesos), así
   que se rechaza por diseño, no por esfuerzo.
4. **El precio del vendor no es cero.** `actions/checkout` vendorado son 1,4 MB
   de `dist/` con un solo entrypoint; `actions/cache` v4 necesita entrypoints de
   restore y save y una copia upstream traída por la receta documentada
   (`docs/guides/ci-runner-images.md` §"Updating the vendored action": clonar el
   mirror de GitHub). Un bundle binario nuevo en el repo + auditoría de supply
   chain, para ~3 s de reloj por corrida.

## Next time

- **Reabrir solo con regresión medida**: comparar las líneas `^real` de los
  steps `Setup mise toolchain` entre corridas (`time -p` ya está puesto como
  tripwire). Si el setup sigue en ~2-5 s, el cache no es la palanca; si sube a
  15 s+, primero revisar el drift de digest imagen vs `mise.lock` (con drift, el
  install deja de ser no-op y descarga de verdad).
- **Orden correcto si se decide cablear** (no invertirlo): (1) hacer alcanzable
  el servidor de cache — `cache.host`/`port` o `/tmp/actcache` con volumen en el
  `HelmRelease` del runner — y probar el alcance desde un contenedor del podman
  del host con **una corrida real** (humano-gateada); (2) vendorar
  `actions/cache` con la receta documentada y registrar el ref upstream en el
  comentario del `uses:`; (3) recién entonces cablear restore/save alrededor del
  `mise install` con key `mise-lock-${{ hashFiles('mise.lock', '.mise/locks/**') }}`
  + `restore-keys: mise-lock-`; (4) mantener el Setup copiado por job
  (`ci-workflow-standard.md`), nunca un reusable workflow.
- **La palanca con payoff medido sigue siendo paralelismo/renders**, no cache:
  `capacity: 2` + render-once (PR #676) bajaron load 21,31 → 15,58 sin cache.
- Un cache que no se puede verificar en la misma corrida que lo introduce no es
  un slice honesto: es deuda con apariencia de verde.
