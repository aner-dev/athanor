#!/usr/bin/env bash
# host-mint — mint (and revoke) a scoped Forgejo token through the admin API,
# under one authorized vault unlock and one recorded human ack.
#
# SSOT: scripts/host-mint.sh in the homelab repo. The write-side sibling of
# scripts/gt-harness.sh (which spends a credential, never creates one).
#
# Normative source: docs/adr/111-host-credential-provisioning-under-one-unlock.md
# (D1-D8) and docs/conventions/forgejo-token-lifecycle.md (scope model,
# mint-use-DELETE). This header is the flag reference; those files state the
# rules and never restate the flags.
#
# Why this exists: `POST /users/:name/tokens` needs the user's PASSWORD, so an
# agent could never mint. Forgejo 17.0.1 also exposes
#   POST   /api/v1/admin/users/{username}/tokens
#   GET    /api/v1/admin/users/{username}/tokens
#   DELETE /api/v1/admin/users/{username}/tokens/{id}
# admin-token-authenticated and explicitly not Basic-auth (verified at tag
# v17.0.1). The agent already holds `forgejo_admin`'s admin PAT from OpenBao, so
# the derivation call needs no password, no UI and no shell in the pod.
#
# What is ENFORCED (the real controls, ADR-111 D2):
#   1. `scripts/host-mint.manifest` present, then scope syntax (`all`, the
#      `admin` group and wildcards refused structurally), then per-account
#      ceiling (deny-by-default). These are argument validation over a public
#      file and leak nothing, so an impossible request costs no pop-up.
#   2. `BAO_TOKEN` gate — one authorized vault unlock; nothing runs without it,
#      and it still precedes any network call or vault read.
#   3. Audit line — account, scopes, purpose, token id and a 12-hex fingerprint
#      of the value, so every mint has a DELETE target (D7).
#
# What is NOT a control: `--ack <nonce>`. It records that a human saw this exact
# request (account, scopes, purpose, delete plan) and said yes in the driving
# plan's Log. The nonce is derived from those arguments, so a changed request
# cannot inherit an earlier yes — that is specificity, not enforcement. Nothing
# here can stop a caller who does not care about the ack; a human who wants a
# hard stop removes the capability, not the prompt.
#
# Usage:
#   host-mint request --account <name> --scope <scope> [--scope ...] --purpose <text>
#   host-mint mint    --account <name> --scope <scope> [--scope ...] --purpose <text> --ack <nonce>
#   host-mint revoke  --account <name> --id <token-id>
#   host-mint status
#
# Subcommands:
#   request  print the exact mint request and its nonce. Read-only, no network.
#   mint     create the token. The VALUE goes to stdout exactly once, for the
#            caller to capture; the audit line goes to stderr.
#   revoke   delete a token by id. No ack by design: the safe direction must not
#            be harder than the dangerous one.
#   status   manifest, vault gate and drift (granted ⊆ ceiling). Read-only, no
#            network: a status probe must never mint or leak.
#
# Environment:
#   HOST_MINT_FORGEJO_URL    instance base URL (default https://forgejo.athanor.local;
#                            live 2026-11-06: :9443 is dead post-incident, :443 serves)
#   HOST_MINT_MANIFEST       ceiling file (default scripts/host-mint.manifest)
#   HOST_MINT_ADMIN_RECORD   OpenBao KVv2 record holding the admin PAT
#                            (default secret/data/host/agent/gt)
#   HOST_MINT_ADMIN_PROPERTY property holding the admin PAT (default forgejo_admin_token)
#   HOST_MINT_AUDIT_FILE     optional path to append the audit line to (stderr always)
#   BAO_ADDR / BAO_TOKEN     OpenBao endpoint and token (eval "$(mise run bao:auth)",
#                            or the cached 6h read-only child from mise run cluster:bao-session)
#
# Exit: 0 success; 1 the API refused or the record is invalid; 2 any preflight
# refusal or a usage error; 127 a required tool is missing from PATH.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR="${script_dir}"
readonly MANIFEST_DEFAULT="${SCRIPT_DIR}/host-mint.manifest"
readonly MEASURED_MANIFEST="${SCRIPT_DIR}/gt-check-scopes.manifest"

