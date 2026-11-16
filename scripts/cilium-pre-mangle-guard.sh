#!/usr/bin/env bash
# cilium-pre-mangle-guard — keep the transparent-socket mark guard in place.
#
# WHY THIS EXISTS
# Replies to Gateway/Ingress L7 upstream sockets die on the node. The chain:
#
#   1. cilium-envoy's upstream socket to the backend pod is IP_TRANSPARENT.
#   2. The backend's SYN-ACK arrives at mangle PREROUTING with MARK=0x35550f01.
#   3. Cilium's CILIUM_PRE_mangle rule
#        -m socket --transparent ... -j MARK --set-xmark 0x200/0xffffffff
#      ("any->pod redirect proxied traffic to host proxy") matches ANY
#      transparent transport socket, including a CONNECTING one, and overwrites
#      the mark with 0x200.
#   4. The following `CONNMARK --restore-mark --nfmask 0xff0000` re-ORs the
#      connmark bits (0x080000, from the SYN's fwmark 0x80b00) -> 0x80200.
#   5. `ip rule` priority 9 sends fwmark 0x200/0xf00 to table 2004, which holds
#      only `local default dev lo`.
#   6. fib_validate_source() resolves the SOURCE (the pod IP) with the same skb
#      mark, gets a `local` (non-unicast) result, returns -EINVAL and the skb is
#      dropped as a martian source between mangle PREROUTING and mangle INPUT.
#
# The drop is silent: no `cilium-dbg monitor` event, no /proc/net/snmp counter
# moves, and no netfilter drop rule exists. It is visible ONLY as
# `in_martian_src` in /proc/net/stat/rt_cache. Symptom: every Gateway host
# answers 503 at exactly 5.0s with `upstream_cx_connect_fail` growing.
#
# The guard is one rule, FIRST in Cilium's chain: a packet that already carries
# Cilium's identity magic (0x35550f01 & 0x0f00 = 0x0f00) must not be rewritten.
# Cilium already excludes 0xe00/0xf00 and 0x800/0xf00 in that same rule; 0x0f00
# is the hole.
#
# HOW IT RUNS (OpenRC host, no systemd)
# cronie, every minute, as the operator, through a narrow doas exception:
#   * * * * * doas -n /usr/local/sbin/cilium-pre-mangle-guard converge
#   permit nopass aner cmd /usr/local/sbin/cilium-pre-mangle-guard
# The crontab snippet ships as scripts/cron/cilium-pre-mangle-guard.cron.
#
# WHY A RECONCILER AND NOT A BOOT HOOK
# This state lives INSIDE a Cilium-owned chain, so it is lost whenever the agent
# rebuilds its ruleset (any agent restart, image bump, rollout) — not only at
# boot. ADR-110 records the class; its second instance (this one) needs
# converging rather than a one-shot hook, because the loss event is not the
# boot. `converge` is idempotent and safe to run every minute.
#
# Upstream: cilium/cilium#49784 (ours; mechanism, reproduction and this guard
# were posted as issuecomment-6661634566), #46422 (same family), #16166
# (netfilter interop umbrella), #12879 (upstream intends to remove iptables —
# when that lands this script's chain disappears; exit 20 reports it instead of
# failing like a bug).
#
# REMOVAL CONDITION: delete this script, its units and this file's tracker entry
# when a Cilium version stops clobbering the mark (verified by the
# IP_TRANSPARENT reproduction leaving in_martian_src flat and PRE2 MARK at
# 0x35080f01), or when Cilium drops iptables (exit 20 on every run).
#
# Usage: cilium-pre-mangle-guard.sh [status|converge|remove]
#   status    read-only; exit 0 when the guard is present AND first
#   converge  idempotent repair (what the timer runs)
#   remove    remove every copy of the guard
# converge/remove need root only because iptables does; the script checks the
# capability (can we read the chain?) instead of the identity (are we uid 0), so
# a refused read is reported as UNREADABLE rather than as a missing rule.
# Exit codes: 0 converged/ok, 10 repaired, 20 chain absent, 21 cannot converge.
# Notification fires only on entering a non-ok outcome (see notify), never per
# tick and never again for the same ongoing outcome.

set -euo pipefail

TABLE=mangle
CHAIN=CILIUM_PRE_mangle
MARK='0x0f00/0x0f00'
# iptables -S prints the mark without leading zeros ("0xf00/0xf00").
MARK_RE='--mark 0x0?f00/0x0?f00'
# doas strips the environment, so an ntfy endpoint cannot ride in on the crontab
# export: it has to come from a root-owned file the script reads itself.
if [ -z "${NTFY_URL:-}" ] && [ -r /etc/cilium-pre-mangle-guard.env ]; then
  # shellcheck disable=SC1091
  . /etc/cilium-pre-mangle-guard.env
fi
STATE_DIR="${STATE_DIRECTORY:-/var/lib/cilium-pre-mangle-guard}"
STATE_FILE="$STATE_DIR/last-outcome"
RETRIES=3

usage() {
  echo "usage: ${0##*/} [status|converge|remove]" >&2
  exit 2
}

