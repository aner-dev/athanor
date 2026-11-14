# El cache no era el problema: era `capacity: 3` con triple render

## Context

El 2026-11-14 la PC se puso imposible: `loadavg 24.3/19/16` en 12 hilos, `swap 4.1G/4G` llena, `btm` con todos los threads prendidos y `vmstat` con `cs 200k` + `sy 24%`. Medido en el momento:

- 3 jobs Forgejo corriendo en paralelo (`capacity: 3`): `Scrape-contract-GATE`, `Toolchain-falsification-SIGNAL`, `L2-render-GATE` (después rotaron a `Lint-signal` + `Schema-coverage`). Cada contenedor con ~530 PIDs; `podman stats` reportaba `11480%/37190% CPU` y `BLOCK IO 14.7GB/112GB` en 1 minuto de vida — suma de cientos de `tar/grep/kustomize/python` cortos, no un proceso.
- Adentro: `kustomize build infrastructure/.../cilium` a 300% (Go multithread), `python scrape_bindings.py`, `grep -rlI ^kind: VM(...)` sobre `infrastructure+apps`, `tar -cf/-xf` a `/tmp`, `fuse-overlayfs` a 17-43% por job (podman rootless + tar masivo = CPU en `sys`).
- Base siempre prendida: `k3s-server` + otro `k3s`, `cilium-agent` a 127% con 29s de vida, `containerd`, `longhorn`, Xorg/picom, 6-7 procesos `pi`.
- `pr-gate.yaml` con 13 jobs, cero steps `actions/cache` (solo dos comentarios `ci-cache-waste`), 12 bloques `mise install --locked`, `/tmp` efímero por job, 222 `kustomization.yaml`.
- El usuario juraba que `fix/ci-cache` existía y que el cache estaba óptimo. No existía ningún worktree ni branch con ese nombre; lo que existía era `perf/ci-cache-waste`, mergeado en #338, con su TIL del 2026-11-09. La recurrencia pedía otro explore thorough y un fix grande en un solo PR con TIL thorough.

## Surprise

Tres correcciones, todas verificadas en `fix/ci-cache` contra `forgejo/main`:

1. **El cache nunca existió, ni parcial.** `actions/cache` como step: cero hits. `ACTIONS_CACHE`: cero hits. `cache:` del runner (`/tmp/actcache`, enabled) sin ningún step que lo use; README lo admite ("container-ephemeral, no S3 backup"); sin volumen para `/tmp`, `/tmp/mise-cache` ni `/opt/mise`. `KUBECONFORM_CACHE` apunta a `/tmp/mise-cache/kubeconform` — efímero por job. Lo único persistente es la capa bakeada (`/opt/mise`) + layer cache de podman. El `tar` a `/tmp` que se ve en `ps` no está en los gates: solo en tests (`test-gate-tool-parity.sh:100`, `test-gates-image-tools*.sh`, `test-scrape-*.sh`) que corren dentro de `scrape-contract`/`toolchain-falsification`.
2. **El culpable es `capacity: 3` con triple render, no la falta de cache.** `validate-kustomize.sh:88-92` hace 1 build por overlay, `validate-kubeconform.sh:99-126` otro build completo + bundle (y re-corre todo en falla), `check-schema-coverage.sh:73` un tercer build — 222 overlays x2-3 renders, en `render + schema + schema-coverage + rule-contract` concurrently a `capacity: 3`. `docs/conventions/hardware-limits.md` trae el ejemplo con `capacity=2` y dice explícito "revisar 48h antes de capacity=3"; el comentario del HelmRelease decía "2 -> 3 ... 3 jobs fit with headroom" pero la medición del 14/11 dice lo contrario. El TIL del 2026-11-01 ya lo advertía: "cache never fixes CPU-bound probes; `mise install` is 2.4-4.5s, mostly resolving" — y el Setup ya trae `time -p`, así que instrumentación sobra, falta paralelismo acorde.
3. **Drift de digest + base móvil.** `helm-release.yaml:219` pinea `debian-runner@db03dace…` pero el `README` documentaba `f4d13f9f…` para el mismo label: si lo vivo va stale, el `mise install` deja de ser no-op y descarga de verdad. Y mientras se armaba el fix, `forgejo/main` avanzó `027387c4 -> bafc6878` (PR #497, fix del comentario CNP soularr/lidarr): el `git diff --stat` mostraba 4 archivos pero solo 2 eran nuestros; el tercero era base drift, no edición local. `check-base-integrity.sh --all` existe exactamente para no confundir eso con "CI ruidoso".

## Next time

- Antes de culpar al cache, medir: `uptime + vmstat 1 3 + ps -eo ... --sort=-%cpu + podman ps + podman stats --no-stream`. Si `cs > 100k` y `BLOCK IO` en GB/min con cientos de PIDs por contenedor, es fork-storm (renders/scans repetidos x paralelismo), no descarga.
- Matemática de capacidad primero: `hardware-limits.md` (8 hilos / 28 GB para workloads, ejemplo `capacity=2`) manda sobre el comentario del chart. `capacity 3 -> 2` baja de 9 a 6 renders concurrentes; `4+` sigue esperando métricas 48h. El feedback sube ~50% a cambio de una PC usable — documentarlo en el PR, no esconderlo.
- Alinear digest vivo vs documentado en cada cambio del runner (`helm-release` vs `README` vs `Containerfile`+`mise.lock`); si difieren, el Setup deja de ser no-op.
- No prometer `actions/cache` sin vendoring + auditoría + volumen persistente: sin S3/RustFS y sin mount para `/tmp/mise-cache`, es follow-up, no parte del slice. Igual el coalesce de renders (un solo `kustomize build` reusado por `kubeconform + schema-coverage` vía artifacts): requiere diseño de artefactos entre jobs, fuera de un fix chico honesto.
- Base móvil: ante un archivo inesperado en el diff, `git status` + `git diff forgejo/main -- <path>` + `git log --oneline -2 forgejo/main` antes de asumir edición propia; rebasear rama privada (`sin upstream`) sobre el tip y re-correr `check-base-integrity.sh --all`.
