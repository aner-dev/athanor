# Feature: mcp-servers-policy

## Objective
Decidir y dejar binding qué MCP servers viven en el harness y cablear solo `flux-operator-mcp --read-only`.

## Problem
Gemini recomendó stack genérico DevOps (k8s genérico, github, terraform, AWS/GCP, prometheus, sentry) que choca con GitOps SSOT + SOPS + gentle-ai harness.

## Why
Evitar mutaciones por chat, exfiltración de secretos, bloat de contexto y drift de config managed por `gentle-ai/sdd`.

## Scope
- Cableado `flux-operator-mcp serve --read-only` (global personal, no repo).
- ADR-075 Proposed + INDEX atómico.
- Mirror Engram.

## Constraints
- Tofu provisions, GitOps reconciles (ADR-014). Sin `kubectl apply` / `terraform apply` por MCP.
- Secrets SOPS+Teller nunca se imprimen; MCP debe enmascarar (`--mask-secrets` default true).
- `opencode.json` proyecto es managed por `gentle-ai/sdd`; no editar a mano, usar `opencode mcp` CLI.
- Worktree `feat/headscale` con `M apps/headscale/README.md` pre-existente: no tocar.
- No `wt switch/merge`, no push/PR sin orden explícita.

## Checklist
- [ ] T1 — Wire flux-operator-mcp --read-only (global). Route: inline (delegation intentada y fallida, ver Rationale).
- [ ] T2 — Author ADR-075 + INDEX + check-adr.sh green. Route: inline (writer trigger fired, fallback por modelo no disponible).
- [ ] T3 — Mirror Engram + resumen. Route: inline.

## Authorized scope
- T1: `~/.config/opencode/opencode.json` solo vía `opencode mcp add/list`, `~/.kube/config` solo lectura. Cero archivos del repo.
- T2: `docs/adr/075-mcp-servers-policy.md` (nuevo) + `docs/adr/INDEX.md` (una fila + chain si aplica). Nada más.
- Prohibido: `apps/headscale/**`, secretos (`*secret*`, `*credential*`, `.sops.yaml`, `.teller.yaml`), otros ADRs.

## Acceptance criteria
- T1: `opencode mcp list` muestra `flux-operator-mcp` connected, args incluyen `--read-only`, `--mask-secrets` true (default), kubeconfig `/home/aner/.kube/config`.
- T2: `scripts/check-adr.sh` verde, ADR-075 con Title+Status(Date)+Context+Decision+Consequences, Status Proposed, INDEX fila en dominio correcto.
- T3: `mem_save` con topic `odd/mcp-servers-policy/tasks` + decisión `architecture/mcp-policy`.

## Applicable checks
- TDD: OFF. Fuente: sin runner para docs; validación L1-L4 de `docs/guides/testing-and-validation.md` + `AGENTS.md`. Docs = `check-adr.sh`, no RED/GREEN.
- T1: `opencode service status`, `opencode mcp list`, `flux-operator-mcp serve --help` (flags).
- T2: `scripts/check-adr.sh`.

## Rationale / delegation evidence
- Mapping trigger fired (7 ficheros: 053,055,INDEX,074,mcp-server.md,opencode.json x2,mise.toml). Intenté delegar a `athanor-reviewer` para mapping estrecho el 2026-10-13; falló `Model unavailable: opencode/nemotron-3-super-free (ses_ec8f7bc44ffehqvwtIK7IWcWDP)`. Fallback inline flaco y registrado.
- Writer trigger fired para T2 (2 ficheros no triviales: ADR+INDEX). Mismo fallo de modelo, sigo inline mínimo sin reintento en loop.
- Decisión global vs proyecto-local: global personal para no hardcodear `/home/aner/...` en repo portable. Repo solo documenta, no cablea paths de máquina.

## Progress
- 2026-10-13: feature doc creado. Base `ace2dfd [feat/headscale]`, `M apps/headscale/README.md` preservado. Next: T1 service restart + mcp add --global --read-only.

## Verification evidence
- (pendiente T1/T2 outputs)

## Next step
- Ejecutar T1.
