#!/usr/bin/env bash
# probe-input-devices.sh — read-only host input probe for the games lane (T1).
#
# Enumerates evdev devices from /proc/bus/input/devices and hidraw devices from
# /sys/class/hidraw, keeps plausible gamepads, and prints a deterministic TOML
# device map with VID/PID, node, bus, driver and the exact invocation used.
# It writes nothing, reads no secrets and touches no device node: no evdev /
# hidraw character device is ever opened.
#
# Usage:
#   bash scripts/probe-input-devices.sh                  # real host, hardware attached
#   bash scripts/probe-input-devices.sh --root DIR       # DIR/sys + DIR/proc fixture
#   bash scripts/probe-input-devices.sh --help
#
# Exit: 0 = at least one plausible gamepad observed; 3 = fail-closed, no match
# (no map on stdout); 2 = bad arguments or missing sysfs/proc input.
#
# A --root run is labelled `synthetic-fixture`: its VID/PIDs are fixture data,
# never a measurement. Only a rootless run can fill the unmeasured placeholders
# in config/arr-stack/input/host-devices.toml.

set -uo pipefail
export LC_ALL=C

usage() {
  printf '%s\n' \
    'Usage: bash scripts/probe-input-devices.sh [--root DIR] | [--help]' \
    '' \
    'Read-only enumeration of evdev/hidraw gamepads. Emits a deterministic TOML' \
    'device map on stdout. Never opens a device node and writes no file.' \
    '' \
    '  --root DIR  read DIR/sys and DIR/proc/bus/input/devices instead of the' \
    '              host trees; used only for synthetic fixtures' \
    '  --help      print this message' \
    '' \
    'Exit 0 = map emitted; 3 = fail-closed, no plausible gamepad; 2 = usage/missing tree.'
}

argv=("$@")
root="/"
observation="host"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ $# -ge 2 ]] || { printf 'probe-input-devices: --root needs a directory\n' >&2; exit 2; }
      root="$2"
      observation="synthetic-fixture"
      shift 2
      ;;
    --root=*)
      root="${1#--root=}"
      observation="synthetic-fixture"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf 'probe-input-devices: unknown argument: %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

sysroot="${root%/}/sys"
proc_file="${root%/}/proc/bus/input/devices"
if [[ ! -f "$proc_file" && ! -d "$sysroot/class/hidraw" ]]; then
  printf 'probe-input-devices: missing sysfs/proc tree under %s (looked for %s and %s)\n' \
    "$root" "$proc_file" "$sysroot/class/hidraw" >&2
  exit 2
fi

# The recorded command is the canonical `bash` invocation plus the exact argv,
# shell-quoted so the line can be pasted back unchanged.
quote_arg() {
  local value="$1"
  if [[ "$value" =~ ^[A-Za-z0-9_./:=@%+,^-]+$ ]]; then
    printf '%s' "$value"
  else
    printf "'%s'" "${value//\'/\'\\\'\'}"
  fi
}
command_line="bash $(quote_arg "$0")"
for arg in "${argv[@]}"; do
  command_line+=" $(quote_arg "$arg")"
done

toml_escape() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  value="${value//$'\t'/ }"
  printf '%s' "$value"
}

bus_name() {
  case "$1" in
    0003) printf 'usb' ;;
    0005) printf 'bluetooth' ;;
    0001) printf 'pci' ;;
    0018) printf 'i2c' ;;
    0002) printf 'isa' ;;
    *) printf 'unknown(%s)' "$1" ;;
  esac
}

valid_id() {
  [[ "$1" =~ ^[0-9a-f]{4}$ && "$1" != "0000" ]]
}

is_plausible_gamepad() {
  local name="${1,,}"
  case "$name" in
    *keyboard* | *mouse* | *trackpad* | *touchpad* | *consumer*control* | \
      *system*control* | *power*button* | *video*bus* | *speaker*) return 1 ;;
  esac
  case "$name" in
    *gamepad* | *joystick* | *controller* | *dualshock* | *dualsense* | \
      *playstation* | *xbox* | *ps2* | *ps3* | *ps4* | *ps5* | *fightstick* | \
      *arcade*stick* | *wheel* | *guitar* | *drum*) return 0 ;;
  esac
  return 1
}

driver_of() {
  local link="$1" target
  if [[ ! -L "$link" ]]; then
    printf 'unavailable'
    return
  fi
  target="$(readlink "$link" 2>/dev/null)" || target=""
  if [[ -z "$target" ]]; then
    printf 'unavailable'
    return
  fi
  printf '%s' "${target##*/}"
}

# One record = name, kind, node, vid, pid, bus, driver, source (tab separated),
# prefixed by a sort key. The map is sorted on the key, never on readdir order.
records=()
add_record() {
  local name="$1" kind="$2" node="$3" vid="$4" pid="$5" bus="$6" driver="$7" source="$8"
  local key="${vid}:${pid}:${kind}:${node}"
  records+=("${key}"$'\t'"${name}"$'\t'"${kind}"$'\t'"${node}"$'\t'"${vid}"$'\t'"${pid}"$'\t'"${bus}"$'\t'"${driver}"$'\t'"${source}")
}