base_url="${HOST_MINT_FORGEJO_URL:-https://forgejo.athanor.local}"
manifest="${HOST_MINT_MANIFEST:-${MANIFEST_DEFAULT}}"
admin_record="${HOST_MINT_ADMIN_RECORD:-secret/data/host/agent/gt}"
admin_property="${HOST_MINT_ADMIN_PROPERTY:-forgejo_admin_token}"
audit_file="${HOST_MINT_AUDIT_FILE:-}"

die() {
  # die <exit-code> <message...> — names the cause, never a credential.
  local code="$1"
  shift
  printf 'host-mint: %s\n' "$*" >&2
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

adopt_session_token() {
  # Session cache first (docs/conventions/host-credential-standard.md §4/§6):
  # this wrapper only *reads* host-plane records, which is exactly the one
  # capability the 6h child carries, so a mint or a revoke no longer needs a
  # fresh KeePassXC dialog while a session is live. scripts/bao-session.sh owns
  # that file (0600, path, reuse floor); this wrapper never re-reads it itself.
  if [[ -n "${BAO_TOKEN:-}" ]]; then
    return 0
  fi
  [[ -x "${SCRIPT_DIR}/bao-session.sh" ]] || return 0
  local session
  session="$(bash "${SCRIPT_DIR}/bao-session.sh" token 2>/dev/null || true)"
  [[ -n "${session}" ]] || return 0
  export BAO_TOKEN="${session}"
  unset session
}

vault_gate_message() {
  # One wording for every gate in this file, so the fix named is the same one.
  printf '%s' "BAO_TOKEN is unset and no live session cache exists — one authorized pop-up: run 'mise run cluster:bao-session' (mints the 6h read-only child used for the host-plane read below) or 'eval \"\$(mise run bao:auth)\"' for a root token in this shell, then retry"
}

# ---------------------------------------------------------------- manifest ---

ceiling_of() {
  # Prints the ceiling scopes for one account. Empty output = account absent
  # (deny-by-default); the caller decides how loud that is.
  local account="$1" line name scopes
  while IFS= read -r line; do
    case "${line}" in
      ''|\#*) continue ;;
    esac
    name="${line%%:*}"
    scopes="${line#*:}"
    if [[ "${name}" == "${account}" ]]; then
      printf '%s' "${scopes}"
      return 0
    fi
  done < "${manifest}"
  return 0
}

assert_scope_syntax() {
  # Structural refusals first: `all` is never mintable, the `admin` group is
  # never mintable, and a scope outside the read:/write: vocabulary is a typo or
  # an escalation attempt, not a request. These hold whatever a ceiling line
  # says — a human who widens a ceiling by mistake must still not get site
  # administration out of it.
  local scope="$1"
  [[ "${scope}" != "all" ]] \
    || die 2 "refusing scope 'all': the ceiling is a list of individual scopes, and a god-mode token is prohibited (docs/conventions/forgejo-token-lifecycle.md)"
  case "${scope}" in
    read:admin|write:admin)
      die 2 "refusing scope '${scope}': the admin group is never mintable here, whatever a ceiling line says (ADR-111 D3). Site administration belongs to the provider, not to an acked mint" ;;
  esac
  [[ "${scope}" =~ ^(read|write):[a-z]+$ ]] \
    || die 2 "refusing scope '${scope}': expected read:<group> or write:<group> (wildcard scopes are never mintable here)"
}

assert_within_ceiling() {
  local account="$1" scope="$2" ceiling granted found=0
  ceiling="$(ceiling_of "${account}")"
  [[ -n "${ceiling// /}" ]] \
    || die 2 "account '${account}' has no ceiling in ${manifest} — deny by default. Add a line only on an explicit human order recorded in the driving plan's Log (ADR-111 D3)"
  for granted in ${ceiling}; do
    [[ "${granted}" == "${scope}" ]] && found=1
  done
  [[ "${found}" -eq 1 ]] \
    || die 2 "scope '${scope}' is outside the ceiling of account '${account}' in ${manifest} (ceiling:${ceiling}). Widening a ceiling is a human order first, an edit second (ADR-111 D3); a scope the admin route cannot cover is path (b) in docs/conventions/forgejo-token-lifecycle.md"
}

# ------------------------------------------------------------------- vault ---

