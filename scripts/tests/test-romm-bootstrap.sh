#!/usr/bin/env bash
# test-romm-bootstrap.sh — synthetic RomM 5.4.1 HTTP stub and contract tests.
# The stub never logs request bodies or CSRF/cookie values; synthetic values are
# generated at runtime and asserted absent from every observed output and log.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BOOTSTRAP="$ROOT/scripts/romm-bootstrap-admin.sh"

TMP="$(mktemp -d)"
STUB_PID=""
STUB_URL=""
LAST_CODE=0
LAST_OUT=""
PASSES=0
FAILURES=0

MODE_FILE="$TMP/mode"
LOG_FILE="$TMP/requests.log"
PORT_FILE="$TMP/port"
USER_FILE="$TMP/user"
MAIL_FILE="$TMP/email"
PASS_FILE="$TMP/password"
CSRF_FILE="$TMP/csrf"

SYN_USER="synthetic-user-$$"
SYN_EMAIL="synthetic-$$@example.invalid"
SYN_PASS="synthetic-pass-$$"
SYN_CSRF="synthetic-csrf-$$"
printf '%s\n' "$SYN_USER" > "$USER_FILE"
printf '%s\n' "$SYN_EMAIL" > "$MAIL_FILE"
printf '%s\n' "$SYN_PASS" > "$PASS_FILE"
printf '%s\n' "$SYN_CSRF" > "$CSRF_FILE"

# The stub source is deliberately quoted verbatim.
# shellcheck disable=SC2016
STUB_PY='
import http.server
import json
import socketserver
import sys

port_file, mode_file, log_file, user_file, mail_file, pass_file, csrf_file = sys.argv[1:8]

expected = {}
for key, path in (("username", user_file), ("email", mail_file), ("password", pass_file)):
    with open(path, encoding="utf-8") as fh:
        expected[key] = fh.read().rstrip("\r\n")
with open(csrf_file, encoding="utf-8") as fh:
    csrf = fh.read().strip()

created = False
EMPTY_MODES = {"new", "wizard-false", "create-fail", "verify-fail", "version-540"}


def current_mode():
    with open(mode_file, encoding="utf-8") as fh:
        return fh.read().strip()


def note(line):
    with open(log_file, "a", encoding="utf-8") as fh:
        fh.write(line + "\n")


