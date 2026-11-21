#!/usr/bin/env bash
# romm-bootstrap-admin.sh — deterministic, idempotent headless first-admin bootstrap
# for RomM 5.4.1 (5.4.0 OpenAPI also accepted). Credentials come from ESO-mounted
# FILES and never appear in argv, environment, stdout, stderr, diagnostics, or on
# disk. The CSRF cookie captured from heartbeat is replayed in memory as
# X-CSRFToken; it is never printed or persisted. The only network destination is
# the operator-supplied --url; there is no DB access and no sudo.
# Empty-DB state comes from GET /api/setup/library, public only while no admin
# exists: SHOW_SETUP_WIZARD is masked by DISABLE_SETUP_WIZARD=true.
# /api/login is canonical: /api/auth/login is absent in 5.4.1 and is not probed.
#
# Exit codes: 0 success/already-admin, 2 usage, 3 readiness/openapi mismatch,
# 4 creation failed, 5 verification failed, 6 dry-run ok.
set -uo pipefail

readonly EX_USAGE=2
readonly EX_CONTRACT=3
readonly EX_CREATE=4
readonly EX_VERIFY=5
readonly EX_DRYRUN=6

USAGE='usage: romm-bootstrap-admin.sh --url URL --user-file FILE --email EMAIL --password-file FILE [--timeout N] [--dry-run]'

usage() {
  printf '%s\n' "$USAGE"
}

die() {
  local code=$1 message=$2
  printf 'romm-bootstrap: %s\n' "$message" >&2
  exit "$code"
}

die_usage() {
  printf 'romm-bootstrap: usage error\n' >&2
  usage >&2
  exit "$EX_USAGE"
}

PY_URL_CHECK='
import sys
import urllib.parse
try:
    parsed = urllib.parse.urlparse(sys.argv[1])
    valid = parsed.scheme in ("http", "https") and parsed.hostname and parsed.username is None and parsed.password is None
except Exception:
    valid = False
sys.exit(0 if valid else 1)
'

PY_NONEMPTY='
import sys
try:
    with open(sys.argv[1], encoding="utf-8") as fh:
        value = fh.read().rstrip("\r\n")
except Exception:
    sys.exit(1)
sys.exit(0 if value else 1)
'

PY_PAYLOAD='
import json
import sys

def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read().rstrip("\r\n")

kind = sys.argv[1]
if kind == "user":
    payload = {"username": read(sys.argv[2]), "email": sys.argv[3], "password": read(sys.argv[4]), "role": "admin"}
elif kind == "login":
    payload = {"username": read(sys.argv[2]), "password": read(sys.argv[3])}
else:
    sys.exit(1)
sys.stdout.write(json.dumps(payload))
'

# The heartbeat parser source is deliberately quoted verbatim.
# shellcheck disable=SC2016
PY_HEARTBEAT='
import json
import re
import sys

raw = sys.stdin.read()
parts = raw.rsplit("\n", 1)
code = "000"
if len(parts) == 2 and re.fullmatch(r"[0-9]{3}", parts[1].strip()):
    code = parts[1].strip()
    composite = parts[0]
else:
    composite = raw
headers, sep, body = composite.partition("\r\n\r\n")
if not sep:
    headers, sep, body = composite.partition("\n\n")
if not sep:
    sys.exit(1)
match = re.search(r"(?im)^set-cookie:[ \t]*romm_csrftoken=([^;\r\n]+)", headers)
if not match:
    sys.exit(1)
token = match.group(1).strip()
sys.stdout.write(code + "\t" + token + "\n")
'

# The Python validator source is deliberately quoted verbatim.
# shellcheck disable=SC2016
PY_OPENAPI='
import json
import sys

try:
    doc = json.load(sys.stdin)
except Exception:
    sys.exit(1)
if not isinstance(doc, dict):
    sys.exit(1)
if doc.get("info", {}).get("version") not in ("5.4.0", "5.4.1"):
    sys.exit(1)
operation = doc.get("paths", {}).get("/api/users", {}).get("post")
if not isinstance(operation, dict):
    sys.exit(1)
setup_operation = doc.get("paths", {}).get("/api/setup/library", {}).get("get")
if not isinstance(setup_operation, dict):
    sys.exit(1)
schema = operation.get("requestBody", {}).get("content", {}).get("application/json", {}).get("schema")
schemas = doc.get("components", {}).get("schemas", {})

def resolve(node, hops=0):
    while isinstance(node, dict) and "$ref" in node and hops < 20:
        ref = node["$ref"]
        if not isinstance(ref, str) or not ref.startswith("#/components/schemas/"):
            return None
        node = schemas.get(ref.rsplit("/", 1)[-1])
        hops += 1
    return node

