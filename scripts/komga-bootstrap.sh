#!/usr/bin/env bash
# komga-bootstrap — claim a fresh Komga server and declare its libraries via API.
#
# Read this header before changing the script:
#   - OpenAPI 1.30.1: GET/POST /api/v1/claim and POST /api/v1/libraries.
#   - ADR-130: EPUB is the working representation, PDF archival. The ebooks
#     library scans both read-only; `convertToCbz` stays false, so no format
#     is converted or manufactured here.
#   - The admin credential lives in the host-plane OpenBao record
#     secret/data/host/agent/komga (properties: email, password), outside
#     contracts/contract.yaml and ESO (ADR-111 D6).
#   - Values arrive from OpenBao into shell variables. Headers are handed to
#     curl through --config - on stdin (never argv, never a temp file, never
#     echoed). Basic auth is base64'd from stdin too.
#   - Idempotent: an already claimed server and already declared libraries are
#     reported and left untouched.
#
# Usage:
#   eval "$(mise run bao:auth)"        # one authorized unlock for this shell
#   ./scripts/komga-bootstrap.sh status
#   ./scripts/komga-bootstrap.sh all
#
# Test hooks (test-only): KOMGA_API_URL, KOMGA_CURL_BIN, KOMGA_BAO_BIN and
# BAO_TOKEN, always with dummy values. KOMGA_BAO_PATH, KOMGA_EMAIL and
# KOMGA_PASSWORD are refused with exit 2 before any BAO or API call: the only
# credential source is the fixed host-plane record above.
set -euo pipefail

die() {
  local code="${1:-1}"
  local message="${2:-unspecified error}"
  printf 'komga-bootstrap: %s\n' "$message" >&2
  exit "$code"
}

API_BASE="${KOMGA_API_URL:-https://komga.athanor.local}"
BAO_PATH='secret/data/host/agent/komga'
CURL_BIN="${KOMGA_CURL_BIN:-curl}"
BAO_BIN="${KOMGA_BAO_BIN:-bao}"

EMAIL=""
PASSWORD=""
RESPONSE=""
RESPONSE_CODE=""
RESPONSE_BODY=""

reject_overrides() {
  if [[ -v KOMGA_BAO_PATH ]]; then
    die 2 "KOMGA_BAO_PATH override is not allowed; source is fixed to ${BAO_PATH}"
  fi
  if [[ -v KOMGA_EMAIL ]]; then
    die 2 "KOMGA_EMAIL override is not allowed; source is fixed to ${BAO_PATH}"
  fi
  if [[ -v KOMGA_PASSWORD ]]; then
    die 2 "KOMGA_PASSWORD override is not allowed; source is fixed to ${BAO_PATH}"
  fi
}

# api_request <GET|POST> <path> [payload] [config-lines]
# The config lines (which may carry the password) travel on stdin. The payload
# is not secret and may be an argv value.
api_request() {
  local method="$1" path="$2" payload="${3:-}" config="${4:-}"
  local args=(-sS -m 30 -w $'\n%{http_code}' -X "$method")
  [[ -n "$payload" ]] && args+=(--data-binary "$payload")
  RESPONSE="$(printf '%s\n' "$config" \
    | "$CURL_BIN" "${args[@]}" --config - "${API_BASE}${path}")" \
    || die 3 "API request ${method} ${path} failed"
  RESPONSE_CODE="${RESPONSE##*$'\n'}"
  RESPONSE_BODY="${RESPONSE%$'\n'*}"
}

read_credentials() {
  command -v "$BAO_BIN" >/dev/null 2>&1 \
    || die 2 "${BAO_BIN} is not in PATH"
  command -v jq >/dev/null 2>&1 \
    || die 2 "jq is not in PATH"
  [[ -n "${BAO_TOKEN:-}" ]] \
    || die 2 "BAO_TOKEN is unset — read the host-plane record with the cached session child: 'eval \"\$(mise run bao:auth)\"' in this shell"

  export BAO_ADDR="${BAO_ADDR:-https://bao.athanor.local}"
  local raw
  raw="$("$BAO_BIN" read -format=json "$BAO_PATH" 2>/dev/null)" \
    || die 2 "cannot read ${BAO_PATH}; seed it with 'mise run host:seed' (ADR-111 D6)"
  EMAIL="$(printf '%s' "$raw" | jq -er '.data.data.email // empty' 2>/dev/null)" \
    || die 2 "property 'email' missing in ${BAO_PATH}"
  PASSWORD="$(printf '%s' "$raw" | jq -er '.data.data.password // empty' 2>/dev/null)" \
    || die 2 "property 'password' missing in ${BAO_PATH}"
  unset raw
  [[ -n "$EMAIL" && -n "$PASSWORD" ]] \
    || die 2 "empty credential in ${BAO_PATH}"
}

claim_status() {
  api_request GET /api/v1/claim
  [[ "$RESPONSE_CODE" == "200" ]] \
    || die 3 "GET /api/v1/claim returned ${RESPONSE_CODE}: ${RESPONSE_BODY}"
  if printf '%s' "$RESPONSE_BODY" | jq -e '.isClaimed == true' >/dev/null 2>&1; then
    printf 'komga-bootstrap: server claimed\n'
  else
    printf 'komga-bootstrap: server unclaimed\n'
  fi
}

