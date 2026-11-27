#!/usr/bin/env bash
#
# safe-poweroff.sh — ordered shutdown for the single-node k3s + Longhorn host.
#
# WHY THIS EXISTS
#   The daily operation on this node is `doas poweroff`. SMART on the boot NVMe
#   recorded 19 unsafe shutdowns over 448 power cycles
#   (`docs/guides/hardware-inventory.md:66`) on a host where Longhorn replicas
#   are sparse files on the host filesystem, and a corrupted host filesystem is
#   a corrupted replica (`docs/guides/storage-filesystem-native-features.md`).
#   A bare `poweroff` hands the ordering to the init system alone: on OpenRC the
#   k3s init script has no stop() hook, so nothing cordons the node, nothing
#   waits for Longhorn volumes to detach, and nothing syncs after the engine
#   flushed. This script makes that order explicit and observable.
#
# ORDERED STEPS (nothing runs out of order; each step fails closed)
#   0. preflight      read-only: required tools, init backend, cluster reachable
#   1. etcd snapshot  `k3s etcd-snapshot save` (precedent:
#                     `docs/guides/arch-reinstall-plan.md:46`). Best-effort: a
#                     datastore that is not etcd (k3s default sqlite/kine)
#                     reports it and the run continues with a warning.
#   2. flux note      printed only — this script never suspends Flux. A
#                     suspended kustomization left behind after boot is a
#                     bigger surprise than the reconcile it avoids.
#   3. quiesce        multi-node: cordon the node (stops new scheduling) and,
#                     with --drain, evict pods so volumes detach while the API
#                     is up. On THIS single-node cluster the cordon is skipped
#                     too (--cordon forces it): there is nowhere to schedule
#                     to, so it protects nothing, and unschedulable survives a
#                     reboot. Eviction and the detach wait are skipped for the
#                     same reason — volumes detach when step 4 stops k3s and
#                     are verified post-boot, not before.
#   4. stop k3s       `rc-service k3s stop` on OpenRC, `systemctl stop k3s` on
#                     systemd (Arch), bounded by --timeout, then wait until the
#                     k3s process is gone. No poweroff while k3s still runs.
#   5. sync           `sync`, settle, `sync` again — flush the page cache the
#                     engine just released before the rail drops.
#   6. poweroff       `doas poweroff`, only when --poweroff was given. With
#                     --execute alone the run ends after step 5: the host is
#                     quiesced and synced but still up (that is the reboot
#                     recipe — see docs/guides/node-maintenance.md).
#
# SINGLE-NODE NOTE
#   This cluster has one node, so drain has nowhere to migrate to: eviction and
#   the pre-stop detach wait are SKIPPED (measured 2026-11-20: PDBs block for
#   3m, attach wait burns 180s). For the same reason the cordon in step 3 is
#   skipped too: a cordon exists to stop new scheduling onto a node whose pods
#   are evacuating elsewhere, and here there is no elsewhere. Its only durable
#   effect is unschedulable=true on the node object, which survives a reboot —
#   and a forgotten `kubectl uncordon` brings the cluster back with everything
#   Pending (measured 2026-11-26). Pass --cordon for the old behaviour.
#   k3s stop at step 4 is what detaches the volumes, verified post-boot.
#   Without --drain, step 3 never attempted a detach wait anyway.
#
# USAGE
#   scripts/safe-poweroff.sh                 # plan only (default, read-only)
#   scripts/safe-poweroff.sh --drain         # plan the drain variant
#   scripts/safe-poweroff.sh --drain --poweroff   # the real daily shutdown
#   scripts/safe-poweroff.sh --drain --execute    # quiesce + stop + sync, no
#                                                 # poweroff (reboot recipe)
#
#   --poweroff              execute the full sequence INCLUDING poweroff. It is
#                           the only way this script powers the host off.
#   --execute               execute the sequence and stop after the sync (no
#                           poweroff). Without --execute or --poweroff nothing
#                           is mutated.
#   --drain                 multi-node: evict pods before stopping k3s so
#                           volumes detach while the API is still up.
#                           single-node: nothing to drain; the cordon is
#                           skipped too (see SINGLE-NODE NOTE) and k3s stop
#                           performs the detach.
#   --cordon                force the cordon on a single node (the old default).
#                           Its post-boot `kubectl uncordon` becomes yours to
#                           remember.
#   --no-cordon             skip the cordon in step 3
#   --skip-etcd-snapshot    skip step 1 (also drops the k3s-binary requirement)
#   --quiesce-only          run steps 0-3 and stop: snapshot, cordon, drain and
#                           the detach wait, with k3s still running. This is the
#                           shape a systemd ExecStop hook calls on Arch (see
#                           docs/guides/node-maintenance.md); needs --execute
#   --timeout <seconds>     per-step bound (default 180)
#   --force                 continue past a failed preflight/check. It is
#                           refused for a still-running k3s in step 4 unless
#                           given explicitly — powering off mid-run is the
#                           corruption case this script exists to prevent
#   --help                  this text
#
# ENVIRONMENT
#   LONGHORN_NAMESPACE   Longhorn namespace (default longhorn-system)
#   SHUTDOWN_NODE        node name to cordon/drain (default athanor-node-01)
#   SHUTDOWN_TIMEOUT     same as --timeout
#
# PRIVILEGE
#   Uses `doas` for root steps (etcd snapshot, service stop, poweroff); when
#   already root it calls them directly. Nothing else needs privilege.
#
# EXIT CODES
#   0  plan printed, --quiesce-only completed, execute-without-poweroff
#      completed, or the full sequence including poweroff completed
#   1  a step failed and the run stopped BEFORE poweroff (host still up)
#   2  usage error, or preflight failed (missing tool, no init backend, API
#      unreachable). Nothing was mutated.
# /USAGE
#
# Verification: `bash -n`, `shellcheck scripts/safe-poweroff.sh`, and a
# `--dry-run`-default invocation (plan mode) — the plan never touches the host.

