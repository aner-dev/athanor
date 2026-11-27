# Safe power-off on the single-node k3s + Longhorn host

Use this page before shutting down or rebooting `athanor-node-01`. The answer first: **never type a bare `doas poweroff`**. Run `scripts/safe-poweroff.sh`, read its plan, then choose one execution command below. This page owns the decision and the recovery; [node maintenance](node-maintenance.md) owns the host mechanics, and [storage management](storage-management.md) owns volume recovery.

## Quick path

1. Plan (always read-only): `scripts/safe-poweroff.sh --drain`.
2. Pick exactly one execution line from the decision table. A reboot needs a second, separate command.
3. After boot, run the post-boot checks. No cycle is "verified" until those checks pass.

## Mental model

### Why bare `doas poweroff` is the enemy

A Longhorn replica is a sparse `volume.img` on the **host** filesystem. A host that was not shut down in order is a replica that was not shut down in order. This is measured risk here, not theory: 19 unsafe shutdowns over 448 power cycles on the boot NVMe ([hardware inventory](hardware-inventory.md)).

On OpenRC today the `k3s` init script has no `stop()` hook. A bare `poweroff` hands the ordering to the init system, which cannot know Longhorn's state: it does not cordon the node, does not wait for volumes to detach, does not sync the page cache after the engine releases its buffers, and does not snapshot the datastore. The rail can drop inside the flush window. Switching to systemd changes nothing by itself — systemd orders only what a unit declares.

### What single-node changes

There is no second node to migrate pods to. A `PDB` with `minAvailable: 1` or `maxUnavailable: 1` (`blocky`, `instance-manager`) can **never** be satisfied, so eviction loops until the global timeout (measured: 3 minutes). The current script therefore detects one node and skips eviction and the pre-stop detach wait. Volumes stay attached until k3s stops; detachment is verified **after boot**, not waited for before the stop. The cordon is skipped for the same reason: `unschedulable` lives on the node object and survives the reboot, so a forgotten `uncordon` brings the cluster back with nothing schedulable (measured 2026-11-26, and the same chain fired on 2026-11-23). Pass `--cordon` on a single node only if you want the old behaviour and will remember the undo.

Read the two measured bugs in the [TIL](../til/2026-11-20-longhorn-single-node-no-drain.md) if a run ever shows a PDB loop or a detach timeout again.

## One-page decision table

| Situation | Command (one line, zsh-safe) | What happens | Next action |
|---|---|---|---|
| Unsure / daily safety check | `scripts/safe-poweroff.sh --drain` | Plan only: prints every step, changes nothing | Choose a row below |
| Daily shutdown | `scripts/safe-poweroff.sh --drain --poweroff` | Snapshot, skip single-node cordon and eviction/wait, stop k3s, sync, then power off | After boot: post-boot checks |
| Reboot | `scripts/safe-poweroff.sh --drain --execute` | Same sequence but stops after the sync; host stays up | Only after exit `0`, run `doas reboot`, then post-boot checks |
| Arch hook shape | `scripts/safe-poweroff.sh --drain --quiesce-only --execute` | Preflight/snapshot/cordon only, with the API still up; no k3s stop and no poweroff | Used by the systemd unit in [node maintenance](node-maintenance.md) §3 |
| Never for daily use | `doas poweroff` | No cordon, no detach observation, no ordered sync | Replace it with one of the rows above |

`--poweroff` is the **only** destructive flag. `--execute` deliberately stops before poweroff. Do not add `--force` to silence a failed check. On a single node the cordon is skipped by default; `--cordon` forces it back on and the post-boot `uncordon` then becomes yours to remember.

## What success looks like

- Plan run exits `0` and prints `[plan]` lines; nothing was cordoned, stopped, synced, or powered off.
- Execute run exits `0`: k3s is stopped, two `sync` passes completed, and the host is still up if you used `--execute`. A slow `doas rc-service k3s stop` (measured 3m6s) is not a failure by itself; continuing with k3s still running is.
- Exit `1` means **STOPPED (host still up)** — a correct fail-closed refusal, not a broken host. Exit `2` means usage or preflight failure with nothing mutated. Investigate; do not retry with `--force`.
- Post-boot (measured 2026-11-20): node `Ready`, 29 volumes attached healthy, 0 real-volume corruption, 18 class labels + 4 class jobs + 7 snapshots intact. The one `faulted` volume, `pvc-2ac3eeb9…`, was a pre-existing `Released` orphan from geocode/nominatim.
- Baselines live in `$HOME` (for example `$HOME/longhorn-volumes-preboot.txt`), never in `/tmp`: the reboot clears `/tmp`, which is how the first baseline was lost.

