#!/usr/bin/env bash
# check-gateway-martians.sh — report-only watcher for the Gateway L7
# transparent-socket mark-clobber outage class (2026-11-06: every Gateway
# route 503 after exactly 5s).
#
# WHAT IT WATCHES
#   The node-level signature of that incident: Tailscale sets
#   net.ipv4.conf.all.src_valid_mark=1 (the trigger) and Cilium's
#   transparent-socket mangle rule then clobbers the Envoy upstream reply
#   mark, so fib_validate_source drops the replies as martian sources.
#   No /proc/net/snmp counter moves; the ONLY counter that tracked the
#   drops 1:1 is in_martian_src in /proc/net/stat/rt_cache (the effect).
#   Four distinguished states, not one boolean:
#     1. HEALTHY  trigger absent (src_valid_mark=0) + no martian delta.
#     2. LATENT   trigger present (src_valid_mark=1) + no martian delta
#        yet — the combination that kills the Gateway can arm without
#        traffic, so this is reported, not silent-green.
#     3. ACTIVE   martian delta > 0 across two in-run reads — drops are
#        happening now; loud in every mode.
#     4. UNDETERMINED  a source is unreadable/unparsable; exit 2.
#   Report-only: never remediates (no iptables/sysctl write, no restart).
#   Unprivileged: reads world-readable /proc + `ip -s rule` only.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation
#   cron against the long-lived checkout, never a worktree, never in-cluster.
#   The push goes to an EXTERNAL ntfy topic so the alert survives the very
#   Gateway outage it reports (alert-path independence).
#
# Usage:
#   ./scripts/check-gateway-martians.sh          # verbose human report
#   ./scripts/check-gateway-martians.sh status    # same report (verb alias)
#   ./scripts/check-gateway-martians.sh --cron   # quiet: output only on transition/error
#
# Automation (weekly workstation cron, Monday 11:00 house slot):
#   0 11 * * 1 NTFY_URL=https://ntfy.sh/<long-random-topic> /home/aner/workspaces/homelab/scripts/check-gateway-martians.sh --cron >> /home/aner/.local/state/gateway-martians.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it).
#
# Environment:
#   NTFY_URL            REQUIRED in --cron mode (external topic URL).
#   PROC_ROOT           /proc override for tests (default /proc).
#   IP_RULE_CMD         command printing `ip rule` output (default "ip -s rule").
#   MARTIAN_INTERVAL    seconds between the two in-run rt_cache reads (default 2).
#   STATE_FILE          override the state file location (tests use a temp file).
# State file (line 1 is the verdict):
#   <STATE>
#
# Exit codes (watcher standard): 0 = check completed (any verdict);
# 2 = state undetermined (source unreadable, unparsable, or misconfigured).

set -euo pipefail

PROC_ROOT="${PROC_ROOT:-/proc}"
IP_RULE_CMD="${IP_RULE_CMD:-ip -s rule}"
MARTIAN_INTERVAL="${MARTIAN_INTERVAL:-2}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${STATE_FILE:-$STATE_DIR/gateway-martians.state}"
NTFY_URL="${NTFY_URL:-}"