def openapi_doc(mode):
    if mode == "bad-version":
        version = "5.3.0"
    elif mode == "version-540":
        version = "5.4.0"
    else:
        version = "5.4.1"
    if mode == "bad-enum":
        role_enum = ["user"]
    elif mode == "role-uppercase":
        role_enum = ["user", "Admin"]
    else:
        role_enum = ["user", "admin"]
    required = ["username", "email", "password", "role"]
    if mode == "bad-schema":
        required = ["username", "email", "password"]
    return {
        "openapi": "3.1.0",
        "info": {"title": "RomM", "version": version},
        "paths": {
            "/api/setup/library": {
                "get": {"responses": {"200": {"description": "setup state"}}}
            },
            "/api/users": {
                "post": {
                    "requestBody": {
                        "required": True,
                        "content": {"application/json": {"schema": {"$ref": "#/components/schemas/UserCreate"}}},
                    },
                    "responses": {"201": {"description": "created"}},
                }
            }
        },
        "components": {"schemas": {
            "UserCreate": {
                "type": "object",
                "required": required,
                "properties": {
                    "username": {"type": "string"},
                    "email": {"type": "string", "format": "email"},
                    "password": {"type": "string"},
                    "role": ({"type": "string", "title": "Role"}
                             if mode == "live-shape" else {"$ref": "#/components/schemas/Role"}),
                },
            },
            "Role": {"type": "string", "enum": role_enum},
        }},
    }


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        return

    def reply(self, code, payload, cookie=False):
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        if cookie:
            self.send_header("Set-Cookie", "romm_csrftoken=" + csrf + "; Path=/; SameSite=Lax")
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def body(self):
        try:
            size = int(self.headers.get("Content-Length", "0"))
        except Exception:
            size = 0
        raw = self.rfile.read(size) if size > 0 else b""
        try:
            return json.loads(raw.decode("utf-8"))
        except Exception:
            return None

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        note("GET " + path)
        mode = current_mode()
        if path == "/api/heartbeat":
            if mode == "heartbeat-down":
                self.reply(503, {"detail": "starting"}, cookie=True)
            else:
                wizard = mode in EMPTY_MODES
                self.reply(200, {"SYSTEM": {"SHOW_SETUP_WIZARD": wizard, "VERSION": "5.4.1"}}, cookie=True)
            return
        if path == "/api/setup/library":
            if mode == "setup-probe-down":
                self.reply(503, {"detail": "starting"})
            elif mode in EMPTY_MODES:
                self.reply(200, {"library_ready": True, "library_structure": "{platform}/{rom_name}", "existing_platforms": [], "supported_platforms": []})
            else:
                self.reply(403, {"detail": "forbidden"})
            return
        if path == "/openapi.json":
            if mode == "openapi-down":
                self.reply(503, {"detail": "starting"})
            else:
                self.reply(200, openapi_doc(mode))
            return
        self.reply(404, {"detail": "not found"})

    def do_POST(self):
        global created
        path = self.path.split("?", 1)[0]
        note("POST " + path)
        mode = current_mode()
        if path == "/api/auth/login":
            self.reply(404, {"detail": "not found"})
            return
        csrf_ok = self.headers.get("X-CSRFToken") == csrf
        note("csrf_ok=" + ("yes" if csrf_ok else "no"))
        if not csrf_ok:
            self.reply(403, {"detail": "csrf verification failed"})
            return
        data = self.body()
        if path == "/api/users":
            ok = isinstance(data, dict) and data.get("username") == expected["username"] and data.get("email") == expected["email"] and data.get("password") == expected["password"] and data.get("role") == "admin"
            note("users_body_ok=" + ("yes" if ok else "no"))
            if mode == "create-fail":
                self.reply(400, {"detail": "refused password=" + expected["password"]})
                return
            if ok:
                created = True
                self.reply(201, {"id": 1, "username": expected["username"], "role": "admin"})
                return
            self.reply(400, {"detail": "invalid body"})
            return
        if path in ("/api/login", "/api/token"):
            is_token = path == "/api/token"
            ok = isinstance(data, dict) and data.get("username") == expected["username"] and data.get("password") == expected["password"]
            note("token_body_ok=" + ("yes" if ok else "no") if is_token else "login_body_ok=" + ("yes" if ok else "no"))
            if mode == "already":
                success = ok
            else:
                success = ok and created and mode != "verify-fail"
            if success:
                self.reply(200, {"access_token": "synthetic-token", "token_type": "bearer"})
            else:
                self.reply(401, {"detail": "invalid credentials"})
            return
        self.reply(404, {"detail": "not found"})


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


server = Server(("127.0.0.1", 0), Handler)
with open(port_file, "w", encoding="utf-8") as fh:
    fh.write(str(server.server_address[1]))
server.serve_forever()
'

MSG_CREATED='romm-bootstrap: admin created and verified'
MSG_ALREADY='romm-bootstrap: admin already present; no changes made'
MSG_DRY='romm-bootstrap: dry-run; contract valid, no changes made'
MSG_TIMEOUT='romm-bootstrap: readiness timeout'
MSG_OPENAPI='romm-bootstrap: openapi contract mismatch'
MSG_CREATE='romm-bootstrap: admin creation failed'
MSG_VERIFY='romm-bootstrap: verification failed'
MSG_USAGE=$'romm-bootstrap: usage error\nusage: romm-bootstrap-admin.sh --url URL --user-file FILE --email EMAIL --password-file FILE [--timeout N] [--dry-run]'

cleanup() {
  if [ -n "$STUB_PID" ]; then
    kill "$STUB_PID" 2>/dev/null || true
    wait "$STUB_PID" 2>/dev/null || true
  fi
  rm -rf "$TMP"
}
trap cleanup EXIT

fail_case() {
  local name=$1 reason=$2
  printf 'FAIL %s: %s\n' "$name" "$reason" >&2
  FAILURES=$((FAILURES + 1))
}

