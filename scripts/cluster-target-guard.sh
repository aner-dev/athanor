#!/usr/bin/env bash
# cluster-target-guard — the one guard every script that mutates a cluster uses.
#
# WHY IT EXISTS
#   A mutation's target must be a DECISION, not an environment. Until
#   odd/tasks/mise-cluster-target.md, `mise.toml` pinned
#   `KUBECONFIG={{env.HOME}}/.kube/config` in the global `[env]`, so every script
#   a task ran resolved the LIVE cluster from the environment — a lane-pointed
#   shell included. Measured 2026-11-16: a
#   `CONFORMANCE_CLUSTER=k3d mise run testing:contract` pointed at a lane
#   resolved to context `athanor` (live); the inline guard of
#   `scripts/zero-trust-smoke.sh` is the only reason no policy was applied.
#   T2 removed that default (S2); this helper is the shared half of S3 — one
#   guard, one declaration per script, instead of N hand-written copies that
#   drift apart the next time one of them is copied.
#
# WHAT IT DOES
#   One question — "is the cluster this kubeconfig points at the one this caller
#   declared?" — answered with a refusal otherwise. It resolves the kubeconfig (a
#   lane file wins over the ambient one), reads the current context with
#   `kubectl config current-context` — a LOCAL read: no API call, no
#   create/apply/delete anywhere in this file — and compares it with the
#   declared target.
#
# DECLARED TARGETS
#   lane            any context named `k3d-*` (a disposable k3d cluster)
#   <literal>       exactly that context: `k3d-my-slug`, or `athanor` for a
#                   script whose intent really is the live cluster
#   A glob is NOT a target. `--expect 'k3d-*'` is a usage error: the declaration
#   is typed by a human in the caller, so a stray `*` is a typo, and a typo that
#   widens a mutation's reach is the failure this guard exists to prevent.
#
# USAGE
#   scripts/cluster-target-guard.sh --expect lane
#   scripts/cluster-target-guard.sh --expect k3d-my-slug --kubeconfig FILE
#   scripts/cluster-target-guard.sh --expect lane --print-kubeconfig
#   scripts/cluster-target-guard.sh --selftest
#
#   --expect <target>      required. `lane`, or a literal context name.
#   --kubeconfig <file>    verify this file. Default: $K3D_KUBECONFIG, else
#                          $KUBECONFIG, else refuse — never an implicit
#                          `~/.kube/config` fallback.
#   --print-kubeconfig     on success print the verified path to stdout (one
#                          line) so the caller can export it for its own run.
#   --selftest             both directions, no cluster: the guard runs against a
#                          stub kubectl and fake kubeconfigs in a temp dir.
#   -h, --help             this text.
#
# EXIT
#   0  the kubeconfig's current context matches the declared target
#   3  refused, or cannot evaluate (no/unknown target, no kubeconfig, unreadable
#      kubeconfig, no kubectl, a context that is not the declared one). Callers
#      that document 2 for "cannot evaluate" map it: `guard || exit 2`.
#
# STDOUT is empty unless --print-kubeconfig; every diagnostic goes to stderr, so
# a caller can capture the path with
#   KCFG="$(guard --expect lane --print-kubeconfig)" || exit 3
# and still see the refusal message on its own stderr.

set -euo pipefail

err() { printf 'cluster-target-guard: %s\n' "$*" >&2; }

usage() { sed -n '2,/^$/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; }

# resolve_kubeconfig — which file the caller means. The lane file wins over the
# ambient one on purpose: the ambient KUBECONFIG is whatever the calling shell
# was pointed at, and that is exactly what silently redirected a lane run to
# prod (measured 2026-11-16). Prints the path; returns 1 when nothing is set.
resolve_kubeconfig() {
  if [ -n "${KCFG_ARG:-}" ]; then
    printf '%s' "$KCFG_ARG"
  elif [ -n "${K3D_KUBECONFIG:-}" ]; then
    printf '%s' "$K3D_KUBECONFIG"
  elif [ -n "${KUBECONFIG:-}" ]; then
    printf '%s' "$KUBECONFIG"
  else
    return 1
  fi
}

# target_matches <declared> <found> — `lane` is the only alias; everything else
# is an exact context name.
target_matches() {
  if [ "$1" = "lane" ]; then
    case "$2" in
      k3d-*) return 0 ;;
      *) return 1 ;;
    esac
  fi
  [ "$2" = "$1" ]
}

