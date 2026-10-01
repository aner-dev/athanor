# Homelab — Agent Guidelines

## Purpose

GitOps-managed Kubernetes cluster. Declarative infrastructure only. No application code lives in this repository.

## Context

Single-node homelab. No SLA, no on-call, no production traffic.

## Repository Layout

| Path | Contents |
|------|----------|
| `apps/` | Workloads (HelmRelease + Kustomize per service) |
| `clusters/` | Flux entrypoints, sources, bootstrap layers |
| `infrastructure/` | Shared platform pieces (CRDs, controllers, configs) |
| `tofu/` | OpenTofu provisioning (bootstrap, OpenBao, Forgejo) |
| `docs/` | ADRs, conventions, guides, TILs |
| `mirrors/` | HTTP mirror configs for external resources |
| `scripts/` | Operational helpers |
| `tests/` | Smoke tests and validation manifests |

## Non-Negotiable Constraints

- **Tofu provisions, GitOps reconciles.** Never manage the same resource from both.
- **Secrets:** SOPS + Teller. Never print values. Never read `.sops.yaml`, `.teller.yaml`, or any file matching `*secret*`, `*credential*`, `*key*`.
- **Labels:** Kustomization is SSOT. Never duplicate label declarations in resources (ADR-045).
- **Cilium:** Namespace-prefixed matchLabels mandatory (ADR-040).
- **Buckets:** 4-bucket taxonomy (`athanor-backups`, `athanor-vault`, `athanor-media`, `athanor-public`) (ADR-047).
- **Paths:** Follow ADR-007 pathing convention for all IaC resources.

## Validation Commands

| Change in | Command |
|-----------|---------|
| `apps/<name>/` | `kustomize build apps/<name>/production` |
| `tofu/<module>/` | `cd tofu/<module> && tofu validate` |
| `clusters/athanor/` | `flux build kustomization <name> --path ./clusters/athanor` |
| Any YAML manifest | `kubeconform -strict <file>` |
| Cilium policies | `kubectl apply --dry-run=server -f <file>` (cluster must be reachable) |

## Operating Boundaries

- **Inspect before mutating.** Read the relevant manifests, explain the change, then edit.
- **Never apply, reconcile, or commit.** Prepare changes for user review only. `kubectl apply`, `flux reconcile`, `tofu apply`, and `git commit` are human decisions.
- **Stay inside this repo.** Outside paths only when explicitly named by the user, and read-only unless requested otherwise.
- **Ask before destructive operations.** Any command that deletes, prunes, or overwrites requires explicit user confirmation.

### Worktree Policy

- **Human-only**: `wt switch --create`, `wt merge`, `wt remove`. These operations change repository topology and are the user's decision.
- **Agent-allowed**: Commits, pushes, PR creation inside an existing worktree.
- **Isolation**: If you need a new worktree, ask the user. Do not run `wt switch` or any command that alters the repository's worktree topology.

## Skill Loading

Skills are loaded on demand. The `<available_skills>` block in the system prompt is authoritative.

**Repo-specific skills** live in `.opencode/skills/`. Load the matching `SKILL.md` BEFORE starting work when the task matches.

| Action | Skill |
|--------|-------|
| Design or modify a CiliumNetworkPolicy | `design-cilium-policy` |
| Create a new skill | `skill-creator` |
| _Add rows as skills are created_ | |

**Global skills** (Gentle-AI ecosystem) are available automatically via the orchestrator. Do not duplicate them here.

## Ecosystem References

- **ADRs:** `docs/adr/README.md` — read relevant ADRs before proposing architectural changes.
- **Conventions:** `docs/conventions/` — naming, labels, file structure, manifest patterns.
- **Guides:** `docs/guides/` — operational procedures (networking, secrets, storage, CI).
- **TILs:** `docs/til/` — non-obvious learnings and gotchas.

## Nested AGENTS.md

A subtree may add a nested `AGENTS.md` only when its rules genuinely diverge from this file.

On conflict, the nearest file to the edited path wins. Explicit user instructions in chat override everything.
