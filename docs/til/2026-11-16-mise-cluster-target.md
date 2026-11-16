# A mutation's target was decided by the environment, not by the caller

**Date:** 2026-11-16
**Context:** `mise.toml` declared `KUBECONFIG = "{{env.HOME}}/.kube/config"` in
the **global** `[env]` block. Feature, inventory and specs: `odd/tasks/mise-cluster-target.md`
(T1–S4); this note is the doctrine half (S5), and
`docs/adr/127-mise-task-cluster-target-declaration.md` is its decision record.

## The defect

`mise run <task>` applies `[env]` over the caller's exports, so every script a
task started resolved the **live** cluster from the environment — including when
the shell that ran it was pointed at a disposable lane. The target of a mutation
was not a decision the caller made; it was a default the repo had set on their
behalf.

The blast radius was narrower than the shape suggests (T1 found two commands that
really mutate, and every k3d task already pins its own kubeconfig inside its own
process). The shape is the part worth remembering: **an omission selected
production**, silently, and nothing in the repo said so. Any script written later
inherited the same authority without ever choosing it.

## The measurement (near miss, 2026-11-16)

`CONFORMANCE_CLUSTER=k3d mise run testing:contract`, run against a k3d lane,
resolved to context `athanor` — the live cluster. What stopped it was the inline
guard in `scripts/zero-trust-smoke.sh`, written minutes earlier: it read the
current context, saw it was not `k3d-*`, and refused. Nothing was applied,
created or deleted; no API server was contacted by the refused command.

Two conclusions, both from that one reading:

- **The failure was silent, not loud.** No error, no wrong-looking output —
  the run simply had the wrong cluster in its environment, and would have
  mutated it with a perfectly green exit.
- **The guard was the only thing in the path.** That is precisely why the next
  script written without one would have been the incident, and why "be careful"
  was never the fix.

## The remedy

1. **No repo-level default.** `[env]` in `mise.toml` no longer declares
   `KUBECONFIG`. The host-level declaration was also removed under the same
   authorized scope (`~/.config/mise/config.toml` + SSOT
   `~/sysadmin/configs/mise-config.toml`, KUBECONFIG line deleted, rest
   preserved) — verified: `mise env --json` reports no KUBECONFIG. What the
   repo can decide is that it adds no ambient authority of its own.
2. **Intent per task.** A task that means the live cluster says so in its own
   `[tasks."<name>".env]` block, with its own `KUBECONFIG`; a lane task keeps
   pinning its lane inside its script, exactly as `mise/tasks/k3d/*` already did.
3. **One shared guard for scripts:** `scripts/cluster-target-guard.sh --expect lane|<context>`.
   It asks one question — is the cluster this kubeconfig points at the one this
   caller declared? — and refuses otherwise, naming both contexts; `--selftest`
   proves both directions against a stub `kubectl`, with no cluster. It folds the
   two hand-written guards (`zero-trust-smoke.sh`, `gateway-l7-k3d-repro.sh`) into
   one helper instead of adding a third copy.
4. **A SIGNAL for the file nobody has written yet:**
   `scripts/check-cluster-target.sh` reports every mutation verb
   (`kubectl apply|delete|patch|scale|create`, `flux reconcile|suspend`,
   `helm upgrade|install|uninstall`) under `scripts/` and `mise/tasks/` that has no
   declaration, as `file:lineno`, against the recorded
   `scripts/check-cluster-target-baseline.txt`. It stays a SIGNAL until a streak of
   "NEW 0, stale 0" earns it a GATE (`docs/conventions/ci-workflow-standard.md`).

## Transferable rules

- A default that decides **which system you touch** is authority, not
  convenience. Declare it at the call site, or do not set it at all.
- When the failure mode is "the wrong production cluster", fail closed: a
  refusal that names both contexts is cheaper than any audit of what might have
  been applied.
- If one check is all that stands between a typo and production, that check is
  load-bearing: give it a self-test, a shared implementation, and a baseline — a
  lone hand-written guard is a coincidence waiting for the next script.
- Declare the target, then verify the declaration mechanically. A convention
  nobody computes is the same cache-by-hand as an index nobody checks.