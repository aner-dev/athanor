#!/usr/bin/env bash
# bao-session — mint and reuse the 6h OpenBao child token the agent plane
# reads, so one authorized KeePassXC pop-up per day covers every lookup.
#
# Normative source: docs/conventions/host-credential-standard.md (§4 bounded
# carry-over, §6 host plane, §7 pop-up accounting).
#
# Why this exists: `eval "$(mise run bao:auth)"` exports the *root* token of one
# authorized pop-up into one process. Every command that needs a lookup starts
# its own process, so that export never reaches the next one and the pop-up
# returns per command. The fix is a *child* token of that same unlock: 6h TTL,
# one scoped read-only policy, cached in a 0600 file that any later process can
# read without opening KeePassXC.
#
# Boundaries this script keeps:
#   1. The cached token is read-only by construction: it can only carry the
#      `agent-session-reader` policy (tofu/openbao/base/policies.tf), whose only
#      grant is `read` on `secret/data/host/agent/*` (+ `list` on its metadata).
#      No `sudo`, no k8s payload, no write. A lane that writes (host:seed,
#      contract:ceremony) still needs the root pop-up — a child cannot do it.
#   2. The value never reaches a terminal, a log or argv. `mint` and `status`
#      print the accessor, the policy, the TTL and the path; only the machine
#      subcommand `token` hands the value to a caller that captures it into an
#      environment variable. `bao` never receives it on a command line.
#   3. Verify before write: the child must answer its own `token lookup` (the
#      bare form is the self lookup; this build has no `-self` flag), report the
#      scoped policy and a live TTL *before* it is cached. A child that fails any
#      check is revoked, so a broken mint never becomes a stale cache that keeps
#      failing silently for six hours.
#   4. Never ambient: nothing here writes a shell rc, `~/.vault-token` or any
#      path outside `$XDG_RUNTIME_DIR` (0600, session-scoped) and its `TMPDIR`
#      fallback at the same mode.
#
# Usage:
#   bao-session            # alias for `mint`
#   bao-session mint [--force]
#   bao-session token      # the value, for `VAR="$(bao-session token)"` only
#   bao-session status     # shapes only; exits 0 when a session is live
#   bao-session path       # the resolved cache path
#
# Environment:
#   BAO_ADDR / BAO_TOKEN  OpenBao endpoint and admin token (eval "$(mise run bao:auth)")
#   XDG_RUNTIME_DIR       cache directory (fallback: TMPDIR, then /tmp)
#
# Exit: 0 success; 1 the vault refused, or no usable session; 2 a refusal or
# usage error; 127 a required tool is missing from PATH.

set -euo pipefail

readonly POLICY="agent-session-reader"
readonly TTL="6h"
# A session with less than this left is not handed out: it would die mid-command
# and turn one slow command into a confusing auth failure.
readonly REUSE_FLOOR_SECONDS=1800
readonly CACHE_BASENAME="bao-session-token"

bao_bin="bao"
cache_dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}"
cache_file="${cache_dir%/}/${CACHE_BASENAME}"

# Loaded by load_cache; never printed as a value.
cached_token=""
cached_accessor=""
cached_policy=""
cached_expires=0
cached_remaining=0
cache_state="absent"
cache_reason=""

die() {
  # die <exit-code> <message...> — names the cause, never a value.
  local code="$1"
  shift
  printf 'bao-session: %s\n' "$*" >&2
  exit "$code"
}

usage() {
  sed -n '/^# Usage:/,/^# Exit:/p' "$0" | sed 's/^# \{0,1\}//'
}

require_tools() {
  local tool
  for tool in "$@"; do
    command -v "${tool}" >/dev/null 2>&1 || die 127 "${tool} not found in PATH"
  done
}

now_epoch() {
  date +%s
}

hms() {
  # hms <seconds> — 6h0m / 41m / 30s. A duration, never a timestamp.
  local seconds="$1"
  if [[ "${seconds}" -ge 3600 ]]; then
    printf '%dh%dm' "$((seconds / 3600))" "$(((seconds % 3600) / 60))"
  elif [[ "${seconds}" -ge 60 ]]; then
    printf '%dm' "$((seconds / 60))"
  else
    printf '%ds' "${seconds}"
  fi
}