start_stub() {
  local mode=$1 i=0
  SYN_CSRF="synthetic-csrf-$$-start-$RANDOM$RANDOM"
  printf '%s\n' "$mode" > "$MODE_FILE"
  printf '%s\n' "$SYN_CSRF" > "$CSRF_FILE"
  : > "$LOG_FILE"
  : > "$PORT_FILE"
  python3 -c "$STUB_PY" "$PORT_FILE" "$MODE_FILE" "$LOG_FILE" \
    "$USER_FILE" "$MAIL_FILE" "$PASS_FILE" "$CSRF_FILE" >/dev/null 2>&1 &
  STUB_PID=$!
  while [ ! -s "$PORT_FILE" ] && [ "$i" -lt 100 ]; do
    sleep 0.05
    i=$((i + 1))
  done
  if [ ! -s "$PORT_FILE" ]; then
    printf 'FAIL: stub server did not start\n' >&2
    exit 1
  fi
  STUB_URL="http://127.0.0.1:$(cat "$PORT_FILE")"
}

stop_stub() {
  if [ -n "$STUB_PID" ]; then
    kill "$STUB_PID" 2>/dev/null || true
    wait "$STUB_PID" 2>/dev/null || true
    STUB_PID=""
  fi
}

run_and_capture() {
  LAST_CODE=0
  if LAST_OUT="$("$@" 2>&1)"; then
    LAST_CODE=0
  else
    LAST_CODE=$?
  fi
}

count_lines() {
  local needle=$1 file=$2 count
  count="$(grep -Fxc -- "$needle" "$file" || true)"
  printf '%s' "${count:-0}"
}

check_case() {
  local name=$1 expected_code=$2 expected_out=$3
  if [ "$LAST_CODE" -ne "$expected_code" ]; then
    fail_case "$name" "exit $LAST_CODE, expected $expected_code"
    return
  fi
  if [ "$LAST_OUT" != "$expected_out" ]; then
    fail_case "$name" "output mismatch (expected exact message; raw output withheld)"
    return
  fi
  if [[ "$LAST_OUT" == *"$SYN_USER"* || "$LAST_OUT" == *"$SYN_EMAIL"* ||
        "$LAST_OUT" == *"$SYN_PASS"* || "$LAST_OUT" == *"$SYN_CSRF"* ]]; then
    fail_case "$name" "credential or CSRF token value echoed"
    return
  fi
  if [ -f "$LOG_FILE" ] && grep -Fq -e "$SYN_USER" -e "$SYN_EMAIL" \
      -e "$SYN_PASS" -e "$SYN_CSRF" "$LOG_FILE"; then
    fail_case "$name" "secret value persisted in stub log"
    return
  fi
  PASSES=$((PASSES + 1))
  printf 'PASS %s\n' "$name"
}

check_requests() {
  local name=$1 expected_users=$2 expected_logins=$3 expected_setup=$4
  local users logins tokens auth_logins csrf_ok body_ok setup_probe
  users="$(count_lines 'POST /api/users' "$LOG_FILE")"
  logins="$(count_lines 'POST /api/login' "$LOG_FILE")"
  tokens="$(count_lines 'POST /api/token' "$LOG_FILE")"
  auth_logins="$(count_lines 'POST /api/auth/login' "$LOG_FILE")"
  csrf_ok="$(count_lines 'csrf_ok=yes' "$LOG_FILE")"
  setup_probe="$(count_lines 'GET /api/setup/library' "$LOG_FILE")"
  if [ "$setup_probe" -ne "$expected_setup" ]; then
    fail_case "$name" "GET /api/setup/library count $setup_probe, expected $expected_setup"
    return
  fi
  if [ "$users" -ne "$expected_users" ]; then
    fail_case "$name" "POST /api/users count $users, expected $expected_users"
    return
  fi
  if [ "$tokens" -ne "$expected_logins" ]; then
    fail_case "$name" "POST /api/token count $tokens, expected $expected_logins"
    return
  fi
  if [ "$logins" -ne 0 ]; then
    fail_case "$name" "obsolete /api/login probed $logins times"
    return
  fi
  if [ "$auth_logins" -ne 0 ]; then
    fail_case "$name" "nonexistent /api/auth/login probed $auth_logins times"
    return
  fi
  if [ "$csrf_ok" -ne "$((users + tokens))" ]; then
    fail_case "$name" "CSRF token replayed on $csrf_ok of $((users + tokens)) POSTs"
    return
  fi
  if [ "$expected_users" -gt 0 ]; then
    body_ok="$(count_lines 'users_body_ok=yes' "$LOG_FILE")"
    if [ "$body_ok" -lt 1 ]; then
      fail_case "$name" "POST /api/users did not carry the file-supplied credential shape"
    fi
  fi
}