read_admin_token() {
  # Prints the admin PAT on stdout for the caller to capture. Names-only
  # diagnostics: an empty read is never treated as a measurement.
  # NOTE (live 2026-11-06, CLI 2.7.1 vs server 2.6.2): `bao kv get`
  # preflights sys/internal/ui/mounts even with -mount= and even as root
  # (403). `bao read` is a direct GET on the full API path.
  require_tools bao jq
  adopt_session_token
  [[ -n "${BAO_TOKEN:-}" ]] \
    || die 2 "$(vault_gate_message) (ADR-111 D1: no vault unlock, no mint)"
  local raw value
  if ! raw="$(bao read -format=json "${admin_record}" 2>/dev/null)"; then
    die 2 "cannot read the admin credential from OpenBao (${admin_record}) — check BAO_ADDR (${BAO_ADDR:-unset}) and BAO_TOKEN. Connectivity first move is the declarative route: BAO_ADDR=https://bao.athanor.local (no port-forward needed); the manual forward (kubectl port-forward -n openbao svc/openbao-openbao 8200:8200) is break-glass only. Seed the record first (docs/conventions/host-credential-standard.md §6)"
  fi
  if ! value="$(printf '%s' "${raw}" | jq -er --arg p "${admin_property}" '.data.data[$p] // empty' 2>/dev/null)"; then
    die 2 "property '${admin_property}' not found in OpenBao (${admin_record}) — see the standard's seeding section"
  fi
  [[ -n "${value}" ]] \
    || die 2 "property '${admin_property}' is empty in OpenBao (${admin_record}) — an empty value is not a credential"
  printf '%s' "${value}"
}

# -------------------------------------------------------- request identity ---

sorted_scopes() {
  # One scope per line, sorted: the nonce must not depend on argument order.
  printf '%s\n' "$@" | sort
}

nonce_of() {
  # sha256 over the request identity. SPECIFICITY, NOT ENFORCEMENT (D2): the
  # nonce makes an ack refer to exactly one request, and a changed request
  # cannot ride on an earlier yes. It cannot make a yes memorable.
  local account="$1" purpose="$2"
  shift 2
  {
    printf 'account=%s\n' "${account}"
    printf 'scopes=%s\n' "$(sorted_scopes "$@" | paste -sd, -)"
    printf 'purpose=%s\n' "${purpose}"
  } | sha256sum | cut -c1-12
}

token_name_for() {
  # Forgejo requires a display name; it is metadata, never a credential.
  local purpose="$1" slug
  slug="$(printf '%s' "${purpose}" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9.\n' '-' | sed -e 's/-\{1,\}/-/g' -e 's/^-//' -e 's/-$//' | cut -c1-60)"
  printf 'host-mint-%s-%s' "$(date +%Y-%m-%d)" "${slug:-request}"
}

# --------------------------------------------------------------------- api ---

api_error_hint() {
  case "$1" in
    401|403) printf 'the admin credential is not authorized for the admin token routes — check the account behind %s, that it is a site admin, and that it carries write:admin (the /admin routes require the Admin scope category at Write level for POST/DELETE — api.go v17.0.1)\n' "${admin_property}" ;;
    404) printf 'the target account or token id does not exist on %s\n' "${base_url}" ;;
    422) printf 'the instance rejected the request payload — check the token name length and the scope vocabulary on this server version\n' ;;
    000) printf 'no HTTP response — %s unreachable (front door down, tunnel closed, or wrong HOST_MINT_FORGEJO_URL)\n' "${base_url}" ;;
    *) printf 'unexpected answer from %s\n' "${base_url}" ;;
  esac
}