# ------------------------------------------------------------------ evdev --
ev_name=""
ev_vid=""
ev_pid=""
ev_bus=""
ev_sysfs=""
ev_handlers=""

finish_evdev() {
  local event="" token driver bus node
  if [[ -n "$ev_name" ]] && is_plausible_gamepad "$ev_name" &&
    valid_id "$ev_vid" && valid_id "$ev_pid"; then
    for token in $ev_handlers; do
      if [[ "$token" =~ ^event[0-9]+$ ]]; then
        if [[ -z "$event" ]] || ((10#${token#event} < 10#${event#event})); then
          event="$token"
        fi
      fi
    done
    if [[ -n "$event" ]]; then
      node="/dev/input/$event"
      driver="unavailable"
      if [[ "$ev_sysfs" == /* ]]; then
        driver="$(driver_of "${sysroot}${ev_sysfs}/device/driver")"
      fi
      bus="$(bus_name "$ev_bus")"
      add_record "$ev_name" "evdev" "$node" "$ev_vid" "$ev_pid" "$bus" "$driver" "proc/bus/input/devices"
    fi
  fi
  ev_name=""; ev_vid=""; ev_pid=""; ev_bus=""; ev_sysfs=""; ev_handlers=""
}

if [[ -f "$proc_file" ]]; then
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -z "$line" ]]; then
      finish_evdev
      continue
    fi
    case "$line" in
      'I: '*)
        read -r -a fields <<< "${line#I: }"
        for field in "${fields[@]}"; do
          case "$field" in
            Bus=*) ev_bus="${field#Bus=}" ;;
            Vendor=*) ev_vid="${field#Vendor=},,"; ev_vid="${ev_vid:0:4}" ;;
            Product=*) ev_pid="${field#Product=},,"; ev_pid="${ev_pid:0:4}" ;;
          esac
        done
        ;;
      'N: '*)
        ev_name="${line#*Name=\"}"
        ev_name="${ev_name%%\"*}"
        ;;
      'S: '*) ev_sysfs="${line#*Sysfs=}" ;;
      'H: '*) ev_handlers="${line#*Handlers=}" ;;
    esac
  done < "$proc_file"
  finish_evdev
fi

# ----------------------------------------------------------------- hidraw --
shopt -s nullglob
for dir in "$sysroot"/class/hidraw/hidraw*; do
  uevent="$dir/device/uevent"
  [[ -f "$uevent" ]] || continue
  hid_id=""
  hid_name=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      HID_ID=*) hid_id="${line#HID_ID=}" ;;
      HID_NAME=*) hid_name="${line#HID_NAME=}" ;;
    esac
  done < "$uevent"
  IFS=':' read -r hid_bus hid_vid hid_pid _rest <<< "$hid_id"
  hid_vid="${hid_vid,,}"
  hid_pid="${hid_pid,,}"
  if [[ -n "$hid_name" ]] && is_plausible_gamepad "$hid_name" &&
    valid_id "$hid_vid" && valid_id "$hid_pid"; then
    instance="${dir##*/hidraw}"
    [[ "$instance" =~ ^[0-9]+$ ]] || continue
    node="/dev/hidraw$instance"
    driver="$(driver_of "$dir/device/driver")"
    add_record "$hid_name" "hidraw" "$node" "$hid_vid" "$hid_pid" \
      "$(bus_name "$hid_bus")" "$driver" "sys/class/hidraw/hidraw${instance}/device/uevent"
  fi
done
shopt -u nullglob

if [[ ${#records[@]} -eq 0 ]]; then
  printf 'probe-input-devices: fail-closed: no plausible gamepad device found\n' >&2
  exit 3
fi

printf '# host input device map — generated by probe-input-devices.sh\n'
printf '# VID/PID and driver values are observations, never inferred identities.\n'
printf 'command = "%s"\n' "$(toml_escape "$command_line")"
printf 'observation = "%s"\n' "$observation"
printf 'status = "observed"\n'
printf 'device_count = %d\n\n' "${#records[@]}"

while IFS= read -r record; do
  IFS=$'\t' read -r _sort_key name kind node vid pid bus driver source <<< "$record"
  printf '[[device]]\n'
  printf 'name = "%s"\n' "$(toml_escape "$name")"
  printf 'kind = "%s"\n' "$kind"
  printf 'node = "%s"\n' "$node"
  printf 'vid = "%s"\n' "$vid"
  printf 'pid = "%s"\n' "$pid"
  printf 'bus = "%s"\n' "$bus"
  printf 'driver = "%s"\n' "$driver"
  printf 'source = "%s"\n\n' "$source"
done < <(printf '%s\n' "${records[@]}" | sort)
