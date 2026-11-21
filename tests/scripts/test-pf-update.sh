#!/bin/bash
# Behaviour tests for apps/media/qbittorrent/base/pf-update.py (airvpn-prep T2).
#
# The sidecar's only observable effect is a qBittorrent `setPreferences` POST,
# so every case runs the REAL script against a mocked qBittorrent API on
# 127.0.0.1 and asserts on the requests the mock received -- never on the
# script's internals. Mock state lives in a fresh mktemp directory outside the
# repo (removed on exit).
#
# Why the rewrite: AirVPN has no port-forwarding API. The operator reserves
# static ports in the Client Area and one of them is the listen port for the
# plan's life, so the port is a VALUE passed in through VPN_PORT, not a handoff
# file. gluetun implements native PF only for PIA / Perfect Privacy /
# PrivateVPN / ProtonVPN -- those providers write /tmp/gluetun/forwarded_port
# and honour VPN_PORT_FORWARDING_UP_COMMAND. Neither exists for AirVPN, which
# is why the previous stub (cat a file that AirVPN never writes) posted
# nothing, ever.
#
# Usage: bash tests/scripts/test-pf-update.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/apps/media/qbittorrent/base/pf-update.py"
TMP_ROOT="$(mktemp -d)"

TOTAL_FAILURES=0
CASE_NAME=""
CASE_OK=1
OUT=""
RC=0
MOCK_PID=""
MOCK_LOG=""
QBIT_BASE_URL=""
PASSWORD_SENTINEL="pw-sentinel-7f3a"
SID_VALUE="mock-sid-2c9f"

# --- mocked qBittorrent API (stdlib only, ephemeral port) ------------------
cat >"$TMP_ROOT/mock_qbit.py" <<'PY'
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs

LOG_PATH = os.environ["MOCK_LOG"]
PORT_PATH = os.environ["MOCK_PORT_FILE"]
REQUIRE_AUTH = os.environ.get("MOCK_REQUIRE_AUTH") == "1"
SID = os.environ["MOCK_SID"]


def record(entry):
    with open(LOG_PATH, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(entry) + "\n")
        fh.flush()
        os.fsync(fh.fileno())


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):  # keep the test output readable
        pass

    def _send(self, status, body="", cookie=None):
        payload = body.encode()
        self.send_response(status)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(payload)))
        if cookie:
            self.send_header("Set-Cookie", cookie)
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        if self.path == "/api/v2/app/version":
            record({"kind": "version", "status": 200})
            self._send(200, "v5.3.0")
        else:
            record({"kind": "other", "status": 404, "path": self.path})
            self._send(404)

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length).decode() if length else ""
        form = {key: values[0] for key, values in parse_qs(raw).items()}
        entry = {"path": self.path, "form": form}

        if self.path == "/api/v2/auth/login":
            entry["kind"] = "login"
            entry["status"] = 200
            record(entry)
            self._send(200, "Ok.", cookie="SID=%s; path=/" % SID)
            return

        if self.path == "/api/v2/app/setPreferences":
            entry["kind"] = "setPreferences"
            payload = form.get("json")
            try:
                entry["json"] = json.loads(payload) if payload else None
            except ValueError:
                entry["json"] = None
            cookie = self.headers.get("Cookie") or ""
            if REQUIRE_AUTH and ("SID=%s" % SID) not in cookie:
                entry["status"] = 403
                record(entry)
                self._send(403, "Forbidden")
                return
            entry["status"] = 200
            record(entry)
            self._send(200)
            return

        entry["kind"] = "other"
        entry["status"] = 404
        record(entry)
        self._send(404)


def main():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    with open(PORT_PATH, "w", encoding="utf-8") as fh:
        fh.write(str(server.server_address[1]))
    server.serve_forever()


if __name__ == "__main__":
    main()
PY

# --- harness --------------------------------------------------------------
case_start() {
  CASE_NAME="$1"
  CASE_OK=1
}