api_create() {
  # api_create <admin-token> <account> <purpose> <scope...> — prints
  # "<token-id> <value>" on stdout. The body never touches disk: it lives in one
  # shell variable. The admin token arrives as an argument because this runs in
  # a command substitution, where a `die` would only kill the subshell — the
  # refusal must happen in the caller (cmd_mint), not in here.
  local admin="$1" account="$2" purpose="$3"
  shift 3
  require_tools curl jq
  local name json scopes_json resp code body id value

  name="$(token_name_for "${purpose}")"
  scopes_json="$(printf '%s\n' "$@" | jq -R . | jq -cs .)"
  json="$(jq -cn --arg n "${name}" --argjson s "${scopes_json}" '{name:$n, scopes:$s}')"

  # No `-x`, no `-v`, no body on failure: a 2xx body carries the token value.
  if ! resp="$(curl -sS --max-time 15 -o - -w '\n%{http_code}' \
        -X POST "${base_url}/api/v1/admin/users/${account}/tokens" \
        -H "Authorization: token ${admin}" \
        -H 'Content-Type: application/json' \
        --data "${json}" 2>/dev/null)"; then
    die 1 "the mint request did not complete against ${base_url} (curl failure) — no credential was created"
  fi
  code="${resp##*$'\n'}"
  body="${resp%$'\n'*}"
  if [[ "${code}" != 2* ]]; then
    die 1 "the instance refused the mint (HTTP ${code}): $(api_error_hint "${code}") — no credential was created"
  fi

  # Wire name is `sha1` (Go field Token, json:"sha1" — modules/structs/user_app.go
  # v17.0.1; confirmed live 2026-11-06 after two valueless mints). `.token`
  # stays as fallback for tolerance.
  if ! id="$(printf '%s' "${body}" | jq -er '.id // empty' 2>/dev/null)" || [[ -z "${id}" ]]; then
    die 1 "the instance answered HTTP ${code} without a token id — treat this as an unrecorded mint on account '${account}' and list the account's tokens before retrying (D7: a token without a recorded delete is an incident)"
  fi
  if ! value="$(printf '%s' "${body}" | jq -er '.sha1 // .token // empty' 2>/dev/null)" || [[ -z "${value}" ]]; then
    die 1 "token id ${id} was created but the response carried no value — delete it now: mise run host:revoke -- --account ${account} --id ${id}"
  fi
  body=""
  printf '%s %s' "${id}" "${value}"
}

api_delete() {
  # api_delete <admin-token> <account> <id> — the token arrives as an argument
  # because the refusal to read it belongs to the caller (cmd_revoke).
  local admin="$1" account="$2" id="$3"
  require_tools curl
  local code
  if ! code="$(curl -sS --max-time 15 -o /dev/null -w '%{http_code}' \
        -X DELETE "${base_url}/api/v1/admin/users/${account}/tokens/${id}" \
        -H "Authorization: token ${admin}" 2>/dev/null)"; then
    die 1 "the revoke did not complete against ${base_url} (curl failure) — token ${id} may still exist"
  fi
  case "${code}" in
    200|204) printf 'revoked token %s on account %s\n' "${id}" "${account}" ;;
    *) die 1 "the instance refused the revoke of token ${id} (HTTP ${code}): $(api_error_hint "${code}")" ;;
  esac
}

audit_line() {
  # Metadata only. No value, no full hash, no token name that could carry one.
  local account="$1" purpose="$2" id="$3" fingerprint="$4"
  shift 4
  local line
  line="host-mint: audit account=${account} scopes=$(sorted_scopes "$@" | paste -sd, -) purpose=${purpose} token_id=${id} fingerprint=${fingerprint}"
  printf '%s\n' "${line}" >&2
  if [[ -n "${audit_file}" ]]; then
    printf '%s\n' "${line}" >> "${audit_file}" \
      || die 1 "the audit line could not be appended to ${audit_file} — the mint stands; record the line above before continuing (D7)"
  fi
}

# ------------------------------------------------------------- subcommands ---

parse_mint_args() {
  ACCOUNT=""
  PURPOSE=""
  ACK=""
  SCOPES=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --account) ACCOUNT="${2:-}"; shift 2 ;;
      --scope) SCOPES+=("${2:-}"); shift 2 ;;
      --purpose) PURPOSE="${2:-}"; shift 2 ;;
      --ack) ACK="${2:-}"; shift 2 ;;
      *) die 2 "unknown argument (not shown: argv is never echoed — a value passed as argv would leak into diagnostics and shell history; see the Usage block: --account, --scope, --purpose, --ack)" ;;
    esac
  done
  [[ -n "${ACCOUNT}" ]] || die 2 "missing --account (the token's owner; the ceiling is looked up per account)"
  [[ "${#SCOPES[@]}" -gt 0 ]] || die 2 "missing --scope (at least one; the ceiling is checked per scope)"
  [[ -n "${PURPOSE}" ]] || die 2 "missing --purpose (it is the audit trail: name the track, e.g. 'odd/foo T3')"
}

