#!/usr/bin/env bash
# tea-forgejo — run `tea` against the in-cluster Forgejo.
#
# SSOT: scripts/tea-forgejo.sh in the homelab repo. `~/.local/bin/tea-forgejo` is
# a thin shim that execs this file, so the wrapper is versioned and any clone can
# read it instead of depending on one machine's home directory.
#
# Why this exists: the Gateway's :443 front door answers 403 from Envoy
# (upstream cilium/cilium#49297), so a login pointing at
# https://forgejo.athanor.local does not work. The in-cluster ClusterIP path is
# unaffected by that bug, so this wrapper transparently ensures a local
# port-forward to the Forgejo Service and drives tea through the pre-existing
# `local` tea login. It is version-independent: it keeps working after the
# workaround is reverted, unlike a login pinned to the :9443 bypass lane.
#
# `tea` defines --login/--repo per subcommand, and Go's flag parser stops at the
# first positional argument, so the injected flags go right after the
# subcommand, before any positional.
#
# Usage (same arguments as `tea`):
#   tea-forgejo pulls list --limit 10 -o simple
#   tea-forgejo pulls 14
#   tea-forgejo pulls create --title "fix: ..." \
#     --description-file /tmp/opencode/pr-body.md --base main --head fix/foo
#
# Environment:
#   TEA_FORGEJO_REPO   repo slug, default derived from the `forgejo` git remote
#   TEA_FORGEJO_PORT   local port for the forward, default 3000
set -euo pipefail

export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

local_port="${TEA_FORGEJO_PORT:-3000}"
state_dir="${XDG_RUNTIME_DIR:-/tmp}"
log="${TMPDIR:-/tmp}/tea-forgejo-forward-${local_port}.log"
pidfile="${state_dir}/tea-forgejo-pf-${local_port}.pid"

health() {
  curl -skf -o /dev/null --max-time 2 \
    "https://localhost:${local_port}/api/healthz" 2>/dev/null
}

ensure_forward() {
  health && return 0
  # clear a stale forward from an earlier run (e.g. the pod was rescheduled and
  # the old listener survived); otherwise the new one cannot bind the port.
  # Deliberately pid-based, never pkill -f: a pattern match can hit an
  # unrelated shell whose command line merely mentions the forward.
  if [ -f "$pidfile" ]; then
    oldpid="$(cat "$pidfile" 2>/dev/null || true)"
    if [ -n "$oldpid" ] && kill -0 "$oldpid" 2>/dev/null; then
      kill "$oldpid" 2>/dev/null || true
      sleep 0.3
    fi
    rm -f "$pidfile"
  fi
  setsid kubectl port-forward -n forgejo \
    svc/forgejo-forgejo-http "${local_port}:3000" >"$log" 2>&1 &
  echo $! >"$pidfile"
  local i
  for i in $(seq 1 25); do
    sleep 0.4
    health && return 0
  done
  echo "tea-forgejo: port-forward to svc/forgejo-forgejo-http never came up on :${local_port} (see $log)" >&2
  return 1
}

repo_slug() {
  if [ -n "${TEA_FORGEJO_REPO:-}" ]; then
    printf '%s' "$TEA_FORGEJO_REPO"
    return 0
  fi
  local url
  url="$(git remote get-url forgejo 2>/dev/null || true)"
  [ -n "$url" ] || return 1
  printf '%s' "$url" | sed -E 's#^([^:]+://)?[^/]+/##; s#\.git$##'
}

args=("$@")
seen_login=0
seen_repo=0
for a in "$@"; do
  case "$a" in
    --login|--login=*|-l|-l=*) seen_login=1 ;;
    --repo|--repo=*|-r|-r=*)   seen_repo=1 ;;
  esac
done

extra=()
[ "$seen_login" = 1 ] || extra+=(--login local)
if [ "$seen_repo" = 0 ]; then
  if slug="$(repo_slug)"; then
    extra+=(--repo "$slug")
  else
    echo "tea-forgejo: no forgejo remote here; pass --repo <owner>/<name> or set TEA_FORGEJO_REPO" >&2
    exit 1
  fi
fi

# insertion point: up to two leading non-flag tokens (the subcommand path)
idx=0
while [ "$idx" -lt "${#args[@]}" ] && [ "$idx" -lt 2 ]; do
  case "${args[$idx]}" in
    -*) break ;;
    *) idx=$((idx + 1)) ;;
  esac
done

ensure_forward
exec tea "${args[@]:0:$idx}" "${extra[@]}" "${args[@]:$idx}"
