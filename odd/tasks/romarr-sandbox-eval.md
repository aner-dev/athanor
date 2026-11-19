# ROMarr sandbox evaluation results — T1

Status: Closed — PR #716 merged at `cb89ea63a`. Lane: `docs/romarr-sandbox-eval` (creada desde `forgejo/main@ee4e4d2f`). SSOT del plan: `odd/tasks/romarr-as-code-plan.md` (worktree `~/workspaces/homelab.docs-romarr-as-code-plan`; espejo Engram #1939/#1940).

## Specs

- **S7** — API medida en sandbox: `/api/health` público con `library_path:"/roms"`; `/api/roms` paginado; `/api/queue`; `/api/search` exige URL http(s); `/api/manual-import`, `/api/plugins`, `/api/settings`, `/api/sources`, `/api/system/status` → 404; sin `openapi.json`. Manual Import es flujo de UI (`/downloads` → scan → revisar plataforma y DAT → import → History/destino), no endpoint medido. `ROMARR_API_KEY` habilita la API con header `X-Api-Key`; `ROMARR_PASSWORD` no.

## Tasks

- **T1** — S7 — route `docs/romarr-sandbox-eval` — commit: `b73d33de7` (post-rebase onto `forgejo/main@f7a06810`).

## Log

**L1** — 2026-11-19, usuario (verbatim): «Planear ese ODD como un Work Tree separado Y comité al ODD así compacto El contexto de esta sesión y recién ahí ejecutamos en la próxima request No quiero que ejecutes ahora con casi 50% de la ventana de contexto Entonces con todos esos lanes Ya tendríamos a un clic o una selección de Resident Evil 1 por ejemplo Las Data Sources de Magnet o Torrenting Sources? Quiero llegar a ese ideal point»

**L2** — 2026-11-19, usuario (verbatim): «el punto de entrada es #1939 → odd/tasks/romarr-as-code-plan.md → arrancar por T0 y T1.»

**L3** — Lane abierta con `wt switch --create --base forgejo/main --no-cd docs/romarr-sandbox-eval`; base `ee4e4d2f`; marker `🧪 ODD ROMarr T1`. Resultados crudos: Engram #1932 (probe 1) y #1937 (probe 2). La documentación oficial de ROMarr publica la API bajo `/api/v1/`; el documento debe distinguir lo medido en el probe de lo que sólo declara el upstream.
