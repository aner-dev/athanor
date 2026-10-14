# Feature: adr-renumber-072-074

## Objective
Eliminar la colisión NNN 072/073/074 entre esta rama y `main` renombrando los tres ADRs locales a 077/078/079 (orden preservado).

## Problem
`main` acuñó 072-kustomize-overlay-contract, 073-path-family, 074-monorepo-src-lane mientras esta rama tiene 072-headplane-ui, 073-headplane-cookie, 074-headscale-sqlite. Mismo NNN, distinto contenido: `check-adr.sh [5] NNN uniqueness` explotaría al mergear. Además `fix/ci` ya es dueño de 075 (commiteado).

## Why
Pedido explícito del usuario ("no quiero conflictos") + higiene de PRs. Los tres ADRs nunca landed en `main`, así que renombrar pre-merge es correcto y no requiere supersession (el contenido no cambia, solo la identidad NNN).

## Scope
- Renames: 072-headplane-ui→077, 073-headplane-cookie→078, 074-headscale-sqlite→079 (077/078/079 libres en los 11 worktrees verificados).
- Edits identidad: títulos `# ADR-NNN`, links cruzados 072↔073 (incluye chain `072 §5 → 073` del INDEX), filas INDEX (Networking 072/073, Storage 074).
- Refs externas: `apps/headscale/README.md` (ADR-074 ×3), `apps/headplane/README.md` (072 link + ADR-073), `.opencode/skills/workload-decision-review/SKILL.md:87`, `odd/tasks/headplane-deployment.md` (narrativa ADR-072/073).
- 064/037/032/023/012/052/047 y resto: NO se tocan.

## Constraints
- `apps/headscale/README.md` tiene `M` pre-existente del usuario: editar SOLO los strings `ADR-074`, nada más.
- No tocar `main` ni otros worktrees (read-only fuera de acá). No `wt switch/merge`. No push.
- ADR-053 §3: contenido de decisión intacto; solo identidad NNN + links.

## Checklist
- [x] T1 — Renames git mv 072→077, 073→078, 074→079 + títulos + links cruzados. Route: inline (scout delegado falló 2da vez, ver Rationale).
- [x] T2 — INDEX (3 filas + chain row) + refs externas. Route: inline.
- [x] T3 — Verificación: `check-adr.sh` verde + grep cero-stale (`ADR-07[234]`, slugs viejos) + mirror Engram. Route: inline.

## Authorized scope
- `docs/adr/077-*.md`, `078-*.md`, `079-*.md` (renames + líneas identidad/links); `docs/adr/INDEX.md` (filas + chain).
- Refs externas listadas arriba, strings ADR-NNN y filenames solamente.
- Prohibido: resto de ADRs, secretos, `apps/headscale/*` más allá de `ADR-074→079`.

## Acceptance criteria
- `scripts/check-adr.sh` PASS 6/6.
- `grep -rn "ADR-07[234]\b\|072-headplane\|073-headplane\|074-headscale" --exclude-dir=.git .` → cero hits (salvo historial intencional, documentado).
- Esta rama no reclama ningún NNN de `main` ni de `fix/ci`.

## Applicable checks
- TDD OFF (docs; sin runner). Checks: `check-adr.sh` + stale-ref grep.

## Rationale / delegation evidence
- Mapping trigger fired (3 ADRs + INDEX + 4 archivos externos). Reintenté `athanor-reviewer` 2026-10-13 2da vez → mismo fallo `Model unavailable: opencode/nemotron-3-super-free (ses_ec8f1fe2effe5UeQLla0knRDhC)`. Fallback inline con mapeo propio (grep, arriba en Scope). Doble-fallo registrado, no silencioso.
- Writer trigger fired (7+ ficheros) → mismo fallback.

## Progress
- 2026-10-13: feature doc creado. Mapping completo. Next: T1 git mv.

## Verification evidence
- `scripts/check-adr.sh` → `PASS: all 6 checks hold over 74 ADR files (73 INDEX rows verified)`.
- Stale grep `ADR-07[234]\b|07[234]-headplane|074-headscale` (excluye `.git`, `.codegraph` y este log de renombre) → cero hits.
- `apps/headscale/README.md`: solo se tocaron los 3 strings `ADR-074→079`; el resto del diff es trabajo pre-existente del usuario (DERP, api_key) — ese archivo NO se commitea acá.

## Next step
- Ejecutar T1.
