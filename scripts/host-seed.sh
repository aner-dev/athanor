#!/usr/bin/env bash
# host-seed — write a host-plane OpenBao record: create is plumbing, overwrite
# is rotation (ADR-111 D5).
#
# SSOT: scripts/host-seed.sh in the homelab repo.
#
# Normative source: docs/adr/111-host-credential-provisioning-under-one-unlock.md
# (D1, D2, D5, D6) and docs/conventions/host-credential-standard.md §6 (the
# record inventory). This header is the flag reference.
#
# Why this exists: the standard used to say the human fills the host plane with
# `bao kv put`. That is not a capability gap — `bao kv put` works for whoever
# holds `BAO_TOKEN`, which the agent holds after the one authorized unlock. What
# was missing was the guard that only ever mattered for the human's `put`:
# overwriting a property silently invalidates whatever consumer already holds
# that value (the 2026-10 incident that produced the converge rotate guard).
#
# The rule this script makes executable:
#   - record absent / property absent  -> write. Plumbing. No ack needed.
#   - property present, no --rotate    -> REFUSE (exit 2), naming the property.
#   - property present, --rotate + ack -> rotate.
#
# Values NEVER travel in argv (a value in argv is visible in /proc for the life
# of the process). They arrive on stdin as `NAME=value` lines, one line per
# property, and are handed to `bao` as `name=-` (the CLI reads the value from
# stdin). Nothing here echoes a value, and nothing writes one to disk.
#
# Concurrency: the create path uses `-cas=0` (write only if the record does not
# exist) and the rotate path uses `-cas=<version read>` (write only if nobody
# rotated since). A lost race is a refusal, never a silent overwrite.
#
# Known behaviour, stated rather than hidden: the batch is fully validated before
# the FIRST write (names, values, rotate guard, ack), but each property is one
# vault call, so a vault failure mid-batch leaves the properties already written
# in place and exits 1. Every successful property prints its own line first, so
# the operator sees exactly which ones landed; a read-then-rewrite of the whole
# record would trade that visibility for a wider failure surface.
#
# Usage:
#   host-seed request --path <api-path> --property <name> [--property ...] [--rotate]
#   host-seed seed    --path <api-path> --property <name> [--property ...] [--rotate] --ack <nonce>
#
#   Values arrive on stdin, never argv (argv leaks into usage errors and
#   shell history — observed live 2026-11-06). Under `mise run` stdin is not
#   forwarded, so invoke the script directly with a redirect:
#
#   umask 077
#   printf '%s\n' "forgejo_admin_token=<value>" > /tmp/seedval
#   ./scripts/host-seed.sh seed --path secret/data/host/agent/gt \
#       --property forgejo_admin_token --ack <nonce> < /tmp/seedval
#   rm -f /tmp/seedval
#
# Subcommands:
#   request  print the dry plan (record present/absent, per-property state) and
#            the nonce. Read-only: it never writes.
#   seed     write the batch. Prints the path, the property names and whether it
#            created or rotated — never a value, never a length.
#
# Environment:
#   HOST_SEED_MOUNT      KVv2 mount (default secret)
#   HOST_SEED_OPENBAO    `bao` binary to use (default bao; the proof suite points
#                        this at a stub, the live vault is never a test target)
#   BAO_ADDR / BAO_TOKEN OpenBao endpoint and token (eval "$(mise run bao:auth)")
#
# Exit: 0 success; 1 the vault refused the write; 2 any preflight refusal or a
# usage error; 127 a required tool is missing from PATH.
set -euo pipefail

mount="${HOST_SEED_MOUNT:-secret}"
bao_bin="${HOST_SEED_OPENBAO:-bao}"

die() {
  # die <exit-code> <message...> — names the cause, never a value.
  local code="$1"
  shift
  printf 'host-seed: %s\n' "$*" >&2
  exit "$code"
}

usage() {
  sed -n '/^# Usage:/,/^# Environment:/p' "$0" | sed 's/^# \{0,1\}//'
}

require_tools() {
  local tool
  for tool in "$@"; do
    command -v "${tool}" >/dev/null 2>&1 || die 127 "${tool} not found in PATH"
  done
}

require_vault_gate() {
  if [[ -n "${BAO_TOKEN:-}" ]]; then
    return 0
  fi
  # A live session cache does NOT satisfy this gate. The cached child carries the
  # read-only policy `agent-session-reader` (it exists so lookups stop asking for
  # KeePassXC) and seeding is a write, so adopting it would turn today's clear
  # refusal into a 403 halfway through a batch. Naming that difference is the
  # point: the operator minting a session first would still need the pop-up.
  local session_script reason
  session_script="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/bao-session.sh"
  reason="no live session cache either"
  if [[ -x "${session_script}" ]] && bash "${session_script}" token >/dev/null 2>&1; then
    reason="a live session cache exists, but it carries the read-only policy agent-session-reader and seeding writes"
  fi
  die 2 "BAO_TOKEN is unset and ${reason} — this lane needs the root token: run 'eval \"\$(mise run bao:auth)\"' in this shell (the one authorized KeePassXC pop-up), then retry (ADR-111 D1: no vault unlock, no seeding)"
}

