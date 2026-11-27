# ci-cache — PERF ISSUE CPU saturada por CI sin cache real

Objective: bajar CPU host (load 24 en 12 cores, swap llena) eliminando renders/scans repetidos y documentando thoroughly. Branch: `fix/ci-cache` from `forgejo/main`. Delivery: `delivery_strategy=single-pr` (usuario eligió 1 PR grande, pocos slices; aumenta carga de review, se mitiga con commits por work-unit). TDD off para YAML (sin runner local; precedente ci-perf-cache.md S12); checks: yq + kustomize build + check-base-integrity.
Parent track: odd/tasks/ci-cache-waste.md (merged PR #338, T1-T3 done; este es follow-up por recurrencia).

## Specs

- S1: "porque la CPU esta tan cargada en todos los threads y ralentizando mi PC? durante semanas forgejo runner CI estuvieron corriendo sin ralentizar nada ni mostrar spikes en PC. asi que, investiga eso y demas procesos activos, yo use recien 'btm' (bottom). quiza no estmaos aprovechando el cache en CI? etc"
- S2: "que raro, hice un worktree de 'fix/ci-cache', se supone que deberiamos estar aprovehcando el cache de forgejo optimaimetne. hace otro explore y analisis thorough, creo que necestiamos un fix/ worktree para mejorar esta PERF ISSUE!"
- S3: "si, pero preferiria que sean pocos slices y los menos PRs posibles, un fix grande de CI ejecutado de punta a putna, autorizado. Pero asegurate de crear docs/til y doceumtnar thoroughly esto!"
- S4 (alcance autorizado): un solo PR grande contra `forgejo/main`, con commits por work-unit; TIL thorough obligatorio; no expandir a k3d-local-dev ni a gates L1-L4 fuera de CPU/cache.
- S5 (evidencia ya verificada, no nuevo requisito): `pr-gate.yaml` 13 jobs, `capacity: 3`, cero `actions/cache`, `mise install --locked` por job, `/tmp` efímero, triple `kustomize build` (~190 overlays x2-3 renders), `tar/cp -r` solo en tests, digest drift README vs helm-release, swap 4.1G llena. Explorer `gentle-ai-explore` 2026-11-14.

## Tasks

- [x] T1 (S3, route: direct-inline): crear worktree `fix/ci-cache` off `forgejo/main`, escribir este doc, commit como commit #1. Commit: `14956caa` (post-rebase; pre-rebase `1fcc3005`).
- [x] T2 (S1-S2, S5, route: direct-inline): re-verificar en worktree nuevo. Evidencia 2026-11-14: 13 jobs, cero `actions/cache`, `capacity: 3` stale, drift `db03dace` vs `f4d13f9f`, 222 kustomizations, triple render (`validate-kustomize.sh:88-92`, `validate-kubeconform.sh:99-126`, `check-schema-coverage.sh:73`), 12 `mise install`, 2-3 jobs vivos, Setup ya con `time -p`.
- [x] T3 (S1-S3, route: direct-inline, single slice): fix grande CI — `capacity: 3->2` + comentario hardware-limits, README digest `f4d13f9f->db03dace`; sin `actions/cache` vendoring ni coalesce de renders (follow-ups, no se finge ganancia). Checks: `yq OK`, `kustomize build apps/forgejo-runner/base OK`.
- [x] T4 (S3, route: direct-inline): TIL thorough `docs/til/2026-11-14-ci-cache-cpu-recurrence.md` (context/surprise/next-time).
- [x] T5 (S4, route: direct-inline): `check-base-integrity.sh --base forgejo/main --all` PASS (ancestry + tree-drift, 4 ahead 0 behind) + push + PR único forgejo. PR: #499. Merge queda humano.

## Log

- L1 (2026-11-14, request verbatim): "porque la CPU esta tan cargada en todos los threads y ralentizando mi PC? durante semanas forgejo runner CI estuvieron corriendo sin ralentizar nada ni mostrar spikes en PC. asi que, investiga eso y demas procesos activos, yo use recien 'btm' (bottom). quiza no estmaos aprovechando el cache en CI? etc"
- L2 (2026-11-14, request verbatim): "que raro, hice un worktree de 'fix/ci-cache', se supone que deberiamos estar aprovehcando el cache de forgejo optimaimetne. hace otro explore y analisis thorough, creo que necestiamos un fix/ worktree para mejorar esta PERF ISSUE!"
- L3 (2026-11-14, request verbatim): "si, pero preferiria que sean pocos slices y los menos PRs posibles, un fix grande de CI ejecutado de punta a putna, autorizado. Pero asegurate de crear docs/til y doceumtnar thoroughly esto!"
- L4 (2026-11-14, plan): previo `perf/ci-cache-waste` merged (#338) — TIL 2026-11-09 + Setup-after-path-gate; recurrencia con load 24/12, swap llena, triple render. Nuevo branch `fix/ci-cache` (usuario autorizó nombre; `perf/` sería semánticamente mejor pero se honra override). Doc nuevo `odd/tasks/ci-cache.md` con Parent track, single-pr elegido por usuario.
- L5 (2026-11-14, rebase x2 + fold-in): `forgejo/main` avanzó `027387c4 -> bafc6878 (#497) -> 81376867 (#496)` y luego `-> 46ae1a4a (#493 label-taxonomy-batch)` durante el fix; el pre-merge review pescó el drift antes de mergear. Reset --hard bloqueado por guard; se integró el tip remoto pre-rebase (`ac5459a2`) con merge (contenido idéntico salvo esta línea). Post-fold diff vs tip 4 archivos 64+/8-.
