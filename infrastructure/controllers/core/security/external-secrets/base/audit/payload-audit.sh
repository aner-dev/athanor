#!/bin/sh
# Live payload contract audit — OpenBao KV names versus secrets/contract.yaml.
#
# Runs as the `payload-audit` CronJob in the external-secrets namespace and by
# hand from a workstation. Read-only: it authenticates with the read-only
# External Secrets policy, asks OpenBao for the property NAMES of each declared
# record and reports drift. Values are never read into output, files or logs.
#
# The repository audit (`mise run bao:audit`) owns the manifest-side checks
# (naming, key form, store refs, reachability); this script owns the live KV
# side, because rendered manifests are not available inside the cluster.
#
# Exit codes: 0 = clean, 1 = drift, 2 = the audit could not run.
#
# Environment:
#   CONTRACT   contract file  (default: /etc/payload-contract/contract.yaml)
#   BAO_ADDR   OpenBao address (default: in-cluster active service)
#   BAO_TOKEN  token; when unset, log in through the Kubernetes auth method
#              with BAO_ROLE and the mounted service-account JWT
#   BAO_ROLE   Kubernetes auth role (default: external-secrets — read-only)
#   NTFY_URL   ntfy topic URL; empty disables alerting
#   NTFY_AUTH  optional Authorization header value for ntfy
#   SA_TOKEN   service-account JWT path

set -eu

CONTRACT="${CONTRACT:-/etc/payload-contract/contract.yaml}"
BAO_ADDR="${BAO_ADDR:-http://openbao-openbao-active.openbao.svc.cluster.local:8200}"
BAO_ROLE="${BAO_ROLE:-external-secrets}"
SA_TOKEN="${SA_TOKEN:-/var/run/secrets/kubernetes.io/serviceaccount/token}"
NTFY_URL="${NTFY_URL:-}"
NTFY_AUTH="${NTFY_AUTH:-}"
export BAO_ADDR

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
DRIFT_FILE="${WORK}/drift"
EXPECTED_FILE="${WORK}/expected"
ACTUAL_FILE="${WORK}/actual"

: > "${DRIFT_FILE}"

info() { printf 'INFO %s\n' "$1"; }
warn() { printf 'WARN %s\n' "$1" >&2; }
drift() { printf '%s\n' "$1" >> "${DRIFT_FILE}"; }

# notify <title> <body> — best effort; a slow or rejected topic never changes
# the audit verdict.
notify() {
  title="$1"
  body="$2"
  [ -n "${NTFY_URL}" ] || { info 'ntfy: not configured'; return 0; }
  command -v wget >/dev/null 2>&1 || { warn 'ntfy: wget not available'; return 0; }
  if [ -n "${NTFY_AUTH}" ]; then
    set -- --header "${NTFY_AUTH}"
  else
    set --
  fi
  wget -q -O /dev/null "$@" \
    --header "Title: ${title}" \
    --header 'Priority: high' \
    --header 'Tags: warning,lock' \
    --post-data "${body}" "${NTFY_URL}" \
    || warn 'ntfy: delivery failed'
}

# fatal <message> — the audit could not reach a verdict; never reported as drift.
fatal() {
  printf 'ERROR audit: %s\n' "$1" >&2
  notify 'OpenBao payload audit could not run' "$1"
  exit 2
}

command -v yq >/dev/null 2>&1 || fatal 'yq is required'
[ -f "${CONTRACT}" ] || fatal "contract not found: ${CONTRACT}"

# ---------------------------------------------------------------------------
# Authentication (read-only policy; never a write capability)
# ---------------------------------------------------------------------------

if [ -z "${BAO_TOKEN:-}" ]; then
  command -v bao >/dev/null 2>&1 || fatal 'bao is required'
  [ -r "${SA_TOKEN}" ] || fatal "no BAO_TOKEN and no ${SA_TOKEN}"
  BAO_TOKEN="$(bao write -field=token auth/kubernetes/login \
    role="${BAO_ROLE}" jwt="$(cat "${SA_TOKEN}")")" \
    || fatal "Kubernetes auth login failed (role ${BAO_ROLE})"
  [ -n "${BAO_TOKEN}" ] || fatal 'Kubernetes auth returned no token'
  export BAO_TOKEN
fi

MOUNT="$(yq -r '.spec.store.mount // "secret"' "${CONTRACT}")"
[ -n "${MOUNT}" ] || fatal 'spec.store.mount is empty'

# ---------------------------------------------------------------------------
# Contract-side: rotation coverage
# ---------------------------------------------------------------------------

# One flat projection of the contract: path, property, rotation class, owner.
# Awk (not yq boolean select) keeps the property context intact; yq `select`
# with compound boolean expressions drops sibling fields in 4.52.
yq -r '
  .spec.payloads[]? | .path as $path | .properties[]?
  | [$path, .name, (.rotationClass | tostring), (.rotationOwner | tostring)]
  | @tsv
' "${CONTRACT}" > "${WORK}/properties"

awk -F'\t' '
  $3 == "null" || $3 == "" || ($3 == "generated" && ($4 == "null" || $4 == "")) {
    print "rotation-owner " $1 "." $2
  }