# describe_target <declared> — the expected side of the refusal message, in
# words, so the message names the found context and the declared one alike.
describe_target() {
  if [ "$1" = "lane" ]; then
    printf "lane (any context named 'k3d-*')"
  else
    printf "context '%s'" "$1"
  fi
}

# guard <declared> — the check itself. 0 = accepted, 3 = refused/cannot evaluate.
guard() {
  local expect="$1" kcfg rc=0 ctx

  command -v kubectl >/dev/null 2>&1 || {
    err "missing required tool: kubectl"
    return 3
  }

  kcfg="$(resolve_kubeconfig)" || {
    err "no kubeconfig to check: set K3D_KUBECONFIG or KUBECONFIG, or pass --kubeconfig."
    err "a mutation's target is declared, not discovered — this guard will not guess one."
    return 3
  }
  if [ -z "$kcfg" ]; then
    err "no kubeconfig to check: K3D_KUBECONFIG/KUBECONFIG is set but empty."
    return 3
  fi
  [ -f "$kcfg" ] || { err "kubeconfig not found: $kcfg"; return 3; }
  [ -r "$kcfg" ] || { err "kubeconfig not readable: $kcfg"; return 3; }

  ctx="$(kubectl --kubeconfig "$kcfg" config current-context 2>/dev/null)" || rc=$?
  if [ "$rc" -ne 0 ]; then
    err "kubectl could not read a current context from: $kcfg"
    return 3
  fi
  if [ -z "$ctx" ]; then
    err "refusing: kubeconfig '$kcfg' declares no current context"
    err "declared target is $(describe_target "$expect"); nothing was applied."
    return 3
  fi

  if target_matches "$expect" "$ctx"; then
    if [ "${PRINT_KCFG:-0}" -eq 1 ]; then printf '%s\n' "$kcfg"; fi
    return 0
  fi

  err "refusing: found context '$ctx' (kubeconfig $kcfg), expected $(describe_target "$expect")"
  err "the target was declared by the caller; the environment does not get a vote."
  err "nothing was applied, created or deleted — the context was read locally, no cluster was contacted."
  return 3
}

