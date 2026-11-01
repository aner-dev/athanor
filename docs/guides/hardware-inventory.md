# Hardware Inventory — athanor (single-node)

Verified from the running kernel on 2026-10-07. User-reported values are marked as such until confirmed physically or with `sudo` on the host.

## Node

| Item | Value | Source |
|------|-------|--------|
| Role | Single-node Kubernetes cluster (`athanor`) | Repo context |
| CPU | AMD Ryzen 5 5600GT with Radeon Graphics, 6C/12T, boost up to 4.67 GHz, 16 MiB L3, AMD-V | `lscpu` |
| Motherboard | MSI B550M PRO-VDH (MS-7C95) | `/sys/devices/virtual/dmi/id/board_*` |
| BIOS | Version 2.I0, date 10/10/2023 | `/sys/devices/virtual/dmi/id/bios_*` |
| RAM (usable) | 27 GiB (`MemTotal: 28618920 kB`) | `free -h`, `/proc/meminfo` |
| RAM (physical) | 32 GB (2× PNY XLR8 16 GB DDR4-3200, one DIMM per channel = dual-channel OK) | `dmidecode -t memory` + vendor DB |
| RAM (configured speed) | 2667 MT/s — XMP is OFF, leaving free bandwidth on the table (see below) | `dmidecode`: `Configured Memory Speed: 2667 MT/s` |
| Storage (NVMe) | Verbatim Vi3000 1 TB (`nvme0n1`, 953.9 GB usable) — owner-confirmed | `lsblk` + purchase record |
| Storage (PCI note) | `lspci` misidentifies the NVMe controller string as Patriot P300 (DRAM-less); ignore it, the drive is the Verbatim | `lspci` (unreliable here) |
| Network | Realtek RTL8111/8168/8211/8411 PCIe Gigabit Ethernet | `lspci` |
| GPU | Integrated AMD Cezanne Radeon Vega (no discrete GPU) | `lspci` |
| USB | MSI MYSTIC LIGHT controller, Hangsheng R75 QMK keyboard, USB optical mouse | `lsusb` |
| PSU | XPG Probe, 600 W or 700 W — UNCONFIRMED | Physical label only (see below) |
| Thermals (at inventory time) | CPU Tctl +40.4 °C, GPU edge +33 °C, NVMe composite +24.9 °C | `sensors` |

> Note: `sda`–`sdf` VIRTUAL-DISK entries visible via `lsblk` in some shells are virtual/test devices, not physical host disks. The physical disk is `nvme0n1`.

## Cluster consoles (bookmarks, internal-only)

- vmui (stored-data queries, Explore, top/active queries): https://vmui.athanor.local — internal gateway, see ADR-105.

## Client endpoints (alerting plane)

| Item | Value | Source |
|------|-------|--------|
| Device | Honor X6a Plus (WDY-LX3, regional Plus variant), dual nano-SIM | Owner unit + honor.com/pe spec |
| Role | First-class alerting endpoint: ntfy sink for 4 self-hosted topics + 1 ntfy.sh cron topic | ntfy-feat T3.4 |
| SoC / RAM | MediaTek Helio G36 + 6 GB (+ Honor RAM Turbo virtual extension — irrelevant for a push client) | Settings → About phone (owner-read 2026-10-16) |
| Storage | 256 GB + microSDXC | Owner unit |
| Display | 6.56" 1612x720, 90 Hz (owner read 1512 — probable misread, see checklist) | Spec sheet; confirm on device |
| Battery | 5200 mAh — carries the F-Droid foreground-service drain by design | Spec sheet |
| OS | Android 14, MagicOS 8.0 | Settings (owner-read 2026-10-16) |
| ntfy client | F-Droid flavor (no Firebase, instant always-on); Play rejected (Google dep, zero benefit — self-hosted never uses FCM) | docs.ntfy.sh/subscribe/phone |
| Transport | Headscale tailnet → `https://ntfy.athanor.local` (no public path) | headscale-system live |
| DND policy | p5 urgent channel overrides Do Not Disturb | T3 proof pending |
| Doze proof | PENDING — forced alerts received with screen off (T3 acceptance) | — |

> Privacy rule: model + role + OS only. IMEI, serial, SIM numbers and phone numbers NEVER enter this repo (same firewall as the ntfy PII rule). Re-verify this section on device change.

## PSU: why no command can detect it

A consumer ATX PSU is a "dumb" power brick: it delivers 12 V / 5 V / 3.3 V rails with no data bus back to the kernel. There is no `/sys/class/power_supply` entry for ATX, no PMBus, no USB. Only server PSUs (PMBus) or a few enthusiast units (e.g. Corsair HX with USB) report wattage — the XPG Probe does not. Action: read the sticker on the PSU side and record whether it is 600 W or 700 W.

## RAM note for local LLMs

`free` shows 27 GiB usable out of 32 GB physical — the missing ~5 GB is reserved by the 5600GT integrated GPU plus kernel overhead. Budget for local models accordingly: keep 4–6 GB for OS + k8s, which leaves roughly 20 GB for model weights + KV cache. That is why the local suite targets sub-6 GB footprints (MiniCPM5-2B, LFM2.5-1.2B, Maple ternary package).

