#!/usr/bin/env bash
# gt-harness — drive the `gt` CLI against Forgejo with the credential
# materialized from OpenBao.
#
# SSOT: scripts/gt-harness.sh in the homelab repo. `~/.local/bin/gt-harness`
# may be a thin shim that execs this file, so the wrapper is versioned and any
# clone can read it instead of depending on one machine's home directory.
#
# Normative source: docs/conventions/host-credential-standard.md (the one
# pop-up rule, the routes, the forbidden list) and docs/guides/gt-agent-skills.md
# (`gt` rules). scripts/gh-harness.sh is the sibling for GitHub; this file
# mirrors its shape on purpose.
#
# Why this exists: `gt` keeps account tokens in the system keyring and reads
# them on every invocation, so a keyring-backed `gt` asks KeePassXC for access
# once per command (per-D-Bus-connection authorization — the same model as
# `gh`, keepassxreboot/keepassxc#7464). The agent path never touches the
# keyring: the token is read from OpenBao and handed to the child process as
# GITEA_TOKEN, which `gt` uses instead of any stored credential (env-only, no
# persisted login — docs/conventions/forgejo-token-lifecycle.md).
#
# Rules this wrapper enforces:
#   1. Exactly one credential in play: an inherited GITEA_TOKEN is refused
#      under the default mode rather than silently overridden, and required
#      under --credential env.
#   2. No keyring fallback: a missing or empty OpenBao record exits non-zero
#      and names the record path and property. The child never runs
#      credential-less, because a credential-less `gt` resolves the keyring.
#   3. Instance and account are pinned (GITEA_CLI_HOST, GITEA_CLI_USER), so the
#      token's identity and the resolved account cannot drift apart.
#   4. `gt auth token` never runs (it prints the access token) and
#      `gt auth login|refresh|logout|switch` are refused (they persist or drop
#      a stored credential — a human act). `auth status` passes through.
#   5. No token value is ever printed, logged or written. Errors name paths,
#      properties, files and exit codes only.
#   6. `doctor` never enumerates accounts: `gt auth status` resolves every
#      stored credential, so it reads the Secret Service per invocation. That
#      command belongs to the human (`scripts/gt-forgejo.sh doctor`).
#   7. Session cache first: an unset BAO_TOKEN is answered from the 6h read-only
#      child cached by `mise run cluster:bao-session`, so a full day of lookups
#      costs one KeePassXC pop-up (docs/conventions/host-credential-standard.md
#      §4, §6). scripts/bao-session.sh owns that file; nothing here re-reads it
#      or re-derives its TTL.
#
# Repo context (--host/--user/-R injection) is NOT this wrapper's job: `run`
# execs scripts/gt-forgejo.sh, which owns it. Credential plane here, context
# plane there, one SSOT each.
#
# Usage:
#   gt-harness status                     # instance, account, credential source (names only)
#   gt-harness doctor                     # credential plane + context health (never `gt auth status`)
#   gt-harness run issue list --limit 1   # exec gt with GITEA_TOKEN from OpenBao
#   gt-harness --credential env run api user
#
# Credential sources (--credential):
#   bao  the Forgejo credential is read from OpenBao and handed to the child
#        process as GITEA_TOKEN (default; the agent path)
#   env  the inherited GITEA_TOKEN is used as-is — for a human who exported an
#        ephemeral minted token per docs/conventions/forgejo-token-lifecycle.md
#
# Environment:
#   GT_AGENT_TOKEN_PATH      OpenBao KVv2 record (default secret/data/host/agent/gt)
#   GT_AGENT_TOKEN_PROPERTY  property holding the token (default forgejo_admin_token)
#   GT_FORGEJO_HOST          instance URL (default https://forgejo.athanor.local)
#   GT_FORGEJO_USER          account name (default forgejo_admin)
#   BAO_ADDR / BAO_TOKEN     OpenBao endpoint and token (eval "$(mise run bao:auth)",
#                            or `mise run cluster:bao-session` for the cached 6h child)
set -euo pipefail

