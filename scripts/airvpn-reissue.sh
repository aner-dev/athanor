#!/usr/bin/env bash
# airvpn-reissue.sh — re-issue the AirVPN WireGuard .conf for the torrent plane.
#
# AirVPN mints the WireGuard keypair itself and serves the finished client
# config from its generator API. The `.conf` is MATERIAL: it carries
# PrivateKey / PresharedKey, so this script never prints it, never writes it
# inside this repository, and never lets the API key reach a command line.
#
#   API key  : env AIRVPN_API_KEY only (https://airvpn.org/apisettings/).
#              It travels to curl as a `header` line on stdin, so `ps` sees no
#              credential. Never commit it, never export it globally.
#   Output   : --output PATH, mode 600, written atomically. A path inside the
#              repository is refused: converge supplies the cluster copy, this
#              file is only the workstation-side source for that ceremony.
#
# Monthly rhythm (measured, see docs/guides/airvpn-hummingbird-check.md):
#   - Re-issue around day 25 of each billing month ONLY when the box is doing
#     real work — download queue above 30% of the plan's traffic budget, or
#     private-tracker ratios below 0.5. An idle month does not earn the ritual.
#   - Re-issuing does NOT rotate the keys. Rotation is a UI act on
#     /apisettings/ (it invalidates the old keypair and forces a re-download);
#     until you rotate, this script returns the same material, which makes it a
#     cheap validity check, not a secrecy measure.
#   - LAPSE CONSEQUENCE: the 5 static forwarded ports are reserved only while
#     the plan is valid. When it lapses the reservation is lost and the port
#     qBittorrent was told to listen on is somebody else's. Nothing in this
#     script can win the port back — re-reserving is a Client Area /ports/ act
#     plus a fresh converge. That is why the rhythm exists at all.
#
# Usage: scripts/airvpn-reissue.sh --output PATH [--server NAME] [--port N]
#                                  [--device NAME] [--force] [--self-test]
#
# Exit: 0 written or unchanged · 1 refusal/failure · 2 usage.
#
# Verified API facts (re-check on any failure, providers move):
#   GET https://airvpn.org/api/generator/  (header API-KEY, or ?key=)
#   params: system=linux, protocols=wireguard_<entry>_udp_<port>,
#           servers=<server>, iplayer_entry=ipv4, iplayer_exit=ipv4
#   UDP 1637 and 47107 are the WireGuard ports that return packages; 51820 and
#   the OpenVPN-style ports answer "zero files in package". Not every entry IP
#   serves every port, so entries 1/3/2/4 are tried in order.
#   Rate limit: the account IP is banned above 600 requests / 10 minutes. One
#   run costs at most 4 requests.

set -euo pipefail

API_URL="https://airvpn.org/api/generator/"
SERVER_DEFAULT="Hummingbird"
PORT_DEFAULT=1637
CURL_BIN="${AIRVPN_CURL:-curl}"
SELF="${BASH_SOURCE[0]}"

OUTPUT=""
SERVER="${SERVER_DEFAULT}"
PORT="${PORT_DEFAULT}"
DEVICE=""
FORCE=0
SELF_TEST=0

die() {
  printf 'ERROR %s\n' "$*" >&2
  exit 1
}
warn() { printf 'WARN %s\n' "$*" >&2; }
info() { printf 'INFO %s\n' "$*"; }

