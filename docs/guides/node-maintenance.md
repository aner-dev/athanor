# Node Maintenance & Recovery Guide

Lifecycle operations for the single node in the `athanor` cluster, in the order
they are actually used: **§1 daily power-off** (the operation with a history of
damage), **§2 safe reboot**, then **§3 init-system state** (OpenRC today,
systemd after the Arch migration), **§4 post-boot verification**, and only then
the rarer hardware procedures: **§5 removing a node**, **§6 reusing a node
name**.

Storage rules (class choice, backup lanes, retention) live in
[storage management](storage-management.md) — this guide owns the host
lifecycle, and never restates a storage rule.

## 1. Daily power-off — an ordered shutdown, not `doas poweroff`

### 1.1 Why the bare command is the wrong tool on this host

A Longhorn replica is a sparse `volume.img` on the **host** filesystem, so a
host filesystem that was not shut down in order is a replica that was not shut
down in order ([storage filesystem features](storage-filesystem-native-features.md)
§3). This is not theoretical here: the 2026-10-07 audit recorded **19 unsafe
shutdowns over 448 power cycles** on the boot NVMe
([hardware inventory](hardware-inventory.md), SSD row) — a rate a single-node
Longhorn host cannot afford, because a damaged replica has nowhere to rebuild
from.

What `doas poweroff` gives k3s today on OpenRC: the init system stops services
in reverse dependency order, and the `k3s` init script (`supervise-daemon`) has
**no `stop()` hook**, so k3s receives a plain `SIGTERM` and unwinds on its own.
Nothing in that path:

- tells the API server to stop scheduling new pods on the node (no cordon);
- evicts pods while the API server is still alive (no drain);
- waits until Longhorn reports every volume `detached`;
- syncs the page cache after the engine released its buffers;
- snapshots the datastore before the shutdown.

Every one of those is a step that makes the difference between "the engine
flushed and we waited" and "the rail dropped during the flush window". They are
also absent from any other shutdown entry point: `shutdown -h now` from a TTY,
an ACPI power-button press, or a crash bypass a shell script entirely — which
is why §3 exists and why the script is not the whole answer.

### 1.2 The script

`scripts/safe-poweroff.sh` performs the ordered sequence and **defaults to a
read-only plan**; nothing is mutated until `--execute` or `--poweroff` is on the
command line.

```bash
scripts/safe-poweroff.sh                      # plan only (read-only, safe anytime)
scripts/safe-poweroff.sh --drain              # plan the drain variant
scripts/safe-poweroff.sh --drain --poweroff   # the real daily shutdown
scripts/safe-poweroff.sh --drain --execute    # same, but stop short of poweroff
```

| Step | Action | Why it is in that position |
|---|---|---|
| 0 | preflight: tools, init backend, `kubectl get node` | Fail-closed **before** anything is touched: missing `kubectl`, no init backend, or an unreachable API stops at exit `2` with the host untouched |
| 1 | `k3s etcd-snapshot save --name pre-shutdown-<ts>` | Datastore recoverable before anything stops. Best-effort with a loud warning: a non-etcd datastore (k3s default sqlite/kine) answers "etcd disabled" and the run continues — a recovery gap must not leave the host half-shutdown |
| 2 | Flux note (printed, never executed) | This script never suspends Flux. A suspension left behind after boot needs a manual resume, so quiescing GitOps stays a deliberate human act |
| 3 | `kubectl cordon`, optional `--drain`, wait for `detached` | New pods stop arriving, then volumes detach **while the API server is still up** — the only window in which a detach can be observed and waited on |
| 4 | `rc-service k3s stop` (OpenRC) / `systemctl stop k3s` (systemd), then wait for the process to exit | Bounded by `--timeout`. The script refuses to continue while k3s is still running: powering off mid-unwind is exactly the corruption case |
| 5 | `sync`, settle, `sync` | Flush the page cache the engine just released, still before the rail drops |
| 6 | `doas poweroff` — **only** with `--poweroff` | The destructive step is never implied by anything else |