load_cache() {
  # Reads the cache and returns 0 only when the session is usable: a regular
  # file (never a symlink), mode 0600, parseable, and more than the reuse floor
  # left. Sets cache_state/cache_reason so a report can name the one reason.
  cached_token=""
  cached_accessor=""
  cached_policy=""
  cached_expires=0
  cached_remaining=0
  cache_state="absent"
  cache_reason=""

  [[ -e "${cache_file}" ]] || return 1

  if [[ -L "${cache_file}" || ! -f "${cache_file}" ]]; then
    cache_state="untrusted"
    cache_reason="not a regular file (a symlink is never trusted): ${cache_file}"
    return 1
  fi

  local mode
  mode="$(stat -c '%a' "${cache_file}" 2>/dev/null || printf 'unknown')"
  if [[ "${mode}" != "600" ]]; then
    # A session token anyone else can read is not a session token.
    cache_state="untrusted"
    cache_reason="mode ${mode} is not 0600: ${cache_file}"
    return 1
  fi

  local raw
  if ! raw="$(cat "${cache_file}" 2>/dev/null)"; then
    cache_state="unreadable"
    cache_reason="cannot read ${cache_file}"
    return 1
  fi

  cached_token="$(jq -er '.token // empty' <<<"${raw}" 2>/dev/null || true)"
  cached_accessor="$(jq -er '.accessor // empty' <<<"${raw}" 2>/dev/null || true)"
  cached_policy="$(jq -er '.policy // empty' <<<"${raw}" 2>/dev/null || true)"
  cached_expires="$(jq -er '.expires_at // 0' <<<"${raw}" 2>/dev/null || printf '0')"

  if [[ -z "${cached_token}" || "${cached_expires}" == "0" ]]; then
    cache_state="unreadable"
    cache_reason="not a session record: ${cache_file}"
    return 1
  fi

  cached_remaining=$((cached_expires - $(now_epoch)))
  if [[ "${cached_remaining}" -le 0 ]]; then
    cache_state="expired"
    return 1
  fi
  if [[ "${cached_remaining}" -le "${REUSE_FLOOR_SECONDS}" ]]; then
    cache_state="expiring"
    cache_reason="expires in $(hms "${cached_remaining}"), under the $(hms "${REUSE_FLOOR_SECONDS}") reuse floor"
    return 1
  fi

  cache_state="live"
  return 0
}

write_cache() {
  # write_cache <token> <accessor> <ttl-seconds> — atomic, 0600, one record.
  local token="$1" accessor="$2" ttl_seconds="$3"
  local dir tmp now expires
  dir="$(dirname -- "${cache_file}")"
  mkdir -p -- "${dir}" 2>/dev/null \
    || die 1 "cannot create the session cache directory: ${dir}"

  now="$(now_epoch)"
  expires=$((now + ttl_seconds))

  # mktemp creates the file 0600 and never overwrites; the mv is the atomic
  # install, so a reader sees either the old record or the new one, never half.
  tmp="$(mktemp "${cache_file}.XXXXXX" 2>/dev/null)" \
    || die 1 "cannot create a temporary file next to ${cache_file} (write permission?)"

  if ! jq -nc \
      --arg token "${token}" \
      --arg accessor "${accessor}" \
      --arg policy "${POLICY}" \
      --argjson created_at "${now}" \
      --argjson expires_at "${expires}" \
      --argjson ttl_seconds "${ttl_seconds}" \
      '{token:$token,accessor:$accessor,policy:$policy,created_at:$created_at,expires_at:$expires_at,ttl_seconds:$ttl_seconds}' \
      >"${tmp}"; then
    rm -f -- "${tmp}"
    die 1 "cannot write the session record: ${cache_file}"
  fi

  chmod 600 -- "${tmp}" 2>/dev/null || { rm -f -- "${tmp}"; die 1 "cannot set mode 0600 on ${tmp}"; }
  mv -f -- "${tmp}" "${cache_file}" 2>/dev/null \
    || { rm -f -- "${tmp}"; die 1 "cannot install the session record at ${cache_file}"; }
  chmod 600 -- "${cache_file}" 2>/dev/null \
    || die 1 "cannot keep mode 0600 on ${cache_file}"
}

revoke_child() {
  # Best effort: a child that cannot be cached must not stay alive for 6h.
  # Bare `token revoke` is the self form (this build rejects `-self`).
  BAO_TOKEN="$1" "${bao_bin}" token revoke >/dev/null 2>&1 || true
}

report_session() {
  # Shapes only — accessor, policy, path, remaining TTL. Never the token.
  printf '  policy:    %s\n' "$1"
  printf '  accessor:  %s\n' "$2"
  printf '  cache:     %s (mode 0600)\n' "${cache_file}"
  printf '  expires:   in %s\n' "$(hms "$3")"
}

cmd_token() {
  # The machine path: the value on stdout for a caller that captures it into an
  # environment variable. Nothing else is printed, so the caller cannot confuse
  # a diagnostic with a credential.
  load_cache || return 1
  printf '%s\n' "${cached_token}"
}

cmd_path() {
  printf '%s\n' "${cache_file}"
}

