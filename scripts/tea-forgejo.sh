#!/usr/bin/env bash
# tea-forgejo — run `tea` against the in-cluster Forgejo.
#
# SSOT: scripts/tea-forgejo.sh in the homelab repo. `~/.local/bin/tea-forgejo` is
# a thin shim that execs this file, so the wrapper is versioned and any clone can
# read it instead of depending on one machine's home directory.
#
# Why this exists: the Gateway's :443 front door used to answer 403 from Envoy
# (upstream cilium/cilium#49297), so a login pointing at
# https://forgejo.athanor.local did not work. The in-cluster ClusterIP path was
# unaffected by that bug, so this wrapper transparently ensures a local
# port-forward to the Forgejo Service and drives tea through the pre-existing
# `local` tea login. It is version-independent: it kept working after the
# workaround was reverted (odd/tasks/fix-gateway-403.md F4, forgejo/main@6f826488),
# unlike the retired :9443 bypass lane, which was deleted by that revert.
#
# BACKEND RESOLUTION (two tiers). The wrapper drives tea through one of two
# authenticated logins, chosen by probing what is actually reachable:
#   Tier 1 (the :9443 bypass lane, RETIRED by the F4 gateway revert): if a tea
#     login whose URL contains ":9443" exists AND its /api/healthz returns
#     200, that login is injected. The lane is gone, so this probe fails fast
#     and tier 2 serves; the probe-first shape stays so a future lane needs
#     no wrapper change (see runbook in docs/guides/tea-agent-skills.md).
#   Tier 2 (ClusterIP tunnel): otherwise the wrapper injects --login local and
#     ensures a local port-forward to svc/forgejo-forgejo-http, exactly as the
#     base wrapper did.
#   TEA_FORGEJO_BACKEND=9443|clusterip forces a tier (for tests / when the probe
#     is undesirable). An explicit --login from the caller is always honoured and
#     never duplicated or replaced by the probe.
#
# Flag injection is CONDITIONAL and PROBED, never assumed. `tea` defines
# --login/--repo per leaf subcommand, and Go's flag parser stops at the first
# positional, so flags must land immediately after the subcommand path. Probing
# is what makes that safe:
#   - `tea runners list` defines neither flag, so injecting would fail with
#     `flag provided but not defined: -login`. (Incident, 2026-10-18.)
#   - `tea repos` and `tea clone` define --login but NOT --repo.
#   - `tea actions secrets` (parent) defines neither, while
#     `tea actions secrets list` (leaf) defines both -- so the injection point
#     has to be chosen by path depth, not by the first command name.
# The subcommand path is resolved by MEMBERSHIP, not by exit codes: the first
# non-flag token is taken as the command, then each following token is admitted
# only if it appears in the `COMMANDS:` block of the previous token's help. That
# is deliberate -- `tea pulls 14 -h` and `tea runners -h` both exit 1 with the
# same "No help topic" text, so a status-code test cannot tell a positional from
# a real command. Cost is one `-h` per path element, about 16ms each.
#
# Known limitation: a command with no help topic exposes no flag list, so it is
# treated as taking neither flag and the wrapper warns. Hidden commands such as
# `runners` cut the walk short at depth 1 for the same reason. Any subcommand the
# probe cannot read is reachable by calling `tea` directly with explicit flags.
#
# The walk is bounded at three path elements. That bound is measured on tea 0.16.0
# rather than assumed -- no command path in the tree is deeper; the enumeration is
# recorded in the tracker (odd/tasks/tea-forgejo-access.md). Note that two parsers
# agreeing is NOT proof of completeness, since they can share a blind spot: the
# decisive count is `COMMANDS:` entries DROPPED, with the block bounded by the
# first column-0 line rather than by the first blank line. A future tea release
# that adds a four-element path would stop this probe one element short and inject
# the flags in the wrong position -- the original incident again, but silently.
#
# When a subcommand defines no --login, there is nothing to inject and tea falls
# back to its DEFAULT login. Nothing is default on this machine, so tea silently
# falls back further to the `codeberg` mirror. The wrapper cannot fix that for
# such subcommands (`tea runners`, `tea admin`, `tea keys`, `tea whoami`, and
# parents like `tea actions secrets`); it warns on stderr instead. Those commands
# only reach Forgejo after `tea logins default local`, which is a machine-global
# change -- see the tracker's D1 ruling for why the wrapper does not set one.
#
# Repo slug: TEA_FORGEJO_REPO wins, otherwise it is derived from the `forgejo`
# git remote. When a subcommand does need --repo and neither is available, the
# wrapper fails fast with an actionable message (exit 2) rather than letting tea
# report something confusing. Subcommands that do not accept --repo never need a
# slug and never fail for its absence.
#
# Sensitive data: this wrapper must never print credentials and must never echo
# the argument vector it injects. It does not read `$XDG_CONFIG_HOME/tea/config.yml`
# -- that file holds access tokens. Error and warning text names files and
# subcommands, never contents. Keep it that way: verify Forgejo access by effect
# (health endpoint, HTTP status, the consumer's log), never by printing a token,
# and never print a Kubernetes Secret's data -- `jsonpath='{.data}'` and
# `custom-columns='KEYS:.data'` DEREFERENCE the map and print values. Key names
# only: `-o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'`.
#
# doctor subcommand (read-only): reports the HTTP status of :443, :9443 and the
# local port-forward, the port-forward PID (if any), and lists logins WITHOUT
# their tokens. It never starts a port-forward and never prints secrets.
#
# Usage (same arguments as `tea`, plus `doctor`):
#   tea-forgejo pulls list --limit 10 -o simple
#   tea-forgejo pulls 14
#   tea-forgejo pulls create --title "fix: ..." \
#     --description-file /tmp/opencode/pr-body.md --base main --head fix/foo
#   tea-forgejo doctor
#
# Environment:
#   TEA_FORGEJO_REPO        repo slug, default derived from `forgejo` git remote
#   TEA_FORGEJO_PORT        local port for the forward, default 3000
#   TEA_FORGEJO_BACKEND     force a tier: "9443" or "clusterip"
set -euo pipefail

