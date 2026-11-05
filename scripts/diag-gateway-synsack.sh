#!/bin/sh
# diag-gateway-synsack.sh — correlated PRE/POST mangle LOG for gateway upstream replies.
#
# Privilege model: root ONLY via a doas nopass exception on the INSTALLED path
# (/usr/local/sbin/athanor-gwdiag, root-owned 0755). This repo copy is SOURCE;
# a human promotes it after review (install -o root -g root -m 0755) and owns
# the single doas.d line. The agent NEVER edits the installed copy.
#
# What root CAN do through this wrapper: -j LOG inserts/deletes with the fixed
# GWDIAG- prefixes, ip/dmesg/ss reads. What it CANNOT do: any other iptables
# target, any ip mutation, anything outside the subcommands below.
# full-run always removes its LOG rules (trap EXIT/INT/TERM).
#
# Fixes the 2026-11-06 relay failure mode: waits for the SYN-SENT socket
# (retry loop) instead of sampling ss before curl connects.
set -u

POD_IP="${POD_IP:-10.42.253.29}"
PRE_PREFIX="GWDIAG-PRE: "
POST_PREFIX="GWDIAG-POST: "

die() { echo "gwdiag: $*" >&2; exit 1; }

is_num() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

ss_sport() {
  # envoy upstream sport(s) to the pod currently SYN-SENT; empty when none.
  ss -tnp state syn-sent '( dport = :3000 )' 2>/dev/null \
    | awk '$4 ~ /:3000$/ { n = split($3, a, ":"); print a[n]; }' | head -1
}

wait_sport() {
  timeout="${1:-8}"; i=0
  while [ "$i" -lt "$timeout" ]; do
    sport="$(ss_sport)"
    if [ -n "$sport" ] && is_num "$sport"; then echo "$sport"; return 0; fi
    sleep 1; i=$((i + 1))
  done
  return 1
}

log_on() {
  sport="$1"; is_num "$sport" || die "sport no numerico"
  iptables -t mangle -I PREROUTING -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$PRE_PREFIX" --log-level 7
  iptables -t mangle -I INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$POST_PREFIX" --log-level 7
  echo "log-on sport=$sport"
}

log_off() {
  sport="$1"; is_num "$sport" || die "sport no numerico"
  iptables -t mangle -D PREROUTING -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$PRE_PREFIX" --log-level 7 2>/dev/null || true
  iptables -t mangle -D INPUT -s "$POD_IP" -p tcp --sport 3000 \
    --dport "$sport" -j LOG --log-prefix "$POST_PREFIX" --log-level 7 2>/dev/null || true
  echo "log-off sport=$sport"
}

log_list() {
  iptables -t mangle -L PREROUTING --line-numbers -v -n 2>/dev/null | grep GWDIAG || true
  iptables -t mangle -L INPUT --line-numbers -v -n 2>/dev/null | grep GWDIAG || true
}

route_marks() {
  for m in 0x35550f01 0x35080f01 0x80a00 0xa00 0x80b00; do
    echo "== mark $m"; ip route get 10.42.61.59 mark "$m"
  done
}

full_run() {
  url="${1:-https://forgejo.athanor.local/}"
  sport=""
  cleanup() { [ -n "$sport" ] && log_off "$sport" >/dev/null 2>&1; return 0; }
  trap cleanup EXIT INT TERM
  curl -k -s -o /dev/null --max-time 10 "$url" &
  CURLPID=$!
  sport="$(wait_sport 6)" || {
    kill "$CURLPID" 2>/dev/null || true; wait 2>/dev/null || true
    die "sin SYN-SENT a :3000 en 6s"
  }
  log_on "$sport"
  wait "$CURLPID" 2>/dev/null || true
  sleep 2
  log_off "$sport"
  trap - EXIT INT TERM
  echo "--- GWDIAG sport=$sport"
  dmesg | grep -E "GWDIAG-(PRE|POST): " | grep "DPT=$sport" | tail -6
}

usage() {
  echo "uso: $0 {sport [timeout]|log-on <sport>|log-off <sport>|log-list|route-marks|full-run [url]}" >&2
  exit 2
}

cmd="${1:-}"; case "$cmd" in
  sport) wait_sport "${2:-8}" ;;
  log-on) log_on "${2:-}" ;;
  log-off) log_off "${2:-}" ;;
  log-list) log_list ;;
  route-marks) route_marks ;;
  full-run) full_run "${2:-}" ;;
  *) usage ;;
esac