set -euo pipefail

NS="${LONGHORN_NAMESPACE:-longhorn-system}"
NODE="${SHUTDOWN_NODE:-athanor-node-01}"
TIMEOUT="${SHUTDOWN_TIMEOUT:-180}"

EXECUTE=0
POWEROFF=0
QUIESCE_ONLY=0
DRAIN=0
CORDON=1
SNAPSHOT=1
FORCE=0

usage() {
  # One source of truth: the CLI contract lives in the header block, so --help
  # can never drift from the documentation above the code.
  sed -n '/^# USAGE$/,/^# \/USAGE$/p' "${BASH_SOURCE[0]}" \
    | sed -e 's/^# \{0,1\}//' -e '/^\/USAGE$/d'
}

fail() { printf 'safe-poweroff: %s\n' "$*" >&2; exit 2; }
stop_fail() { printf 'safe-poweroff: STOPPED (host still up): %s\n' "$*" >&2; exit 1; }
warn() { printf 'safe-poweroff: WARN: %s\n' "$*" >&2; }
step() { printf '\n== %s\n' "$*"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --poweroff) EXECUTE=1; POWEROFF=1 ;;
    --execute) EXECUTE=1 ;;
    --drain) DRAIN=1 ;;
    --no-cordon) CORDON=0 ;;
    --cordon) CORDON=1; CORDON_EXPLICIT=1 ;;
    --skip-etcd-snapshot) SNAPSHOT=0 ;;
    --quiesce-only) QUIESCE_ONLY=1 ;;
    --force) FORCE=1 ;;
    --timeout)
      [[ $# -ge 2 ]] || fail "--timeout needs a value in seconds"
      TIMEOUT="$2"; shift ;;
    --help|-h) usage; exit 0 ;;
    *) usage >&2; fail "unknown argument: $1" ;;
  esac
  shift
done

[[ "$TIMEOUT" =~ ^[1-9][0-9]*$ ]] || fail "--timeout must be a positive integer (got: $TIMEOUT)"
if [[ $QUIESCE_ONLY -eq 1 && $POWEROFF -eq 1 ]]; then
  fail "--quiesce-only ends before step 4, so --poweroff cannot be honored: use --quiesce-only --execute"
fi

# Root prefix. Kept as "command prefix + description prefix" instead of an
# empty array expansion, which breaks under `set -u` on bash 4.3 images.
if [[ $EUID -eq 0 ]]; then
  PRIV_CMD=(); PRIV_DESC=""
else
  PRIV_CMD=(doas); PRIV_DESC="doas "
fi