export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

local_port="${TEA_FORGEJO_PORT:-3000}"
state_dir="${XDG_RUNTIME_DIR:-/tmp}"
log="${TMPDIR:-/tmp}/tea-forgejo-forward-${local_port}.log"
pidfile="${state_dir}/tea-forgejo-pf-${local_port}.pid"

health() {
  curl -sf -o /dev/null --max-time 2 \
    "http://localhost:${local_port}/api/healthz" 2>/dev/null
}

# Probe the retired :9443 bypass lane DIRECTLY (CA by default, never -k).
# Post-F4 the lane is deleted, so this fails fast (connection refused) and the
# caller falls through to tier 2. Kept probe-first: no kubectl, no tunnel.
health_9443() {
  curl -sf -o /dev/null --max-time 2 \
    "https://forgejo.athanor.local:9443/api/healthz" 2>/dev/null
}

# Print an HTTP status code (e.g. 200, 403, 000) for doctor. CA by default.
http_code() {
  curl -s -o /dev/null -w '%{http_code}' --max-time 2 "$1" 2>/dev/null || printf '000'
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
  for _ in $(seq 1 25); do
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

# A flag definition line in tea's help starts with the long form, e.g.
# "   --login string, -l string   Use a different Gitea Login. Optional".
has_flag() {
  printf '%s\n' "$1" | grep -qE "^[[:space:]]+$2([[:space:]]|,)"
}

# Subcommand names (and aliases) listed in a help text's COMMANDS block. The
# description column is separated by two or more spaces, so cut there and split
# what is left on commas.
subcommands_of() {
  printf '%s\n' "$1" | awk '
    /^COMMANDS:/ { inb=1; next }
    inb && (/^[[:space:]]*$/ || /^[A-Z]/ || /^GLOBAL/) { inb=0 }
    inb {
      line=$0
      sub(/^[[:space:]]+/, "", line)
      if (match(line, /[[:space:]][[:space:]]+/)) line=substr(line, 1, RSTART-1)
      gsub(/[[:space:]]+$/, "", line)
      n=split(line, parts, ",")
      for (i=1; i<=n; i++) {
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", parts[i])
        if (parts[i] != "") print parts[i]
      }
    }
  '
}

# Name of the tea login whose URL contains ":9443" (the bypass lane). Prints it
# and returns 0, or prints nothing and returns 1 if there is no such login.
probe_9443_login_name() {
  local login_info found
  login_info="$(tea logins list 2>/dev/null)" || return 1
  # tea's table is pipe-delimited on "│"; column 3 is URL, column 2 is NAME.
  found="$(printf '%s\n' "$login_info" | awk -F'│' '
    $3 ~ /:9443/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }
  ')"
  [ -n "$found" ] || return 1
  printf '%s' "$found"
}