preflight() {
  # Order is the documented one (docs/conventions/forgejo-token-lifecycle.md):
  # (1) manifest present, (2) scope syntax, (3) account + scope ceiling,
  # (4) BAO_TOKEN vault gate, (5) the caller's own ack (checked in cmd_mint).
  # Steps 1-3 are argument validation over a public file and leak nothing, so
  # an impossible request is refused without costing a human pop-up (S8). The
  # gate still precedes any network call and any vault read.
  [[ -f "${manifest}" ]] || die 2 "ceiling manifest not found: ${manifest}"
  local scope
  for scope in "${SCOPES[@]}"; do
    [[ -n "${scope}" ]] || die 2 "empty --scope value"
    assert_scope_syntax "${scope}"
  done
  local ceiling
  ceiling="$(ceiling_of "${ACCOUNT}")"
  [[ -n "${ceiling// /}" ]] \
    || die 2 "account '${ACCOUNT}' has no ceiling in ${manifest} — deny by default. Add a line only on an explicit human order recorded in the driving plan's Log (ADR-111 D3)"
  for scope in "${SCOPES[@]}"; do
    assert_within_ceiling "${ACCOUNT}" "${scope}"
  done
  adopt_session_token
  [[ -n "${BAO_TOKEN:-}" ]] \
    || die 2 "$(vault_gate_message) (ADR-111 D1: no vault unlock, no mint)"
}

cmd_request() {
  parse_mint_args "$@"
  preflight
  local nonce ceiling_words=()
  nonce="$(nonce_of "${ACCOUNT}" "${PURPOSE}" "${SCOPES[@]}")"
  # The ceiling is a space-separated list by design: split it into an array
  # instead of relying on unquoted expansion.
  read -r -a ceiling_words <<< "$(ceiling_of "${ACCOUNT}")"
  cat <<EOF
host-mint: request (no side effects — nothing created, nothing sent)
  account:  ${ACCOUNT}
  scopes:   $(sorted_scopes "${SCOPES[@]}" | paste -sd, -)
  purpose:  ${PURPOSE}
  token:    $(token_name_for "${PURPOSE}") (display name only, never a credential)
  delete:   mise run host:revoke -- --account ${ACCOUNT} --id <token_id printed at mint>
  ceiling:  $(printf '%s\n' "${ceiling_words[@]}" | sort | paste -sd, -) (source: ${manifest})
  nonce:    ${nonce}

Record this ack in the driving plan's Log, then mint with:
  mise run host:mint -- mint --account ${ACCOUNT} $(printf -- '--scope %s ' "${SCOPES[@]}")--purpose "${PURPOSE}" --ack ${nonce}

An ack is a decision, not a control (ADR-111 D2): the ceiling, the vault gate
and the audit line are what actually bound this operation.
EOF
}

cmd_mint() {
  parse_mint_args "$@"
  preflight
  [[ -n "${ACK}" ]] \
    || die 2 "missing --ack — run 'host-mint request' first, record the human ack in the plan's Log, then pass the nonce it printed (ADR-111 D2)"
  local nonce
  nonce="$(nonce_of "${ACCOUNT}" "${PURPOSE}" "${SCOPES[@]}")"
  [[ "${ACK}" == "${nonce}" ]] \
    || die 2 "--ack does not match this request (expected the nonce 'host-mint request' prints for account '${ACCOUNT}', these scopes and this purpose). A changed request needs a new request and a new human yes"

  # The vault read happens in the caller, not inside the command substitution
  # below: a `die` in a subshell only kills the subshell, and an empty admin
  # token would then be sent as a credential-less request.
  local admin
  if ! admin="$(read_admin_token)"; then
    exit 2
  fi

  local result id value fingerprint
  if ! result="$(api_create "${admin}" "${ACCOUNT}" "${PURPOSE}" "${SCOPES[@]}")"; then
    exit 1
  fi
  unset admin
  id="${result%% *}"
  value="${result#* }"
  [[ -n "${id}" && -n "${value}" && "${id}" != "${value}" ]] \
    || die 1 "the mint answered malformed metadata (no id/value pair) — list the account's tokens before retrying"

  fingerprint="$(printf '%s' "${value}" | sha256sum | cut -c1-12)"
  audit_line "${ACCOUNT}" "${PURPOSE}" "${id}" "${fingerprint}" "${SCOPES[@]}"
  # The value reaches exactly one process: this stdout, once.
  printf '%s\n' "${value}"
  unset value result
}