case_end() {
  if [ "$CASE_OK" -eq 1 ]; then
    echo "ok - $CASE_NAME"
  else
    echo "not ok - $CASE_NAME"
    TOTAL_FAILURES=$((TOTAL_FAILURES + 1))
  fi
}

assert_eq() { # label expected actual
  if [ "$2" = "$3" ]; then
    return 0
  fi
  echo "  expected [$2]"
  echo "  actual   [$3]"
  CASE_OK=0
}

assert_contains() { # label needle haystack
  if printf '%s\n' "$3" | grep -Fq -- "$2"; then
    return 0
  fi
  echo "  expected to contain [$2]"
  CASE_OK=0
}

assert_not_contains() { # label needle haystack
  if printf '%s\n' "$3" | grep -Fq -- "$2"; then
    echo "  expected NOT to contain [$2]"
    CASE_OK=0
  fi
}

start_mock() { # require_auth(0|1) scratch_dir
  local dir="$2"
  MOCK_LOG="$dir/requests.jsonl"
  local port_file="$dir/qbit.port"
  : >"$MOCK_LOG"
  MOCK_LOG="$MOCK_LOG" MOCK_PORT_FILE="$port_file" \
    MOCK_REQUIRE_AUTH="$1" MOCK_SID="$SID_VALUE" \
    python3 "$TMP_ROOT/mock_qbit.py" >"$dir/mock.out" 2>&1 &
  MOCK_PID=$!
  local i
  for i in $(seq 1 100); do
    if [ -s "$port_file" ]; then
      QBIT_BASE_URL="http://127.0.0.1:$(cat "$port_file")"
      return 0
    fi
    sleep 0.1
  done
  echo "  mock qBittorrent API did not start: $(cat "$dir/mock.out" 2>/dev/null)"
  CASE_OK=0
  return 1
}

stop_mock() {
  if [ -n "${MOCK_PID:-}" ]; then
    kill "$MOCK_PID" 2>/dev/null
    wait "$MOCK_PID" 2>/dev/null
    MOCK_PID=""
  fi
}

run_sidecar() { # VAR=VALUE ... (the script runs bounded by MAX_ITERATIONS)
  OUT="$(env "$@" timeout 60 python3 -u "$SCRIPT" 2>&1)"
  RC=$?
}

mock_query() { # python expression over `reqs` (list of recorded requests)
  python3 - "$MOCK_LOG" "$1" <<'PY'
import json
import sys

reqs = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
print(eval(sys.argv[2], {"reqs": reqs, "json": json}))
PY
}