def walk(node, depth=0):
    if depth > 20:
        return
    if isinstance(node, dict):
        if "$ref" in node:
            target = resolve(node)
            if target is not None:
                for item in walk(target, depth + 1):
                    yield item
        yield node
        for value in node.values():
            for item in walk(value, depth + 1):
                yield item
    elif isinstance(node, list):
        for value in node:
            for item in walk(value, depth + 1):
                yield item

required_fields = {"username", "email", "password", "role"}
candidates = [node for node in walk(schema) if isinstance(node, dict) and required_fields.issubset(set(node.get("required") or []))]
if not candidates:
    sys.exit(1)

def role_has_admin(node):
    props = node.get("properties")
    if not isinstance(props, dict):
        return False
    role = resolve(props.get("role"))
    if not isinstance(role, dict):
        return False
    values = role.get("enum")
    if isinstance(values, list):
        return "admin" in values
    # RomM 5.4.1 serves the body `role` inline without an enum, while the
    # closed enum lives in components.schemas.Role.
    role_comp = schemas.get("Role")
    return (role.get("title") == "Role" and isinstance(role_comp, dict)
            and isinstance(role_comp.get("enum"), list)
            and "admin" in role_comp["enum"])

sys.exit(0 if any(role_has_admin(node) for node in candidates) else 1)
'

PY_TOKEN='
import json
import sys
try:
    data = json.loads(sys.stdin.read())
except Exception:
    sys.exit(1)
token = None
if isinstance(data, dict):
    token = data.get("access_token") or data.get("token")
sys.exit(0 if isinstance(token, str) and token else 1)
'

URL=""
USER_FILE=""
EMAIL=""
PASSWORD_FILE=""
TIMEOUT=30
DRY_RUN=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --url)
      [ "$#" -ge 2 ] || die_usage
      URL=$2
      shift 2
      ;;
    --url=*)
      URL=${1#*=}
      shift
      ;;
    --user-file)
      [ "$#" -ge 2 ] || die_usage
      USER_FILE=$2
      shift 2
      ;;
    --user-file=*)
      USER_FILE=${1#*=}
      shift
      ;;
    --email)
      [ "$#" -ge 2 ] || die_usage
      EMAIL=$2
      shift 2
      ;;
    --email=*)
      EMAIL=${1#*=}
      shift
      ;;
    --password-file)
      [ "$#" -ge 2 ] || die_usage
      PASSWORD_FILE=$2
      shift 2
      ;;
    --password-file=*)
      PASSWORD_FILE=${1#*=}
      shift
      ;;
    --timeout)
      [ "$#" -ge 2 ] || die_usage
      TIMEOUT=$2
      shift 2
      ;;
    --timeout=*)
      TIMEOUT=${1#*=}
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      die_usage
      ;;
  esac
done

[ -n "$URL" ] && [ -n "$USER_FILE" ] && [ -n "$EMAIL" ] && [ -n "$PASSWORD_FILE" ] || die_usage
[[ "$TIMEOUT" =~ ^[1-9][0-9]*$ ]] || die_usage
for tool in curl python3; do
  command -v "$tool" >/dev/null 2>&1 || die_usage
done
python3 -c "$PY_URL_CHECK" "$URL" >/dev/null 2>&1 || die_usage
[ -f "$USER_FILE" ] && [ -r "$USER_FILE" ] || die_usage
[ -f "$PASSWORD_FILE" ] && [ -r "$PASSWORD_FILE" ] || die_usage
python3 -c "$PY_NONEMPTY" "$USER_FILE" >/dev/null 2>&1 || die_usage
python3 -c "$PY_NONEMPTY" "$PASSWORD_FILE" >/dev/null 2>&1 || die_usage

HTTP_CODE="000"
HTTP_BODY=""
HB_CODE="000"
CSRF_TOKEN=""

make_payload() {
  case "$1" in
    user)
      python3 -c "$PY_PAYLOAD" user "$USER_FILE" "$EMAIL" "$PASSWORD_FILE" 2>/dev/null
      ;;
    login)
      python3 -c "$PY_PAYLOAD" login "$USER_FILE" "$PASSWORD_FILE" 2>/dev/null
      ;;
    *)
      return 1
      ;;
  esac
}

post_json() {
  local path=$1 kind=$2 payload response code body
  payload="$(make_payload "$kind")" || return 1
  [ -n "$payload" ] || return 1
  [ -n "$CSRF_TOKEN" ] || return 1
  response="$(printf '%s' "$payload" | curl --silent --show-error --max-time "$TIMEOUT" \
    -H 'Content-Type: application/json' -H "X-CSRFToken: ${CSRF_TOKEN}" \
    -X POST --data-binary @- -w $'\n%{http_code}' "${URL}${path}")" || response=""
  code="${response##*$'\n'}"
  body="${response%$'\n'*}"
  HTTP_BODY=""
  HTTP_CODE="000"
  if [[ "$code" =~ ^[0-9]{3}$ ]]; then
    HTTP_CODE=$code
    HTTP_BODY=$body
  fi
}

