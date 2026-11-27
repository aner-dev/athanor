# Arch reinstall — manual runbook (PENDING, user-executed)

Tags: host, arch-migration, backup, luks, manual-odD, pending
Status: PENDING — nothing here executes until the user opens the window.
Owner of every command below: the human, on the node, with sudo. The agent
never runs these (no tty/doas). Precedence: firmware window FIRST (BIOS +
XMP + UMA, OS-agnostic), Arch install SECOND, OS-level config THIRD.
Related: `docs/guides/hardware-inventory.md:89-95` (window items),
`~/sysadmin/odd/tasks/athanor-arch-omarchy.md` (migration track),
Engram `host/kernel-hold-policy` (obs 1400 — kernel choice is load-bearing).

Live layout at authoring (2026-11-04, read-only): LVM on LUKS (`cryptroot`):
`main-root` 118G **78% used**, `main-home` 810G 61% used, swap, tmp;
`/boot` nvme0n1p1 511M 17%; NVMe ~1T. sda–sdh are Longhorn-attached small
disks, not backup targets.

## 0. Verdict on the `.bak` partition idea (read before planning further)

A same-disk `.bak` copy protects against a **botched install**, not against
disk death, and at ~500G+ used it is slow and eats the NVMe you are trying to
free. Better sysadmin approach, in order:

1. **LVM snapshot of root (+ home if extents allow)** — atomic, copy-on-write,
   seconds to take, instant rollback. Strictly superior to a `.bak` partition
   for the botched-install case. Check at execution: free extents
   (`vgs`/`lvs` need sudo); root is 78% — clean first (pacman cache, journal,
   container overlay) or the snapshot has no room to grow. If no extents:
   shrink nothing, skip to (2) and accept slower rollback.
2. **External USB full-disk image** (`dd`/`rescuezilla`, compressed) — the
   only layer that survives disk death. One-time, kept until Arch is verified
   a full week, then rotated out.
3. **Selective crown-jewel copies off-node** (table §2) — fast to restore
   piecemeal when only one thing breaks.

Do (1)+(2)+(3). Never (3) alone; never `.bak`-partition instead of (1).

## 1. Backup matrix (all to EXTERNAL target — see §4 why)

| # | What (irreplaceable first) | How (human cmd at execution) | Verify |
|---|---|---|---|
| 1 | **LUKS header** (bytes that decrypt everything) | `cryptsetup luksHeaderBackup /dev/<luks-dev> --header-backup-file /mnt/usb/luks-header-$(date +%F).img` | `file` + size ~16M, TWO copies (usb + paper-less second medium) |
| 2 | Worktrees: push ALL branches, list uncommitted | `git status` per worktree under `~/workspaces/`; push or `git stash`; record `wt list` | `git log forgejo/<branch>` visible remotely |
| 3 | `/home` personal data (467G — selective, not blind) | rsync to usb, exclude caches (`~/.cache`, fontconfig, `*/node_modules`, container storage) | `du` reconciliation + spot restores |
| 4 | Explicit package list + pacman cache keeps | `pacman -Qqe > /mnt/usb/pkglist.txt`; keep `linux-7.1.9` + headers pkgs from cache (kernel-hold rollback ammo) | list non-empty, kernel pkgs present |
| 5 | `/etc` essentials (crypttab, fstab, grub, doas.conf, sysctl.d, cron) | versioned copy to usb (never the live secret values beyond what is already there — names review) | diff against fresh install later |
| 6 | k3s etcd snapshot | `k3s etcd-snapshot save` (sudo, pre-shutdown) + copy off-node | `k3s etcd-snapshot ls` shows it; copy checksum |
| 7 | Cluster data: Forgejo DB + registry blobs, OpenBao, Longhorn volumes | Longhorn on-demand S3 backup (`bak` per storage-management §5.3) + Velero/Barman schedules forced run pre-window | backup objects listed in RustFS BEFORE wipe |
| 8 | Dotfiles/sysadmin repo | push `~/sysadmin` clean | remote HEAD matches |
| 9 | Fresh-install inputs: archinstall `config.json` (if Q-B goes that way), new LUKS params record, new header backup POST-format | saved on usb + paper copy of passphrase procedure (ceremony stays human, never in chat) | — |

## 2. Order of operations (the window)

