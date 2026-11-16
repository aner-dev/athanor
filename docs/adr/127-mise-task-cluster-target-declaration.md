# ADR-127: Cluster Mutation Targets Are Declared, Not Ambient

- **Status:** Proposed
- **Date:** 2026-11-16
- **Deciders:** Aner (operator-authorized; implemented on `fix/mise-cluster-target`)
- **Technical Domain:** Repo tooling — mise task environment / operational safety

## Context

`mise.toml` declared

```toml
[env]
KUBECONFIG = "{{env.HOME}}/.kube/config"
```

in the **global** `[env]` block. mise applies `[env]` over the caller's exports
(the mechanism ADR-118 measured in the other direction: `export BAO_ADDR=…` never
reached `mise run` because `[env]` won). The consequence here was that every task,
and every script a task started, resolved the **live** cluster from the
environment — including when the calling shell was pointed at a disposable k3d
lane.

Measured 2026-11-16 (feature `odd/tasks/mise-cluster-target.md`, L2): a
`CONFORMANCE_CLUSTER=k3d mise run testing:contract` pointed at a lane resolved to
context `athanor`. The only reason no policy was applied was the inline guard in
`scripts/zero-trust-smoke.sh`, written minutes earlier; it read the context,
refused, and contacted no API server. The defect is therefore latent and
symmetric: no task declared its target, and an omission selected production.
T1's inventory shrinks the blast radius to two commands that really mutate
(`mise/tasks/cluster/rotate-unseal:22`, `mise/tasks/radarr/profiles:280`) plus
the indirect path (`testing/contract` runs child scripts), which is why the
remediation is proportionate rather than an audit of history — no lane policy
ever reached the live cluster.

ADR-118 is the precedent for this record existing at all: a change to the
`[env]` block of `mise.toml` is a repo-wide contract change, and ADR-118's
`BAO_ADDR` line required one. This removes a different key from the same block.

## Decision

1. **The repo declares no default cluster.** `[env]` in `mise.toml` carries no
   `KUBECONFIG`.
2. **Live intent is declared per task.** A task that means the live cluster says
   so in its own `[tasks."<name>".env]` block with its own `KUBECONFIG`. The
   declaration is anchored on the exact task name, so one task's declaration
   never covers another's omission.
3. **Lane intent stays inside the lane script.** `mise/tasks/k3d/*` keeps pinning
   its own kubeconfig inside its process before it runs anything; that is a
   declaration, not an inherited default.
4. **Scripts that mutate a cluster verify their target before the verb.**
   `scripts/cluster-target-guard.sh --expect lane|<context>` is the one guard;
   `--selftest` proves both directions with a stub `kubectl` and no cluster.
   A glob is not a target (`--expect 'k3d-*'` is a usage error): the declaration
   is typed by a human, and a stray `*` widens a mutation's reach.
5. **A SIGNAL reports the omission.** `scripts/check-cluster-target.sh` lists
   every mutation verb (`kubectl apply|delete|patch|scale|create`,
   `flux reconcile|suspend`, `helm upgrade|install|uninstall`) under `scripts/`
   and `mise/tasks/` with no declaration, as `file:lineno`, against
   `scripts/check-cluster-target-baseline.txt`. It is `continue-on-error` in CI
   until a recorded streak of "NEW 0, stale 0" promotes it to a GATE.
6. **Host scope, authorized and executed:** the host-level declaration in
   `~/.config/mise/config.toml` (SSOT outside this repo,
   `~/sysadmin/configs/mise-config.toml`) had its KUBECONFIG line removed under
   the same authorized scope (rest preserved, rollback = re-add the line);
   verified `mise env --json` reports no KUBECONFIG. What this decision removes
   is ambient authority at both levels, repo and host.

## Consequences

- **Fail-closed by default.** A task with a cluster verb and no declaration now
  resolves its target from the caller's environment (or kubectl's own loading
  rules), and the SIGNAL names the file. That is worse in appearance — the target
  depends on the caller — and better in fact: the caller's choice is visible and
  attributable instead of repo-imposed and invisible.
- **ADR-118 is untouched.** Its `BAO_ADDR` default is orthogonal and stays
  Accepted. One of its rejected options is corrected here without editing that
  record (ADR-053 §3): it dismissed "per-task env override" as unavailable in
  mise, and `[tasks."<name>".env]` is exactly what decisions 2 uses. Its decision
  stands; the reason given for rejecting the alternative does not.
- **CI gains one SIGNAL job** (`cluster-target-signal`) that cannot block a PR by
  construction. Promotion is a recorded condition, not an edit someone makes when
  the signal gets noisy — and a stale baseline entry is itself a failure, so the
  baseline cannot become permanent amnesty.
- **Workstation shells are clean.** The host KUBECONFIG line was removed, so
  interactive `mise` calls no longer inherit a live target; only tasks that
  declare their own target set one for their own process.
- **Reversal cost is one ADR.** Restoring the global default (or replacing this
  contract with another) means a new record superseding this one; the per-task
  blocks become redundant, not contradictory.

## Considered Options

- **Keep the global default and document the hazard** — rejected. The hazard was
  already documented (`mise/tasks/k3d/up:103` records that its self-export keeps
  "the ambient/prod" from winning) and documentation did not stop the near miss.
- **Write a guard per script, no shared helper** — rejected. Two hand-written
  guards already existed and were already drifting; a third copy is the same
  defect one level up.
- **Audit history for a mutation that reached the live cluster** — rejected per
  L2. The evidence shows none (`kubectl get cnp,ccnp -A` on the live cluster has
  no lane scratch policy); declare + guard + signal is the proportional
  remediation.
- **Per-task declarations alone, no shared guard** — rejected. It fixes the
  tasks that remember and leaves the omission undetected, which is the defect.

## Related ADRs

- ADR-118 (mise `[env]` `BAO_ADDR` route default; Accepted) — the precedent that
  a change to mise's `[env]` metadata is recorded.
- ADR-005 (Version Pinning with Mise; Accepted) — same axis: mise config is a
  repo-declared contract, not a workstation habit.
- ADR-099 (Persistent Rootful Socket for K3D Validation; Proposed) — the lane
  whose isolation this declaration protects.
- ADR-053 (Lifecycle; Accepted) and ADR-055 (Governance; Proposed) — this record
  follows §2 (INDEX row + in-file links) and §3 (immutable Context/Decision).