args=("$@")

# Flags the caller already passed anywhere in argv are never duplicated.
seen_login=0
seen_repo=0
for a in "$@"; do
  case "$a" in
    --login|--login=*|-l|-l=*) seen_login=1 ;;
    --repo|--repo=*|-r|-r=*)   seen_repo=1 ;;
  esac
done

# Asking for help needs no routing, and no warning either.
wants_help=0
for a in "$@"; do
  case "$a" in -h|--help) wants_help=1 ;; esac
done

# `doctor` is read-only diagnostics: resolve here, before any flag injection,
# so it never touches kubectl, the port-forward, or tea's consumer path.
if [ "${args[0]:-}" = "doctor" ]; then
  echo "=== tea-forgejo doctor ==="
  echo
  echo "Logins (tokens never printed):"
  tea logins list 2>/dev/null || echo "(could not list logins)"
  echo
  echo "Health (HTTP status, CA by default):"
  printf '  :443  (forgejo.athanor.local)       %s\n' "$(http_code https://forgejo.athanor.local/api/healthz)"
  printf '  :9443 (forgejo.athanor.local:9443)  %s\n' "$(http_code https://forgejo.athanor.local:9443/api/healthz)"
  printf '  :%s (localhost port-forward)         %s\n' "$local_port" "$(http_code "https://localhost:${local_port}/api/healthz")"
  echo
  if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile" 2>/dev/null || true)" 2>/dev/null; then
    echo "Port-forward: running (PID $(cat "$pidfile"))"
  else
    echo "Port-forward: not running"
  fi
  echo
  echo "Note: 'tea logins status' is NOT a health check -- it reports a false"
  echo "      negative (403 'read:user' scope) for repo-scoped tokens that DO work"
  echo "      for repo endpoints. Use this command for real diagnostics."
  echo "      Run 'scripts/tea-forgejo.sh doctor' for full status."
  exit 0
fi

# Resolve the subcommand path. The first token is always taken as the command:
# hidden commands such as `runners` do not appear in `tea --help`, and commands
# without help topics cannot be validated by exit code either.
path_len=0
path_help=""
if [ "${#args[@]}" -gt 0 ]; then
  case "${args[0]}" in
    -*) ;; # starts with a flag: the subcommand cannot be identified
    *)
      path_len=1
      path_help="$(tea "${args[0]}" -h 2>&1 || true)"
      depth=1
      while [ "$depth" -lt 3 ] && [ "$depth" -lt "${#args[@]}" ]; do
        case "${args[$depth]}" in
          -*) break ;;
        esac
        if ! subcommands_of "$path_help" | grep -qxF -- "${args[$depth]}"; then
          break
        fi
        depth=$((depth + 1))
        path_len=$depth
        path_help="$(tea "${args[@]:0:$path_len}" -h 2>&1 || true)"
      done
      ;;
  esac
fi

# ---- Backend resolution (S6/S15/S20): never let a probe exit kill the shell ----
# injected_login is what we would pass as --login if the caller did not supply
# one and the subcommand accepts it. "" is impossible (we always pick a tier);
# "local" is the ClusterIP/tier-2 login; <name> is a :9443 login (tier 1).
# needs_forward=true only for the tier-2 path (ClusterIP tunnel).
injected_login=""
needs_forward=1