readonly DEFAULT_HOST="https://forgejo.athanor.local"
readonly DEFAULT_USER="forgejo_admin"

# Host-plane agent material. The record lives in OpenBao (the repo's
# machine-material home); one record, one property per consumer. The gh
# sibling is secret/data/host/agent/gh.
readonly TOKEN_PATH_DEFAULT="secret/data/host/agent/gt"
readonly TOKEN_PROPERTY_DEFAULT="forgejo_admin_token"

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly CONTEXT_WRAPPER="${script_dir}/gt-forgejo.sh"

host="${GT_FORGEJO_HOST:-${DEFAULT_HOST}}"
user="${GT_FORGEJO_USER:-${DEFAULT_USER}}"
token_path="${GT_AGENT_TOKEN_PATH:-${TOKEN_PATH_DEFAULT}}"
token_property="${GT_AGENT_TOKEN_PROPERTY:-${TOKEN_PROPERTY_DEFAULT}}"
credential_source="bao"
# Where BAO_TOKEN came from: none (unset, no cache), env (the caller set it),
# or cache (adopted from the 6h session child). Names only.
session_source="none"

die() {
  # die <exit-code> <message...> — names the cause, never a credential.
  local code="$1"
  shift
  printf 'gt-harness: %s\n' "$*" >&2
  exit "$code"
}

usage() {
  sed -n '/^# Usage:/,/^# Environment:/p' "$0" | sed 's/^# \{0,1\}//'
}

adopt_session_token() {
  # Session cache first (host-credential-standard §4/§6): while a 6h read-only
  # child minted by `mise run cluster:bao-session` is live, every lookup below
  # runs with no KeePassXC dialog. scripts/bao-session.sh owns the file, its
  # 0600 rule, its path and its reuse floor, so none of that is re-implemented
  # here; the helper never mints and never touches the keyring.
  if [[ -n "${BAO_TOKEN:-}" ]]; then
    if [[ "${session_source}" == "none" ]]; then
      session_source="env"
    fi
    return 0
  fi
  [[ -x "${script_dir}/bao-session.sh" ]] || return 0
  local session
  session="$(bash "${script_dir}/bao-session.sh" token 2>/dev/null || true)"
  [[ -n "${session}" ]] || return 0
  export BAO_TOKEN="${session}"
  unset session
  session_source="cache"
}

read_openbao_token() {
  # Prints the property value on stdout for the caller to capture. Nothing in
  # this function writes to stderr except a names-only diagnostic.
  command -v bao >/dev/null 2>&1 || die 127 "bao (OpenBao CLI) not found in PATH"
  command -v jq >/dev/null 2>&1 || die 127 "jq not found in PATH"
  adopt_session_token
  [[ -n "${BAO_TOKEN:-}" ]] \
    || die 2 "BAO_TOKEN is unset and no live session cache exists — one authorized pop-up: run 'mise run cluster:bao-session' (mints the 6h read-only child and caches it 0600) or 'eval \"\$(mise run bao:auth)\"' for a root token in this shell, then retry"

  local raw value
  if ! raw="$(bao read -format=json "${token_path}" 2>/dev/null)"; then
    die 2 "cannot read the Forgejo credential from OpenBao (${token_path}) — check BAO_ADDR (${BAO_ADDR:-unset}) and BAO_TOKEN. Connectivity first move is the declarative route: BAO_ADDR=https://bao.athanor.local (no port-forward needed); the manual forward (kubectl port-forward -n openbao svc/openbao-openbao 8200:8200) is break-glass only. A missing record is a refusal, never a keyring fallback: seed ${token_path} property '${token_property}' (docs/conventions/host-credential-standard.md §6)"
  fi
  if ! value="$(printf '%s' "${raw}" | jq -er --arg p "${token_property}" '.data.data[$p] // empty' 2>/dev/null)"; then
    die 2 "property '${token_property}' not found in OpenBao (${token_path}) — seed it or point GT_AGENT_TOKEN_PROPERTY at the right one"
  fi
  [[ -n "${value}" ]] || die 2 "property '${token_property}' is empty in OpenBao (${token_path})"
  printf '%s' "${value}"
}

