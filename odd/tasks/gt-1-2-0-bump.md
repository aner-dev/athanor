# gt-1-2-0-bump: subir gitea-cli de 0.2.0 a 1.2.0

Objetivo: `gt run list` vuelve a funcionar (1.2.0 detecta el 404 de `/actions/workflows` y lista los runs igual), sin romper ningún consumidor del binario.
Worktree: `/home/aner/workspaces/homelab.chore-gt-1-0-0-bump`, rama `chore/gt-1-0-0-bump` desde `forgejo/main`.

## Specs

- S1: "dale, abrilo y ejecuta de punta a punta" — abrir el lane del bump de `gt` (propuesto como "1.0.0 en su propio lane") y ejecutarlo completo.
- S2: El pin vive en `mise.toml:30` (`"forgejo:gitea/cli" = { version = "0.2.0", api_url = "https://gitea.com/api/v1", rename_exe = "gt" }`) con el comentario "refresh mise.lock after bump". Subir a la última estable verificada, refrescar `mise.lock`, y no dejar el lock desalineado.
- S3: Ningún consumidor se rompe: `scripts/gt-harness.sh`, `scripts/gt-forgejo.sh`, `scripts/ci-watch.sh`, `scripts/ci-logs.sh`, `scripts/gt-check-scopes.sh`, `mise/tasks/system/gt-agent`, `mise/tasks/system/gt-doctor`.
- S4: La documentación que cita la versión o el fallo queda consistente: skill `gt-core`, `gt-pr-workflow`, `forgejo-ci-self-healing` (incluida la nota de workaround recién mergeada en #474) y el TIL de hoy.

## Tasks

- [ ] T1 (S1,S2) — bump del pin + `mise lock` refrescado — route: inline
- [ ] T2 (S3) — verificación de consumidores: suites existentes + comandos live (pr checks, run list, api, repo view, issue list) + `gt-doctor` — route: delegated (verify) o inline
- [ ] T3 (S4) — actualizar docs/skills que citan 0.2.0 o el fallo de `run list` — route: delegated (writer)
- [ ] T4 — commit firmado + push + PR — route: inline

Risk: item 5 (dependencia pinneada: el bump mueve el binario de todos los consumidores) + item 3 (contrato CLI que otros scripts ya consumen) → verificación por efecto de cada consumidor antes de cerrar.

## Log

- L1 (request original verbatim): "dale, abrilo y ejecuta de punta a punta" (sobre la propuesta: "lo escribo como TIL + línea en el skill, o preferís primero probar el bump de `gt` a 1.0.0 en un lane aparte?").
- L2 (recon parent 2026-11-13, medido): `mise ls-remote forgejo:gitea/cli` → 0.1.0 0.2.0 1.0.0 1.1.0 1.2.0. Instalado 1.2.0 (2026-11-09). Con 1.2.0 y `GITEA_CLI_HOST` seteado: `run list --debug` → `/actions/runs` 200, `/actions/workflows` 404, y **avisa** `! workflow listing is unsupported` y LISTA los runs (contra 0.2.0 que abortaba con "repository not found"). `pr checks` OK, `api` OK, `run view` falla distinto (`Gitea returned an invalid JSON response`, sigue roto pero no peor). Cambio de contrato 1.x: `GITEA_TOKEN` exige `GITEA_CLI_HOST`/`GITEA_INSTANCE_URL` — `scripts/gt-harness.sh:148` ya lo exporta, así que el harness está cubierto; una invocación cruda `gt` sin ese env falla con mensaje explícito.