' "${WORK}/properties" > "${WORK}/rotation"

while IFS= read -r finding; do
  [ -n "${finding}" ] || continue
  drift "${finding}"
done < "${WORK}/rotation"

# Adopt-alias declarations: a declared property NEW that adopts the live value
# of a legacy property OLD. OLD is never declared in the contract, and a pair
# is never drift while OLD is live.
yq -r '
  .spec.payloads[]? | .path as $path | .properties[]?
  | (.generator // "") as $generator
  | select($generator | test("^adopt:"))
  | ($generator | sub("^adopt:"; "")) as $old
  | select($old != "")
  | [$path, .name, $old]
  | @tsv
' "${CONTRACT}" > "${WORK}/adopt"

# ---------------------------------------------------------------------------
# Live-side: declared records and property names
# ---------------------------------------------------------------------------

yq -r '.spec.payloads[]? | .path' "${CONTRACT}" | sort -u > "${WORK}/paths"

while IFS= read -r path; do
  [ -n "${path}" ] || continue
  api_path="${MOUNT}/${path}"

  awk -F'\t' -v path="${path}" '$1 == path { print $2 }' "${WORK}/properties" \
    | sort -u > "${EXPECTED_FILE}"

  if record="$(bao kv get -format=json "${api_path}" 2>"${WORK}/bao.err")"; then
    if ! printf '%s' "${record}" \
      | yq -p=json -r '.data.data | keys | .[]' > "${ACTUAL_FILE}" 2>/dev/null; then
      fatal "cannot parse the KV response for ${api_path}"
    fi
    sort -o "${ACTUAL_FILE}" "${ACTUAL_FILE}"

    # Adopt-alias pairs for this path: pending while OLD is live, complete
    # once NEW is. None of the cases is drift while OLD is live.
    awk -F'\t' -v path="${path}" '$1 == path { print $2 "\t" $3 }' \
      "${WORK}/adopt" > "${WORK}/adopt-path"
    while IFS="$(printf '\t')" read -r new_property old_property; do
      [ -n "${new_property}" ] || continue
      new_live=0
      old_live=0
      if grep -qxF "${new_property}" "${ACTUAL_FILE}"; then new_live=1; fi
      if grep -qxF "${old_property}" "${ACTUAL_FILE}"; then old_live=1; fi
      if [ "${new_live}" -eq 1 ] && [ "${old_live}" -eq 1 ]; then
        info "adopt-alias: ${old_property}→${new_property}"
      elif [ "${new_live}" -eq 1 ]; then
        warn "adopt-alias: ${old_property}→${new_property} (OLD absent)"
      elif [ "${old_live}" -eq 1 ]; then
        warn "adopt-alias: declared but not activated (${old_property}→${new_property})"
      fi
    done < "${WORK}/adopt-path"

    while IFS= read -r property; do
      [ -n "${property}" ] || continue
      old_property="$(awk -F'\t' -v name="${property}" '$1 == name { print $2; exit }' "${WORK}/adopt-path")"
      # Pending migration: NEW is declared for adoption and OLD is live, so
      # the missing NEW is expected, not drift.
      if [ -n "${old_property}" ] && grep -qxF "${old_property}" "${ACTUAL_FILE}"; then
        continue
      fi
      if ! grep -qxF "${property}" "${ACTUAL_FILE}"; then
        drift "missing-property ${api_path}.${property}"
      fi
    done < "${EXPECTED_FILE}"

    while IFS= read -r property; do
      [ -n "${property}" ] || continue
      # An adopt OLD is reported by its pair above, never as extra-property.
      if awk -F'\t' -v name="${property}" '$2 == name { found = 1 } END { exit found ? 0 : 1 }' "${WORK}/adopt-path"; then
        continue
      fi
      if ! grep -qxF "${property}" "${EXPECTED_FILE}"; then
        info "extra-property ${api_path}.${property}"
      fi
    done < "${ACTUAL_FILE}"

    info "record ${api_path} properties=$(grep -c . "${ACTUAL_FILE}" || true)"
  else
    rc=$?
    # `bao kv get` exits 2 for BOTH a missing path and an unreachable server;
    # only the message distinguishes them. An operational failure must never
    # masquerade as contract drift.
    if [ "${rc}" -eq 2 ] && grep -q 'No value found' "${WORK}/bao.err"; then
      drift "missing-record ${api_path}"
    else
      fatal "cannot read ${api_path}: bao kv get exited ${rc}"
    fi
  fi
done < "${WORK}/paths"

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------

DRIFT_COUNT="$(grep -c . "${DRIFT_FILE}" || true)"

if [ "${DRIFT_COUNT}" -gt 0 ]; then
  printf 'DRIFT %s finding(s):\n' "${DRIFT_COUNT}"
  sed 's/^/  - /' "${DRIFT_FILE}"
  notify 'OpenBao payload contract drift' "$(cat "${DRIFT_FILE}")"
  exit 1
fi

printf 'OK payload contract holds: every declared record exposes its declared properties\n'
exit 0
