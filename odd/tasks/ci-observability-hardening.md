# ci-observability-hardening — cerrar gaps medidos y quitar desperdicio de CI

Status: Active
Lane: `perf/ci-observability-hardening` off `forgejo/main@2cf756349`. Worktree: `~/workspaces/homelab.perf-ci-observability-hardening`.
Parent track: `odd/tasks/ci-job-metrics.md` (pilot, 5/5 series live), `odd/tasks/ci-perf-cache.md` (D2 no-build), `odd/tasks/ci-cache-waste.md` (T3 Setup-after-path-gate), `odd/tasks/ci-queue-cache.md` (GitHub split/switch rechazado). Validación: L1-L4 local (check-vmrules, helm template, validate-yaml, check-base-integrity); sin k3d (solo manifiestos/docs), sin live cluster pre-merge.

## Specs

- S1: "Encontraste bastantes gaps y lugares para mejorar, tanto para acelerar si hay como huecos. Así que podés con toda esta información crear un plan ODD y ejecutarlo de punta a punta incluso con subagentes para optimizar contexto y ejecutarlo más rápido?"
- S2: "El paso correcto y todo lo necesario para la observability. Igual creo que ya había integrado una observability de CI for J Actions. Inspeccioná."
- S3: "Pero me gustaría acelerar todo el CI Shop Processing lo más posible. Ya que eso puede traducirse en días y horas significantes de trabajo."
- S4: "Digo, en otra sesión de este mismo tema sobre GitHub Actions Usage y demás providers externos para correr mi CI, que parecía no viable ya que iba a requerir una migración muy grande, pero aún así quiero reanalizarlo y que me lo expliques nuevamente."

## Tasks

- [x] T0 (S1-S4, route: inline): lane + este doc como commit #1. Commit: pendiente.
- [ ] T1 (S2, route: worker — allowed surfaces `apps/forgejo-runner/base/observability/rule.yaml`, `apps/forgejo-runner/README.md`): detectar sampler colgado, no solo silencioso — el `absent()` actual no ve un loop con heartbeat viejo. Agregar alerta de heartbeat stale y documentarla. Verificar con `scripts/check-vmrules.sh`. Commit: pendiente.
- [ ] T2 (S2, route: inline — allowed surfaces `apps/forgejo-runner/base/helm-release.yaml`): los edits del ConfigMap del sampler no hacen roll del pod (`checksum/configMaps` content-independent, deuda L14). Hacer que un cambio de contenido fuerce el roll. Verificar con `helm template`. Commit: pendiente.
- [ ] T3 (S3/S4, route: worker — allowed surfaces `docs/research/**`, `docs/conventions/ci-workflow-standard.md`, `apps/forgejo-runner/README.md`): corregir drift `capacity: 2` vs README `3`, persistir el reanálisis de providers externos con los precios y el alcance de migración medidos, y dejar `[skip ci]` como propuesto-no-verificado. Commit: pendiente.
- [ ] T4 (S3, route: inline): auditoría de Setup-antes-de-path-gate en `pr-gate.yaml`; solo editar si queda algún job con `Setup` previo al `Detect` que no necesite toolchain. Commit: pendiente.
- [ ] T5 (S2/S3/S4, route: none — blocked): watcher de costo en cron con topic ntfy minted (destino externo + credential: requiere autorización humana explícita), timings de API queue/setup/step (auth humana gated, T2 de ci-job-metrics), `capacity: 2 → 3` (revertido en d22f5ac6f por load 24/12; requiere 48h de series), shadow lane de GitHub (rechazado como autoritativo + remote work sin autorizar). No se ejecuta en este slice.
- [ ] T6 (S1, route: inline): cortar commits por work unit (<400 líneas), correr gates, pushear a `forgejo` y abrir PR con template. No mergear en esta sesión: cierre requiere review fresca según worktree-lifecycle. Commit: pendiente.

## Log

- L1 (request verbatim): "Encontraste bastantes gaps y lugares para mejorar, tanto para acelerar si hay como huecos. Así que podés con toda esta información crear un plan ODD y ejecutarlo de punta a punta incluso con subagentes para optimizar contexto y ejecutarlo más rápido?"
- L2 (2026-11-19, auditoría read-only): observabilidad ya integrada — 5 series live (`forgejo_ci_*`, ci-job-metrics L14), dashboard `ci-jobs`, `ForgejoCiSamplerSilent` por `absent()`, `ci-watch.sh` con tabla por job como autoridad, `check-ci-job-cost.sh` con baseline. Gaps: watcher sin cron y state file `COST-SPIKE` del 16/11 con topic placeholder; drift de capacity (`helm-release.yaml:215` = 2, README = 3) tras `d22f5ac6f`; heartbeat viejo invisible; edits del ConfigMap no ruedan el pod; `[skip ci]` no verificado. Host medido: 27Gi total / 20Gi used / 6.7Gi available, swap 5.7Gi pero si/so=0, load 8 sobre 12 cores, 0 jobs podman → sin thrashing; no hay acción correctiva de RAM.
- L3 (2026-11-19, cached no-build): `docs/til/2026-11-01-ci-setup-resolving-not-downloading.md` mide `mise install` en 2.4-4.5 s/job, ~2-4 s de `yayamlls resolving`, solo ~0.5 s cacheable. La meta vieja de 40-60 s con `actions/cache` quedó refutada. Runner 13.2.x sí tiene servidor de cache interno (`cache.enabled`); el bloqueo real es que `actions/cache` no está vendoreado. No se persigue cache en este slice.
- L4 (2026-11-19, reanálisis externo): GitHub hosted Linux 2-core USD 0.006/min redondeado por job → ~16 jobs ≈ USD 0.10/PR; el costo no es el bloqueo. Lo son el checkout vendoreado `forgejo_admin/athanor/.forgejo/actions/checkout@main`, secretos SOPS/OpenBao/ESO, registry, gates Forgejo-specific y la política mirror-only de GitHub en AGENTS. Forgejo sigue autoritativo.
- L5 (2026-11-19, subagentes): dos `gentle-ai-explore` fallaron con error de quota antes del primer write; se aplicó fallback inline. Se reintenta con worker para T1/T3 bajo hipótesis de modelo distinto; si vuelve a fallar, se ejecuta inline y se reporta como indisponible, sin disfrazar la evidencia.
- L6 (2026-11-19, merge): fuera de alcance de esta sesión — cierre por fresh-session review; este documento queda final en el push.
