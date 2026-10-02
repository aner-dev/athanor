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
- **Worktrees are human-only.** Never run `wt switch`, `wt merge`, `wt remove`,
  or `git worktree` commands. Work inside the worktree the user provides.


## Skill Loading

Skills are loaded on demand. The `<available_skills>` block in the *system prompt* is authoritative.

**Repo-specific skills** live in `.opencode/skills/`. Load the matching `SKILL.md` BEFORE starting work when the task matches.

| Action | Skill |
|--------|-------|
| Design or modify a CiliumNetworkPolicy | `design-cilium-policy` |
| Create a new skill | `skill-creator` |
| _Add rows as skills are created_ | |

**Global skills** (Gentle-AI ecosystem) are available automatically via the orchestrator. Do not duplicate them here.


## References

### ADRs
The full index lives at `docs/adr/INDEX.md`. Domains:
- **GitOps & Repository:** 001, 005, 007, 010, 030, 031, 038, 045
- **Networking (Cilium):** 011, 022, 025, 026, 027, 037, 040, 041, 042, 044, 049, 050
- **Storage:** 004, 012, 023, 039
- **Security & Secrets:** 017, 018, 019, 021, 028, 029, 032, 035, 048
- **Observability:** 016, 024, 036, 051, 052
- **S3 / RustFS:** 034, 035, 047, 052

Read the relevant ADRs before proposing architectural changes.

### Other References
- **Conventions:** `docs/conventions/` — naming, labels, file structure, manifest patterns.
- **Guides:** `docs/guides/` — operational procedures (networking, secrets, storage, CI).
- **TILs:** `docs/til/` — non-obvious learnings and gotchas.