cleanup() {
  stop_mock
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

SETPREFS='[r for r in reqs if r["kind"] == "setPreferences"]'

# --- (a) static port set: exactly one agreement POST ----------------------
case_start "a) VPN_PORT=51413 posts listen_port + interface + random/upnp=false"
dir="$TMP_ROOT/a"; mkdir -p "$dir"
if start_mock 0 "$dir"; then
  run_sidecar VPN_PORT=51413 QBIT_BASE_URL="$QBIT_BASE_URL" \
    QBIT_LISTEN_INTERFACE=wg0 POLL_INTERVAL_SECONDS=0.05 \
    REASSERT_INTERVAL_SECONDS=300 MAX_ITERATIONS=1
  assert_eq "exit code" 0 "$RC"
  assert_eq "setPreferences count" 1 "$(mock_query "len($SETPREFS)")"
  assert_eq "status" 200 "$(mock_query "$SETPREFS[0][\"status\"]")"
  assert_eq "listen_port" 51413 "$(mock_query "$SETPREFS[0][\"json\"][\"listen_port\"]")"
  assert_eq "current_network_interface" wg0 \
    "$(mock_query "$SETPREFS[0][\"json\"][\"current_network_interface\"]")"
  assert_eq "random_port" False "$(mock_query "$SETPREFS[0][\"json\"][\"random_port\"]")"
  assert_eq "upnp" False "$(mock_query "$SETPREFS[0][\"json\"][\"upnp\"]")"
fi
stop_mock
case_end

# --- (b) no static port yet: idle, never POST, exit 0 ---------------------
case_start "b) VPN_PORT unset posts nothing and exits 0"
dir="$TMP_ROOT/b"; mkdir -p "$dir"
if start_mock 0 "$dir"; then
  run_sidecar QBIT_BASE_URL="$QBIT_BASE_URL" POLL_INTERVAL_SECONDS=0.05 \
    MAX_ITERATIONS=2
  assert_eq "exit code" 0 "$RC"
  assert_eq "setPreferences count" 0 "$(mock_query "len($SETPREFS)")"
  assert_contains "log explains the idle state" VPN_PORT "$OUT"
fi
stop_mock
case_end

# --- (c) 403 -> login -> retry lands the POST, secrets stay out of logs ---
case_start "c) MOCK_REQUIRE_AUTH=1 + credentials logs in and lands the POST"
dir="$TMP_ROOT/c"; mkdir -p "$dir"
if start_mock 1 "$dir"; then
  run_sidecar VPN_PORT=51413 QBIT_BASE_URL="$QBIT_BASE_URL" \
    QBIT_USERNAME=admin QBIT_PASSWORD="$PASSWORD_SENTINEL" \
    POLL_INTERVAL_SECONDS=0.05 REASSERT_INTERVAL_SECONDS=300 MAX_ITERATIONS=2
  assert_eq "exit code" 0 "$RC"
  assert_eq "login attempted" True \
    "$(mock_query "any(r['kind'] == 'login' and r['status'] == 200 for r in reqs)")"
  assert_eq "first attempt refused" 403 "$(mock_query "$SETPREFS[0][\"status\"]")"
  assert_eq "retry after login landed" True \
    "$(mock_query "any(r['kind'] == 'setPreferences' and r['status'] == 200 for r in reqs)")"
  assert_eq "port on the authenticated POST" 51413 \
    "$(mock_query "[r for r in $SETPREFS if r['status'] == 200][0]['json']['listen_port']")"
  assert_not_contains "log never echoes the password" "$PASSWORD_SENTINEL" "$OUT"
  assert_not_contains "log never echoes the SID cookie" "$SID_VALUE" "$OUT"
fi
stop_mock
case_end

# --- (d) 403 without credentials: logged refusal, loop survives ----------
case_start "d) MOCK_REQUIRE_AUTH=1 without credentials refuses without crashing"
dir="$TMP_ROOT/d"; mkdir -p "$dir"
if start_mock 1 "$dir"; then
  run_sidecar VPN_PORT=51413 QBIT_BASE_URL="$QBIT_BASE_URL" \
    POLL_INTERVAL_SECONDS=0.05 REASSERT_INTERVAL_SECONDS=300 MAX_ITERATIONS=1
  assert_eq "exit code" 0 "$RC"
  assert_contains "refusal is logged" 403 "$OUT"
  assert_eq "no authenticated POST" False \
    "$(mock_query "any(r['kind'] == 'setPreferences' and r['status'] == 200 for r in reqs)")"
fi
stop_mock
case_end

# --- (e) non-numeric VPN_PORT: refuse instead of posting garbage ---------
case_start "e) non-numeric VPN_PORT refuses without posting"
dir="$TMP_ROOT/e"; mkdir -p "$dir"
if start_mock 0 "$dir"; then
  run_sidecar VPN_PORT=5141x QBIT_BASE_URL="$QBIT_BASE_URL" \
    POLL_INTERVAL_SECONDS=0.05 MAX_ITERATIONS=1
  assert_eq "exit code" 2 "$RC"
  assert_eq "setPreferences count" 0 "$(mock_query "len($SETPREFS)")"
  assert_contains "refusal names the bad variable" VPN_PORT "$OUT"
fi
stop_mock
case_end

echo "---"
if [ "$TOTAL_FAILURES" -gt 0 ]; then
  echo "FAILED CASES: $TOTAL_FAILURES"
  exit 1
fi
echo "ALL CASES PASSED"