if [ -n "${TEA_FORGEJO_BACKEND:-}" ]; then
  case "${TEA_FORGEJO_BACKEND}" in
    9443)
      if ! probe_name="$(probe_9443_login_name 2>/dev/null || true)" || [ -z "$probe_name" ]; then
        echo "tea-forgejo: TEA_FORGEJO_BACKEND=9443 but no login with ':9443' in its" >&2
        echo "  URL was found in 'tea logins list'. Run 'tea-forgejo doctor' to inspect" >&2
        echo "  the available logins, or remove the override to fall back to the" >&2
        echo "  ClusterIP tunnel." >&2
        exit 1
      fi
      injected_login="$probe_name"
      needs_forward=0
      ;;
    clusterip)
      injected_login="local"
      needs_forward=1
      ;;
    *)
      echo "tea-forgejo: TEA_FORGEJO_BACKEND='${TEA_FORGEJO_BACKEND}' is unknown" >&2
      echo "  (expected '9443' or 'clusterip')" >&2
      exit 1
      ;;
  esac
else
  # probe-first: a healthy :9443 lane wins; otherwise fall back to clusterip.
  # The subshell is guarded so a failing probe (no tea / no logins) can never
  # trip `set -e` and abort the wrapper (S15) -- see the fallback defaults below.
  probe_name="$(probe_9443_login_name 2>/dev/null || true)"
  if [ -n "$probe_name" ] && health_9443; then
    injected_login="$probe_name"
    needs_forward=0
  fi
  # No :9443 login OR it was not healthy: fall back to the clusterip tier. The
  # locals above already default to login="local", needs_forward=1, so an empty
  # injected_login simply confirms the fallthrough.
  [ -n "$injected_login" ] || { injected_login="local"; needs_forward=1; }
fi

extra=()
warn_no_login=0

if [ "$path_len" -gt 0 ]; then
  if has_flag "$path_help" --login; then
    [ "$seen_login" = 1 ] || extra+=(--login "$injected_login")
  else
    warn_no_login=1
  fi

  if has_flag "$path_help" --repo; then
    if [ "$seen_repo" = 0 ]; then
      if slug="$(repo_slug)"; then
        extra+=(--repo "$slug")
      else
        echo "tea-forgejo: '${args[0]}' needs a repo slug but there is no 'forgejo' git" >&2
        echo "  remote in $PWD and TEA_FORGEJO_REPO is unset. Fix one of these:" >&2
        echo "    - run from a checkout that has the forgejo remote (git remote -v)" >&2
        echo "    - pass --repo <owner>/<name> yourself" >&2
        echo "    - export TEA_FORGEJO_REPO=<owner>/<name>" >&2
        exit 2
      fi
    fi
  fi
else
  echo "tea-forgejo: could not identify a tea subcommand in the arguments (they start" >&2
  echo "  with a flag), so no --login/--repo was injected. Put the subcommand first," >&2
  echo "  e.g. 'tea-forgejo pulls list -o simple', or call tea directly with explicit" >&2
  echo "  --login/--repo." >&2
fi

# Naming the subcommand is fine; the wrapper never echoes the injected values.
if [ "$warn_no_login" = 1 ] && [ "$wants_help" = 0 ] && [ "$path_len" -gt 0 ]; then
  case "${args[0]}" in
    logins|login|logout|help)
      ;; # purely local; no server context to get wrong
    *)
      case "$path_help" in
        *"COMMANDS:"*)
          ;; # a parent command: it just prints its help, nothing reaches a server
        *)
          echo "tea-forgejo: '${args[0]}' takes neither --login nor --repo, so it uses tea's DEFAULT" >&2
          echo "  login. Nothing is default here, so it targets the codeberg MIRROR. For Forgejo," >&2
          echo "  run 'tea logins default local' once (machine-global) or call tea directly." >&2
          ;;
      esac
      ;;
  esac
fi

if [ "$needs_forward" = 1 ]; then
  ensure_forward
fi

# ---- Assemble final argv: subcommand path + injected flags + remaining args ----
final=()
if [ "$path_len" -gt 0 ]; then
  final+=("${args[@]:0:$path_len}")
fi
if [ "${#extra[@]}" -gt 0 ]; then
  final+=("${extra[@]}")
fi
if [ "$path_len" -lt "${#args[@]}" ]; then
  final+=("${args[@]:$path_len}")
fi

exec tea "${final[@]}"
