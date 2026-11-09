# ci-cache-waste — CI ephemerality wastes toolchain + spikes host CPU

Parent track: odd/tasks/ci-perf-cache.md (D2 deferred `actions/cache`; T1 dropped, T2 `capacity: 2 → 3` done).
Branch: `perf/ci-cache-waste` from `forgejo/main@0c03967f`. Worktree: `~/workspaces/homelab.perf-ci-cache-waste`.
TDD: off for YAML/docs (no local runner; precedent ci-perf-cache.md S12). Delivery: single PR, forecast <400 authored lines.

## Specs

- S1 (CPU symptom + inspect): "mi CPU hace ruido corriendo los CI jobs."
- S2 (inspect scope): "fetcheá e inspecciona."
- S3 (cache hypothesis + pattern): "quiza estamos desaprovechando el cache o algo asi, estuvo dias sin hacer 1 solo ruido mientras corria muchos jobs, ahora de la nada vuelve a hacerlos y veo 99% CPU spikes de tanto en tanto"
- S4 (docs request): "ok, podemos crear un postmortem y/o docs/til documentacon sobre este issue?"
- S5 (prior work state): "ya habia creado un worktree de 'ci perf', pero parece que el cache no fue corregido."
- S6 (idle gate + order): "Si no hay nada corriendo, y luego de la documentacion, podes empezar los steps para fixearlo?"
- S7 (ODD worktree + commit): "requiere esto un ODD en worktree separado? si es asi crealo y commitea el odd"
- S8 (verified evidence, no new requirement): run #337 Success 2026-11-09T11:16:24-03:00, 0 `FORGEJO-ACTIONS-TASK` containers at inspect time; `pr-gate.yaml` 13 jobs, `capacity: 3`, zero `actions/cache`, per-job `mise install --locked`, host-podman execution outside runner cgroup, nightly `17 3 * * *` + hourly Renovate triggers.

## Tasks

- [x] T1 (S7, S8; route: direct-inline; trigger evidence: mechanical, 1 area `odd/tasks/`, 1 file): create worktree `perf/ci-cache-waste` off `forgejo/main`, write this doc, commit as branch commit #1. Commit: `96c86bf5`.
- [x] T2 (S4; route: direct-inline; trigger evidence: docs-only, 1 file `docs/til/2026-11-09-*.md`): write TIL/postmortem (context/surprise/next-time per `docs/til/README.md`), commit alongside. Commit: pending (this commit).
- [ ] T3 (S3, S5, S6; route: delegated-direct; trigger evidence: writer trigger — 2+ non-trivial files across `.forgejo/workflows/` + `apps/forgejo-runner/`): bounded cache-fix slice (Setup-after-path-gate for `diagrams-drift` + `toolchain-falsification`; evaluate `actions/cache` vendoring vs `/tmp/mise-cache` volume vs rebake check). No scope expansion beyond cache/CPU. Commit: pending.
- [ ] T4 (S6; route: direct-inline; trigger evidence: checks-only, no source edits): idle re-check + `check-base-integrity.sh --base forgejo/main --all` + single PR per `pr-standard.md`. Commit: pending.

## Log

- L1 (2026-11-09, request verbatim): "mi CPU hace ruido corriendo los CI jobs. \nfetcheá e inspecciona. \nquiza estamos desaprovechando el cache o algo asi, estuvo dias sin hacer 1 solo ruido mientras corria muchos jobs, ahora de la nada vuelve a hacerlos y veo 99% CPU spikes de tanto en tanto"
- L2 (2026-11-09, request verbatim): "ok, podemos crear un postmortem y/o docs/til documentacon sobre este issue? \nya habia creado un worktree de 'ci perf', pero parece que el cache no fue corregido. \nSi no hay nada corriendo, y luego de la documentacion, podes empezar los steps para fixearlo? \nrequiere esto un ODD en worktree separado? si es asi crealo y commitea el odd"
- L3 (2026-11-09, explore): `odd/tasks/ci-perf-cache.md` read (D2 `actions/cache` deferred as follow-up — this doc IS that follow-up; T2 capacity 3 done `a1eb46aa`); `docs/conventions/branch-worktree-naming.md` read (type `perf/` closed-set OK, slug `ci-cache-waste` 14 chars, regex OK); `docs/til/README.md` read (`YYYY-MM-DD-slug.md`, one idea, context/surprise/next-time). Idle verified: `podman ps | grep -c FORGEJO-ACTIONS-TASK` = 0, `ci-watch --latest` = 629 Success #337 2026-11-09T11:16:24-03:00. Explorer `gentle-ai-explore` returned file:line evidence (12/13 jobs `mise install`, no cache, capacity 3, host podman, nightly+Renovate). Worktree created: `wt switch --create perf/ci-cache-waste --base forgejo/main --no-cd` → `~/workspaces/homelab.perf-ci-cache-waste @ 0c03967f`; principal stays on `main`.
- L4 (2026-11-09, T2): TIL `docs/til/2026-11-09-ci-cache-ephemeral-cpu-spikes.md` written (context/surprise/next-time). T1 hash corrected to `96c86bf5`.