usage() {
  cat <<'EOF'
usage: airvpn-reissue.sh --output PATH [--server NAME] [--port N] [--device NAME]
                         [--force] [--self-test]

  --output PATH   where the WireGuard .conf is written (mode 600). Refused
                  inside the repository: the file is material.
  --server NAME   AirVPN server name (default: Hummingbird)
  --port N        WireGuard UDP port of the generated profile (default: 1637)
  --device NAME   AirVPN device (keypair) name; server-side default when unset
  --force         overwrite an existing, different .conf (kept as PATH.bak)
  --self-test     run the offline suite against a mocked curl; no network, no key

The API key is read from AIRVPN_API_KEY and never from an argument.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --output)
      [[ $# -ge 2 ]] || { echo "ERROR usage: --output needs a value" >&2; exit 2; }
      OUTPUT="$2"
      shift 2
      ;;
    --server)
      [[ $# -ge 2 ]] || { echo "ERROR usage: --server needs a value" >&2; exit 2; }
      SERVER="$2"
      shift 2
      ;;
    --port)
      [[ $# -ge 2 ]] || { echo "ERROR usage: --port needs a value" >&2; exit 2; }
      PORT="$2"
      shift 2
      ;;
    --device)
      [[ $# -ge 2 ]] || { echo "ERROR usage: --device needs a value" >&2; exit 2; }
      DEVICE="$2"
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --self-test)
      SELF_TEST=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR usage: unknown argument '$1'" >&2
      usage >&2
      exit 2
      ;;
  esac
done

###############################################################################
# API
###############################################################################

# fetch_profile <entry-ip> — prints the response body. The API key reaches
# curl as a config line on stdin: `header` is the config-file spelling of -H,
# and nothing secret ever appears in the process arguments.
fetch_profile() {
  local entry="$1"
  local extra=()
  [[ -n "${DEVICE}" ]] && extra+=(--data-urlencode "device=${DEVICE}")
  printf 'header = "API-KEY: %s"\n' "${AIRVPN_API_KEY}" \
    | "${CURL_BIN}" -sS -m 30 --proto '=https' -G --config - \
        --data-urlencode "protocols=wireguard_${entry}_udp_${PORT}" \
        --data-urlencode "servers=${SERVER}" \
        --data-urlencode "system=linux" \
        --data-urlencode "iplayer_entry=ipv4" \
        --data-urlencode "iplayer_exit=ipv4" \
        ${extra[@]+"${extra[@]}"} \
        "${API_URL}"
}

# result_text <body> — the API's own error/result string. A body that is a
# client config has neither, and is never printed.
result_text() {
  jq -r '(.error // .result // empty)' <<<"$1" 2>/dev/null || printf ''
}

# is_profile <body> — a complete WireGuard client config, not an error object.
is_profile() {
  local body="$1"
  grep -q '^\[Interface\]' <<<"${body}" \
    && grep -q '^PrivateKey' <<<"${body}" \
    && grep -q '^Endpoint' <<<"${body}" \
    && grep -q '^Address' <<<"${body}"
}

###############################################################################
# Self-test (offline)
###############################################################################

self_test() {
  local tmp failures=0
  tmp="$(mktemp -d)" || die "self-test: cannot create a scratch directory"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmp}'" EXIT

  local mock="${tmp}/curl-mock"
  cat > "${mock}" <<'MOCK'
#!/usr/bin/env bash
# Mocked curl: records argv and stdin, then answers per MOCK_SCENARIO.
set -u
printf '%s\n' "$*" >> "${MOCK_DIR}/argv.log"
cat >> "${MOCK_DIR}/stdin.log"

entry=""
for a in "$@"; do
  case "$a" in
    protocols=wireguard_*) entry="${a#protocols=wireguard_}"; entry="${entry%%_*}" ;;
  esac
done
printf '%s\n' "${entry}" >> "${MOCK_DIR}/requests.log"

profile() {
  cat <<'PROFILE'
[Interface]
PrivateKey = FIXTURE-PRIVATE-KEY-NOT-A-REAL-SECRET
Address = 10.128.0.2/32
DNS = 10.128.0.1

[Peer]
PublicKey = FIXTURE-SERVER-PUBLIC-KEY-NOT-REAL
PresharedKey = FIXTURE-PRESHARED-KEY-NOT-REAL
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = 203.0.113.9:1637
PROFILE
}

case "${MOCK_SCENARIO}" in
  ok) profile ;;
  fallback)
    case "${entry}" in
      2) profile ;;
      *) printf '{"result":"zero files in package"}\n' ;;
    esac
    ;;
  auth) printf '{"error":"Not authorized"}\n' ;;
  *) printf '{"error":"unexpected mock scenario"}\n' ;;
