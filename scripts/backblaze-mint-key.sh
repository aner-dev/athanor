#!/usr/bin/env bash
# backblaze-mint-key.sh — mint the offsite mirror's B2 application key through
# the B2 native API, with a capability array the web UI cannot express.
#
# WHY THIS SCRIPT EXISTS (read before touching the capability array)
# ----------------------------------------------------------------
# ADR-154 d3 requires the mirror key to carry exactly `listFiles`, `readFiles`
# and `writeFiles`, and nothing else. **The Backblaze web UI cannot produce that
# key.** It offers only *Read Only* / *Read and Write* / *Write Only*, and
# "Read and Write" grants nineteen capabilities with `deleteFiles` among them
# (observed 2026-11-26 on a UI-created key:
#   deleteFiles, listAllBucketNames, listBuckets, listFiles,
#   readBucketEncryption, readBucketLifecycleRules, readBucketLogging,
#   readBucketNotifications, readBucketReplications, readBuckets, readFiles,
#   shareFiles, writeBucketEncryption, writeBucketLifecycleRules,
#   writeBucketLogging, writeBucketNotifications, writeBucketReplications,
#   writeBuckets, writeFiles)
# — which voids d3 outright, and "Write Only" drops `readFiles`, which the
# verification ladder needs (`check --one-way` reads the destination). The only
# route to the ADR-154 key is therefore the B2 API with an explicit
# `capabilities` array: `b2_authorize_account` → `b2_list_buckets` →
# `b2_create_key`.
#
# `deleteFiles` AND `writeKeys` MUST NEVER APPEAR in the minted capability array:
#   - `deleteFiles` is the append-only property itself (ADR-154 d3/d4). The
#     transport wrapper refuses 31 destructive verbs in code, but a wrapper is a
#     guard, not a capability: it dies with the process that runs it, while the
#     key survives in OpenBao and in a CronJob's environment. A key that can
#     delete makes the whole design advisory.
#   - `writeKeys` lets its holder MINT keys, so a compromised cluster could
#     create itself a delete-capable key and route around d3 without ever
#     holding one. `deleteBuckets` is the same escape one level up. A key that
#     can mint is a master key with extra steps.
# The array is deliberately NOT configurable — no flag supplies capabilities,
# because a caller-supplied capability set is exactly the trap this closes.
#
# THE MASTER PAIR
# ---------------
# A master key carries `deleteFiles`, `deleteBuckets` and `writeKeys`, so it can
# mint keys and destroy history. It is used ONCE, here, to mint — and never
# enters the cluster. It therefore arrives on **stdin as two lines**
# (`keyID`, then `applicationKey`), so it never touches a file, an argument, or
# the environment, and never appears in a process list. The minted pair goes to
# files under `--out-dir` (mode 0600) for one ceremony to seed OpenBao; this
# script prints only the last 4 characters of the minted key ID and the paths.
#
# NETWORK SURFACE
# ---------------
# Exactly two hosts, both Backblaze: `api.backblazeb2.com` for
# `b2_authorize_account`, then the cluster storage API host that call returns
# (`api00N.backblazeb2.com`) for the two storage calls. The returned host is
# validated against `*.backblazeb2.com` before it is used. Nothing else is
# contacted — no console, no S3 endpoint, no metadata service.
#
# Request shape (v3): `b2_authorize_account` is a GET with HTTP Basic auth;
# `b2_list_buckets` takes its parameters in the query string; `b2_create_key` is
# a POST with a JSON body. `--dry-run` prints the exact body and query string
# before anything is sent, so a shape change is visible without a live call.
#
# Rules this implements (never restated here):
#   docs/adr/154-backblaze-b2-as-offsite-destination.md d3 — the key model
#   docs/conventions/cloud-storage-transport.md T3 — append-only is a capability
#   docs/conventions/cloud-storage-transport.md T10 — no credential in a file,
#     an argv or a commit (the master pair in; the minted pair out to 0600 files
#     that a ceremony reads and shreds)
#
# Usage:
#   printf '%s\n%s\n' "$B2_MASTER_KEY_ID" "$B2_MASTER_APP_KEY" \
#     | backblaze-mint-key.sh --bucket <bucket-name> [options]
#   backblaze-mint-key.sh --dry-run --bucket <bucket-name>
#   backblaze-mint-key.sh --help
#
# Options:
#   --bucket <name>   B2 bucket to scope the key to (required). Resolved to its
#                     bucketId by exact name; absent or ambiguous is an error,
#                     never a guess.
#   --name <key-name> name of the key to create (default: athanor-offsite-mirror)
#   --out-dir <dir>   where to write `offsite-key-id` and `offsite-app-key`
#                     (default: /tmp). Both are mode 0600, no trailing newline,
#                     and an existing file is never overwritten.
#   --dry-run         print the planned requests (auth headers redacted) and the
#                     output paths; sends nothing, writes nothing. A piped stdin
#                     is still validated; a terminal is not read at all.
#   -h, --help        this header.
#
# Environment:
#   TMPDIR   where the short-lived request-body scratch directory is created
#            (default /tmp). It holds request bodies only — no credential — and
#            is removed on exit.
#
# Exit: 0 success; 1 the API refused, the bucket did not resolve, or the minted
# key's capabilities were wrong (nothing written in every one of those cases);
# 2 a usage or preflight error; 127 a required tool is missing from PATH.