## Post-boot verification

Run these one at a time. Each is a single command; none needs a heredoc or a multi-line paste.

1. `kubectl get nodes` — `Ready`, and not `SchedulingDisabled` after step 2.
2. `kubectl uncordon athanor-node-01` — only if a cordon actually happened (`--cordon`, or a multi-node cluster). The single-node default cordons nothing, and the script says so rather than printing a reminder for a debt it did not incur.
3. `rc-service k3s status` on OpenRC, or `systemctl is-active k3s` on Arch — the service is back.
4. `kubectl -n longhorn-system get volumes.longhorn.io -o custom-columns='NAME:.metadata.name,STATE:.status.state,ROBUSTNESS:.status.robustness'` — real volumes attached and healthy.
5. `scripts/check-longhorn-health.sh` — no `FAULTED`, `UNSCHEDULABLE`, or `HEADROOM-LOW` beyond the known orphan.
6. `kubectl -n longhorn-system get recurringjobs` — the 4 class jobs are present.
7. `doas k3s etcd-snapshot ls` — the step-1 snapshot exists (that step is best-effort; verify it, do not assume it).
8. `kubectl -n longhorn-system get volumes.longhorn.io -o custom-columns='NAME:.metadata.name,STATE:.status.state,ROBUSTNESS:.status.robustness' > "$HOME/longhorn-volumes-postboot.txt"` then `diff "$HOME/longhorn-volumes-preboot.txt" "$HOME/longhorn-volumes-postboot.txt"` — compare against the baseline you saved before the shutdown in `$HOME`.

The full incident timeline and the three-attempt reboot proof are in the [postmortem](../research/postmortem-2026-11-18-longhorn-plane.md) §9.

## Failure playbook

| Symptom | What it means | What to do |
|---|---|---|
| PDB / eviction loop, ~3m then `STOPPED (host still up)` | The script predates the single-node fix or is applying the multi-node shape | Stay up. Re-run the plan and confirm the line "single node: skipping eviction". Do not wait it out and do not use `--force`. |
| `waiting for detach` until `--timeout` (measured 180s) | A pre-stop detach wait cannot succeed when nothing was evicted | Same: host is still up. Confirm the plan says "no pre-stop detach wait"; upgrade the script, then re-run. Detach is verified after boot. |
| `doas` authentication fails at a root step | That root step did not run; the sequence stopped before poweroff | Stay at an interactive terminal. Check with `doas true` and inspect the rules with `doas -L`. Never paste a password into a script, never store one, and do not add `NOPASSWD` just to make the run green. |
| A volume is `faulted` after boot | Could be new damage or the known orphan | Compare with the `$HOME` baseline first. If it is only `pvc-2ac3eeb9…` (`Released`, geocode/nominatim), it predates the cycle. Capture the volume name and `smartctl -A /dev/nvme0` before touching anything, then follow the recovery path in [storage management](storage-management.md). Do not delete the volume to make the count zero. |

## Should this be automatic?

**Not today.** The tradeoff is real: unattended poweroff needs `NOPASSWD doas`, which turns any process able to invoke the alias into root. That is a security decision, not a documentation default.

- **Now:** keep it interactive. `alias safeoff='$HOME/workspaces/homelab/scripts/safe-poweroff.sh --drain --poweroff'` (point the path at the checkout you use; check it with `alias safeoff`). For reboots use `alias saferestart='$HOME/workspaces/homelab/scripts/safe-poweroff.sh --drain --execute'` and then type `doas reboot` yourself.
- **After the Arch migration:** wire the quiesce unit from [node maintenance](node-maintenance.md) §3 to a systemd timer so the API-up quiesce happens in order; keep the actual poweroff human-triggered.
- **Never unattended until N verified cycles.** N is a number the operator writes down before enabling it; the 2026-11-20 loop had three attempts but only one clean post-boot verification, and aborted attempts do not count.