MODE="human"
if [[ "${1:-}" == "--cron" ]]; then MODE="cron"; fi
if [[ "${1:-}" == "status" ]]; then MODE="human"; fi
if [[ "$MODE" == "cron" && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode." >&2
  exit 2
fi

log() { if [[ "$MODE" == "human" ]]; then echo "$*"; fi; }

# --- probe 1: src_valid_mark trigger (world-readable sysctl) ---
svm_file="$PROC_ROOT/sys/net/ipv4/conf/all/src_valid_mark"
svm=""
if [[ -r "$svm_file" ]]; then
  svm="$(tr -d '[:space:]' < "$svm_file" 2>/dev/null || true)"
fi
if [[ "$svm" != "0" && "$svm" != "1" ]]; then
  msg="UNDETERMINED — cannot read src_valid_mark ($svm_file)"
  if [[ "$MODE" == "cron" ]]; then
    echo "$msg"  # cron: source unreachable is loud by contract
    if [[ -n "$NTFY_URL" ]]; then
      curl -sS --max-time 15 -H "Title: gateway-martians UNDETERMINED" \
        --data-binary "$msg" "$NTFY_URL" >/dev/null 2>&1 || true
    fi
  else
    echo "$msg"
  fi
  exit 2
fi

# --- probe 2: in_martian_src delta across two bounded in-run reads ---
read_martians() { # prints summed in_martian_src, or "UNREADABLE"
  local f="$PROC_ROOT/net/stat/rt_cache"
  [[ -r "$f" ]] || { echo "UNREADABLE"; return 0; }
  local idx
  idx="$(head -n 1 "$f" 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i=="in_martian_src") print i}' || true)"
  [[ -n "$idx" ]] || { echo "UNREADABLE"; return 0; }
  awk -v c="$idx" 'NR>1 {s+=strtonum("0x" $c)} END {if (NR<2) {print "UNREADABLE"} else {print s+0}}' "$f" 2>/dev/null || echo "UNREADABLE"
}

m1="$(read_martians)"
sleep "$MARTIAN_INTERVAL" 2>/dev/null || true
m2="$(read_martians)"
if [[ "$m1" == "UNREADABLE" || "$m2" == "UNREADABLE" ]]; then
  msg="UNDETERMINED — cannot parse $PROC_ROOT/net/stat/rt_cache (in_martian_src)"
  if [[ "$MODE" == "cron" ]]; then
    echo "$msg"
    if [[ -n "$NTFY_URL" ]]; then
      curl -sS --max-time 15 -H "Title: gateway-martians UNDETERMINED" \
        --data-binary "$msg" "$NTFY_URL" >/dev/null 2>&1 || true
    fi
  else
    echo "$msg"
  fi
  exit 2
fi
delta=$((m2 - m1))
if [[ "$delta" -lt 0 ]]; then delta=0; fi  # counter reset / CPU hotplug: not a drop

# --- probe 3 (context only): ip rule present? never fails the verdict ---
if ! $IP_RULE_CMD >/dev/null 2>&1; then
  log "note: ip-rule output unreadable; verdict from proc counters only"
fi

# --- verdict ---
if [[ "$delta" -gt 0 ]]; then
  state="ACTIVE"
  detail="in_martian_src delta +$delta over ${MARTIAN_INTERVAL}s (src_valid_mark=$svm): upstream replies dropping as martian sources now"
elif [[ "$svm" == "1" ]]; then
  state="LATENT"
  detail="src_valid_mark=1 with no martian delta yet: trigger armed (Tailscale sets it), Gateway L7 dies on next transparent-socket traffic"
else
  state="HEALTHY"
  detail="src_valid_mark=0, in_martian_src delta 0 over ${MARTIAN_INTERVAL}s"
fi

log "gateway-martians: $state — $detail"

# --- transition push (cron only) ---
previous="unknown"
if [[ -f "$STATE_FILE" ]]; then previous="$(head -n 1 "$STATE_FILE" 2>/dev/null || echo unknown)"; fi
if [[ -z "$previous" ]]; then previous="unknown"; fi

if [[ "$MODE" == "cron" ]]; then
  if [[ "$state" != "$previous" ]]; then
    mkdir -p "$(dirname "$STATE_FILE")"
    printf '%s\n' "$state" > "$STATE_FILE"
    curl -sS --max-time 15 -H "Title: gateway-martians $previous -> $state" \
      --data-binary "gateway-martians $previous -> $state: $detail" \
      "$NTFY_URL" >/dev/null 2>&1 \
      || { echo "ERROR: ntfy push failed." >&2; exit 2; }
    echo "gateway-martians $previous -> $state: $detail"
  fi
fi
exit 0
