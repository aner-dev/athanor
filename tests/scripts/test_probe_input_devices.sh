#!/usr/bin/env bash
# test_probe_input_devices.sh — offline, falsable suite for scripts/probe-input-devices.sh.
#
# No hardware is touched: every case runs against a synthetic sysfs/proc tree in
# a fresh mktemp sandbox. The VID/PID values below are deliberately non-real
# sentinels (ffff:00xx); they are fixture literals, NEVER measurements, and must
# never be copied into config/arr-stack/input/host-devices.toml.
#
# Falsability: this suite goes red if the probe
#   - misses a plausible evdev or hidraw gamepad;
#   - includes a keyboard or a mouse that merely has a handler;
#   - invents a VID/PID for a device without one instead of skipping it;
#   - emits a different map for the same fixture and the same argv;
#   - succeeds (or emits a device map) when nothing plausible matches;
#   - omits the exact invocation, node, bus or driver from its output.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/probe-input-devices.sh"

SB="$(mktemp -d)" || { echo "suite: mktemp sandbox unusable" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT

FX="$SB/fixture"
EMPTY="$SB/empty-fixture"
PC_DEV="$FX/proc/bus/input/devices"
SYS="$FX/sys"

# ------------------------------------------------------------- fixtures ----
# Synthetic proc tree: two non-gamepads, two evdev gamepads, one gamepad with
# no driver symlink, and one gamepad block with no VID/PID (must be skipped).
mkdir -p "$FX/proc/bus/input" "$SYS/class/hidraw" \
  "$SYS/devices/pci0000:00/usb1/1-3/input/input4/device" \
  "$SYS/devices/pci0000:00/usb1/1-3/input/input5/device" \
  "$SYS/devices/bt0/input/input6/device" \
  "$SYS/devices/pci0000:00/usb1/1-4/input/input7/device" \
  "$SYS/devices/pci0000:00/usb1/1-5/input/input8/device"
cat > "$PC_DEV" <<'PROC_EOF'
I: Bus=0003 Vendor=ffff Product=0010 Version=0111
N: Name="SYNTHETIC Keyboard"
P: Phys=usb-0000:00:14.0-2/input0
S: Sysfs=/devices/pci0000:00/usb1/1-2/input/input2
H: Handlers=event0 kbd

I: Bus=0003 Vendor=ffff Product=0011 Version=0111
N: Name="SYNTHETIC Mouse"
P: Phys=usb-0000:00:14.0-2/input1
S: Sysfs=/devices/pci0000:00/usb1/1-2/input/input3
H: Handlers=event1 mouse

I: Bus=0003 Vendor=ffff Product=0001 Version=0111
N: Name="SYNTHETIC PS2 adapter gamepad"
P: Phys=usb-0000:00:14.0-3/input0
S: Sysfs=/devices/pci0000:00/usb1/1-3/input/input4
H: Handlers=event4 js0

I: Bus=0003 Vendor=ffff Product=0002 Version=0111
N: Name="SYNTHETIC DualShock 4 USB"
P: Phys=usb-0000:00:14.0-3/input1
S: Sysfs=/devices/pci0000:00/usb1/1-3/input/input5
H: Handlers=event5 js1

I: Bus=0005 Vendor=ffff Product=0003 Version=0111
N: Name="SYNTHETIC DualShock 4 Bluetooth"
P: Phys=bt-00:11:22:33:44:55/input0
S: Sysfs=/devices/bt0/input/input6
H: Handlers=event6 js2

I: Bus=0003 Vendor=ffff Product=0004 Version=0111
N: Name="SYNTHETIC generic joystick no driver"
P: Phys=usb-0000:00:14.0-4/input0
S: Sysfs=/devices/pci0000:00/usb1/1-4/input/input7
H: Handlers=event7 js3

I: Bus=0003 Version=0111
N: Name="SYNTHETIC gamepad without ids"
P: Phys=usb-0000:00:14.0-5/input0
S: Sysfs=/devices/pci0000:00/usb1/1-5/input/input8
H: Handlers=event8 js4

I: Bus=0003 Vendor=0000 Product=0000 Version=0111
N: Name="SYNTHETIC anonymous gamepad"
P: Phys=usb-0000:00:14.0-6/input0
S: Sysfs=/devices/pci0000:00/usb1/1-6/input/input9
H: Handlers=event9
PROC_EOF

ln -s synthetic-ps2-adapter "$SYS/devices/pci0000:00/usb1/1-3/input/input4/device/driver"
ln -s synthetic-ds4-usb "$SYS/devices/pci0000:00/usb1/1-3/input/input5/device/driver"
ln -s synthetic-ds4-bluetooth "$SYS/devices/bt0/input/input6/device/driver"
# input7 intentionally has no driver symlink -> driver = "unavailable".

for n in 0 2 3 4; do mkdir -p "$SYS/class/hidraw/hidraw$n/device"; done
printf 'HID_ID=0003:ffff:0010\nHID_NAME=SYNTHETIC Keyboard\n' \
  > "$SYS/class/hidraw/hidraw0/device/uevent"
printf 'HID_ID=0003:ffff:0002\nHID_NAME=SYNTHETIC DualShock 4 USB\n' \
  > "$SYS/class/hidraw/hidraw2/device/uevent"
printf 'HID_ID=0005:ffff:0003\nHID_NAME=SYNTHETIC DualShock 4 Bluetooth\n' \
  > "$SYS/class/hidraw/hidraw3/device/uevent"
printf 'HID_NAME=SYNTHETIC no-id hidraw\n' \
  > "$SYS/class/hidraw/hidraw4/device/uevent"
ln -s synthetic-ds4-usb "$SYS/class/hidraw/hidraw2/device/driver"
ln -s synthetic-ds4-bluetooth "$SYS/class/hidraw/hidraw3/device/driver"

# A second fixture where only non-gamepads exist: the probe must fail closed.
mkdir -p "$EMPTY/proc/bus/input" "$EMPTY/sys/class/hidraw"
cat > "$EMPTY/proc/bus/input/devices" <<'PROC_EMPTY'
I: Bus=0003 Vendor=ffff Product=0010 Version=0111
N: Name="SYNTHETIC Keyboard"
H: Handlers=event0 kbd

I: Bus=0003 Vendor=ffff Product=0011 Version=0111
N: Name="SYNTHETIC Mouse"
H: Handlers=event1 mouse
PROC_EMPTY

# -------------------------------------------------------------- harness ----
RC=0
OUT=""
ERR=""
run_probe() {
  RC=0
  bash "$SCRIPT" "$@" > "$SB/out" 2> "$SB/err" || RC=$?
  OUT="$(cat "$SB/out")"
  ERR="$(cat "$SB/err")"
}

FAILS=0
CASES=0
fail() { FAILS=$((FAILS + 1)); printf 'FAIL %s\n' "$*"; }
pass() { printf 'ok   %s\n' "$*"; }
expect_rc() {
  CASES=$((CASES + 1))
  if [[ "$RC" -eq "$2" ]]; then pass "$1"; else fail "$1 (rc=$RC want=$2; stderr: $ERR)"; fi
}
expect_has() {
  CASES=$((CASES + 1))
  if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1 (missing '$3' in: ${2:0:4000})"; fi
}
expect_hasnt() {
  CASES=$((CASES + 1))
  if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1 (unexpected '$3')"; fi
}
expect_eq() {
  CASES=$((CASES + 1))
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1 (got '$2' want '$3')"; fi
}
expect_empty() {
  CASES=$((CASES + 1))
  if [[ -z "$2" ]]; then pass "$1"; else fail "$1 (not empty: ${2:0:200})"; fi
}

# ---------------------------------------------------------------- cases ----
run_probe --root "$FX"
expect_rc "fixture: exits 0 when plausible gamepads exist" 0
expect_has "fixture: records exact invocation" "$OUT" "command = \"bash $SCRIPT --root $FX\""
expect_has "fixture: marks the observation as a fixture" "$OUT" "observation = \"synthetic-fixture\""
expect_has "fixture: PS2 adapter PID" "$OUT" "pid = \"0001\""
expect_has "fixture: DS4 USB VID/PID" "$OUT" "pid = \"0002\""
expect_has "fixture: DS4 Bluetooth VID/PID" "$OUT" "pid = \"0003\""
expect_has "fixture: evdev event4 node" "$OUT" "/dev/input/event4"
expect_has "fixture: evdev event6 node" "$OUT" "/dev/input/event6"
expect_has "fixture: hidraw node" "$OUT" "/dev/hidraw2"
expect_has "fixture: USB bus from proc" "$OUT" "bus = \"usb\""
expect_has "fixture: Bluetooth bus from proc" "$OUT" "bus = \"bluetooth\""
expect_has "fixture: PS2 adapter driver from sysfs" "$OUT" "driver = \"synthetic-ps2-adapter\""
expect_has "fixture: DS4 Bluetooth driver from sysfs" "$OUT" "driver = \"synthetic-ds4-bluetooth\""
expect_has "fixture: missing driver is explicit, never invented" "$OUT" "driver = \"unavailable\""
expect_has "fixture: both kinds are emitted" "$OUT" "kind = \"hidraw\""
expect_has "fixture: device count excludes keyboard, mouse and id-less blocks" "$OUT" "device_count = 6"
expect_hasnt "fixture: keyboard is filtered out" "$OUT" "SYNTHETIC Keyboard"
expect_hasnt "fixture: mouse is filtered out" "$OUT" "SYNTHETIC Mouse"
expect_hasnt "fixture: id-less block is filtered out" "$OUT" "SYNTHETIC gamepad without ids"
expect_hasnt "fixture: zero-id gamepad is filtered out" "$OUT" "SYNTHETIC anonymous gamepad"
expect_hasnt "fixture: no-id hidraw is filtered out" "$OUT" "SYNTHETIC no-id hidraw"

FIXTURE_OUT="$OUT"
FIRST="$SB/first.toml"
printf '%s\n' "$OUT" > "$FIRST"
run_probe --root "$FX"
expect_rc "determinism: second run exits 0" 0
expect_eq "determinism: identical stdout for identical argv and tree" "$OUT" "$(cat "$FIRST")"

run_probe --root "$EMPTY"
expect_rc "no-match: fails closed with a non-zero exit" 3
expect_empty "no-match: emits no device map on stdout" "$OUT"
expect_has "no-match: stderr names the fail-closed condition" "$ERR" "fail-closed"

run_probe --root "$SB/does-not-exist"
expect_rc "missing root: fails closed with a non-zero exit" 2
expect_empty "missing root: emits no device map on stdout" "$OUT"
expect_has "missing root: stderr names the missing fixture" "$ERR" "missing"

run_probe --help
expect_rc "help: exits 0" 0
expect_has "help: documents the fixture switch" "$OUT" "--root"

if [ "${PROBE_TEST_DUMP:-0}" = "1" ]; then
  printf '%s\n' "$FIXTURE_OUT"
fi

printf '\n%d case(s), %d failure(s)\n' "$CASES" "$FAILS"
[[ "$FAILS" -eq 0 ]] || exit 1
