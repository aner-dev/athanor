# Runner capacity (runner-side tracker)

## Objective
Subir el HelmRelease del Forgejo Runner a `capacity: 2` con los resources documentados, y dejar la estrategia escrita en README + TIL.

## Problem
- `capacity: 1` encola pipelines concurrentes; se propuso subir a 2-3 y reservar 2G RAM sin evidencia de que el daemon lo necesite.
- La higiene del seed vive en su propio track y OTRO worktree la ejecuta — explícitamente FUERA de este doc (ver `odd/tasks/mise-runner-seed-hygiene.md`).

## Why
- El daemon es liviano; los jobs corren fuera del pod vía socket podman del host (`DOCKER_HOST` + `hostPath` en `helm-release.yaml`), así que los limits del pod NO dan más RAM a los jobs.
- Nodo con headroom (12 CPU / ~27GiB, uso actual ~17% CPU / ~39% mem), pero reservar 2G al daemon reduce capacidad schedulable sin beneficio.
- Sizing ya estandarizado en `docs/conventions/hardware-limits.md` (ejemplo capacity=2).

## Scope
- `apps/forgejo-runner/base/helm-release.yaml` (capacity 2 + resources, solo valores)
- `apps/forgejo-runner/README.md` (estrategia: 1 runner = 1 credencial, capacity-first)
- Docs: TIL nuevo + ADR-069 Proposed (la decisión direct-service resultó arquitectónica; aceptación humana pendiente)
- FUERA: todo lo de seed (track dedicado en otro worktree) y todo lo de `mise/tasks/cluster/` polish (track `refine-mise-tasks`)

## Constraints
- No leer ni imprimir valores de secretos. Nombres y longitudes solamente.
- No tocar otros secretos del seed ni otros workloads.
- Coordinador no edita fuentes hasta que los scouts devuelvan evidencia file:line.
- Trabajar en el worktree actual, sin comandos worktree.

## Actionable Checklist
- [x] T0 GitOps permanence (URL directa http al Service en HelmRelease, fuera hostAliases; break-glass vivo = git; reconcile post-merge lo pone verde)
- [x] T1 capacity+resources (req 300m/384Mi, lim 1000m/768Mi, capacity 2 en git; rollout via merge a main)
- [x] T3 docs: README overhaul + naming (self-review con 3 fixes propios) + TIL saga + ADR-069 Proposed + INDEX row; check-adr.sh limpio salvo colisión 068 preexistente
- [ ] T4 cierre: PR a main (tea sin login: lo abre el usuario), reconcile post-merge, rotación admin password + db-creds en manos del usuario

## Authorized Scope
Usuario autorizó evaluación de capacity y estrategia runner en esta branch. Seed e higiene mise viven en sus tracks dedicados (fuera de este PR).

## Acceptance Criteria
- T1: capacity y resources con justificación numérica y headroom del nodo citado.
- T3: README + TIL presentes; ADR-069 existe en Proposed con aceptación humana pendiente (revisión del alcance original sin-ADR documentada aquí).
- Seed (ex-T2): owned by seed track, fuera de este PR.

## Applicable Checks
- `kustomize build` / `helm template` del path runner.
- `scripts/check-adr.sh` PASS (sin ADR tocado).
- `rg` del bloque seed sin valores.
