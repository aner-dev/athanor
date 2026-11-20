# Host Shutdown Standard — `safeoff`, never bare `doas poweroff`

**Status:** normative. Applies to the athanor host (single-node k3s + Longhorn)
on every init system (OpenRC today, systemd after the Arch migration).

## Rule

The operator **never** powers the host off with bare `doas poweroff` (nor
`doas reboot`, `shutdown -h now`, or the power button). Every ordinary shutdown
goes through the ordered script:

| Intent | Command | Effect |
| ------ | ------- | ------ |
| End of day, power off | `safeoff` | etcd snapshot → cordon → stop k3s → double `sync` → `poweroff` |
| Reboot for maintenance | `saferestart` then `doas reboot` | same sequence minus poweroff; the `&&` prevents a reboot if the script fails |

`safeoff` and `saferestart` are zsh aliases owned by chezmoi at
`~/.local/share/chezmoi/dot_config/zsh/aliases.zsh`. They invoke
`scripts/safe-poweroff.sh` with `--drain --poweroff` and `--drain --execute`
respectively. `scripts/safe-poweroff.sh` is the implementation SSOT; this
document is the rule SSOT. Do not duplicate the sequence in prose elsewhere.

## Why this is a rule, not a preference

Longhorn/CSI volumes were corrupted after unstructured shutdowns on this host
(19 unsafe events / 448 power cycles measured in `docs/guides/hardware-inventory.md`).
A bare `poweroff` kills the kernel while pods still hold RWO volumes; the
ordered sequence lets k3s release them and flushes the page cache before the
rail drops. The alias removes the need to remember the steps: one command,
same result every time.

## The human gate is mandatory

`safeoff` deliberately keeps the **interactive `doas` prompt** for the root
steps. Confirming those prompts *is* the operator's authorization for each
shutdown. Therefore:

1. **Never** add `NOPASSWD` for these commands, never wrap the alias in a
   timer/cron/service, and never pipe a password into it. An unattended
   poweroff is a security decision that has not been made.
2. **Never** call the script with `--force` for routine shutdowns. `--force`
   exists only for a diagnosed stuck step, and its use must be recorded in the
   ODD log.
3. Plan mode (no flags) is read-only and is the default. `--execute` stops
   after `sync` (host stays up). `--poweroff` is the **only** path that powers
   the host off.

## Single-node behavior (do not "fix" it back)

On this one-node cluster `--drain` does **not** evict pods and does **not** wait
for a pre-stop detach: PDBs can never be satisfied without a second node and
volumes only detach when k3s stops. This is intentional and measured; see
`docs/til/2026-11-20-longhorn-single-node-no-drain.md`. Multi-node behavior is
unchanged. A cordon survives reboot — always run `kubectl uncordon
athanor-node-01` after boot (the script prints this debt).

## Failure contract

A failing step stops the sequence **before poweroff** (`STOPPED (host still
up)`, exit 1). That is success: never bypass it to force a shutdown. Failures
in steps 0-4 leave k3s running; a `sync` failure in step 5 leaves k3s stopped
but the host still up and unpowered. Diagnose using `docs/guides/safe-poweroff-human-guide.md`
§Failure playbook, then retry. Failure modes already seen and fixed: PDB
eviction loop, impossible pre-stop detach wait, `doas` authentication failure.

## Verification after every shutdown/reboot

```
kubectl get nodes
kubectl uncordon athanor-node-01
bash scripts/check-longhorn-health.sh
```

Expect: node `Ready`, zero `faulted` volumes beyond known orphans, snapshots
intact. Save any before/after volume baseline under `$HOME`, never `/tmp` —
`/tmp` is cleared by the reboot.

## Exceptions

- A kernel panic, hardware fault, or host-unresponsive event is not an
  "ordinary shutdown": use whatever recovery is required and document it.
- The disposable k3d validation cluster has its own teardown
  (`k3d cluster delete`); this standard applies to the athanor host only.
- After the Arch/systemd migration, a quiesce unit may call
  `safe-poweroff.sh --quiesce-only --execute` from `ExecStop`, but the actual
  poweroff remains human-triggered.