# A refused read is not a measurement: distinguish "chain does not exist" from
# "we are not allowed to look". Reporting EPERM as ABSENT would reintroduce the
# false negative this whole workaround exists to kill.
CHAIN_ERR=""
chain_exists() {
  local err
  if err="$(iptables -t "$TABLE" -S "$CHAIN" 2>&1 >/dev/null)"; then
    CHAIN_ERR=""; return 0
  fi
  CHAIN_ERR="$err"
  return 1
}

unreadable() {
  case "$CHAIN_ERR" in
    *"Permission denied"*|*"you must be root"*) return 0 ;;
    *) return 1 ;;
  esac
}

guard_present() {
  iptables -t "$TABLE" -C "$CHAIN" -m mark --mark "$MARK" -j RETURN >/dev/null 2>&1
}

# The guard only works if it runs before Cilium's rewrite: check its position,
# not just its existence.
guard_first() {
  iptables -t "$TABLE" -S "$CHAIN" 2>/dev/null \
    | sed -n '/^-A /p' \
    | head -n1 \
    | grep -qE -- "$MARK_RE.*-j RETURN"
}

converged() {
  chain_exists && guard_present && guard_first
}

# How many copies of the guard live in the chain. More than one is not an
# outage (the first one still returns) but it is drift: collapse it, or the next
# debugger inherits an unexplained pile.
guard_count() {
  local n
  n="$(iptables -t "$TABLE" -S "$CHAIN" 2>/dev/null | grep -cE -- "$MARK_RE.*-j RETURN" || true)"
  printf '%s\n' "${n:-0}"
}

state_of() {
  if ! chain_exists; then
    if unreadable; then echo unreadable; else echo absent; fi
  elif ! guard_present; then echo missing
  elif [ "$(guard_count)" -gt 1 ]; then echo duplicated
  elif ! guard_first; then echo misordered
  else echo ok
  fi
}

repair() {
  local n
  # Drop every copy (normally one), then insert at position 1.
  n=0
  while guard_present && [ "$n" -lt 10 ]; do
    iptables -t "$TABLE" -D "$CHAIN" -m mark --mark "$MARK" -j RETURN
    n=$((n + 1))
  done
  iptables -t "$TABLE" -I "$CHAIN" 1 -m mark --mark "$MARK" -j RETURN
}

# Notify only when a run ENTERS a non-ok outcome, i.e. on the transition that
# carries new information. Recovery is deliberately silent: the next rule-loss
# would otherwise produce two messages for one event (repair + recovery) and the
# signal ages badly. Silence when already non-ok prevents one POST per minute
# while the agent keeps wiping the rule.
notify() {
  local outcome="$1" detail="$2" total msg
  total="$(repaired_total)"
  case "$outcome" in
    repaired) msg="guard was lost/misordered and has been reinstated (repairs so far: $total)" ;;
    absent)   msg="chain $CHAIN is gone (Cilium without iptables?); guard not applied" ;;
    cannot)   msg="could not converge after $RETRIES attempts; Gateway upstreams will 503" ;;
    *) return 0 ;;
  esac
  echo "NOTIFY[$outcome]: $msg ($detail)"
  if [ -n "${NTFY_URL:-}" ]; then
    curl -sS --max-time 10 \
      -H "Title: cilium guard $outcome on $(hostname)" \
      -H "Priority: high" \
      -H "Tags: warning,cilium" \
      -d "$msg" "$NTFY_URL" >/dev/null 2>&1 \
      || echo "WARNING: ntfy POST failed — this log line IS the alert."
  else
    echo "WARNING: NTFY_URL unset — this log line IS the alert."
  fi
}

repaired_total() {
  cat "$STATE_DIR/repaired-total" 2>/dev/null || echo 0
}

repaired_bump() {
  printf '%s\n' "$(( $(repaired_total) + 1 ))" >"$STATE_DIR/repaired-total" 2>/dev/null || true
}

# Record the outcome and notify only if this run's outcome differs from the last
# recorded one (transition-based, never per tick).
record_outcome() {
  local outcome="$1" detail="$2" prev=""
  mkdir -p "$STATE_DIR" 2>/dev/null || true
  [ -r "$STATE_FILE" ] && prev="$(cat "$STATE_FILE" 2>/dev/null || true)"
  [ "$prev" = "$outcome" ] || notify "$outcome" "$detail"
  printf '%s\n' "$outcome" >"$STATE_FILE" 2>/dev/null || true
  export_metrics "$outcome"
}