cmd_claim() {
  api_request GET /api/v1/claim
  [[ "$RESPONSE_CODE" == "200" ]] \
    || die 3 "GET /api/v1/claim returned ${RESPONSE_CODE}: ${RESPONSE_BODY}"
  if printf '%s' "$RESPONSE_BODY" | jq -e '.isClaimed == true' >/dev/null 2>&1; then
    printf 'komga-bootstrap: already claimed, nothing to do\n'
    return 0
  fi

  read_credentials
  local config
  config="$(printf 'header = "X-Komga-Email: %s"\nheader = "X-Komga-Password: %s"\n' "$EMAIL" "$PASSWORD")"
  api_request POST /api/v1/claim "" "$config"
  unset config
  case "$RESPONSE_CODE" in
    200) printf 'komga-bootstrap: admin claimed\n' ;;
    *) die 3 "POST /api/v1/claim returned ${RESPONSE_CODE}: ${RESPONSE_BODY}" ;;
  esac
}

library_payload() {
  local name="$1" root="$2" scan_cbx="$3" scan_epub="$4" scan_pdf="$5"
  jq -n \
    --arg name "$name" \
    --arg root "$root" \
    --argjson scanCbx "$scan_cbx" \
    --argjson scanEpub "$scan_epub" \
    --argjson scanPdf "$scan_pdf" \
    '{
      name: $name,
      root: $root,
      analyzeDimensions: false,
      convertToCbz: false,
      emptyTrashAfterScan: false,
      hashFiles: false,
      hashKoreader: false,
      hashPages: false,
      importBarcodeIsbn: false,
      importComicInfoBook: false,
      importComicInfoCollection: false,
      importComicInfoReadList: false,
      importComicInfoSeries: false,
      importComicInfoSeriesAppendVolume: false,
      importEpubBook: false,
      importEpubSeries: false,
      importLocalArtwork: false,
      importMylarSeries: false,
      repairExtensions: false,
      scanCbx: $scanCbx,
      scanDirectoryExclusions: [],
      scanEpub: $scanEpub,
      scanForceModifiedTime: false,
      scanInterval: "DAILY",
      scanOnStartup: true,
      scanPdf: $scanPdf,
      seriesCover: "FIRST"
    }'
}

cmd_libraries() {
  read_credentials
  local basic config existing entry name root scan_cbx scan_epub scan_pdf payload
  basic="$(printf '%s:%s' "$EMAIL" "$PASSWORD" | base64 | tr -d '\n')"
  config="$(printf 'header = "Authorization: Basic %s"\n' "$basic")"
  unset basic

  api_request GET /api/v1/libraries "" "$config"
  [[ "$RESPONSE_CODE" == "200" ]] \
    || die 3 "GET /api/v1/libraries returned ${RESPONSE_CODE}: ${RESPONSE_BODY}"
  existing="$(printf '%s' "$RESPONSE_BODY" | jq -r '.[] | .name + "\t" + .root' 2>/dev/null)" \
    || die 3 "GET /api/v1/libraries returned an unexpected shape"

  # ADR-130: EPUB is the working representation, PDF the archival one. Both
  # are scanned read-only in `ebooks`; no conversion is enabled anywhere
  # (`convertToCbz` stays false in every payload). Comics/manga keep their
  # previous CBZ-only scan flags.
  for entry in \
    'comics|/data/media/comics|true|false|false' \
    'manga|/data/media/manga|true|false|false' \
    'ebooks|/data/media/books/ebooks|false|true|true'; do
    IFS='|' read -r name root scan_cbx scan_epub scan_pdf <<<"$entry"
    if grep -Fq "${name}"$'\t'"${root}" <<<"$existing"; then
      printf 'komga-bootstrap: library exists: %s\n' "$name"
      continue
    fi
    payload="$(library_payload "$name" "$root" "$scan_cbx" "$scan_epub" "$scan_pdf")"
    api_request POST /api/v1/libraries "$payload" "$(printf '%s\nheader = "Content-Type: application/json"\n' "$config")"
    unset payload
    case "$RESPONSE_CODE" in
      200|201) printf 'komga-bootstrap: library created: %s\n' "$name" ;;
      *) die 3 "POST /api/v1/libraries (${name}) returned ${RESPONSE_CODE}: ${RESPONSE_BODY}" ;;
    esac
  done
  unset config existing
}

usage() {
  cat <<'EOF'
Usage: komga-bootstrap.sh <status|claim|libraries|all>
  status     read GET /api/v1/claim (no credentials needed)
  claim      create the initial admin via POST /api/v1/claim if unclaimed
  libraries  declare comics, manga and ebooks via POST /api/v1/libraries, once each
  all        claim then libraries
Credential source: secret/data/host/agent/komga (email, password), read with
BAO_TOKEN from the cached session child. No value is printed or stored here.
KOMGA_BAO_PATH / KOMGA_EMAIL / KOMGA_PASSWORD overrides are refused (exit 2).
EOF
}

reject_overrides

case "${1:-}" in
  status) claim_status ;;
  claim) cmd_claim ;;
  libraries) cmd_libraries ;;
  all) cmd_claim; cmd_libraries ;;
  -h|--help|help) usage ;;
  *) usage >&2; die 2 "unknown command: ${1:-<none>}" ;;
esac

unset EMAIL PASSWORD RESPONSE RESPONSE_CODE RESPONSE_BODY