Flags: `--poweroff` (execute, end with poweroff), `--execute` (execute, stop
after the sync), `--drain`, `--no-cordon`, `--skip-etcd-snapshot`,
`--quiesce-only` (steps 0–3 only, k3s left running — the shape a systemd
`ExecStop` hook calls, §3), `--timeout <seconds>` (default 180), `--force`
(continue past a failed check; never the default), `--help`.
Environment: `SHUTDOWN_NODE` (default `athanor-node-01`), `LONGHORN_NAMESPACE`
(default `longhorn-system`), `SHUTDOWN_TIMEOUT`.

Exit codes: `0` plan printed or sequence completed, `1` a step failed and the
run stopped **with the host still up**, `2` usage or preflight failure with
nothing mutated.

### 1.3 Single-node drain: what `--drain` really does

There is one node, so drain has nowhere to migrate to. With `--drain` the pods
are **terminated**, not moved: every workload is down until the node boots
again, and Longhorn can then be observed detaching while the API server is
alive. That is the maximum-safety daily invocation.

Without `--drain`, nothing evicts the pods, so volumes stay `attached` until
step 4 stops k3s — the script says so instead of burning the timeout on a wait
that cannot succeed.

**A cordon survives a reboot.** The node object keeps `unschedulable=true`, so
after the next boot nothing schedules until you run the `kubectl uncordon
athanor-node-01` the script prints. Skip the cordon (`--no-cordon`) only if a
forgotten uncordon is the bigger risk for you.

### 1.4 What the script does not do

Not a UPS: an actual power cut still takes the rail down mid-flight (see the
UPS recommendation in [hardware inventory](hardware-inventory.md)). Not a
backup: it snapshots the datastore, not the volumes. Not a GitOps action: Flux
is never mutated. And not yet a hook: as of this writing nothing invokes it
automatically, so it is only as good as the habit of calling it (§3).

## 2. Safe reboot

The same ordered shutdown, minus the poweroff, then reboot by hand. This is the
procedure referenced from
[storage filesystem features](storage-filesystem-native-features.md) §3.

```bash
scripts/safe-poweroff.sh --drain --execute   # cordon, drain, detach wait, stop k3s, sync
doas reboot
```

After the boot completes, run the checks in §4 — in particular the uncordon,
which is not optional.

## 3. Init system: OpenRC today, systemd after the Arch migration

The script works under both init systems (it detects `rc-service` +
`/etc/init.d/k3s`, else `systemctl`), and that is deliberate: the migration to
Arch is days away and the shutdown gap is a daily risk today.

**OpenRC (current).** There is no `.stop` hook for k3s in this repository, and
the init script lives on the host (`/etc/init.d/k3s`), outside the repo. A
host-side hook that calls `scripts/safe-poweroff.sh --drain --quiesce-only`
before the service stops would extend the protection to `shutdown -h now` and
the ACPI power button; it is a host change, so it is not made here.

**systemd (Arch, target state).** systemd orders only what units *declare*, so
switching init systems alone changes nothing about the shutdown order above.
Two pieces make it automatic on Arch:

```ini
# /etc/systemd/system/k3s-quiesce.service   (TARGET STATE — not applied yet)
[Unit]
Description=Quiesce k3s and detach Longhorn volumes before shutdown
DefaultDependencies=no
Requires=k3s.service
After=k3s.service network-online.target
Before=shutdown.target reboot.target halt.target
Conflicts=shutdown.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/true
# Steps 0-3 of safe-poweroff.sh: preflight, snapshot, cordon, drain, detach wait.
ExecStop=/usr/local/bin/k3s-quiesce
TimeoutStopSec=180

[Install]
WantedBy=multi-user.target
```

```sh
# /usr/local/bin/k3s-quiesce  (TARGET STATE)
#!/bin/sh
exec /home/aner/workspaces/homelab/scripts/safe-poweroff.sh --drain --quiesce-only --execute
```

Why this shape:

- **`Before=shutdown.target` + `Conflicts=shutdown.target`** is what makes it a
  shutdown hook: reaching `shutdown.target` stops this unit, and its `ExecStop`
  runs while the API server is still up.
- **`After=k3s.service`** at start means it stops **before** k3s at shutdown
  (systemd stops in reverse start order), so the quiesce runs first and systemd
  then stops k3s itself. Stopping k3s from inside its own shutdown hook would
  recurse, which is exactly why `--quiesce-only` exists.
- **`TimeoutStopSec=180`** must be at least the script's `--timeout`, otherwise
  systemd kills the detach wait and the host goes down with volumes attached.

A `k3s.service` drop-in with a custom `ExecStop` is the tempting alternative and
the wrong one: it would also drain the node on a manual `systemctl restart k3s`,
turning an ordinary maintenance restart into a cluster-wide outage.

**Kubelet `GracefulNodeShutdown` is not a substitute.** It reacts to the
systemd shutdown signal and terminates pods with a grace period; it does not
cordon, does not wait for Longhorn to report `detached`, and says nothing about
the page cache. Enable it if the migration makes it cheap, but it does not
replace the hook.

## 4. Post-boot verification

```bash
kubectl get nodes                                  # Ready, and NOT SchedulingDisabled
kubectl uncordon athanor-node-01                   # required after any cordoned shutdown
rc-service k3s status                              # OpenRC; systemctl is-active k3s on Arch
kubectl -n longhorn-system get volumes.longhorn.io \
  -o custom-columns='NAME:.metadata.name,STATE:.status.state,ROBUSTNESS:.status.robustness'
scripts/check-longhorn-health.sh                   # FAULTED / UNSCHEDULABLE / HEADROOM-LOW
```

A volume that reports `faulted` after a boot is the incident class this guide
exists to avoid: capture the volume name and the node's SMART counters
(`smartctl -A /dev/nvme0`) before touching anything, then follow
[storage management](storage-management.md) for the recovery path.

## 5. Removing a Node from the Cluster

Follow these steps to safely remove a node without risking data corruption on
Longhorn volumes.

### Prerequisites

- Ensure all workloads are migrated (multi-node only — this cluster has one
  node, so removal is a rebuild, not a migration).
- Verify that no "Last Replicas" exist on this node if it's the only one.

### Procedure

1. **Disable scheduling:** in the Longhorn UI (Node tab), select the node and
   set `Scheduling` to `Disable`.
2. **Evict replicas:** select `Evict Replicas` to move data to other available
   nodes.
3. **Detach volumes:** ensure all volumes on the node are in a `Detached` state
   (`scripts/safe-poweroff.sh --drain --quiesce-only --execute` performs this
   and the detach wait).
4. **Delete via Kubernetes:**

   ```bash
   kubectl delete node athanor-node-01
   ```

> Note: Longhorn detects the deletion and cleans up its internal registry.

## 6. Reusing a Node Name (Hardware Replacement)

Use this procedure if you are replacing the motherboard/CPU or reinstalling the
OS but keeping the same hostname.

### The "Stale Disk" Issue

- Longhorn identifies disks by a unique ID.
- If you reinstall the OS or change the physical disk while keeping the same
  node name, Longhorn sees the new disk as "Unknown" or "Orphaned".

### Procedure

1. **Clean the old metadata:** before adding the new node to the cluster, delete
   the old node object from the Longhorn UI.
2. **Remove original disks:** in the Node tab, delete the entries for the "old"
   disks that no longer exist physically.
3. **Add new disks:** once the new node (with the same name) joins the cluster,
   go to Nodes > Edit Node and Disks and add the new paths (e.g.
   `/var/lib/longhorn`).
4. **Rebuild replicas:** Longhorn synchronizes data to the new disk from
   existing replicas.

> **CAUTION** — on a single-node cluster, replacing the disk without a backup
> loses the data. Verify Longhorn backups in external storage before these
> steps. The migration window itself (LUKS header, image, datastore) is in
> [Arch reinstall plan](arch-reinstall-plan.md) §1–§2.
