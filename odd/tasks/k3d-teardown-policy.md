# K3D teardown policy — when the agent may destroy its own cluster

Status: Active. Base: `forgejo/main@19706609`. Worktree: `~/workspaces/homelab.refine-k3d-teardown-policy`.
Objective: replace four contradictory statements about `k3d:down` ownership with one rule, anchored on evidence capture instead of on "delete is destructive".

## Specs

- S1 (the rule, owner decision 2026-11-12, option "autónomo con evidencia capturada"): "El agente baja el cluster solo si: el slug coincide con su branch (el script ya lo fuerza), el resultado de validate/drill ya está escrito en el task doc, y no hay otro worktree usando ese cluster. Nunca `podman system prune`: eso pregunta siempre."
- S2 (asymmetry to resolve): `SKILL.md:50` removes the per-run human gate for **creating** the cluster ("Session/worktree-authorized escalation only — never auto-spin a cluster; per-run human gate removed (S8: persistent rootful socket on distinct path, started manually per session)"), and no equivalent sentence exists for destroying it. Create-without-asking + destroy-with-asking is the inconsistency this lane closes.
- S3 (the four sources that currently disagree, verbatim):
  - `mise/tasks/k3d/down:2` — `#MISE description="Delete ephemeral per-branch k3d cluster (cleanup owner: runs at slice close)"`
  - `.agents/skills/k3d-local-dev/SKILL.md:71` — "Teardown **with owner** (`down` at slice close): `k3d cluster delete "$SLUG"; k3d cluster list` (verify empty)."
  - `.agents/skills/k3d-local-dev/SKILL.md:56` — "Teardown owner = slice close: `mise run k3d:instant-down` (or `k3d:instant down`); verify with `k3d cluster list`."
  - `AGENTS.md:52` — "**Ask before destructive operations.** Any command that deletes, prunes, or overwrites requires explicit user confirmation."
- S4 (why the anchor is evidence, not destruction): the cluster is disposable by construction; the irreplaceable thing is the **state it holds at the moment of deletion** — a CrashLoop not yet read, a `validate` mid-run, a datapath observation. "Delete is destructive" is therefore the wrong test; "is the evidence already out of the cluster" is the right one.
- S5 (scope): the four files in S3 plus `mise/tasks/k3d/instant-down` if it carries the same wording. Nothing else — this lane adds no new k3d capability and changes no acceptance threshold.

## Tasks

- [x] T1 — Write the canonical rule in `.agents/skills/k3d-local-dev/SKILL.md` as one paragraph next to the lifecycle steps: the three preconditions (slug matches branch — script-enforced; result captured in the task doc or PR body; no other worktree owns that cluster) plus the two hard boundaries (`podman system prune` / `k3d image prune` always ask; a failing state is captured before teardown, never after). Replace, don't append to, the contradictory lines at `:71` and `:56`. Checks: no remaining "with owner"; `rg -n 'with owner|cleanup owner' .agents mise` returns only the new canonical phrasing.
- [x] T2 — Align `AGENTS.md:52` with the rule: add the narrow carve-out (`k3d cluster delete` for the cluster this session created, once its result is captured) so the blanket line stops contradicting the loop it lives beside. One sentence, no restructuring. Checks: the carve-out names the command and the preconditions; `rg -n 'Ask before destructive' AGENTS.md` still a single hit.
- [x] T3 — Make the task self-describing: `mise/tasks/k3d/down:2` description states the rule, and stage 3 prints the evidence precondition instead of only the prune note. `--dry-run` must keep working and must not require evidence (it deletes nothing). Checks: `mise run k3d:down -- --dry-run` prints the rule; description grep.
- [x] T4 — Cover the instant lane: `SKILL.md:56` and `mise/tasks/k3d/instant-down` carry the same rule (it is the same decision, one cluster kind smaller). Checks: both name the three preconditions or reference the canonical paragraph.
- [x] T5 — Gate evidence: `scripts/validate-yaml.sh` on touched docs if applicable, `scripts/check-base-integrity.sh --base forgejo/main --all`, and a fresh-session review before merge (house rule). No L2/L3 (docs + one shell task description; no manifest renders).

## Delivery

- **Strategy: `single-pr`.** The four files are one decision; splitting them would leave the contradiction half-removed, which is worse than the status quo. Forecast: well under 100 authored lines.
- Lane: `refine/k3d-teardown-policy` off `forgejo/main@19706609`; this document is commit #1.

## Log

- L1 (2026-11-12, owner verbatim): "el K3D harness y skill deberia tener claro cuando el agente puede hacer el K3D down por el mismo, quiza debemos refinar esa parte del harness, analiza si tenes conetxto suficientemente para crear un LANE inline de ese refinmenet."
- L2 (analysis delivered): four sources, three rules (S3), plus the create/destroy asymmetry (S2) and the reframing that the risk is lost evidence, not deletion (S4).
- L3 (owner decision, option 1 of 3): autonomous with captured evidence — S1 is that decision verbatim. Rejected alternatives: "autónomo sin condiciones" (allows destroying un-captured evidence, leaves `down --dry-run` decorative) and "siempre pregunta" (maximises evidence retention at one prompt per lane, but makes the task description false and contradicts the create side).
- L4 (precedent that produced the question): the agent stopped and asked before running `k3d:down` on the `feat/sso-authelia` lane because the rule was unreadable; that friction is the defect being fixed.
