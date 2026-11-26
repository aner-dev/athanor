---
name: safe-poweroff
description: "Trigger: safe poweroff, structured shutdown, safe reboot. Audit-only guidance for ordered k3s/Longhorn shutdown; never power off without an explicit token."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# Safe Poweroff

Runtime contract for advising on the ordered shutdown of the single-node k3s +
Longhorn host. Produces a verdict and exact commands; the script owns the order.

## Activation Contract

Use for shutdown, reboot, quiesce, or post-boot questions, and before any agent
touches host power. Read `../../../docs/guides/node-maintenance.md` and
`../../../docs/guides/safe-poweroff-human-guide.md` first. One host, one
operation per run.

## Hard Rules

- Never poweroff without an explicit operator token for that exact operation.
  Return commands; this skill does not invoke them. Audit-only, zero mutations.
- `--execute` stops after sync with the host up; only `--poweroff` powers off.
  Never imply one from the other.
- Single node: skip eviction and the pre-stop detach wait. PDBs block forever;
  detach happens when k3s stops and is verified post-boot.
- Fail-closed is success: exit `1` = host still up, exit `2` = nothing mutated.
  Do not add `--force` to make a check green.
- Baselines go under `$HOME`, never `/tmp` (reboot clears it). Never print
  secret values, SOPS content, or live `Secret` `.data`.

## Decision Gates

| Goal | Shape |
|---|---|
| Inspect | `scripts/safe-poweroff.sh --drain` (plan, read-only) |
| Reboot | `--drain --execute`, then operator runs `doas reboot` |
| Shutdown | `--drain --poweroff` |
| Arch hook | `--quiesce-only --execute`; systemd stops k3s |

## Execution Steps

1. Preflight read-only: node count (`kubectl get nodes -o name`), health
   (`scripts/check-longhorn-health.sh`), PDB blockers (`kubectl get pdb -A`),
   and an `$HOME` baseline path. Confirm the two single-node fixes are present.
2. Dry-run: `scripts/safe-poweroff.sh --drain`; inspect the printed steps and
   the single-node skip lines before recommending any execution flag.
3. Execute only under the explicit token: reboot uses `--drain --execute`
   (host up) plus `doas reboot`; shutdown uses `--drain --poweroff`; the systemd
   hook uses `--quiesce-only --execute`. Without the token, stop after step 2.
4. Verify post-boot: node `Ready` with `spec.unschedulable` absent (the single-node
   default cordons nothing; a cordoned shutdown — `--cordon` or a multi-node cluster —
   owes an explicit `kubectl uncordon`), volumes
   attached/healthy, faulted count compared with the `$HOME` baseline, class
   labels/jobs/snapshots intact. Record command + observed output.

## Output Contract

Return the chosen shape, exit code, and a verdict table:
`| Check | Verdict (OK / FAIL-CLOSED / UNKNOWN) | Evidence (command + observed output) |`.
Include the post-boot diff, baseline path, and open questions. Never call a
plan output "verified".

## References

- `../../../docs/guides/node-maintenance.md` — host lifecycle and systemd unit.
- `../../../docs/guides/safe-poweroff-human-guide.md` — decisions and recovery.
- `../../../docs/til/2026-11-20-longhorn-single-node-no-drain.md` — measured fixes.
- `../../../docs/research/postmortem-2026-11-18-longhorn-plane.md` — incident proof.
