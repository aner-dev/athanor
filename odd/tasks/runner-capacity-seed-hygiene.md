# Runner capacity + seed hygiene

## Objective
Decidir `capacity` y `resources` del Forgejo Runner con evidencia, y extirpar la credencial hardcodeada de `bao-seed-all` con ceremonia explícita.

## Problem
- `capacity: 1` encola pipelines concurrentes; se propuso subir a 2-3 y reservar 2G RAM sin evidencia de que el daemon lo necesite.
- `mise/tasks/cluster/bao-seed-all:197-199` siembra `RUNNER_UUID`/`RUNNER_TOKEN` estáticos en git; el par válido solo puede nacer en Forgejo.

## Why
- El daemon es liviano; los jobs corren fuera del pod vía socket podman del host (`DOCKER_HOST` + `hostPath` en `helm-release.yaml`), así que los limits del pod NO dan más RAM a los jobs.
- Nodo con headroom (12 CPU / ~27GiB, uso actual ~17% CPU / ~39% mem), pero reservar 2G al daemon reduce capacidad schedulable sin beneficio.

## Scope
- `apps/forgejo-runner/base/helm-release.yaml` (capacity + resources, solo valores)
- `mise/tasks/cluster/bao-seed-all` (quitar bloque runner hardcodeado ONLY, nada más)
- `apps/forgejo-runner/README.md` (estrategia: 1 runner = 1 credencial, capacity-first)
- Docs: TIL nuevo, NO ADR (fix + tuning, no decisión arquitectónica nueva)

## Constraints
- No leer ni imprimir valores de secretos. Nombres y longitudes solamente.
- No tocar otros secretos del seed ni otros workloads.
- Coordinador no edita fuentes hasta que los scouts devuelvan evidencia file:line.
- Trabajar en el worktree actual, sin comandos worktree.

## Actionable Checklist
- [ ] T1 capacity+resources con evidencia (actual: req 200m/256Mi, lim 500m/512Mi; propuesta conservadora: req ~300m/384Mi, lim ~1000m/768Mi para capacity 2; 2G descartado salvo prueba en contra)
- [ ] T2 higiene seed en track dedicado `odd/tasks/mise-runner-seed-hygiene.md` (S1-S3); este doc solo consume su resultado
- [ ] T3 README estrategia + TIL (1 runner = 1 UUID/token `athanor-runner-0N`, capacity-first, N runners = N credenciales solo en horizontal)

## Authorized Scope
Usuario autorizó refactor seed + docs en paralelo y evaluación de capacity. Sin bump a ciegas a 2G.

## Acceptance Criteria
- T1: capacity y resources con justificación numérica y headroom del nodo citado.
- T2: cero literales de credencial runner en git (`rg` limpio en ese bloque), ceremonia documentada reproducible.
- T3: README + TIL presentes, sin ADR nuevo.

## Applicable Checks
- `kustomize build` / `helm template` del path runner.
- `scripts/check-adr.sh` PASS (sin ADR tocado).
- `rg` del bloque seed sin valores.