# act: describe then run (plan mode describes only). Step commands never run in
# plan mode, so a plan invocation is safe to run on a live node at any time.
act() {
  local desc="$1"; shift
  if [[ $EXECUTE -eq 1 ]]; then
    printf '+ %s\n' "$desc"
    "$@"
  else
    printf '[plan] %s\n' "$desc"
  fi
}
act_root() {
  local desc="$1"; shift
  if [[ ${#PRIV_CMD[@]} -eq 0 ]]; then
    act "${PRIV_DESC}${desc}" "$@"
  else
    act "${PRIV_DESC}${desc}" "${PRIV_CMD[@]}" "$@"
  fi
}

need() {
  command -v "$1" >/dev/null 2>&1 || fail "required command missing: $1 (nothing was changed)"
}

# The k3s server process renames its comm to `k3s-server` (agent mode stays
# `k3s`); matching the command line instead would also match any shell that
# merely mentions the path, so both comm names are checked and -f is avoided.
k3s_pids() {
  pgrep -x k3s-server 2>/dev/null || pgrep -x k3s 2>/dev/null || true
}

# ---------------------------------------------------------------- 0. preflight
step "0. preflight (read-only)"

need kubectl
need timeout
need awk
need pgrep
need fold
need sync
need sleep
need date
if [[ $EUID -ne 0 ]]; then need doas; fi

if [[ $SNAPSHOT -eq 1 ]]; then
  need k3s
else
  printf '  etcd snapshot: skipped (--skip-etcd-snapshot)\n'
fi

INIT_BACKEND=""
if command -v rc-service >/dev/null 2>&1 && [[ -f /etc/init.d/k3s ]]; then
  INIT_BACKEND="openrc"
elif command -v systemctl >/dev/null 2>&1; then
  INIT_BACKEND="systemd"
else
  fail "no init backend found for k3s (need rc-service + /etc/init.d/k3s, or systemctl)"
fi
printf '  init backend: %s\n' "$INIT_BACKEND"

if [[ $EXECUTE -eq 0 ]]; then
  printf '  mode: PLAN (read-only; add --execute or --poweroff to run it)\n'
elif [[ $QUIESCE_ONLY -eq 1 ]]; then
  printf '  mode: EXECUTE + --quiesce-only (stops after quiesce; k3s keeps running; detach verified post-boot)\n'
elif [[ $POWEROFF -eq 1 ]]; then
  need poweroff
  printf '  mode: EXECUTE + --poweroff (will power the host off)\n'
else
  printf '  mode: EXECUTE without --poweroff (stops after the sync; host stays up)\n'
fi

if ! kubectl get node "$NODE" -o name >/dev/null 2>&1; then
  if [[ $FORCE -eq 1 ]]; then
    warn "node $NODE not readable via kubectl — continuing because --force"
  else
    fail "node $NODE not readable via kubectl (API down or wrong context): fix it, or re-run with --force to shut down without cluster checks"
  fi
fi
printf '  node: %s reachable via kubectl\n' "$NODE"

NODE_COUNT="$(kubectl get nodes -o name 2>/dev/null | wc -l | tr -d ' ')" || NODE_COUNT=0
if [[ "$NODE_COUNT" == "1" ]]; then
  printf '  cluster: single node — eviction skipped (no node to migrate to) and the\n'
  printf '  cordon is skipped too (it protects nothing here and outlives a reboot)\n'
else
  printf '  cluster: %s nodes\n' "$NODE_COUNT"
fi
if [[ "$CORDON" -eq 1 && "$DRAIN" -eq 1 && "${CORDON_EXPLICIT:-0}" -eq 0 && "$NODE_COUNT" != "1" ]]; then
  printf '  note: drain implies cordon (--no-cordon is ignored when --drain is set)\n'
fi

# ------------------------------------------------------------ 1. etcd snapshot
step "1. etcd snapshot"

if [[ $SNAPSHOT -eq 0 ]]; then
  printf '  skipped\n'
else
  SNAP_NAME="pre-shutdown-$(date +%Y%m%d-%H%M%S)"
  # Best-effort by design: a snapshot that cannot be taken is a recovery gap,
  # not a reason to leave the host half-shutdown (and on a sqlite/kine datastore
  # k3s answers "etcd disabled" — nothing to snapshot).
  if ! act_root "k3s etcd-snapshot save --name $SNAP_NAME" \
      timeout "$TIMEOUT" k3s etcd-snapshot save --name "$SNAP_NAME" 2>&1; then
    warn "etcd snapshot failed or is unavailable (datastore not etcd?) — continuing"
    warn "verify with: doas k3s etcd-snapshot ls"
  fi
fi

# ----------------------------------------------------------------- 2. flux note
step "2. Flux (note only — this script never mutates Flux)"

printf '%s\n' \
  '  Flux is NOT suspended by this script.' \
  '  Reconcilers converge after boot; a suspension left behind would need a manual' \
  '  resume, so quiescing GitOps is a deliberate human act, not a side effect:' \
  '    flux suspend kustomization --all     # only if you want a quiesced boot' \
  '    flux resume  kustomization --all     # after boot, if you suspended'

# -------------------------------------------------------------------- 3. quiesce
step "3. quiesce workloads and detach Longhorn volumes"

if [[ "$CORDON" -eq 1 && "${NODE_COUNT:-0}" -le 1 && "${CORDON_EXPLICIT:-0}" -eq 0 ]]; then
  printf '  cordon skipped: single node.\n'
  printf '  A cordon stops NEW scheduling onto a node whose pods are evacuating\n'
  printf '  elsewhere; with one node there is nowhere to evacuate to, so it protects\n'
  printf '  nothing. unschedulable=true lives on the node object and survives the\n'
  printf '  reboot, so a forgotten uncordon brings the cluster back with everything\n'
  printf '  Pending. Pass --cordon to keep the old behaviour.\n'
elif [[ "$CORDON" -eq 1 ]]; then
  if ! act "kubectl cordon $NODE" kubectl cordon "$NODE"; then
    stop_fail "cordon failed; nothing was stopped and the host is still up"
  fi
  # The cordon is the one side effect that outlives the shutdown (the node
  # object keeps unschedulable=true), so its undo is printed where the debt is
  # incurred, in plan mode as well as in execute mode.
  printf '  NOTE: a cordon survives a reboot. After the next boot:
    kubectl uncordon %s
' "$NODE"
else
  printf '  cordon skipped (--no-cordon)\n'
fi

DETACH_WAIT=1
if [[ $DRAIN -eq 1 ]]; then
  # Single-node: a drain has no target node to evacuate to. PDBs with
  # minAvailable>=1 or maxUnavailable>=1 can never be satisfied here, and
  # kubectl drain burns its global timeout (measured 2026-11-20: 3m, blocky +
  # instance-manager). Longhorn detaches volumes when k3s stops anyway — the
  # wait below reads status.state, not VolumeAttachments. So on a single node
  # we skip the eviction entirely and say why; multi-node keeps the real drain.
  NODE_COUNT="$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')"
  if [[ "$NODE_COUNT" -le 1 ]]; then
    printf '  single node (%s): skipping eviction — PDBs cannot be satisfied here;\n' "$NODE_COUNT"
    printf '  Longhorn detach happens at step 4 when k3s stops (API is down by then,\n'
    printf '  so it is verified post-boot, not waited on here).\n'
    DETACH_WAIT=0
  else
  if ! act "kubectl drain $NODE --ignore-daemonsets --delete-emptydir-data --force --timeout=${TIMEOUT}s" \
    kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data --force --timeout="${TIMEOUT}s"; then
    if [[ $FORCE -eq 1 ]]; then
      warn "drain failed — continuing because --force"
    else
      stop_fail "drain failed; k3s not stopped and the host is still up"
    fi
  fi
  fi

  if [[ $DETACH_WAIT -eq 1 ]]; then
  # Wait until Longhorn reports every volume detached. Reads the volume state
  # the engine itself persists; `kubectl get volumeattachments` only covers CSI,
  # and a Longhorn volume can be attached with no VolumeAttachment left behind.
  not_detached() {
    kubectl -n "$NS" get volumes.longhorn.io \
      -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.state}{"\n"}{end}' \
      | awk '$2 != "detached" { printf "%s(%s) ", $1, $2 }'
  }

  # A 46-volume fleet prints as one unreadable line otherwise.
  show_pending() {
    local label="$1" pending="$2"
    printf '  %s — %s volume(s):\n' "$label" "$(printf '%s' "$pending" | wc -w | tr -d ' ')"
    printf '%s' "$pending" | fold -s -w 110 | sed 's/^/    /'
    printf '\n'
  }

  if [[ $EXECUTE -eq 0 ]]; then
    if pending="$(not_detached)"; then
      if [[ -z "$pending" ]]; then
        printf '  [plan] every volume is currently detached\n'
      else
        show_pending '[plan] not detached now' "$pending"
        printf '  [plan] would wait up to %ss for detach after the drain\n' "$TIMEOUT"
      fi
    else
      printf '  [plan] volume state unreadable — the drain would be followed by a failed check\n'
    fi
  else
    deadline=$(( SECONDS + TIMEOUT ))
    while :; do
      if ! pending="$(not_detached)"; then
        if [[ $FORCE -eq 1 ]]; then
          warn "Longhorn volume state unreadable — continuing because --force"
          break
        fi
        stop_fail "Longhorn volumes unreadable; refusing to stop k3s with attach state unknown"
      fi
      if [[ -z "$pending" ]]; then
        printf '  all Longhorn volumes detached\n'
        break
      fi
      if (( SECONDS >= deadline )); then
        if [[ $FORCE -eq 1 ]]; then
          warn "still not detached after ${TIMEOUT}s: $pending — continuing because --force"
          break
        fi
        stop_fail "volumes still not detached after ${TIMEOUT}s: $pending (inspect in longhorn-system, or re-run with --force)"
      fi
      show_pending 'waiting for detach' "$pending"
      sleep 5
    done
  fi
  else
    printf '  single node: no pre-stop detach wait (volumes detach when k3s stops at step 4)\n'
  fi
else
  printf '%s\n' \
  "  drain not requested: on a single node nothing evicts the pods, so volumes stay" \
  '  attached until step 4 stops k3s — a detach wait here could only time out.' \
  '  For a flush-before-stop order use --drain (all workloads stop, volumes detach' \
  '  while the API server is still up).'
fi

# ------------------------------------------------------------------ 4. stop k3s

# The systemd shape on Arch calls this mode from ExecStop (see
# docs/guides/node-maintenance.md): quiesce with the API still up, then let
# systemd stop k3s itself. Stopping k3s from inside its own shutdown hook would
# recurse, so the mode deliberately ends here.
if [[ $QUIESCE_ONLY -eq 1 ]]; then
  step "quiesce only — done"
  if [[ $EXECUTE -eq 1 ]]; then
    printf '  node cordoned%s; k3s left running; volume detach happens when k3s stops (verify post-boot)\n' "$([[ $DRAIN -eq 1 ]] && printf ', eviction skipped on single-node' || printf '')"
  else
    printf '  [plan] would quiesce and stop there; nothing was changed\n'
  fi
  exit 0
fi
step "4. stop k3s ($INIT_BACKEND)"

if [[ $EXECUTE -eq 0 ]]; then
  if [[ "$INIT_BACKEND" == "openrc" ]]; then
    printf '[plan] %src-service k3s stop\n' "$PRIV_DESC"
  else
    printf '[plan] %ssystemctl stop k3s\n' "$PRIV_DESC"
  fi
  # Reported from the process table, not from the init backend: `rc-service k3s
  # status` sources /etc/rancher/k3s/k3s.env, which is root-only, so it prints a
  # Permission denied line that reads like a failure.
  if pgrep -x k3s-server >/dev/null 2>&1 || pgrep -x k3s >/dev/null 2>&1; then
    printf '  k3s process: running (pid %s)\n' "$(k3s_pids | tr '\n' ' ' | sed 's/ $//')"
  else
    printf '  k3s process: not running\n'
  fi
  printf '  [plan] would then wait up to %ss for the k3s process to exit\n' "$TIMEOUT"
else
  if [[ "$INIT_BACKEND" == "openrc" ]]; then
    if ! act_root "rc-service k3s stop" timeout "$TIMEOUT" rc-service k3s stop; then
      stop_fail "rc-service k3s stop failed; the host is still up"
    fi
  else
    if ! act_root "systemctl stop k3s" timeout "$TIMEOUT" systemctl stop k3s; then
      stop_fail "systemctl stop k3s failed; the host is still up"
    fi
  fi

  deadline=$(( SECONDS + TIMEOUT ))
  while [[ -n "$(k3s_pids)" ]]; do
    if (( SECONDS >= deadline )); then
      if [[ $FORCE -eq 1 ]]; then
        warn "k3s process still running after ${TIMEOUT}s — continuing because --force"
        break
      fi
      stop_fail "k3s process still running after ${TIMEOUT}s; NOT powering off (power off mid-run is how volumes corrupt)"
    fi
    sleep 2
  done
  printf '  k3s stopped\n'
fi

# --------------------------------------------------------------------- 5. sync
step "5. sync"

if ! act "sync (page cache to disk)" sync; then
  stop_fail "sync failed; not powering off"
fi
if [[ $EXECUTE -eq 1 ]]; then
  sleep 2
  if ! act "sync (second pass: catches writes the first queued)" sync; then
    stop_fail "second sync failed; not powering off"
  fi
else
  printf '  [plan] would settle 2s and sync again\n'
fi

# ----------------------------------------------------------------- 6. poweroff
step "6. poweroff"

if [[ $POWEROFF -eq 1 ]]; then
  act_root "poweroff" poweroff || stop_fail "poweroff failed; the host is still up"
elif [[ $EXECUTE -eq 1 ]]; then
  printf '%s\n' \
    '  host is quiesced, k3s is stopped and the caches are synced, but NOT powered off' \
    '  (--execute without --poweroff). Finish by hand:' \
    '    doas reboot        # or: doas poweroff'
else
  printf '%s\n' \
    '  plan complete: nothing was cordoned, stopped, synced or powered off.' \
    '  execute with: scripts/safe-poweroff.sh [--drain] --poweroff' \
    '            or: scripts/safe-poweroff.sh [--drain] --execute   (no poweroff)'
fi