esac
MOCK
  chmod +x "${mock}"

  local repo_root out_dir
  repo_root="$(git -C "$(dirname "${SELF}")/.." rev-parse --show-toplevel 2>/dev/null || true)"
  out_dir="${tmp}/out"
  mkdir -p "${out_dir}"

  fail() {
    failures=$((failures + 1))
    printf 'not ok - %s: %s\n' "$CASE" "$1"
  }
  pass() { printf 'ok - %s\n' "${CASE}"; }

  run_script() {
    env MOCK_DIR="${tmp}" MOCK_SCENARIO="${1}" \
      AIRVPN_CURL="${mock}" AIRVPN_API_KEY="fixture-api-key-not-real" \
      bash "${SELF}" --server Hummingbird --port 1637 "${@:2}"
  }

  # 1. happy path: file written, mode 600, key never in argv.
  CASE="happy path writes a 600 profile"
  rm -f "${tmp}/argv.log" "${tmp}/stdin.log" "${tmp}/requests.log" "${tmp}/wg0.conf"
  if run_script ok --output "${tmp}/wg0.conf" >/dev/null 2>&1 \
     && [[ -s "${tmp}/wg0.conf" ]] \
     && [[ "$(stat -c '%a' "${tmp}/wg0.conf")" == "600" ]] \
     && grep -q '^\[Interface\]' "${tmp}/wg0.conf"; then
    pass
  else
    fail "expected exit 0 and a 600 profile"
  fi

  CASE="the API key travels on stdin, never in argv"
  if [[ -s "${tmp}/stdin.log" ]] \
     && grep -q 'API-KEY: fixture-api-key-not-real' "${tmp}/stdin.log" \
     && ! grep -q 'fixture-api-key-not-real' "${tmp}/argv.log"; then
    pass
  else
    fail "key missing from stdin or present in argv"
  fi

  # 2. entry-IP fallback: 1 and 3 answer "zero files", entry 2 serves the port.
  CASE="falls back across entry IPs on zero files in package"
  rm -f "${tmp}/requests.log" "${tmp}/fallback.conf"
  if run_script fallback --output "${tmp}/fallback.conf" >/dev/null 2>&1 \
     && [[ -s "${tmp}/fallback.conf" ]] \
     && [[ "$(paste -sd, "${tmp}/requests.log")" == "1,3,2" ]]; then
    pass
  else
    fail "expected requests 1,3,2 and a written profile"
  fi

  # 3. API error: non-zero exit, nothing written, no body echo.
  CASE="refuses on an API error and writes nothing"
  rm -f "${tmp}/auth.conf"
  local auth_out auth_rc=0
  auth_out="$(run_script auth --output "${tmp}/auth.conf" 2>&1)" || auth_rc=$?
  if [[ "${auth_rc}" -ne 0 ]] && [[ ! -e "${tmp}/auth.conf" ]] \
     && grep -q 'Not authorized' <<<"${auth_out}"; then
    pass
  else
    fail "expected 'Not authorized' and no output file"
  fi

  # 4. existing different profile: refused without --force, untouched.
  CASE="refuses to overwrite an existing profile without --force"
  printf 'previous\n' > "${tmp}/existing.conf"
  if ! run_script ok --output "${tmp}/existing.conf" >/dev/null 2>&1 \
     && [[ "$(cat "${tmp}/existing.conf")" == "previous" ]]; then
    pass
  else
    fail "expected a refusal that leaves the file untouched"
  fi

  CASE="--force overwrites and keeps the previous profile as .bak"
  if run_script ok --force --output "${tmp}/existing.conf" >/dev/null 2>&1 \
     && grep -q '^\[Interface\]' "${tmp}/existing.conf" \
     && [[ "$(cat "${tmp}/existing.conf.bak")" == "previous" ]] \
     && [[ "$(stat -c '%a' "${tmp}/existing.conf.bak")" == "600" ]]; then
    pass
  else
    fail "expected overwrite plus a 600 .bak"
  fi

  # 5. repository guard: material never lands in the tree.
  CASE="refuses an output path inside the repository"
  if [[ -n "${repo_root}" ]] \
     && ! run_script ok --output "${repo_root}/airvpn-wg0.conf" >/dev/null 2>&1 \
     && [[ ! -e "${repo_root}/airvpn-wg0.conf" ]]; then
    pass
  else
    fail "expected a refusal for a path inside ${repo_root}"
  fi

  # 6. missing key: names the variable, never a value.
  CASE="refuses without AIRVPN_API_KEY"
  local nokey_out nokey_rc=0
  nokey_out="$(env -u AIRVPN_API_KEY MOCK_DIR="${tmp}" MOCK_SCENARIO=ok \
    AIRVPN_CURL="${mock}" bash "${SELF}" --output "${tmp}/nokey.conf" 2>&1)" || nokey_rc=$?
  if [[ "${nokey_rc}" -ne 0 ]] && grep -q 'AIRVPN_API_KEY' <<<"${nokey_out}" \
     && [[ ! -e "${tmp}/nokey.conf" ]]; then
    pass
  else
    fail "expected a refusal naming AIRVPN_API_KEY"
  fi

  if [[ "${failures}" -gt 0 ]]; then
    printf 'FAILED %d case(s)\n' "${failures}" >&2
    exit 1
  fi
  printf 'all self-test cases passed\n'
  exit 0
}