cmd_status() {
  printf 'cache:     %s\n' "${cache_file}"
  printf 'policy:    %s\n' "${POLICY}"
  printf 'ttl:       %s\n' "${TTL}"
  if load_cache; then
    printf 'state:     live\n'
    report_session "${cached_policy:-${POLICY}}" "${cached_accessor:-unknown}" "${cached_remaining}"
    return 0
  fi
  case "${cache_state}" in
    absent)
      printf 'state:     absent — mint with: mise run cluster:bao-session\n' ;;
    expired)
      printf 'state:     expired — mint with: mise run cluster:bao-session\n' ;;
    *)
      printf 'state:     %s: %s\n' "${cache_state}" "${cache_reason:-unusable}"
      printf 'next:      mise run cluster:bao-session\n' ;;
  esac
  return 1
}

cmd_mint() {
  local force=0 arg
  for arg in "$@"; do
    case "${arg}" in
      --force) force=1 ;;
      -h|--help) usage; exit 0 ;;
      *) die 2 "unknown argument for mint: '${arg}' (mint takes --force)" ;;
    esac
  done

  require_tools jq "${bao_bin}"

  if [[ "${force}" -eq 0 ]] && load_cache; then
    printf 'bao-session: reused the cached session (no mint, no pop-up)\n'
    report_session "${cached_policy:-${POLICY}}" "${cached_accessor:-unknown}" "${cached_remaining}"
    return 0
  fi

  # Minting is a write to auth/token/create, so it needs the root token of the
  # one authorized pop-up. Reuse above needs nothing.
  [[ -n "${BAO_TOKEN:-}" ]] \
    || die 2 "BAO_TOKEN is unset — minting needs the OpenBao root token: run 'eval \"\$(mise run bao:auth)\"' in this shell (the one authorized KeePassXC pop-up), then retry. The child token it mints is what keeps the rest of the day pop-up free"

  local out token accessor policies ttl_remaining self
  if ! out="$("${bao_bin}" token create -policy="${POLICY}" -ttl="${TTL}" -format=json 2>/dev/null)"; then
    die 1 "token create was refused by OpenBao — the caller needs auth/token/create (the root token from 'eval \"\$(mise run bao:auth)\"'), and policy ${POLICY} must exist (tofu/openbao/base/policies.tf, applied by the provisioning lane). Nothing was written"
  fi
  token="$(printf '%s' "${out}" | jq -er '.auth.client_token // empty' 2>/dev/null || true)"
  accessor="$(printf '%s' "${out}" | jq -er '.auth.accessor // empty' 2>/dev/null || true)"
  [[ -n "${token}" ]] \
    || die 1 "token create returned no client_token — nothing was written"

  # Verify before write: the child answers its own lookup (bare `token lookup`
  # is the self form — this build has no `-self` flag), carries the scoped
  # policy, and reports the TTL it was actually granted.
  if ! self="$(BAO_TOKEN="${token}" "${bao_bin}" token lookup -format=json 2>/dev/null)"; then
    revoke_child "${token}"
    die 1 "the minted token failed its own lookup (auth/token/lookup-self) — revoked, nothing cached"
  fi
  policies="$(printf '%s' "${self}" | jq -r '(.data.policies // []) | join(",")' 2>/dev/null || true)"
  ttl_remaining="$(printf '%s' "${self}" | jq -er '.data.ttl // empty' 2>/dev/null || true)"

  if [[ ",${policies}," != *",${POLICY},"* ]]; then
    revoke_child "${token}"
    die 1 "the minted token does not carry policy ${POLICY} (it reports: ${policies:-<none>}) — revoked, nothing cached. Check that tofu/openbao/base/policies.tf is applied"
  fi
  if [[ ! "${ttl_remaining}" =~ ^[0-9]+$ || "${ttl_remaining}" == "0" ]]; then
    revoke_child "${token}"
    die 1 "the minted token reports no usable TTL ('${ttl_remaining:-<none>}') — revoked, nothing cached"
  fi

  write_cache "${token}" "${accessor:-unknown}" "${ttl_remaining}"
  unset token

  printf 'bao-session: minted a child token\n'
  report_session "${POLICY}" "${accessor:-unknown}" "${ttl_remaining}"
}

main() {
  local sub="${1:-mint}"
  if [[ $# -gt 0 ]]; then
    shift
  fi
  case "${sub}" in
    mint) cmd_mint "$@" ;;
    token) require_tools jq; cmd_token ;;
    status) require_tools jq; cmd_status ;;
    path) cmd_path ;;
    -h|--help|help) usage ;;
    *) usage >&2; die 2 "unknown subcommand: ${sub}" ;;
  esac
}

main "$@"