pin_context() {
  # The instance and the account are part of the decision, not an accident of
  # hosts.yml: exporting them also suppresses gt-forgejo's own --host/--user
  # injection (same values, one source).
  export GITEA_CLI_HOST="${host}"
  export GITEA_CLI_USER="${user}"
}

materialize_bao_credential() {
  # Exactly one credential in play: an inherited env token is refused rather
  # than silently overridden.
  if [[ -n "${GITEA_TOKEN:-}" ]]; then
    die 2 "an env token (GITEA_TOKEN) is already set — unset it before asking for the OpenBao credential, so exactly one credential is in play"
  fi
  local token
  if ! token="$(read_openbao_token)"; then
    exit 2
  fi
  export GITEA_TOKEN="${token}"
  unset token
}

require_env_credential() {
  [[ -n "${GITEA_TOKEN:-}" ]] \
    || die 2 "--credential env requires GITEA_TOKEN to be set (env-only transport; see docs/conventions/forgejo-token-lifecycle.md)"
}

refuse_persisted_auth() {
  # `gt auth token` PRINTS the access token; login/refresh/logout/switch write
  # or delete a stored credential. Neither is an agent operation.
  [[ "${1:-}" == "auth" ]] || return 0
  case "${2:-}" in
    status) return 0 ;;
    token)
      die 2 "refusing 'gt auth token': it prints the access token. Diagnose with 'mise run gt:doctor' (names only)" ;;
    ""|-h|--help)
      return 0 ;;
    *)
      die 2 "refusing 'gt auth ${2}': it persists or drops a stored credential. Logging in is a human act (docs/conventions/forgejo-token-lifecycle.md); the agent path is 'mise run gt:agent'" ;;
  esac
}

cmd_run() {
  [[ $# -gt 0 ]] || die 2 "run requires a gt command (e.g. run issue list --limit 1)"
  refuse_persisted_auth "$@"
  case "${credential_source}" in
    bao) materialize_bao_credential ;;
    env) require_env_credential ;;
    *) die 2 "unknown credential source '${credential_source}': expected bao or env" ;;
  esac
  pin_context
  [[ -x "${CONTEXT_WRAPPER}" ]] \
    || die 127 "context wrapper not executable: ${CONTEXT_WRAPPER} (the credential plane and the context plane are separate scripts)"
  exec "${CONTEXT_WRAPPER}" "$@"
}

cmd_status() {
  printf 'instance:   %s\n' "${host}"
  printf 'account:    %s\n' "${user}"
  printf 'record:     %s (property %s)\n' "${token_path}" "${token_property}"

  if [[ -n "${GITEA_TOKEN:-}" ]]; then
    # An env credential replaces the stored one, so `gt auth status` would show
    # the account's keyring entry as inactive while the env token works. Name
    # the source instead of pretending to read a value.
    printf 'credential: env (GITEA_TOKEN set, never printed)\n'
  else
    printf 'credential: none in this environment (agent path: mise run gt:agent)\n'
  fi

  adopt_session_token
  case "${session_source}" in
    cache)
      printf 'openbao:    cached session child (policy agent-session-reader; mint with: mise run cluster:bao-session)\n' ;;
    env)
      printf 'openbao:    BAO_TOKEN set (BAO_ADDR=%s)\n' "${BAO_ADDR:-unset}" ;;
    *)
      printf "openbao:    BAO_TOKEN unset and no live session cache — run 'mise run cluster:bao-session' (6h child) or eval \"\$(mise run bao:auth)\"\n" ;;
  esac

  if command -v gt >/dev/null 2>&1; then
    printf 'gt:         %s\n' "$(gt --version 2>&1 | head -n 1)"
  else
    printf 'gt:         not found in PATH\n' >&2
    return 127
  fi
}

