#!/usr/bin/env bash
# Test the komga-bootstrap public interface: API claim, libraries, idempotency,
# and no credential in argv or stdout. Uses a local fake API and real curl.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
cd "$repo_root"
script="$repo_root/scripts/komga-bootstrap.sh"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[ -f "$script" ] || fail "scripts/komga-bootstrap.sh is missing"
command -v jq >/dev/null 2>&1 || fail "jq is required"
command -v python3 >/dev/null 2>&1 || fail "python3 is required"

fixture="$(mktemp -d)"
server_pid=""
cleanup() {
  [ -z "$server_pid" ] || kill "$server_pid" 2>/dev/null || true
  rm -rf "$fixture"
}
trap cleanup EXIT

port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
state="$fixture/state.json"
printf '{"claimed":false,"libraries":[]}' >"$state"

cat >"$fixture/server.py" <<'PY'
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

state_path, port = sys.argv[1], int(sys.argv[2])

def load():
    with open(state_path) as f:
        return json.load(f)

def save(data):
    with open(state_path, 'w') as f:
        json.dump(data, f)

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def reply(self, obj, code=200):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == '/api/v1/claim':
            self.reply({'isClaimed': load()['claimed']})
        elif self.path == '/api/v1/libraries':
            self.reply(load()['libraries'])
        else:
            self.reply({'error': 'not found'}, 404)

    def do_POST(self):
        size = int(self.headers.get('Content-Length', '0'))
        body = json.loads(self.rfile.read(size) or b'{}')
        if self.path == '/api/v1/claim':
            if not self.headers.get('X-Komga-Email') or not self.headers.get('X-Komga-Password'):
                self.reply({'error': 'missing claim headers'}, 400)
                return
            data = load()
            data['claimed'] = True
            save(data)
            self.reply({'id': 'test', 'email': self.headers['X-Komga-Email']})
        elif self.path == '/api/v1/libraries':
            if not self.headers.get('Authorization', '').startswith('Basic '):
                self.reply({'error': 'missing auth'}, 401)
                return
            data = load()
            data['libraries'].append({'id': str(len(data['libraries']) + 1), **body})
            save(data)
            self.reply(data['libraries'][-1], 201)
        else:
            self.reply({'error': 'not found'}, 404)

HTTPServer(('127.0.0.1', port), Handler).serve_forever()
PY

cat >"$fixture/curl" <<'SH'
#!/usr/bin/env bash
# Record argv and the --config stdin separately, then run the real curl.
set -euo pipefail
printf '%s\n' "$*" >>"@FIXTURE@/argv.log"
args=()
skip=0
for arg in "$@"; do
  if [ "$skip" -eq 1 ]; then skip=0; continue; fi
  if [ "$arg" = "--config" ]; then skip=1; continue; fi
  [ "$arg" = "-" ] && continue
  args+=("$arg")
done
cfg="$(mktemp)"
cat >"$cfg"
# Config content is intentionally NOT logged: it carries the secret header.
# argv.log proves the secret never reached process arguments.
exec /usr/bin/curl "${args[@]}" --config "$cfg"
SH
sed -i "s|@FIXTURE@|$fixture|g" "$fixture/curl"
chmod +x "$fixture/curl"

python3 "$fixture/server.py" "$state" "$port" &
server_pid=$!
for _ in $(seq 1 50); do
  /usr/bin/curl -fsS "http://127.0.0.1:$port/api/v1/claim" >/dev/null 2>&1 && break
  sleep 0.1
done

out=""
run() {
  set +e
  out="$(env "$@" 2>&1)"
  rc=$?
  set -e
}
assert_exit() {
  [ "$rc" -eq "$1" ] || fail "$2: expected exit $1, got $rc; output: $out"
}

base_env=(
  "KOMGA_API_URL=http://127.0.0.1:$port"
  "KOMGA_CURL_BIN=$fixture/curl"
  "KOMGA_EMAIL=admin@example.invalid"
  "KOMGA_PASSWORD=DUMMY_NOT_SECRET"
)

run "${base_env[@]}" "$script" status
assert_exit 0 "status unclaimed"
grep -q 'unclaimed' <<<"$out" || fail "status did not report unclaimed: $out"

run "${base_env[@]}" "$script" all
assert_exit 0 "bootstrap all"
grep -q 'claimed' <<<"$out" || fail "bootstrap did not report claim: $out"

python3 - "$state" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data['claimed'] is True, 'server was not claimed'
names = sorted(x['name'] for x in data['libraries'])
roots = sorted(x['root'] for x in data['libraries'])
assert names == ['comics', 'manga'], names
assert roots == ['/data/media/comics', '/data/media/manga'], roots
print('fake API state OK')
PY

before="$(sha256sum "$state" | cut -d' ' -f1)"
run "${base_env[@]}" "$script" all
assert_exit 0 "bootstrap all twice"
after="$(sha256sum "$state" | cut -d' ' -f1)"
[ "$before" = "$after" ] || fail "second run duplicated state"

! grep -Fq 'DUMMY_NOT_SECRET' "$fixture/argv.log" || fail "credential leaked into curl argv/config log"
! grep -Fq 'DUMMY_NOT_SECRET' <<<"$out" || fail "credential leaked into output"

# Reset to unclaimed so claim must reach the credential read (an already
# claimed server legitimately exits 0 without credentials).
printf '{"claimed":false,"libraries":[]}' >"$state"
run -u BAO_TOKEN -u KOMGA_EMAIL -u KOMGA_PASSWORD \
  "KOMGA_API_URL=http://127.0.0.1:$port" "KOMGA_CURL_BIN=$fixture/curl" \
  "$script" claim
assert_exit 2 "claim without credential source"
grep -q 'BAO_TOKEN is unset' <<<"$out" || fail "missing-token refusal text: $out"

echo "komga-bootstrap interface tests PASS"