# --- Observability ------------------------------------------------------------
# Why this exists: the counter above reached 226 repairs in nine days and NOTHING
# read it. The guard is the only thing standing between a rebuilt chain and a
# total Gateway outage, so its own liveness has to be a series, not a file you
# cat by hand. See odd/tasks/host-plane-guard-observability.md.
#
# Why a textfile and not an exporter: node-exporter already mounts the host root
# (hostRootFsMount) and runs as uid 65534, so this directory is readable without
# a new mount, a new credential or a new process on the node.
#
# Why atomic and 0644: a half-written file breaks the WHOLE scrape, not one
# series; and 65534 cannot read a 0600 artefact.
#
# Why its OWN subdirectory: a textfile directory is a shared namespace, not a
# private one. A foreign .prom declaring the same metric name with a different
# `# HELP` makes client_golang reject the ENTIRE gather - every series the
# collector emits disappears while the endpoint still answers 200 (measured
# 2026-11-16, docs/til/2026-11-16-textfile-dir-is-a-shared-namespace.md). The
# subdirectory is the isolation: only this script writes there, so nothing else
# on the node can take the guard's own health down with it. Mode 0755 because
# node-exporter traverses it as 65534.
METRICS_FILE="$STATE_DIR/textfile/metrics.prom"
export_metrics() {
  local outcome="$1" in_place=0 stamp
  stamp="$(date +%s)"
  # A repair that succeeded left the guard in place: `repaired` is success, and
  # only `unreadable`/`absent`/`cannot` mean the chain is unprotected right now.
  case "$outcome" in ok|repaired) in_place=1 ;; esac
  mkdir -p "$STATE_DIR/textfile" 2>/dev/null || true
  chmod 755 "$STATE_DIR/textfile" 2>/dev/null || true
  {
    printf '%s\n' \
      '# HELP cilium_pre_mangle_guard_last_run_timestamp_seconds Unix time of the last completed converge run.' \
      '# TYPE cilium_pre_mangle_guard_last_run_timestamp_seconds gauge' \
      "cilium_pre_mangle_guard_last_run_timestamp_seconds $stamp" \
      '# HELP cilium_pre_mangle_guard_repaired_total Repairs performed since the state dir was created.' \
      '# TYPE cilium_pre_mangle_guard_repaired_total counter' \
      "cilium_pre_mangle_guard_repaired_total $(repaired_total)" \
      '# HELP cilium_pre_mangle_guard_in_place 1 when the guard is first in the chain after this run, 0 when the chain is unprotected.' \
      '# TYPE cilium_pre_mangle_guard_in_place gauge' \
      "cilium_pre_mangle_guard_in_place $in_place"
  } >"$METRICS_FILE.tmp" 2>/dev/null \
    && chmod 644 "$METRICS_FILE.tmp" 2>/dev/null \
    && mv "$METRICS_FILE.tmp" "$METRICS_FILE" 2>/dev/null \
    || true
}

cmd_status() {
  local st; st="$(state_of)"
  case "$st" in
    ok) echo "PRESENT+FIRST: chain $CHAIN, -m mark --mark $MARK -j RETURN" ;;
    missing) echo "ABSENT: guard missing from chain $CHAIN (Gateway upstreams will 503)" ;;
    misordered) echo "MISORDERED: guard is not first in $CHAIN (Cilium's rewrite runs first)" ;;
    duplicated) echo "DUPLICATED: $(guard_count) copies of the guard in $CHAIN (drift; converge collapses them)" ;;
    absent) echo "NO CHAIN: $CHAIN does not exist (Cilium not installing iptables rules?)" ;;
    unreadable) echo "UNREADABLE: cannot read $CHAIN without root (that is not 'absent')" ;;
  esac
  [ "$st" = ok ]
}

cmd_converge() {
  local attempt start outcome
  start="$(state_of)"
  if [ "$start" = ok ]; then
    record_outcome ok "already converged"
    echo "ok: guard present and first (repairs so far: $(repaired_total))"
    return 0
  fi
  if [ "$start" = unreadable ]; then
    record_outcome unreadable "cannot read $CHAIN"
    echo "error: cannot read $CHAIN without root (try: doas ${0##*/} converge)" >&2
    return 21
  fi
  if [ "$start" = absent ]; then
    record_outcome absent "chain $CHAIN missing"
    echo "warning: chain $CHAIN absent — nothing to guard"
    return 20
  fi
  for attempt in $(seq 1 "$RETRIES"); do
    echo "repairing (attempt $attempt/$RETRIES, found: $start)"
    repair || true
    if converged; then
      repaired_bump
      record_outcome repaired "was $start"
      echo "repaired: guard reinstated first in $CHAIN (repairs so far: $(repaired_total))"
      return 10
    fi
    sleep 1
  done
  outcome="cannot"
  record_outcome "$outcome" "found $start"
  echo "error: could not converge after $RETRIES attempts" >&2
  return 21
}

cmd_remove() {
  # Capability, not identity: ask iptables, do not check who we are. A refused
  # read must never be reported as "nothing to remove".
  if ! chain_exists; then
    if unreadable; then
      echo "error: cannot read $CHAIN without root (try: doas ${0##*/} remove)" >&2
      return 21
    fi
    echo "chain $CHAIN does not exist — nothing to remove"
    return 0
  fi
  local n; n=0
  while guard_present && [ "$n" -lt 10 ]; do
    iptables -t "$TABLE" -D "$CHAIN" -m mark --mark "$MARK" -j RETURN
    n=$((n + 1))
  done
  echo "removed $n occurrence(s) of the guard"
}

case "${1:-status}" in
  status) cmd_status ;;
  converge) cmd_converge ;;
  remove) cmd_remove ;;
  *) usage ;;
esac