cmd_doctor() {
  local rc=0
  printf '==> credential plane (gt-harness)\n'
  cmd_status || rc=1

  # Record reachability is probed only when the human already authorized
  # OpenBao in this shell: a doctor run must never trigger the pop-up, and
  # property NAMES are the only thing read out of the record.
  if [[ -n "${BAO_TOKEN:-}" ]]; then
    local raw keys
    if raw="$(bao read -format=json "${token_path}" 2>/dev/null)"; then
      keys="$(printf '%s' "${raw}" | jq -r '.data.data | keys | join(",")' 2>/dev/null || true)"
      printf 'record:     reachable; properties: %s\n' "${keys:-<none>}"
      if printf '%s' "${raw}" | jq -e --arg p "${token_property}" '.data.data[$p] | type == "string" and length > 0' >/dev/null 2>&1; then
        printf 'property:   %s present\n' "${token_property}"
      else
        printf 'property:   %s MISSING or empty\n' "${token_property}" >&2
        rc=1
      fi
    else
      printf 'record:     unreadable or missing (%s) — seed it (standard §6)\n' "${token_path}" >&2
      rc=1
    fi
  else
    printf 'record:     not probed (no credential in this environment — a doctor run never opens a pop-up)\n'
  fi

  printf '\n==> context plane\n'
  # Account enumeration is deliberately NOT part of this doctor: `gt auth
  # status` resolves every stored credential, so a keyring-backed account makes
  # it read the Secret Service on every invocation (measured: with an
  # unreachable D-Bus session bus it reports each keyring account as
  # "credential unavailable", and it does that even when GITEA_TOKEN covers the
  # target instance). An agent diagnostic must not open that pop-up.
  # `scripts/gt-forgejo.sh doctor` stays the human's deeper check.
  if curl -sf -o /dev/null --max-time 2 "${host}/api/healthz" 2>/dev/null; then
    printf 'health:     %s reachable (:443)\n' "${host}"
  else
    printf 'health:     %s unreachable or unhealthy (:443)\n' "${host}" >&2
    rc=1
  fi

  if command -v gt >/dev/null 2>&1; then
    # `gt doctor` checks config, instance reachability, repository and git
    # setup, and resolves no credential (its Account check is skipped while the
    # instance does not answer), so it is safe on the agent path.
    printf 'gt doctor:  config, instance, repository, git\n'
    gt doctor 2>&1 | sed 's/^/  /' || true
  else
    printf 'gt doctor:  skipped (gt not found in PATH)\n' >&2
    rc=127
  fi

  printf "\nAccount enumeration is a human command: \`gt auth status [--verify]\` resolves every stored credential (keyring included) and therefore belongs to \`scripts/gt-forgejo.sh doctor\`, never to an agent flow.\n"
  return "${rc}"
}

main() {
  # The global flag may appear before OR after the subcommand; the first
  # non-flag argument is the subcommand and everything else belongs to it.
  local rest=() arg sub=""
  while [[ $# -gt 0 ]]; do
    arg="$1"
    case "${arg}" in
      --credential) credential_source="${2:-}"; shift 2 ;;
      --credential=*) credential_source="${arg#--credential=}"; shift ;;
      *)
        if [[ -z "${sub}" ]]; then
          sub="${arg}"
        else
          rest+=("${arg}")
        fi
        shift ;;
    esac
  done
  set -- "${rest[@]:-}"

  case "${credential_source}" in
    bao|env) ;;
    *) die 2 "unknown credential source '${credential_source}': expected bao or env" ;;
  esac

  case "${sub}" in
    status) cmd_status ;;
    doctor) cmd_doctor ;;
    run) cmd_run "$@" ;;
    ""|-h|--help|help) usage ;;
    *) usage; die 2 "unknown subcommand: ${sub}" ;;
  esac
}

main "$@"
