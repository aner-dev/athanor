# ODD: feat/image-pipeline-cli-standard

Regla de standard para CLIs de pipeline de imágenes: cuándo `oras` vs
`crane` vs `skopeo` (+ `podman`), con matriz de decisión y evaluación
pendiente de skopeo. Sin standard, cada agente elige a criterio (incidente:
digest/copy resueltos con crane por intuición, 2026-10-31).

## Specs

- **S1 (censo).** Relevar TODO uso actual de CLIs de imágenes/artefactos en el
  repo: `oras`, `crane` (go-containerregistry), `skopeo`, `podman-static`,
  `cosign`, `trivy`, `syft` — en `.forgejo/workflows/`, `scripts/`,
  `docs/conventions/`, `mise.toml`/lock. Output: tabla
  herramienta → dónde → para qué. No cambiar nada.
- **S2 (matrix).** Capacidades upstream con fuentes: `oras 1.3.4`
  (`cp`? `resolve`? `discover`? `manifest fetch --descriptor`?),
  `crane` (`digest`/`copy`/`ls`/`manifest`/mutate),
  `skopeo` (`copy`/`sync`/`inspect`, `policy.json`, necesidad de storage).
  Output: hechos decidibles con fuente (docs upstream o `help` local).
- **S3 (skopeo-fit).** ¿Por qué skopeo NO está en el toolchain? Evaluar:
  ¿aporta algo sobre podman-static+crane+oras en ESTE sandbox (driver vfs,
  estáticos, sin daemon)? ¿Costo `policy.json` + binario? Output:
  adoptar o descartar con evidencia. Sin este veredicto el lane no cierra.
- **S4 (standard).** Escribir la sección/matriz en conventions (casa
  probable: `docs/conventions/oci-artifact-standard.md` §herramientas o doc
  nuevo si el scouter lo justifica): regla oras-vs-crane, veredicto skopeo,
  prohibiciones donde aplique. Commits: docs + evidencia de scouts.
- **S5 (skill?).** Decidir DENTRO del lane: ¿SKILL `.agents/skills/` o solo
  doc? Skill solo si aparece procedimiento multi-paso recurrente. Decisión
  explícita sí/no con razón, no por defecto.

## Tasks

- [ ] T0 — Coordinador: worktree + este doc + espejo (hecho al crear).
- [ ] T1 — Scout censo (S1): tabla de uso actual, solo evidencia.
- [ ] T2 — Scout matrix (S2): capacidades upstream con fuentes.
- [ ] T3 — Scout skopeo-fit (S3): adoptar/descartar con evidencia.
- [ ] T4 — Coordinador: sintetizar S4 (+S5) → commit docs → push → PR →
        gates → merge → close + `wt remove`.

## Log

- L1 — Usuario 2026-10-31: "no hay ningun 'crane SKILL' integration. Ni
  tampoco se cuando se usa 'oras' vs. 'crane' y porqué. Esta la
  documentacion necesaria para que el agente pueda responder eso? o
  deberiamos tirar unos scouters de explore para crear la documentacion?
  skopeo no usamos? porqué? o NO se analizo? 'feat/image-pipeline-cli-standard'
  seria la idea de tal worktree, estas de acuerdo?" + "si, lanzá de punta
  a punta". Alcance: standard-first, skill solo si se justifica (S5).
- L2 — 2026-10-31 (coordinador, post-scouts): S5 NO skill — la matriz es
  lookup, no procedimiento multi-paso recurrente. Si aparece triage
  recurrente de registry, se reabre.