if [[ "${SELF_TEST}" -eq 1 ]]; then
  self_test
fi

###############################################################################
# Preflight
###############################################################################

[[ -n "${OUTPUT}" ]] || { echo "ERROR usage: --output is required" >&2; exit 2; }

command -v jq >/dev/null 2>&1 || die "jq is required"
command -v "${CURL_BIN}" >/dev/null 2>&1 || die "curl is required (AIRVPN_CURL=${CURL_BIN})"

[[ -n "${AIRVPN_API_KEY:-}" ]] \
  || die "AIRVPN_API_KEY is unset. Mint a key at https://airvpn.org/apisettings/ and export it for this one command; it is never an argument and never committed."

[[ "${PORT}" =~ ^[0-9]+$ ]] || die "--port must be numeric (got '${PORT}')"

# Material containment: the .conf carries PrivateKey, so it must not land in
# the tracked tree by accident. converge is the only path into the cluster.
repo_root="$(git -C "$(dirname "${SELF}")/.." rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -n "${repo_root}" && "${OUTPUT}" == "${repo_root}/"* ]]; then
  die "refusing to write inside the repository (${repo_root}); it holds material — write to a workstation path and let the ceremony carry it"
fi

[[ -d "$(dirname "${OUTPUT}")" ]] \
  || die "output directory does not exist: $(dirname "${OUTPUT}")"

###############################################################################
# Generate
###############################################################################

conf=""
served_entry=""
for entry in 1 3 2 4; do
  body="$(fetch_profile "${entry}")" || die "generator request failed (network or curl)"
  if is_profile "${body}"; then
    conf="${body}"
    served_entry="${entry}"
    break
  fi
  reason="$(result_text "${body}")"
  if [[ "${reason}" == *"zero files"* ]]; then
    # This entry IP does not serve UDP ${PORT} on ${SERVER}; try the next one.
    continue
  fi
  die "AirVPN did not return a config: ${reason:-no error field in the response; body withheld (it may be material)}"
done

[[ -n "${conf}" ]] \
  || die "no entry IP on ${SERVER} serves UDP ${PORT} (tried 1,3,2,4). Verified WireGuard ports: 1637, 47107."

out_dir="$(dirname "${OUTPUT}")"
tmp_file="$(mktemp "${out_dir}/.airvpn-wg0.XXXXXX")" || die "cannot write to ${out_dir}"
trap 'rm -f "${tmp_file}"' EXIT
printf '%s\n' "${conf}" > "${tmp_file}"
chmod 600 "${tmp_file}"

if [[ -e "${OUTPUT}" ]]; then
  if cmp -s "${tmp_file}" "${OUTPUT}"; then
    info "${OUTPUT}: unchanged (same profile AirVPN serves today)"
    exit 0
  fi
  [[ "${FORCE}" -eq 1 ]] \
    || die "${OUTPUT} exists with different content; re-run with --force to replace it (the previous file is kept as ${OUTPUT}.bak)"
  cp -p "${OUTPUT}" "${OUTPUT}.bak"
  chmod 600 "${OUTPUT}.bak"
  info "${OUTPUT}: previous profile kept as ${OUTPUT}.bak"
fi

mv "${tmp_file}" "${OUTPUT}"
trap - EXIT

###############################################################################
# Report shape, never material
###############################################################################

endpoint="$(sed -n 's/^Endpoint *= *//p' <<<"${conf}" | head -1)"
first_octet="$(sed -n 's/^Address *= *\([0-9][0-9]*\)\..*/\1/p' <<<"${conf}" | head -1)"
fingerprint="$(sha256sum "${OUTPUT}" | cut -d' ' -f1)"

info "wrote ${OUTPUT} (mode 600, $(wc -c < "${OUTPUT}" | tr -d ' ') bytes, entry IP ${served_entry})"
info "endpoint: ${endpoint:-absent}"
info "address: present, first octet ${first_octet:-unknown}.x.x.x (masked on purpose)"
info "fingerprint: sha256 ${fingerprint} (compare against the ceremony, not against the keys)"
info "next: carry the material into OpenBao with 'mise run contract:ceremony' — this file stays on the workstation"