set -euo pipefail

readonly EX_USAGE=2
readonly AUTHORIZE_URL="https://api.backblazeb2.com/b2api/v3/b2_authorize_account"
# ADR-154 d3, exactly. Not a variable to be composed at runtime.
readonly CAPABILITIES='["listFiles","readFiles","writeFiles"]'
# Present in a UI-created "Read and Write" key, or an escape hatch; a response
# carrying any of these is refused before anything is written.
readonly FORBIDDEN_CAPABILITIES=(deleteFiles writeKeys deleteBuckets)
readonly REQUIRED_CAPABILITIES=(listFiles readFiles writeFiles)

die() {
  # die <exit-code> <message...> — names the cause, never a credential.
  local code="$1"
  shift
  printf 'backblaze-mint-key: %s\n' "$*" >&2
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

bucket=""
key_name="athanor-offsite-mirror"
out_dir="/tmp"
dry_run=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --bucket)
      [ "$#" -ge 2 ] || die "${EX_USAGE}" "--bucket needs a value"
      bucket="$2"
      shift 2
      ;;
    --name)
      [ "$#" -ge 2 ] || die "${EX_USAGE}" "--name needs a value"
      key_name="$2"
      shift 2
      ;;
    --out-dir)
      [ "$#" -ge 2 ] || die "${EX_USAGE}" "--out-dir needs a value"
      out_dir="$2"
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "${EX_USAGE}" "unknown argument: $1 (see --help)"
      ;;
  esac
done

[ -n "${bucket}" ] || die "${EX_USAGE}" "--bucket <name> is required (see --help)"
[ -n "${key_name}" ] || die "${EX_USAGE}" "--name must not be empty"
[ -n "${out_dir}" ] || die "${EX_USAGE}" "--out-dir must not be empty"
case "${key_name}" in
  *[[:space:]]*) die "${EX_USAGE}" "--name must not contain whitespace (B2 key names are labels)" ;;
esac

# --- minimal JSON reading, with no dependency beyond curl and base64 ---------
# The response shapes used here are documented and flat (a single string value
# per key, an array of bucket objects). Anything more elaborate would deserve a
# real JSON parser and this script stays dependency-free on purpose.

