# gt-1-2-0-bump: subir gitea-cli de 0.2.0 a 1.2.0

Objetivo: `gt run list` vuelve a funcionar (1.2.0 detecta el 404 de `/actions/workflows` y lista los runs igual), sin romper ningún consumidor del binario.
Worktree: `/home/aner/workspaces/homelab.chore-gt-1-0-0-bump`, rama `chore/gt-1-0-0-bump` desde `forgejo/main`.

## Specs

- S1: "dale, abrilo y ejecuta de punta a punta" — abrir el lane del bump de `gt` (propuesto como "1.0.0 en su propio lane") y ejecutarlo completo.
- S2: El pin vive en `mise.toml:30` (`"forgejo:gitea/cli" = { version = "0.2.0", api_url = "https://gitea.com/api/v1", rename_exe = "gt" }`) con el comentario "refresh mise.lock after bump". Subir a la última estable verificada, refrescar `mise.lock`, y no dejar el lock desalineado.
- S3: Ningún consumidor se rompe: `scripts/gt-harness.sh`, `scripts/gt-forgejo.sh`, `scripts/ci-watch.sh`, `scripts/ci-logs.sh`, `scripts/gt-check-scopes.sh`, `mise/tasks/system/gt-agent`, `mise/tasks/system/gt-doctor`.
- S4: La documentación que cita la versión o el fallo queda consistente: skill `gt-core`, `gt-pr-workflow`, `forgejo-ci-self-healing` (incluida la nota de workaround recién mergeada en #474) y el TIL de hoy.

## Tasks

- [x] T1 (S1,S2) — bump del pin + `mise lock` refrescado — route: inline — commit: este
- [x] T2 (S3) — verificación de consumidores: suites existentes + comandos live (pr checks, run list, api, repo view, issue list) + `gt-doctor` — route: delegated (writer mwgps7qp) — commit: este. Evidencia: `run list` EXIT 0 y lista (warning por stderr), `pr checks 484` 11 checks, `api` JSON, `run view`/`run logs` siguen rotos con otro error, `gt:doctor` verde, wrapper suite 37/37. Parent re-verificó `run list` live.
- [x] T3 (S4) — actualizar docs/skills que citan 0.2.0 o el fallo de `run list` — route: delegated (writer mwgps7qp) — commit: este
- [x] T4 — commit firmado + push + PR — route: inline — commit: pendiente

Risk: item 5 (dependencia pinneada: el bump mueve el binario de todos los consumidores) + item 3 (contrato CLI que otros scripts ya consumen) → verificación por efecto de cada consumidor antes de cerrar.

## Log

- L1 (request original verbatim): "dale, abrilo y ejecuta de punta a punta" (sobre la propuesta: "lo escribo como TIL + línea en el skill, o preferís primero probar el bump de `gt` a 1.0.0 en un lane aparte?").
- L2 (recon parent 2026-11-13, medido): `mise ls-remote forgejo:gitea/cli` → 0.1.0 0.2.0 1.0.0 1.1.0 1.2.0. Instalado 1.2.0 (2026-11-09). Con 1.2.0 y `GITEA_CLI_HOST` seteado: `run list --debug` → `/actions/runs` 200, `/actions/workflows` 404, y **avisa** `! workflow listing is unsupported` y LISTA los runs (contra 0.2.0 que abortaba con "repository not found"). `pr checks` OK, `api` OK, `run view` falla distinto (`Gitea returned an invalid JSON response`, sigue roto pero no peor). Cambio de contrato 1.x: `GITEA_TOKEN` exige `GITEA_CLI_HOST`/`GITEA_INSTANCE_URL` — `scripts/gt-harness.sh:148` ya lo exporta, así que el harness está cubierto; una invocación cruda `gt` sin ese env falla con mensaje explícito.
- L3 (T1, medido): `mise.toml:30` 0.2.0→1.2.0; `mise lock` podó el entry 0.2.0 (diff 5+/5−, un solo tool, target linux-x64); `gt --version` → 1.2.0 vía `mise exec`. `mise install --locked` rojo **pre-existente** por `aqua:cilium/hubble@latest` not in lockfile (reproducido en la base).
- L4 (T2, medido): `run list` EXIT 0 y lista (warning `workflow listing is unsupported` por stderr); `pr checks 484` lista 11 checks; `api runs` JSON ok; `run view`/`run logs` → `Gitea returned an invalid JSON response`; `workflow list` → mensaje explícito unsupported; `ci-watch.sh` imprime runs vía `gt api`; `gt:doctor` verde con 1.2.0; wrapper suite 37/37 PASS; `test-gate-tool-parity.sh` PASS.
- L5 (T2, hallazgo fuera de superficie): `scripts/ci-watch.sh:derive_repo` deja `.git` en el slug desde el remote ssh → `--run-index` sin `--repo` falla (`selector check failed`). Pre-existente, no del bump; fix propuesto no aplicado.
- L6 (T3, medido): gt-core, gt-pr-workflow, forgejo-ci-self-healing, `docs/guides/gt-agent-skills.md` y el TIL actualizados; `run list`/`runner`/`GITEA_TOKEN`+`GITEA_CLI_HOST` re-probados 2026-11-13 sobre gt 1.2.0 + Gitea 17.0.1. Fuera de superficie y stale: `docs/guides/ci/forgejo-token-operations.md:52` (cita 0.2.0).
- L7 (parent, 2026-11-13): re-verificado de primera mano — pin 1.2.0, `mise.lock` solo la entrada `forgejo:gitea/cli`, `run list` live por el wrapper lista runs con el warning por stderr. `mise install --locked` rojo por hubble es ajeno a este diff.