1. Force-run backup schedules (§1.7), verify objects in RustFS.
2. Take LVM snapshots (§0.1). Record VG free extents.
3. LUKS header backup (§1.1) — before ANYTHING touches partitions.
4. Full-disk image to USB (§0.2). Verify (mount image read-only, spot-check).
5. Worktree push inventory (§1.2) + `/home` rsync (§1.3) + pkglist (§1.4).
6. **Firmware window** (BIOS 2.I0→v2P2 via M-FLASH, XMP Profile 1, UMA 4G→1G).
   Reboot, verify (`dmidecode`, `free`, BIOS version). Still on Artix here —
   if anything fails, you fall back to a known-good OS, not an installer.
7. Arch install (decisions Q-A/Q-B below; kernel = `linux-lts`, non-negotiable
   first boot — kernel-hold saga, obs 1400).
8. Restore piecemeal, cluster up, verify a FULL week before rotating the USB
   image out or deleting snapshots.

## 3. Why backups must go external (the RustFS trap)

Velero/Barman/Longhorn-S3 targets all land in RustFS buckets **on this same
NVMe** (`s3://athanor-backups/...`). A disk wipe for reinstall deletes the
backup plane along with the data it protects. Pre-window, the crown jewels
(§1.6–1.7) need a copy that is not on this disk. Post-reinstall, re-seed S3
from the external copies before trusting any schedule again.

## 4. Open questions (decide at execution, not now)

**Q-A: fresh LUKS params — no "re-encrypt" step exists.**
Reinstall = fresh `luksFormat`, so there is no separate re-encryption cost;
the question is only which parameters to format with. Analysis: keep
`aes-xts-plain64` (default, AES-NI makes overhead negligible on the 5600GT);
512-bit key is the boring-safe choice; Argon2id time cost trades unlock delay
for KDF strength — measure on this CPU, don't copy a guide's numbers; enable
discards from day one (`discard` in crypttab + bootloader) so TRIM finally
reaches data (today it stops at `/boot`); take a NEW header backup
post-format; passphrase ceremony stays human-only. Decision: at install time,
record chosen params in this file.

**Q-B: `archinstall` ROI — recommendation: allowed ONLY with saved config.**
For: ~15–60 min saved, scripted/repeatable, kernel selection INCLUDES
`linux-lts` (load-bearing for Cilium — verify the selection screen, do not
assume the default). Against: opaque defaults on LUKS/bootloader/microcode,
and you explicitly want the hard-way repaso. Ruling: interactive archinstall
withOUT a saved `config.json` is forbidden (unrepeatable on the node that
matters most); `config.json` reviewed + versioned in `~/sysadmin` then
archinstall is the best of both; pure-manual remains fully acceptable and is
the fallback if any default looks wrong. The kernel line in the config is the
single most-reviewed line in the file.

## 5. Post-switch operations backlog (NOT part of the window)

Everything below is deliberately deferred until the switch is done and the host
runs Arch/systemd. Nothing here blocks §2, and nothing here may be built on
OpenRC first: each row would otherwise be built twice, once per init system,
and the second build is the one that breaks.

Rule for every row: re-validate against the new host before starting. A plan
written against OpenRC paths (`/etc/user/init.d`) is stale the moment the
switch lands.

| # | Operation | Why it waits for Arch | Owner | Reference |
| - | --------- | --------------------- | ----- | --------- |
| P1 | Deploy KDE Connect (host bridge) | its supervision shapes are init-dependent; nothing is gained by a double build | lane `feat/host-device-bridge` | discovery is UDP broadcast, so it needs a manual `100.x` peer outside the L2; upstream `tailscale/tailscale#14476` |
| P2 | Untagged tailnet receiver for artifacts (Taildrop target) | one more daemon to supervise, on a host about to change init systems | mobile lane | `docs/research/mobile-artifact-transfer-primitives.md` — a tagged node can neither send nor receive Taildrop, and `athanor-node-01` is `tag:exit`+`tag:router` |
| P3 | Second `tailscaled` (userspace networking) as an untagged inbox | same as P2; the laptop enrollment is the cheaper first choice | mobile lane | same note; cost table and the flip condition are there |
| P4 | Egress relay for the on-phone agent (credential stays on the host) | must land as a systemd unit, not an OpenRC user service | mobile lane | the phone's model egress decision: phone holds no credential, the relay injects it |
| P5 | Node naming cleanup under `docs/conventions/tailnet-node-naming.md` | needs the tailnet stable after the switch, and stale nodes deleted before renames | mobile lane | delete stale, then rename; `-1` collisions are a signal, not a convention |

Sequencing note: P1 and P2/P3 answer the same operator need (phone-initiated
file transfer) from two different directions. Pick one after the switch — not
both by default — and let the other stay deferred.