json_string() {
  # json_string <json> <key>: the first string value for <key>.
  local json="$1" key="$2"
  if [[ "${json}" =~ \"${key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\" ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

json_number() {
  # json_number <json> <key>: the first numeric value for <key>.
  local json="$1" key="$2"
  if [[ "${json}" =~ \"${key}\"[[:space:]]*:[[:space:]]*([0-9]+) ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

# --- the two B2 calls that answer HTTP 2xx; everything else is an error ------

HTTP_BODY=""

b2_error() {
  # Report the B2 error code and message, and stop. Never the response body:
  # the create-key response carries a live credential.
  local what="$1" code="$2" ecode="" emsg=""
  ecode="$(json_string "${HTTP_BODY}" code 2>/dev/null || true)"
  emsg="$(json_string "${HTTP_BODY}" message 2>/dev/null || true)"
  die 1 "B2 refused ${what} with HTTP ${code}${ecode:+ code=${ecode}}${emsg:+: ${emsg}} — nothing was written"
}

b2_call() {
  # b2_call <authorization-header-value> <what> <curl args...>
  # The authorization header travels on curl's stdin config (T10: never argv),
  # so neither the master basic-auth blob nor the account authorization token is
  # visible in a process list.
  local authz="$1" what="$2" raw="" rc=0 code=""
  shift 2

  raw="$(printf 'header = "Authorization: %s"\n' "${authz}" |
    curl --silent --show-error --config - --write-out '\n%{http_code}' "$@")" || rc=$?
  if [ "${rc}" -ne 0 ]; then
    die 1 "network failure talking to ${what} (curl exit ${rc}) — nothing was written"
  fi
  code="${raw##*$'\n'}"
  HTTP_BODY="${raw%$'\n'*}"

  case "${code}" in
    2[0-9][0-9]) return 0 ;;
    *) b2_error "${what}" "${code}" ;;
  esac
}

# --- the master pair, on stdin only ------------------------------------------

master_key_id=""
master_app_key=""

read_master_pair() {
  # Two lines, in order: keyID then applicationKey. No file, no argument, no
  # environment variable, and no echo of either value.
  if [ -t 0 ]; then
    die "${EX_USAGE}" "the master key pair must arrive on stdin as two lines (keyID, then applicationKey): it never touches a file, an argument or the environment. Example: printf '%s\\n%s\\n' \"\$B2_MASTER_KEY_ID\" \"\$B2_MASTER_APP_KEY\" | $0 --bucket <name>"
  fi
  IFS= read -r master_key_id || true
  IFS= read -r master_app_key || true
  # Tolerate CRLF from a clipboard paste; refuse whitespace anywhere else.
  master_key_id="${master_key_id%$'\r'}"
  master_app_key="${master_app_key%$'\r'}"

  [ -n "${master_key_id}" ] || die "${EX_USAGE}" "stdin line 1 (master keyID) is empty"
  [ -n "${master_app_key}" ] || die "${EX_USAGE}" "stdin line 2 (master applicationKey) is empty"
}

# --- plan the requests (dry-run prints exactly what would be sent) -----------

account_id="<accountId returned by b2_authorize_account>"
api_url="<apiUrl returned by b2_authorize_account>"
bucket_id="<bucketId resolved by b2_list_buckets>"
create_body=""

build_bodies() {
  # The request carries no credential: accountId, bucket name, bucketId, key name
  # and the fixed capability array. `accountId` is a placeholder until
  # b2_authorize_account answers, so this is called again after step 1.
  create_body="$(printf '{"accountId":"%s","capabilities":%s,"keyName":"%s","bucketId":"%s"}' \
    "${account_id}" "${CAPABILITIES}" "${key_name}" "${bucket_id}")"
}

print_plan() {
  printf 'plan (dry run — nothing is sent, nothing is written):\n'
  printf '  1. GET  %s\n' "${AUTHORIZE_URL}"
  printf '     header: Authorization: Basic <redacted: base64 of the master keyID:applicationKey from stdin>\n'
  printf '     -> accountId, authorizationToken, and the cluster apiUrl\n'
  printf '  2. GET  %s/b2api/v3/b2_list_buckets?accountId=%s&bucketName=%s\n' \
    "${api_url}" "${account_id}" "${bucket}"
  printf '     header: Authorization: <account authorization token, redacted>\n'
  printf '     -> exactly one bucketId for bucket "%s" (0 = error, 2+ = error)\n' "${bucket}"
  printf '  3. POST %s/b2api/v3/b2_create_key\n' "${api_url}"
  printf '     header: Authorization: <account authorization token, redacted>\n'
  printf '     body:   %s\n' "${create_body}"
  printf '     -> applicationKeyId + applicationKey, capabilities verified before any write\n'
  printf '  output: %s/offsite-key-id (0600), %s/offsite-app-key (0600)\n' "${out_dir}" "${out_dir}"
  printf '  capabilities demanded: %s\n' "${CAPABILITIES}"
  printf '  capabilities refused: %s\n' "${FORBIDDEN_CAPABILITIES[*]}"
}

# --- resolve the bucket without guessing -------------------------------------

resolve_bucket_id() {
  # Bucket objects list bucketId before bucketName, so pairing them by position
  # is well defined for the documented response order.
  local json="$1" rest id name matches=0 found=""
  rest="${json}"
  while [[ "${rest}" =~ \"bucketId\"[[:space:]]*:[[:space:]]*\"([^\"]*)\" ]]; do
    id="${BASH_REMATCH[1]}"
    rest="${rest#*"${BASH_REMATCH[0]}"}"
    [[ "${rest}" =~ \"bucketName\"[[:space:]]*:[[:space:]]*\"([^\"]*)\" ]] || break
    name="${BASH_REMATCH[1]}"
    if [ "${name}" = "${bucket}" ]; then
      matches=$((matches + 1))
      found="${id}"
    fi
  done
  if [ "${matches}" -eq 0 ]; then
    die 1 "bucket \"${bucket}\" is not visible to this key — refusing to mint a key against a bucket nobody can name (nothing was written)"
  fi
  if [ "${matches}" -gt 1 ]; then
    die 1 "bucket name \"${bucket}\" matched ${matches} buckets — ambiguous, refusing to guess (nothing was written)"
  fi
  printf '%s' "${found}"
}

# --- report and write the pair ----------------------------------------------

verify_capabilities() {
  # The API is the authority on what it created. A response carrying a forbidden
  # capability, or missing a required one, is refused before any file exists.
  local json="$1" name
  for name in "${FORBIDDEN_CAPABILITIES[@]}"; do
    if [[ "${json}" == *"\"${name}\""* ]]; then
      die 1 "b2_create_key returned a key carrying '${name}' — refusing to write it anywhere. Check the capability array in this script against ADR-154 d3, and treat the created key as compromised at the provider"
    fi
  done
  for name in "${REQUIRED_CAPABILITIES[@]}"; do
    [[ "${json}" == *"\"${name}\""* ]] ||
      die 1 "b2_create_key returned a key without '${name}' — refusing to write it (the verification ladder needs readFiles, and the transfer needs writeFiles). Nothing was written"
  done
}

write_pair() {
  # write_pair <key-id> <application-key>. Both files land 0600 with no trailing
  # newline (a newline poisons an env var or a base64 read), written to temp
  # names first so a failure cannot leave one half of the pair in place.
  local key_id="$1" app_key="$2" tmp_id tmp_key
  mkdir -p -- "${out_dir}" || die 1 "cannot create ${out_dir}"
  if [ -e "${out_dir}/offsite-key-id" ] || [ -e "${out_dir}/offsite-app-key" ]; then
    die 1 "${out_dir}/offsite-key-id or offsite-app-key already exists — refusing to overwrite a key pair that may not have been seeded yet. Move both aside and retry"
  fi
  tmp_id="${out_dir}/.offsite-key-id.$$"
  tmp_key="${out_dir}/.offsite-app-key.$$"
  (
    umask 077
    printf '%s' "${key_id}" >"${tmp_id}"
    printf '%s' "${app_key}" >"${tmp_key}"
  ) || die 1 "failed writing to ${out_dir}"
  chmod 600 -- "${tmp_id}" "${tmp_key}" || die 1 "failed setting 0600 on the key files"
  mv -f -- "${tmp_id}" "${out_dir}/offsite-key-id" || die 1 "failed placing ${out_dir}/offsite-key-id"
  mv -f -- "${tmp_key}" "${out_dir}/offsite-app-key" || die 1 "failed placing ${out_dir}/offsite-app-key"
}

# --- main -------------------------------------------------------------------

require_tools curl base64

if [ "${dry_run}" -eq 1 ] && [ -t 0 ]; then
  : # A dry run needs no credential; the placeholders above are printed as-is.
else
  read_master_pair
fi

build_bodies

if [ "${dry_run}" -eq 1 ]; then
  print_plan
  unset master_key_id master_app_key
  exit 0
fi

work_dir="$(mktemp -d "${TMPDIR:-/tmp}/backblaze-mint-key.XXXXXX")"
cleanup() { rm -rf -- "${work_dir}"; }
trap cleanup EXIT

# 1. b2_authorize_account — HTTP Basic, master pair, once.
basic="$(printf '%s:%s' "${master_key_id}" "${master_app_key}" | base64 | tr -d '\n')"
b2_call "Basic ${basic}" "${AUTHORIZE_URL}" --request GET --url "${AUTHORIZE_URL}"
unset basic master_app_key
authorize_body="${HTTP_BODY}"
api_url="$(json_string "${authorize_body}" apiUrl || true)"
account_id="$(json_string "${authorize_body}" accountId || true)"
authorization_token="$(json_string "${authorize_body}" authorizationToken || true)"
unset authorize_body
[ -n "${api_url}" ] || die 1 "b2_authorize_account returned no apiUrl — nothing was written"
[ -n "${account_id}" ] || die 1 "b2_authorize_account returned no accountId — nothing was written"
[ -n "${authorization_token}" ] || die 1 "b2_authorize_account returned no authorizationToken — nothing was written"
# The only hosts this script is allowed to reach.
[[ "${api_url}" =~ ^https://[A-Za-z0-9.-]+\.backblazeb2\.com$ ]] ||
  die 1 "b2_authorize_account returned a storage API host outside backblazeb2.com (${api_url}) — refusing to send the account token there"

# 2. b2_list_buckets — resolve the name to exactly one bucketId. The v3 form of
# this endpoint takes its parameters as the query string.
b2_call "${authorization_token}" "${api_url}/b2api/v3/b2_list_buckets" \
  --request GET --get \
  --data-urlencode "accountId=${account_id}" \
  --data-urlencode "bucketName=${bucket}" \
  --url "${api_url}/b2api/v3/b2_list_buckets"
bucket_id="$(resolve_bucket_id "${HTTP_BODY}")"

# 3. b2_create_key — the capability array is the whole point.
build_bodies
printf '%s' "${create_body}" >"${work_dir}/create_key.json"
b2_call "${authorization_token}" "${api_url}/b2api/v3/b2_create_key" \
  --request POST --header 'Content-Type: application/json' \
  --data-binary "@${work_dir}/create_key.json" \
  --url "${api_url}/b2api/v3/b2_create_key"
verify_capabilities "${HTTP_BODY}"
minted_key_id="$(json_string "${HTTP_BODY}" applicationKeyId || true)"
minted_app_key="$(json_string "${HTTP_BODY}" applicationKey || true)"
unset authorization_token
[ -n "${minted_key_id}" ] || die 1 "b2_create_key returned no applicationKeyId — nothing was written"
[ -n "${minted_app_key}" ] || die 1 "b2_create_key returned no applicationKey — nothing was written"

write_pair "${minted_key_id}" "${minted_app_key}"

# Only the last 4 characters of the key ID, and the paths. Never a value: this
# output is a transcript.
printf 'minted B2 application key "%s" scoped to bucket "%s" (bucketId %s)\n' \
  "${key_name}" "${bucket}" "${bucket_id}"
printf '  capabilities: %s\n' "${CAPABILITIES}"
printf '  keyID  ...%s -> %s/offsite-key-id\n' "${minted_key_id: -4}" "${out_dir}"
printf '  appKey       -> %s/offsite-app-key\n' "${out_dir}"
printf 'next: seed both files into the External Secrets payload contract, then shred them (docs/conventions/external-secrets-contract.md)\n'
unset minted_key_id minted_app_key
