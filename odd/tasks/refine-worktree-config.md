# refine-worktree-config — presupuesto collect para `wt list` no-TTY

Rama: `fix/ci-runner-cnp-fqdn` (solo hospeda el doc; el cambio vive en la config
global del usuario, fuera del repo, y no se commitea). Scope: únicamente
`~/.config/worktrunk/config.toml` `[list]`. Nada project-local.

## Specs

- S1 — Síntoma (verbatim operador): "Pasa lo mismo, hanging hace 1 minuto"
  (`wtl --no-progressive | rg ...` colgado 60s+ con Ctrl-C). Aislamiento: el pipe
  exonerado (redirect a archivo también cuelga, rc=124, 0 bytes); `--no-progressive`
  y `--format json` también cuelgan; TTY vuela (~0s). Eje real: TTY vs no-TTY.
- S2 — Causa: fase collect sin presupuesto (`timeout-ms = 0` = desactivado). Sin TTY,
  el worktree más lento cuelga todo; en TTY el progresivo enmascara mostrando lo
  rápido primero. Verificado: con `list.timeout-ms=8000` la lista sale entera
  (52 worktrees, rc=0). Sin pager en `wt list` (upstream); `--full`/CI es sospechoso
  secundario solo si el alias `wtl` lo mete (pendiente `alias wtl` del operador).
  Ref scout: worktrunk.dev/list, worktrunk.dev/config, worktrunk.dev/extending,
  cli/mod.rs, PR #1648 (fsmonitor, ya fixeado en 0.80.0), troubleshooting.md;
  repo: `docs/conventions/worktrunk-standard.md` (sin mención a flags/pager; `--full`/CI
  NO activo por SSOT).
- S3 — Cambio autorizado (verbatim autorización): "Aplicar global" + "Crear doc".
  Aplicado en `~/.config/worktrunk/config.toml`:
  `[list] timeout-ms = 15000, full = false, summary = false` (json-schema = 2
  intacto). Verificado post-cambio: `wt list --no-progressive | rg` rc=0 (4 matches),
  `wt list` bare a archivo rc=0 (55 líneas). project-local: nada (preferencia de vista
  per-user; el SSOT difiere CI a post-forge-evaluation).

## Tasks

- T1 (P0) — Diagnosticar eje del hang (repro TTY vs no-TTY, verbose, json,
  timeout-ms). S1. Done 2026-10-31 (scout docs + repros parent).
- T2 (P0) — Aplicar `[list]` global + verificar pipes. S3. Done 2026-10-31
  (edit verificado; verificación con pipe real).
- T3 (P2) — Higiene de alias: confirmar qué expande `wtl` (operador pega `alias wtl`);
  si mete `--full`, definir `wtlf` explícito y dejar `wtl` sin `--full`. S2. Pending
  (del operador, una línea).

## Log

- L1 — Pedido (verbatim): "Pasa lo mismo, hanging hace 1 minuto. Quiza deberiamos
  planear un 'refine' en worktree config both local/homelab & global? fetchea docs
  worktrunk con un scouter y analizá tambien tanto la global como wt config local."
- L2 — Autorización (verbatim cuestionario): refine "Aplicar global", doc "Crear doc".
  Decisión: global-only; project-local excluido con razón registrada en S3.
