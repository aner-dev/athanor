# gt-migration — tea → gt (gitea-cli)

Feature branch: `feat/gt-migration` (base `forgejo/main` @ 1f016f3c).
Probe previa (read-only, repo intacto): `gt` 0.2.0 anda contra Forgejo 15.0.5 en
issues/PRs/checks/labels/releases/packages/api/auth-env; `run`/`workflow`
nativos 404ean (`actions/workflows` no existe en Forgejo 15) → `gitea/cli#53`.
`fj` descartado (más angosto que `tea` + comentario anti-agentes upstream).
Arquitectura objetivo: `gt` (Forge API + packages) + `fj-ex` retenido
(logs/rerun Actions) + podman/flux (OCI). TDD: off (sin runner configurado
para esta área; rigen checks funcionales ordinarios: suites shell + probes
vivos read-only + `check-base-integrity.sh`). Delivery: `ask-once` — un solo
PR contra `forgejo` salvo que el diff supere ~400 líneas.

## Specs

- S1 (verbatim, 2026-10-30): "subí ese issue a gitea, y me respondieorn que
  'tea' ya no es el oficial, hay un nuevo projecto gitea-cli
  (https://gitea.com/gitea/cli). Asi que, creo que hay que planear una
  'migration' de `tea` hacia `gitea-cli`"
- S2 (verbatim, 2026-10-30): "la idea es tener la 'swiss-knife' de CLI para
  que los agentes manejen TODO forgjeo sin limitaciones, registry, code, etc.
  'tea' parecía ser ese proeycto, y quiza me pierdo features interesantes en
  el avance de 'gt'. Eso nomas. Asi que ese es el sesgo, ejecutá y decidí si
  el ODD es necesario"
- S3 (medido en probe, 2026-10-30): `gt run list/view/logs` y
  `workflow list` fallan con `Error: repository forgejo_admin/athanor not
  found`; `--debug` muestra `GET .../actions/runs → 200` y
  `GET .../actions/workflows → 404`. `/actions/runs/{id}/jobs` también 404ea
  (igual que `tea`). Evidencia en `gitea/cli#53`.
- S4 (medido en probe, 2026-10-30): auth env-only anda —
  `XDG_CONFIG_HOME=/tmp/gt-env GITEA_TOKEN=... GITEA_CLI_HOST=...
  gt issue list` lista sin login persistido en ese config. Resuelve el pedido
  original de `gitea/tea#1149`.
- S5 (medido en probe, 2026-10-30): `gt package list --owner athanor
  --type container` lista el registry completo; requiere scope `read:package`
  (fail-fast explícito); refrescar login exige `--yes`.
- S6 (autorización, verbatim, 2026-10-30): "autorizado. Y ejecuta el ODD con
  un 'gentle-ai worker'". Worktree creado por el humano:
  `wt switch -c feat/gt-migration --base forgejo/main`.

## Tasks

- [x] T0 — Probe + `gitea/cli#53` + este documento (padre, inline). Evidencia:
    commit del doc en la rama. Route: inline (read-only + 1 write).
- [x] T1 — Wrapper `scripts/gt-forgejo.sh` + `scripts/gt-check-scopes.sh`
    (o equivalente) + `tests/scripts/test-gt-forgejo-wrapper.sh`. Debe cubrir
    `issue/pr/labels/release/api/package` + fail-fast de scopes + `doctor`.
    Route: worker. Commit: `017173bf` (suite 22/22 verificada por el padre).
- [x] T2 — Skills: `tea-core`/`tea-pr-workflow` → `gt` (flags `--host/--user`,
    `--repo/-R`, `--no-input/--json/--jq`, campo `tag` no `tag_name`),
    más refs en `worktrunk-tea-flow`, `forgejo-ci-self-healing`,
    `forgejo-registry`. Route: worker con T1 (misma unidad: docs + skills del mismo comportamiento).
- [x] T3 — Docs: `docs/guides/tea-agent-skills.md`,
    `docs/conventions/forgejo-pr-body.md`, `forgejo-token-lifecycle.md`,
    `gateway-49297-world-workaround.md`, `ci-runner-images.md`, AGENTS.md S11.
    Route: worker con T2 (misma unidad: docs + skills del mismo comportamiento).
    Commit: `5d8f340f` (incluye fix del padre: 2 refs `tea` operativas en AGENTS.md → `gt`).
- [ ] T4 — Pin `gt` en `mise.toml` + runbook de re-verificación
    (versión, `auth status`, cobertura de comandos, `tea:check-scopes`
    análogo). Reutilizar `/tmp/gt-probe/gt` 0.2.0 para testear. Route: worker.
    Estado: pin + `gt:check-scopes` en rama (commit pendiente); `mise install`
    OK (`gt version 0.2.0` vía shim), lock modificado. `mise install --locked`
    falla por `aqua:cilium/hubble@latest` — preexistente (idéntico en base,
    ajeno a este diff).
- [x] T5 — Cierre: suite nueva + existente en verde, probe vivo read-only
    contra Forgejo, `check-base-integrity.sh --base forgejo/main --all`,
    `Risk:` por item. Route: worker, veredicto por S#. Estado: padre verificó
    suite gt 22/22 + shellcheck + doctor + base-integrity PASS; tea-suite 28/8
    idéntico en worktree descartable de forgejo/main (preexistente probado: la
    suite espera el login `local` retirado, el wrapper inyecta `athanor`).
    `Risk:` ningún item high-risk (sin secretos leídos/impresos, sin mutación
    viva, sin writes fuera de superficie); el `mise install --locked` rojo es
    preexistente (`aqua:cilium/hubble@latest` ajeno al diff).

## Log

- L1 (verbatim, 2026-10-30): "https://gitea.com/gitea/tea/issues/1149 //
  subí ese issue a gitea, y me respondieorn que 'tea' ya no es el oficial,
  hay un nuevo projecto gitea-cli (https://gitea.com/gitea/cli) // Asi que,
  creo que hay que planear una 'migration' de `tea` hacia `gitea-cli`"
- L2 (probe): `gt` 0.2.0 instalado en `/tmp/gt-probe` (checksum OK, fuera del
  repo); login human-gated por el humano; `pr checks 14` lista 4 checks (hueco
  de `tea` cubierto); `actions/workflows` y `.../runs/30/jobs` 404ean;
  `package list --owner athanor` OK con `read:package`; env-only OK.
- L3 (2026-10-30): issue `gitea/cli#53` creado por el padre con login
  `gitea-upstream` de `tea` (autorización explícita del humano). Sin
  duplicados (50 issues revisados).
- L4 (2026-10-30): quirk `mise.toml` L96 — override de `XDG_CONFIG_HOME`
  rompe el template del age-key salvo `ATHANOR_CI_GATE=1` (sentinel
  documentado, no bug).
- L5 (2026-10-30, padre): T1 suite/shellcheck/doctor/base-integrity
  verificados inline; 2 refs `tea` operativas en AGENTS.md 84/87 → `gt`;
  commits `017173bf` (T1) + `5d8f340f` (T2+T3). Delivery: single-PR
  (`ask-once` del doc; ~440 líneas + lock, bajo el presupuesto).
- L6 (2026-10-31, padre): push a `forgejo/feat/gt-migration` (5 commits) + PR
  #234 creado con el propio wrapper (`gt pr create --body-file`, dogfood OK).
  Login `write:repository` human-gated previo. Follow-ups fuera del slice:
  (a) `gt-check-scopes.manifest` mezcla credenciales (write medido con login
  tea, no con el token de gt — el gate dice OK y el servidor 403ea);
  (b) borrar `tea` + su suite cuando el PR mergee; (c) `gitea/cli#53` abierto.