# ------------------------------------------------------------------- selftest
# Both directions, no cluster and no network. A stub `kubectl` answers
# `config current-context` from the `current-context:` line of the FILE it is
# given — so the test also proves which file the guard picked — and logs every
# invocation it receives, so the test can prove the guard's only cluster
# interaction is that local read.
selftest() {
  local tmp rc=0 calls out err kcfg_lane kcfg_live

  tmp="$(mktemp -d)"
  # shellcheck disable=SC2064  # $tmp is expanded now, while it is still in scope
  trap "rm -rf '$tmp'" EXIT
  mkdir -p "$tmp/bin"
  cat >"$tmp/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
# selftest stub: `kubectl --kubeconfig FILE config current-context` prints FILE's
# `current-context:` value. Any other invocation is a bug in the guard.
printf '%s\n' "$*" >>"${GUARD_SELFTEST_LOG:?}"
[ "${1:-}" = "--kubeconfig" ] || exit 1
[ -r "${2:-}" ] || exit 1
[ "${3:-}" = "config" ] && [ "${4:-}" = "current-context" ] || exit 1
sed -n 's/^current-context:[[:space:]]*//p' "${2:-}" | head -1
STUB
  chmod +x "$tmp/bin/kubectl"

  calls="$tmp/calls.log"
  out="$tmp/out"
  err="$tmp/err"
  kcfg_lane="$tmp/lane.kubeconfig"
  kcfg_live="$tmp/live.kubeconfig"
  printf 'apiVersion: v1\nkind: Config\ncurrent-context: k3d-mise-cluster-target\n' >"$kcfg_lane"
  printf 'apiVersion: v1\nkind: Config\ncurrent-context: athanor\n' >"$kcfg_live"

  st_pass() { printf 'ok   %s\n' "$1"; }
  st_fail() { printf 'FAIL %s\n' "$1" >&2; rc=1; }

  # st_invoke [args...] — run the guard with a clean kubeconfig environment.
  # The ambient KUBECONFIG/K3D_KUBECONFIG are dropped so the host shell cannot
  # decide the outcome; env: ST_K3D / ST_KUBECONFIG add one back when a case
  # needs to prove precedence. Sets ST_RC / ST_OUT / ST_ERR and resets $calls.
  st_invoke() {
    local -a e=(-u KUBECONFIG -u K3D_KUBECONFIG "GUARD_SELFTEST_LOG=$calls" "PATH=$tmp/bin:$PATH")
    if [ -n "${ST_K3D:-}" ]; then e+=("K3D_KUBECONFIG=$ST_K3D"); fi
    if [ -n "${ST_KUBECONFIG:-}" ]; then e+=("KUBECONFIG=$ST_KUBECONFIG"); fi
    : >"$calls"
    ST_RC=0
    env "${e[@]}" bash "$0" "$@" >"$out" 2>"$err" || ST_RC=$?
    ST_OUT="$(cat "$out")"
    ST_ERR="$(cat "$err")"
  }

  st_rc() { # $1=label $2=want
    if [ "$ST_RC" -eq "$2" ]; then st_pass "$1 (exit $ST_RC)"
    else st_fail "$1: exit $ST_RC, want $2 — stderr: $ST_ERR"; fi
  }
  st_err_has() { # $1=label $2=needle
    case "$ST_ERR" in
      *"$2"*) st_pass "$1 (stderr names '$2')" ;;
      *) st_fail "$1: stderr lacks '$2' — got: $ST_ERR" ;;
    esac
  }
  st_out_empty() { # $1=label
    if [ -z "$ST_OUT" ]; then st_pass "$1 (stdout empty)"
    else st_fail "$1: unexpected stdout: $ST_OUT"; fi
  }
  st_out_is() { # $1=label $2=want
    if [ "$ST_OUT" = "$2" ]; then st_pass "$1 (stdout = $2)"
    else st_fail "$1: stdout '$ST_OUT', want '$2'"; fi
  }
  st_calls() { # $1=label $2=kubeconfig the guard must have read ("" = no kubectl call)
    local n want
    n="$(wc -l <"$calls")"
    if [ -z "$2" ]; then
      if [ "$n" -eq 0 ]; then st_pass "$1 (kubectl never invoked — no cluster access at all)"
      else st_fail "$1: kubectl invoked $n time(s): $(tr '\n' ';' <"$calls")"; fi
      return
    fi
    want="--kubeconfig $2 config current-context"
    if [ "$n" -eq 1 ] && [ "$(cat "$calls")" = "$want" ]; then
      st_pass "$1 (the only kubectl call was the local 'config current-context' on $2)"
    else
      st_fail "$1: calls = [$(tr '\n' ';' <"$calls")]"
    fi
  }

  echo "cluster-target-guard selftest (stub kubectl, fake kubeconfigs, no cluster)"

  # --- accepted: the declared target
  st_invoke --expect lane --kubeconfig "$kcfg_lane"
  st_rc "lane declaration accepts a k3d-* context" 0
  st_out_empty "lane declaration accepts a k3d-* context"
  st_calls "lane declaration accepts a k3d-* context" "$kcfg_lane"

  st_invoke --expect k3d-mise-cluster-target --kubeconfig "$kcfg_lane"
  st_rc "literal declaration accepts exactly that context" 0
  st_calls "literal declaration accepts exactly that context" "$kcfg_lane"

  st_invoke --expect athanor --kubeconfig "$kcfg_live"
  st_rc "a literal live target is a declaration, not a lane-only filter" 0

  # --- refused: any other context, and the message names both sides
  st_invoke --expect lane --kubeconfig "$kcfg_live"
  st_rc "lane declaration refuses the live context" 3
  st_err_has "lane declaration refuses the live context" "found context 'athanor'"
  st_err_has "lane declaration refuses the live context" "expected lane (any context named 'k3d-*')"
  st_out_empty "lane declaration refuses the live context"
  st_calls "lane declaration refuses the live context" "$kcfg_live"

  st_invoke --expect k3d-mise-cluster-target --kubeconfig "$kcfg_live"
  st_rc "literal declaration refuses a different context" 3
  st_err_has "literal declaration refuses a different context" "found context 'athanor'"
  st_err_has "literal declaration refuses a different context" "expected context 'k3d-mise-cluster-target'"

  printf 'apiVersion: v1\nkind: Config\ncurrent-context: k3d\n' >"$tmp/k3d-bare.kubeconfig"
  st_invoke --expect lane --kubeconfig "$tmp/k3d-bare.kubeconfig"
  st_rc "lane requires the k3d- prefix (context 'k3d' is refused)" 3

  printf 'apiVersion: v1\nkind: Config\n' >"$tmp/no-context.kubeconfig"
  st_invoke --expect lane --kubeconfig "$tmp/no-context.kubeconfig"
  st_rc "a kubeconfig with no current context is refused" 3
  st_err_has "a kubeconfig with no current context is refused" "no current context"

  # --- the kubeconfig is resolved, never guessed
  st_invoke --expect lane --kubeconfig "$tmp/absent.kubeconfig"
  st_rc "a missing kubeconfig is refused" 3
  st_err_has "a missing kubeconfig is refused" "kubeconfig not found"
  st_calls "a missing kubeconfig is refused" ""

  st_invoke --expect lane
  st_rc "no kubeconfig anywhere is refused" 3
  st_err_has "no kubeconfig anywhere is refused" "no kubeconfig to check"
  st_calls "no kubeconfig anywhere is refused" ""

  ST_K3D="$kcfg_lane" ST_KUBECONFIG="$kcfg_live"
  st_invoke --expect lane
  st_rc "K3D_KUBECONFIG wins over the ambient KUBECONFIG" 0
  st_calls "K3D_KUBECONFIG wins over the ambient KUBECONFIG" "$kcfg_lane"
  st_invoke --expect athanor
  st_rc "... and the ambient live file is NOT what gets read" 3
  st_err_has "... and the ambient live file is NOT what gets read" "found context 'k3d-mise-cluster-target'"
  unset ST_K3D ST_KUBECONFIG

  # --- --print-kubeconfig is the caller's way to export the verified path
  st_invoke --expect lane --kubeconfig "$kcfg_lane" --print-kubeconfig
  st_rc "--print-kubeconfig still succeeds" 0
  st_out_is "--print-kubeconfig prints the verified path" "$kcfg_lane"

  # --- a glob is a typo, not a wider target
  st_invoke --expect 'k3d-*' --kubeconfig "$kcfg_lane"
  st_rc "a glob target is a usage error" 3
  st_err_has "a glob target is a usage error" "a glob is not a declaration"
  st_calls "a glob target is a usage error" ""

  st_invoke --kubeconfig "$kcfg_lane"
  st_rc "a missing --expect is a usage error" 3
  st_err_has "a missing --expect is a usage error" "no --expect"

  # --- a broken kubeconfig must not be reported as a context mismatch
  printf 'not: [valid\n' >"$tmp/broken.kubeconfig"
  ST_KUBECONFIG="$tmp/broken.kubeconfig"
  st_invoke --expect lane
  st_rc "an unreadable-to-kubectl kubeconfig is refused" 3
  unset ST_KUBECONFIG

  if [ "$rc" -eq 0 ]; then
    echo "selftest: PASS — both directions, no cluster contacted"
  else
    echo "selftest: FAIL — see the FAIL lines above" >&2
  fi
  return "$rc"
}