http_ok() {
  [ "$HTTP_CODE" -ge 200 ] && [ "$HTTP_CODE" -lt 300 ]
}

wait_for_heartbeat() {
  local start=$SECONDS response
  while [ "$((SECONDS - start))" -lt "$TIMEOUT" ]; do
    response="$(curl --silent --show-error --dump-header - --max-time "$TIMEOUT" \
      -w $'\n%{http_code}' "${URL}/api/heartbeat")" || response=""
    IFS=$'\t' read -r HB_CODE CSRF_TOKEN \
      <<< "$(printf '%s' "$response" | python3 -c "$PY_HEARTBEAT" 2>/dev/null)"
    if [[ "$HB_CODE" =~ ^[0-9]{3}$ ]] && [ "$HB_CODE" -ge 200 ] && \
       [ "$HB_CODE" -lt 300 ] && [ -n "$CSRF_TOKEN" ]; then
      return 0
    fi
    sleep 0.2
  done
  return 1
}

validate_openapi() {
  local response code body
  response="$(curl --silent --show-error --max-time "$TIMEOUT" \
    -w $'\n%{http_code}' "${URL}/openapi.json")" || response=""
  code="${response##*$'\n'}"
  [[ "$code" =~ ^[0-9]{3}$ ]] || return 1
  [ "$code" -ge 200 ] && [ "$code" -lt 300 ] || return 1
  body="${response%$'\n'*}"
  printf '%s' "$body" | python3 -c "$PY_OPENAPI" >/dev/null 2>&1
}

# RomM guards /api/setup/library with "no admin users": 2xx means an empty DB,
# 401/403 means an admin exists. SHOW_SETUP_WIZARD cannot answer this when
# DISABLE_SETUP_WIZARD=true because it is false in both states. Fail closed on
# anything else, including network errors.
setup_db_empty() {
  local code
  code="$(curl --silent --show-error --max-time "$TIMEOUT" \
    -o /dev/null -w '%{http_code}' "${URL}/api/setup/library")" || code="000"
  [[ "$code" =~ ^[0-9]{3}$ ]] || return 1
  [ "$code" -ge 200 ] && [ "$code" -lt 300 ]
}

login_succeeds() {
  # RomM 5.4.1 credential endpoint is POST /api/token (form urlencoded).
  # /api/login declares HTTPBasic and returns 401 for a JSON body.
  [ -n "$CSRF_TOKEN" ] || return 1
  local payload response code body
  payload="$(make_payload login)" || return 1
  [ -n "$payload" ] || return 1
  response="$(printf '%s' "$payload" | curl --silent --show-error --max-time "$TIMEOUT" \
    -H 'Content-Type: application/x-www-form-urlencoded' -H "X-CSRFToken: ${CSRF_TOKEN}" \
    -X POST --data-binary @- -w $'\n%{http_code}' "${URL}/api/token")" || response=""
  code="${response##*$'\n'}"
  body="${response%$'\n'*}"
  HTTP_CODE="000"
  HTTP_BODY=""
  if [[ "$code" =~ ^[0-9]{3}$ ]]; then HTTP_CODE=$code; HTTP_BODY=$body; fi
  http_ok || return 1
  printf '%s' "$HTTP_BODY" | python3 -c "$PY_TOKEN" >/dev/null 2>&1
}

wait_for_heartbeat || die "$EX_CONTRACT" "readiness timeout"
validate_openapi || die "$EX_CONTRACT" "openapi contract mismatch"

if [ "$DRY_RUN" -eq 1 ]; then
  printf 'romm-bootstrap: dry-run; contract valid, no changes made\n'
  exit "$EX_DRYRUN"
fi

if login_succeeds; then
  printf 'romm-bootstrap: admin already present; no changes made\n'
  exit 0
fi

# A failed login alone cannot distinguish "empty DB" from "wrong credentials".
# Only the setup-library probe is public on an empty DB; refuse to create a
# second admin when it is occupied or unreadable.
setup_db_empty || die "$EX_VERIFY" "verification failed"

post_json /api/users user || die "$EX_CREATE" "admin creation failed"
http_ok || die "$EX_CREATE" "admin creation failed"

login_succeeds || die "$EX_VERIFY" "verification failed"
printf 'romm-bootstrap: admin created and verified\n'
exit 0