cmd_revoke() {
  local account="" id=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --account) account="${2:-}"; shift 2 ;;
      --id) id="${2:-}"; shift 2 ;;
      *) die 2 "unknown argument (not shown: argv is never echoed; revoke takes --account and --id)" ;;
    esac
  done
  [[ -n "${account}" ]] || die 2 "missing --account (the token's owner; revoke addresses /admin/users/<account>/tokens/<id>)"
  [[ -n "${id}" ]] || die 2 "missing --id (the token id from the mint's audit line)"
  [[ "${id}" =~ ^[0-9]+$ ]] || die 2 "--id must be numeric, got '${id}' (the id is in the audit line, not the token value)"
  adopt_session_token
  [[ -n "${BAO_TOKEN:-}" ]] \
    || die 2 "$(vault_gate_message)"
  local admin
  if ! admin="$(read_admin_token)"; then
    exit 2
  fi
  api_delete "${admin}" "${account}" "${id}"
  unset admin
  printf 'audit: revoked token %s on account %s\n' "${id}" "${account}" >&2
}

cmd_status() {
  local rc=0 account ceiling line name scopes scope missing
  printf 'ceiling manifest: %s\n' "${manifest}"
  printf 'measured scopes:  %s\n' "${MEASURED_MANIFEST}"
  printf 'instance:         %s\n' "${base_url}"
  printf 'admin record:     %s (property %s)\n' "${admin_record}" "${admin_property}"
  adopt_session_token
  if [[ -n "${BAO_TOKEN:-}" ]]; then
    printf 'vault gate:       BAO_TOKEN set (BAO_ADDR=%s)\n' "${BAO_ADDR:-unset}"
  else
    printf "vault gate:       closed — run 'mise run cluster:bao-session' (6h read-only child) or eval \"\$(mise run bao:auth)\"\n"
  fi

  printf '\nceilings (deny by default; an account absent here cannot be minted for):\n'
  while IFS= read -r line; do
    case "${line}" in
      ''|\#*) continue ;;
    esac
    name="${line%%:*}"
    scopes="${line#*:}"
    printf '  %-20s %s\n' "${name}" "${scopes# }"
  done < "${manifest}"

  # Drift: what an account HOLDS must sit inside what it MAY be given. A scope
  # granted outside the ceiling is a manifest disagreement, not a style opinion.
  # Two classes of rows:
  #   - measured accounts: granted ⊆ ceiling is checkable (rc=1 on a violation);
  #   - ceiling accounts with NO measurement: drift unknown — the ceiling exists
  #     but nothing records what the account actually holds, so the row is
  #     printed (non-fatal) instead of being silently dropped (S9).
  printf '\ndrift (granted ⊆ ceiling):\n'
  local measured_names=" "
  if [[ -f "${MEASURED_MANIFEST}" ]]; then
    while IFS= read -r line; do
      case "${line}" in
        ''|\#*) continue ;;
      esac
      name="${line%%:*}"
      scopes="${line#*:}"
      measured_names+="${name} "
      ceiling="$(ceiling_of "${name}")"
      if [[ -z "${ceiling// /}" ]]; then
        printf '  %-20s WARN measured but no ceiling line (unmintable until a human order adds one)\n' "${name}"
        continue
      fi
      missing=""
      for scope in ${scopes}; do
        case " ${ceiling} " in
          *" ${scope} "*) ;;
          *) missing+=" ${scope}" ;;
        esac
      done
      if [[ -n "${missing}" ]]; then
        printf '  %-20s FAIL holds scopes outside the ceiling:%s\n' "${name}" "${missing}" >&2
        rc=1
      else
        printf '  %-20s ok\n' "${name}"
      fi
    done < "${MEASURED_MANIFEST}"
  else
    printf '  (no measured manifest at %s — drift not checked)\n' "${MEASURED_MANIFEST}"
  fi
  # Ceiling accounts with no dated measurement: name them instead of dropping
  # them, so a ceiling without evidence is visible (renovate-bot today).
  while IFS= read -r line; do
    case "${line}" in
      ''|\#*) continue ;;
    esac
    name="${line%%:*}"
    case " ${measured_names} " in
      *" ${name} "*) continue ;;
    esac
    printf '  %-20s drift unknown — no dated measurement in %s\n' "${name}" "${MEASURED_MANIFEST}"
  done < "${manifest}"
  return "${rc}"
}

main() {
  local sub="${1:-}"
  [[ $# -gt 0 ]] && shift
  case "${sub}" in
    request) cmd_request "$@" ;;
    mint) cmd_mint "$@" ;;
    revoke) cmd_revoke "$@" ;;
    status) cmd_status ;;
    ""|-h|--help|help) usage ;;
    *) usage; die 2 "unknown subcommand (not shown: argv is never echoed)" ;;
  esac
}

main "$@"