# ----------------------------------------------------------------------- main
main() {
  if [ "$#" -eq 0 ]; then
    usage >&2
    exit 3
  fi

  while [ "$#" -gt 0 ]; do
    case "$1" in
      --expect)
        [ "$#" -ge 2 ] || { err "--expect needs a value"; exit 3; }
        EXPECT="$2"; shift 2 ;;
      --expect=*) EXPECT="${1#*=}"; shift ;;
      --kubeconfig)
        [ "$#" -ge 2 ] || { err "--kubeconfig needs a value"; exit 3; }
        KCFG_ARG="$2"; shift 2 ;;
      --kubeconfig=*) KCFG_ARG="${1#*=}"; shift ;;
      --print-kubeconfig) PRINT_KCFG=1; shift ;;
      --selftest) selftest; exit $? ;;
      -h|--help) usage; exit 0 ;;
      *) err "unknown argument: $1"; exit 3 ;;
    esac
  done

  [ -n "${EXPECT:-}" ] || {
    err "no --expect given: declare the target this script mutates (e.g. --expect lane)"
    exit 3
  }
  case "$EXPECT" in
    *[*?[]*)
      err "refusing target '$EXPECT': a glob is not a declaration — name the context, or 'lane' for k3d-*"
      exit 3 ;;
  esac

  guard "$EXPECT"
}

main "$@"