assert_path() {
  # The KVv2 API path, verbatim (it must contain /data/). NOTE (live
  # 2026-11-06): `-mount` does NOT make a full API path safe — CLI 2.7.1
  # preflights sys/internal/ui/mounts for `kv get` even with -mount= and
  # even as root. Reads therefore use `bao read` on this full path, while
  # writes use the mount-relative key (see rel_key); both forms address the
  # same record, and a key from another mount is refused below.
  local path="$1"
  [[ "${path}" =~ ^[A-Za-z0-9._/-]+$ ]] \
    || die 2 "--path '${path}' has characters outside [A-Za-z0-9._/-] — refusing to build a request from it"
  [[ "${path}" == *"/data/"* ]] \
    || die 2 "--path '${path}' is not a KVv2 API path (expected <mount>/data/<key>, e.g. secret/data/host/agent/gt). A mount-relative key resolves to a different record"
  [[ "${path}" == "${mount}"/data/* ]] \
    || die 2 "--path '${path}' is not under mount '${mount}' (expected ${mount}/data/<key>). A key from another mount combined with -mount=${mount} would address a different record"
  [[ "${path}" != *".."* ]] \
    || die 2 "--path '${path}' contains '..' — refusing"
  # Host plane only (D6): this wrapper never touches a k8s/ payload path.
  [[ "${path}" != */data/k8s/* ]] \
    || die 2 "--path '${path}' is a cluster payload (k8s/*, ADR-088): those are converged from contracts/contract.yaml by 'mise run bao:converge', never hand-seeded here (ADR-111 D6)"
}

assert_props() {
  local prop
  [[ "${#PROPS[@]}" -gt 0 ]] || die 2 "missing --property (at least one; the create/rotate decision is per property)"
  for prop in "${PROPS[@]}"; do
    [[ -n "${prop}" ]] || die 2 "empty --property value"
    [[ "${prop}" =~ ^[A-Za-z0-9._-]+$ ]] \
      || die 2 "--property '${prop}' has characters outside [A-Za-z0-9._-]"
  done
  # No duplicates: a repeated name would make the batch order decide the winner.
  local uniq
  uniq="$(printf '%s\n' "${PROPS[@]}" | sort -u | wc -l)"
  [[ "${uniq}" -eq "${#PROPS[@]}" ]] \
    || die 2 "duplicate --property value in the batch — each property may appear once"
}

# ---------------------------------------------------------------- read side ---

read_record() {
  # Sets RECORD_STATE (absent|present), RECORD_JSON and RECORD_VERSION.
  RECORD_STATE="absent"
  RECORD_JSON=""
  RECORD_VERSION=""
  local err_file raw
  err_file="$(mktemp)"
  # shellcheck disable=SC2064
  trap "rm -f '${err_file}'" RETURN
  # NOTE (live 2026-11-06, CLI 2.7.1 vs server 2.6.2): `bao kv get` preflights
  # sys/internal/ui/mounts even with -mount= and even as root (403), dying
  # before it reads. `bao read` is a direct GET on the full API path and
  # answers 'No value found at <path>' (rc=2) for a missing key — which is
  # exactly the string the classification below matches on.
  if raw="$("${bao_bin}" read -format=json "${path}" 2>"${err_file}")"; then
    RECORD_STATE="present"
    RECORD_JSON="${raw}"
    RECORD_VERSION="$(printf '%s' "${raw}" | jq -er '.data.metadata.version // empty' 2>/dev/null || true)"
    return 0
  fi
  # The CLI exits non-zero for BOTH a missing key and an unreachable vault, so
  # the classification is on the CLI's own missing-key message. Anything else is
  # a refusal: creating blind is exactly how a live credential gets replaced.
  if grep -qi 'no value found' "${err_file}"; then
    return 0
  fi
  die 2 "cannot read ${path} and the failure is not 'record absent' (vault unreachable, sealed, or the token lacks permission). Check connectivity first with the declarative route — BAO_ADDR=https://bao.athanor.local, no port-forward needed — and only then 'bao status'. Run no blind write here: it is how a live credential is replaced (D5)"
}

prop_present() {
  # prop_present <name> — 0 when the property exists in the record we read.
  [[ "${RECORD_STATE}" == "present" ]] || return 1
  printf '%s' "${RECORD_JSON}" | jq -e --arg p "$1" '.data.data | has($p)' >/dev/null 2>&1
}

nonce_of() {
  # sha256 over the batch identity. SPECIFICITY, NOT ENFORCEMENT (ADR-111 D2):
  # the nonce ties a yes to this path, these properties and this mode.
  {
    printf 'path=%s\n' "${path}"
    printf 'mount=%s\n' "${mount}"
    printf 'properties=%s\n' "$(printf '%s\n' "${PROPS[@]}" | sort | paste -sd, -)"
    printf 'rotate=%s\n' "${ROTATE}"
  } | sha256sum | cut -c1-12
}

# --------------------------------------------------------------- stdin side ---

read_stdin_values() {
  # Fills VALUE_OF[NAME] from `NAME=value` lines on stdin. Rejecting a TTY is
  # part of the contract: a typed value echoes on screen.
  VALUES=()
  NAMES=()
  local line name value
  [[ -t 0 ]] && die 2 "values must arrive on stdin, not a terminal (a typed value echoes): printf '%s\\n' '<name>=<value>' | mise run host:seed -- seed ..."
  while IFS= read -r line; do
    [[ -n "${line}" ]] || continue
    [[ "${line}" == *=* ]] \
      || die 2 "stdin line without '=' — expected NAME=value (the name must be one of the --property values)"
    name="${line%%=*}"
    value="${line#*=}"
    [[ -n "${value}" ]] \
      || die 2 "property '${name}' has an empty value on stdin — an empty credential is not a credential"
    case " ${PROPS[*]} " in
      *" ${name} "*) ;;
      *) die 2 "stdin names '${name}', which is not in the --property batch — a name outside the batch is a typo, and writing it would create an undeclared property" ;;
    esac
    VALUES+=("${value}")
    NAMES+=("${name}")
  done
  [[ "${#NAMES[@]}" -gt 0 ]] || die 2 "no NAME=value line on stdin — nothing to write"
  local prop
  for prop in "${PROPS[@]}"; do
    case " ${NAMES[*]} " in
      *" ${prop} "*) ;;
      *) die 2 "property '${prop}' is in the batch but has no stdin value — a half-written batch is a refusal, never a partial write" ;;
    esac
  done
}

value_of() {
  local i
  for i in "${!NAMES[@]}"; do
    if [[ "${NAMES[i]}" == "$1" ]]; then
      printf '%s' "${VALUES[i]}"
      return 0
    fi
  done
  return 1
}

# --------------------------------------------------------------- subcommands ---

parse_args() {
  path=""
  ROTATE=0
  PROPS=()
  ACK=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --path) path="${2:-}"; shift 2 ;;
      --property) PROPS+=("${2:-}"); shift 2 ;;
      --rotate) ROTATE=1; shift ;;
      --ack) ACK="${2:-}"; shift 2 ;;
      *) die 2 "unknown argument (not shown: argv is never echoed — a value passed as argv would leak into diagnostics and shell history; see the Usage block: --path, --property, --rotate, --ack)" ;;
    esac
  done
  [[ -n "${path}" ]] || die 2 "missing --path (the KVv2 API path, e.g. secret/data/host/agent/gt)"
  assert_path "${path}"
  assert_props
  require_vault_gate
  require_tools "${bao_bin}" jq
}

plan_lines() {
  local prop state
  for prop in "${PROPS[@]}"; do
    if prop_present "${prop}"; then
      state="present -> rotate required"
    elif [[ "${RECORD_STATE}" == "present" ]]; then
      state="absent -> create"
    else
      state="record absent -> create"
    fi
    printf '  %-28s %s\n' "${prop}" "${state}"
  done
}

cmd_request() {
  parse_args "$@"
  read_record
  local nonce
  nonce="$(nonce_of)"
  printf 'host-seed: request (dry plan — nothing written)\n'
  printf '  path:        %s\n' "${path}"
  printf '  mount:       %s\n' "${mount}"
  if [[ "${RECORD_STATE}" == "present" ]]; then
    printf '  record:      present (version %s)\n' "${RECORD_VERSION:-unknown}"
  else
    printf '  record:      absent\n'
  fi
  printf '  properties:\n'
  plan_lines
  printf '  mode:        %s\n' "$([[ "${ROTATE}" -eq 1 ]] && echo rotate || echo create-only)"
  printf '  nonce:       %s\n' "${nonce}"

  if [[ "${ROTATE}" -eq 0 ]]; then
    local prop blocked=0
    for prop in "${PROPS[@]}"; do
      if prop_present "${prop}"; then
        blocked=1
        printf '\nhost-seed: rotation guard — property %s already exists. Re-run with --rotate and an ack (D5).\n' "${prop}" >&2
      fi
    done
    [[ "${blocked}" -eq 0 ]] || return 2
  fi

  cat <<EOF

Pipe the values (never argv, never a terminal) and repeat the SAME flags:
  printf '%s\n' '<name>=<value>' | mise run host:seed -- seed --path ${path} $(printf -- '--property %s ' "${PROPS[@]}")$([[ "${ROTATE}" -eq 1 ]] && printf -- '--rotate ') --ack ${nonce}

An ack is a decision, not a control (ADR-111 D2): the vault gate, the rotate
guard and the CAS write are what actually bound this operation.
EOF
}

cmd_seed() {
  parse_args "$@"
  [[ -n "${ACK}" ]] \
    || die 2 "missing --ack — run 'host-seed request' first, record the human ack in the plan's Log, then pass the nonce it printed (ADR-111 D2)"

  read_record
  # Validate the whole batch before the first write: a refusal must leave the
  # vault untouched, not half-written. The rotate guard runs BEFORE the ack
  # check on purpose: a caller who forgot --rotate needs that message, not a
  # nonce mismatch (the nonce would differ because the mode differs).
  local prop existed_before=()
  for prop in "${PROPS[@]}"; do
    if prop_present "${prop}"; then
      existed_before+=(1)
      [[ "${ROTATE}" -eq 1 ]] \
        || die 2 "property '${prop}' already exists in ${path} — overwriting it is a rotation and invalidates whatever consumer holds that value. Re-run with --rotate plus an ack (ADR-111 D5; mirrors the converge rotate guard, ADR-088 §9)"
    else
      existed_before+=(0)
    fi
  done

  local nonce
  nonce="$(nonce_of)"
  [[ "${ACK}" == "${nonce}" ]] \
    || die 2 "--ack does not match this batch (expected the nonce 'host-seed request' prints for this path, these properties and this mode). Same flags as the request, or a new request and a new human yes"

  read_stdin_values

  # One write per property, each CAS-guarded against the version we last saw.
  # An absent record takes exactly one `put -cas=0` (create-only) and every
  # later property of the same batch a `patch` at the bumped version; a present
  # record goes straight to `patch`.
  local record_exists=0 cur_version value args i rel_key
  [[ "${RECORD_STATE}" == "present" ]] && record_exists=1
  # Writes use the mount-relative key (proven live 2026-11-06: `kv put/patch`
  # with -mount + relative key succeed where `kv get` with a full API path
  # 403s on the mounts preflight). assert_path already refused keys outside
  # this mount, so the strip cannot escape it.
  rel_key="${path#"${mount}"/data/}"
  cur_version="${RECORD_VERSION:-0}"
  for i in "${!PROPS[@]}"; do
    prop="${PROPS[i]}"
    value="$(value_of "${prop}")" || die 2 "internal: no value captured for '${prop}'"
    args=("${prop}=-")
    if [[ "${record_exists}" -eq 0 ]]; then
      # -cas=0 = write only if the record still does not exist.
      printf '%s' "${value}" | "${bao_bin}" kv put -mount="${mount}" -cas=0 "${rel_key}" "${args[@]}" >/dev/null \
        || die 1 "the vault refused the create of '${prop}' in ${path} (CAS=0: the record appeared since the plan, or the token lacks write policy). Nothing was overwritten"
      record_exists=1
    else
      printf '%s' "${value}" | "${bao_bin}" kv patch -mount="${mount}" -cas="${cur_version}" "${rel_key}" "${args[@]}" >/dev/null \
        || die 1 "the vault refused the write of '${prop}' in ${path} (CAS=${cur_version}: the record was rotated since the plan, or the token lacks write policy). Nothing was overwritten blindly"
    fi
    cur_version=$((cur_version + 1))
    unset value
    local verb="added"
    if [[ "${existed_before[i]}" -eq 1 ]]; then
      verb="rotated"
    elif [[ "${RECORD_STATE}" != "present" && "${i}" -eq 0 ]]; then
      verb="created"
    fi
    printf 'host-seed: %s path=%s property=%s\n' "${verb}" "${path}" "${prop}"
  done
  printf 'host-seed: result=%s path=%s properties=%s\n' \
    "$([[ "${RECORD_STATE}" == "present" ]] && echo updated || echo created)" \
    "${path}" "$(printf '%s\n' "${PROPS[@]}" | paste -sd, -)"
  printf 'verify by effect, never by reading the value: the consumer command itself (standard §7), or: mise run gt:doctor\n'
}

main() {
  local sub="${1:-}"
  [[ $# -gt 0 ]] && shift
  case "${sub}" in
    request) cmd_request "$@" ;;
    seed) cmd_seed "$@" ;;
    ""|-h|--help|help) usage ;;
    *) usage; die 2 "unknown subcommand (not shown: argv is never echoed)" ;;
  esac
}

main "$@"