## Known issue: RAM clocked at 2667 instead of 3200

The sticks are PNY XLR8 DDR4-3200 (part `16GF2X08QFHH36-135-K`), but the board trains them at 2667 MT/s — the classic symptom of A-XMP/DOCP being disabled in BIOS. Population is correct (DIMM 1 on each channel = dual-channel active), only the profile is missing. This matters beyond benchmarks: the 5600GT iGPU uses system RAM as VRAM (bandwidth-starved at 2667), and CPU LLM inference is memory-bandwidth-bound, so this directly slows local models.

Fix (MSI B550M PRO-VDH): reboot into BIOS → OC → A-XMP → Profile 1 (3200) → save. Re-verify with `sudo dmidecode -t memory | rg "Configured Memory Speed"`.

## Audit 2026-10-07 — findings (kernel evidence)

- CPU power: `amd-pstate-epp` (correct Zen3 driver), boost ON, governor `powersave` (EPP) on all 12 threads, max 4.67 GHz. Healthy; no action. Optional: EPP `performance` for lower interactive latency.
- RAM: 2× PNY XLR8 DDR4-3200 dual-rank at 1.2 V JEDEC, clocked 2667 (XMP off). Dual-rank is a small free win once XMP is on. Action: A-XMP Profile 1.
- SSD: Verbatim Vi3000 1 TB at 25 °C, Percentage Used 2%, 12.5 TB written / 17.4 TB read, scheduler `[none]` (correct). 19 unsafe shutdowns over 448 power cycles — unclean power events on a single-node Longhorn host; a UPS (or disciplined shutdowns) is the real fix.
- Network: Realtek 8111/8168 rev 15 on in-kernel `r8169`, link 1000 Mb/s. OK; if microcuts appear, the vendor `r8168` driver is plan B.
- Swap: 4 GB partition on `/dev/dm-1` (LVM over encrypted volume), `swappiness=10`. Sane for a server node.
- Resolved since: NVMe link is PCIe 3.0 x4 at full speed (nothing to fix); init is OpenRC (Artix) so there is no `fstrim.timer` — weekly TRIM now runs via cronie-shipped anacron (hourly trigger `/etc/cron.d/anacron` + executable `/etc/cron.weekly/fstrim`), which survives PC-off edge cases; VRAM carveout measured at 4 GiB; LUKS mapping confirmed WITHOUT `allow_discards` (weekly trim only reaches `/boot` until the `cryptdevice=...:allow-discards` cmdline fix lands).
- Remaining: BIOS 2.I0 (Oct 2023) vs latest v2P2 (Aug 2026): missing LogoFAIL, Sinkclose and AGESA 1.2.0.F fixes.
- Audit round 5 (2026-10-07): `dmsetup table` confirms the LUKS mapping has **no `allow_discards`** — discards stop at the crypto layer, so the weekly cron only trims `/boot`. `/etc/crypttab` is root-only (needs sudo to read). Fix path: `discard` option in crypttab + initramfs rebuild + reboot (combine with the BIOS window).

## Detection commands (native, copy-paste)

```bash
lscpu
free -h; lsmem
cat /sys/devices/virtual/dmi/id/board_vendor /sys/devices/virtual/dmi/id/board_name /sys/devices/virtual/dmi/id/bios_version /sys/devices/virtual/dmi/id/bios_date
sudo dmidecode -t baseboard -t memory -t bios   # RAM speed / channels / serials (needs sudo on the host; unavailable in containers)
lspci
lsusb
lsblk -d -o NAME,SIZE,MODEL,SERIAL
sensors
```

## Reconciliation checklist

- [ ] Read PSU sticker: confirm 600 W vs 700 W and update the table above.
- [ ] Enable A-XMP Profile 1 (3200) in BIOS and re-verify with `sudo dmidecode -t memory | rg "Configured Memory Speed"`.
- [x] NVMe confirmed: Verbatim Vi3000 1 TB (owner purchase record; `lspci` controller string ignored).
- [x] NVMe link confirmed: PCIe 3.0 x4 at full speed (8 GT/s x4) — nothing to fix.
- [x] Weekly TRIM via anacron (cronie-shipped anacron + hourly trigger `/etc/cron.d/anacron` + executable `/etc/cron.weekly/fstrim`).
- [ ] Bootloader edit (no reboot yet): append `:allow-discards` to `cryptdevice=` in `/etc/default/grub` + `grub-mkconfig`. Takes effect on the next boot — combine with the BIOS window, then verify with `dmsetup table | rg allow`. Safety: NOTHING executed yet (agent shell has no sudo); change only adds an open-flag, auth material untouched. Rollback if boot fails: live USB → unlock → revert one line → `grub-mkconfig`.
- [ ] In the same BIOS reboot as XMP: lower UMA Frame Buffer from 4 GiB (measured carveout) to 1 GiB or minimum if headless — reclaims ~3 GiB for the OS/models.
- [ ] Evaluate BIOS update 2.I0 → v2P2 via M-FLASH (single-node downtime; backup first; no beta builds).
- [ ] Phone: confirm display resolution on device (owner read 1512x720 vs spec 1612x720).
- [ ] Phone: doze proof — forced ntfy alerts received with screen off (feeds ntfy-feat T3 acceptance).