run_case() {
  local name=$1 mode=$2 expected_code=$3 expected_out=$4 expected_users=$5 expected_logins=$6 expected_setup=$7
  shift 7
  start_stub "$mode"
  run_and_capture bash "$BOOTSTRAP" \
    --url "$STUB_URL" \
    --user-file "$USER_FILE" \
    --email "$SYN_EMAIL" \
    --password-file "$PASS_FILE" \
    --timeout 1 "$@"
  check_case "$name" "$expected_code" "$expected_out"
  check_requests "$name" "$expected_users" "$expected_logins" "$expected_setup"
  stop_stub
}

printf 'test-romm-bootstrap: RomM 5.4.1 stub on 127.0.0.1\n'

run_case create-first-admin new 0 "$MSG_CREATED" 1 2 1
run_case csrf-token-replayed-on-both-posts new 0 "$MSG_CREATED" 1 2 1
run_case no-csrf-token-in-output-or-log new 0 "$MSG_CREATED" 1 2 1
run_case already-admin-is-idempotent already 0 "$MSG_ALREADY" 0 1 0
run_case setup-wizard-false-with-valid-login already 0 "$MSG_ALREADY" 0 1 0
run_case setup-wizard-false-empty-db-creates wizard-false 0 "$MSG_CREATED" 1 2 1
run_case admin-exists-wrong-credentials-skips-creation occupied 5 "$MSG_VERIFY" 0 1 1
run_case setup-probe-unavailable-fails-closed setup-probe-down 5 "$MSG_VERIFY" 0 1 1
run_case dry-run-changes-nothing new 6 "$MSG_DRY" 0 0 0 --dry-run
run_case auth-login-not-probed new 0 "$MSG_CREATED" 1 2 1
run_case live-shape-inline-role new 0 "$MSG_CREATED" 1 2 1
run_case create-failure-redacts-body create-fail 4 "$MSG_CREATE" 1 1 1
run_case verification-failure verify-fail 5 "$MSG_VERIFY" 1 2 1
run_case heartbeat-timeout heartbeat-down 3 "$MSG_TIMEOUT" 0 0 0
run_case openapi-version-mismatch bad-version 3 "$MSG_OPENAPI" 0 0 0
run_case version-5.4.0-preserved version-540 0 "$MSG_CREATED" 1 2 1
run_case openapi-required-mismatch bad-schema 3 "$MSG_OPENAPI" 0 0 0
run_case openapi-role-enum-mismatch bad-enum 3 "$MSG_OPENAPI" 0 0 0
run_case role-uppercase-rejected role-uppercase 3 "$MSG_OPENAPI" 0 0 0

run_and_capture bash "$BOOTSTRAP" --url http://127.0.0.1:1 \
  --user-file "$USER_FILE" --password-file "$PASS_FILE"
check_case usage-missing-email 2 "$MSG_USAGE"

run_and_capture bash "$BOOTSTRAP" --url http://127.0.0.1:1 \
  --user-file "$TMP/absent" --email "$SYN_EMAIL" --password-file "$PASS_FILE"
check_case usage-unreadable-file 2 "$MSG_USAGE"

run_and_capture bash "$BOOTSTRAP" --url http://127.0.0.1:1 \
  --user-file "$USER_FILE" --email "$SYN_EMAIL" --password-file "$PASS_FILE" --timeout 0
check_case usage-invalid-timeout 2 "$MSG_USAGE"

mkdir -p "$TMP/empty-bin"
BASH_BIN="$(command -v bash)"
run_and_capture env PATH="$TMP/empty-bin" "$BASH_BIN" "$BOOTSTRAP" \
  --url http://127.0.0.1:1 --user-file "$USER_FILE" \
  --email "$SYN_EMAIL" --password-file "$PASS_FILE"
check_case usage-missing-tool 2 "$MSG_USAGE"

printf 'test-romm-bootstrap: %s passed, %s failed\n' "$PASSES" "$FAILURES"
[ "$FAILURES" -eq 0 ]
