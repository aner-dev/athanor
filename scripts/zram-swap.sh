#!/usr/bin/env bash
# zram-swap — compressed RAM swap tier for the athanor workstation.
#
# WHY THIS EXISTS
# 2026-11-19 the host sat at 21/27Gi RAM with the 4G disk swap partition 100%
# full and 8-10 hot Gentle Shell sessions that cannot be closed or shrunk
# (~322 MB each is the node-runtime floor). Idle pages have nowhere to park,
# so every allocation forces disk swapping -> lag spikes. zram (module present:
# /lib/modules/*/kernel/drivers/block/zram/zram.ko.zst, inactive) adds an 8G
# cap of zstd-compressed swap at RAM speed: the kernel pages idle tails there
# first (priority 100 beats the disk partition's -1), disk stays last resort.
# Worst case is bounded: disksize is a cap, not a preallocation — zram only
# consumes what swapped pages actually compress to (~2-3x ratio typical).
#
# No sysctl change on purpose: swappiness stays 10, so the order is
# RAM -> zram -> disk. Eager swapping into zram (swappiness 100, the Fedora
# default) is deliberately NOT adopted here: hot agent heaps must stay
# resident, and 10 already proved too reluctant only because there was no
# zram tier at all.
#
# Usage: zram-swap.sh [status|add|remove]
# add/remove need root. Boot persistence lives in
# /etc/local.d/zram-swap.start (OpenRC `local` service, already in the
# default runlevel and started — same vehicle as
# cilium-mount-propagation.start). Install once as root:
#   doas cp scripts/zram-swap.sh /usr/local/sbin/zram-swap.sh
#   printf '%s\n' '#!/bin/sh' '/usr/local/sbin/zram-swap.sh add' | doas tee /etc/local.d/zram-swap.start >/dev/null
#   doas chmod +x /etc/local.d/zram-swap.start && doas rc-service local restart
#
# Rollback: zram-swap.sh remove (swapoff + reset; the 4G disk partition is
# untouched throughout, so removing zram can never leave the host swapless).

set -eu

ZRAM_DEV="${ZRAM_DEV:-/dev/zram0}"
ZRAM_SYS="${ZRAM_SYS:-/sys/block/zram0}"
ZRAM_SIZE="${ZRAM_SIZE:-8G}"
ZRAM_PRIO="${ZRAM_PRIO:-100}"

log_info() { printf '[INFO] %s\n' "$1"; }
log_error() { printf '[ERROR] %s\n' "$1" >&2; }

cmd_status() {
  swapon --show 2>/dev/null || log_error "swapon not readable"
  if [[ -e "$ZRAM_SYS/disksize" ]]; then
    log_info "disksize=$(cat "$ZRAM_SYS/disksize") comp=$(cat "$ZRAM_SYS/comp_algorithm" 2>/dev/null || echo "?")"
    if [[ -e "$ZRAM_SYS/mm_stat" ]]; then
      log_info "mm_stat=$(tr '\n' ' ' < "$ZRAM_SYS/mm_stat")"
    fi
  else
    log_info "zram device not initialised ($ZRAM_SYS/disksize missing)"
  fi
}

cmd_add() {
  if [[ ! -e "$ZRAM_SYS/disksize" ]]; then
    # Boot path (via /etc/local.d/zram-swap.start) lands here with no module
    # loaded yet — load it ourselves instead of failing. Needs root, like
    # everything else below this line.
    modprobe zram num_devices=1
  fi
  if [[ "$(cat "$ZRAM_SYS/disksize")" == "0" ]]; then
    echo zstd > "$ZRAM_SYS/comp_algorithm"
    echo "$ZRAM_SIZE" > "$ZRAM_SYS/disksize"
    log_info "initialised $ZRAM_DEV size=$ZRAM_SIZE comp=zstd"
  else
    log_info "already initialised (disksize=$(cat "$ZRAM_SYS/disksize")), keeping"
  fi
  if blkid -o value -s TYPE "$ZRAM_DEV" 2>/dev/null | grep -q '^swap$'; then
    log_info "$ZRAM_DEV already swap-formatted, keeping"
  else
    mkswap "$ZRAM_DEV"
  fi
  if swapon --show=NAME 2>/dev/null | grep -qx "$ZRAM_DEV"; then
    log_info "$ZRAM_DEV already active"
  else
    swapon -p "$ZRAM_PRIO" "$ZRAM_DEV"
    log_info "$ZRAM_DEV active with priority $ZRAM_PRIO"
  fi
}

cmd_remove() {
  if swapon --show=NAME 2>/dev/null | grep -qx "$ZRAM_DEV"; then
    swapoff "$ZRAM_DEV"
    log_info "$ZRAM_DEV deactivated"
  else
    log_info "$ZRAM_DEV not active, nothing to swapoff"
  fi
  if [[ -e "$ZRAM_SYS/reset" ]]; then
    echo 1 > "$ZRAM_SYS/reset"
    log_info "$ZRAM_DEV reset"
  fi
}

case "${1:-status}" in
  status) cmd_status ;;
  add) cmd_add ;;
  remove) cmd_remove ;;
  -h|--help) sed -n '2,/^$/p' "$0" ;;
  *) log_error "usage: $0 [status|add|remove]"; exit 1 ;;
esac
