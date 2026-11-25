#!/usr/bin/env bash
# Regression: komga-bootstrap uses only the fixed host-plane BAO record and
# rejects credential/path overrides before any BAO or API call. Dummy values only.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
cd "$repo_root"
script="$repo_root/scripts/komga-bootstrap.sh"
fixed_path='secret/data/host/agent/komga'
dummy_password='DUMMY_NOT_SECRET'
email='admin@example.invalid'

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[ -f "$script" ] || fail "scripts/komga-bootstrap.sh is missing"
for tool in jq python3 /usr/bin/curl; do
  command -v "$tool" >/dev/null 2>&1 || fail "$tool is required"
done

fixture="$(mktemp -d)"
server_pid=""
cleanup() {
  [ -z "$server_pid" ] || kill "$server_pid" 2>/dev/null || true
  rm -rf "$fixture"
}
trap cleanup EXIT
mkdir -p "$fixture/tmp"
: >"$fixture/requests.log"
: >"$fixture/bao-paths.log"
: >"$fixture/bao-argv.log"
: >"$fixture/curl-argv.log"
: >"$fixture/stderr.log"

port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
state="$fixture/state.json"
printf '{"claimed":false,"libraries":[]}' >"$state"

cat >"$fixture/server.py" <<'PY'
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

state_path, port, log_path, expected_email = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]

def load():
    with open(state_path) as f:
        return json.load(f)

def save(data):
    with open(state_path, 'w') as f:
        json.dump(data, f)

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def record(self, method):
        with open(log_path, 'a') as f:
            f.write(method + ' ' + self.path + '\n')

    def reply(self, obj, code=200):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        self.record('GET')
        if self.path == '/api/v1/claim':
            self.reply({'isClaimed': load()['claimed']})
        elif self.path == '/api/v1/libraries':
            self.reply(load()['libraries'])
        else:
            self.reply({'error': 'not found'}, 404)

    def do_POST(self):
        self.record('POST')
        size = int(self.headers.get('Content-Length', '0'))
        body = json.loads(self.rfile.read(size) or b'{}')
        if self.path == '/api/v1/claim':
            if self.headers.get('X-Komga-Email') != expected_email or not self.headers.get('X-Komga-Password'):
                self.reply({'error': 'bad claim headers'}, 400)
                return
            data = load()
            data['claimed'] = True
            save(data)
            self.reply({'id': 'test', 'email': expected_email})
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

# Stub BAO: records each read path, requires BAO_TOKEN, returns dummy values.
# The password is assembled at runtime so it never sits in a fixture file.
cat >"$fixture/bao" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"@FIXTURE@/bao-argv.log"
[ -n "${BAO_TOKEN:-}" ] || { printf 'stub bao: BAO_TOKEN unset\n' >&2; exit 1; }
path="${@: -1}"
printf '%s\n' "$path" >>"@FIXTURE@/bao-paths.log"
printf '{"data":{"data":{"email":"admin@example.invalid","password":"DUMMY_%s"}}}\n' 'NOT_SECRET'
SH

# Stub curl: log argv only, hand stdin (--config -) straight to the real curl.
cat >"$fixture/curl" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"@FIXTURE@/curl-argv.log"
exec /usr/bin/curl "$@"
SH

sed -i "s|@FIXTURE@|$fixture|g" "$fixture/bao" "$fixture/curl"
chmod +x "$fixture/bao" "$fixture/curl"

python3 "$fixture/server.py" "$state" "$port" "$fixture/requests.log" "$email" &
server_pid=$!
for _ in $(seq 1 50); do
  /usr/bin/curl -fsS "http://127.0.0.1:$port/api/v1/claim" >/dev/null 2>&1 && break
  sleep 0.1
done

shared_env=(
  "KOMGA_API_URL=http://127.0.0.1:$port"
  "KOMGA_CURL_BIN=$fixture/curl"
  "KOMGA_BAO_BIN=$fixture/bao"
  "BAO_ADDR=http://bao.invalid"
  "TMPDIR=$fixture/tmp"
)
base_env=(-u KOMGA_EMAIL -u KOMGA_PASSWORD -u KOMGA_BAO_PATH "BAO_TOKEN=DUMMY_BAO_TOKEN" "${shared_env[@]}")
password_env=(-u KOMGA_EMAIL -u KOMGA_BAO_PATH "${shared_env[@]}")
out=""
rc=0

run() {
  set +e
  out="$(env "$@" 2>"$fixture/stderr.log")"
  rc=$?
  set -e
}

assert_exit() {
  [ "$rc" -eq "$1" ] || fail "$2: expected exit $1, got $rc; output: $out"
}

has_text() {
  grep -Fq -- "$1" <<<"$out" || grep -Fq -- "$1" "$fixture/stderr.log"
}

assert_exact_refusal() {
  local expected_line="$1" actual
  actual="$(<"$fixture/stderr.log")"
  grep -Fxq -- "$expected_line" "$fixture/stderr.log" \
    || fail "exact refusal line missing; expected [$expected_line]; stderr: $actual"
  if grep -Fq -- 'numeric argument required' "$fixture/stderr.log"; then
    fail "'numeric argument required' in stderr: $actual"
  fi
}

assert_fixed_bao_reads() {
  [ -s "$fixture/bao-paths.log" ] || fail "no BAO read was recorded"
  if grep -vFxq "$fixed_path" "$fixture/bao-paths.log"; then fail "BAO read a path other than $fixed_path"; fi
  if grep -vFxq "read -format=json $fixed_path" "$fixture/bao-argv.log"; then fail "BAO argv differs from the fixed record read"; fi
}

assert_no_password() {
  if grep -Fq -- "$dummy_password" <<<"$out"; then fail "password in stdout/stderr"; fi
  if grep -Fq -- "$dummy_password" "$fixture/stderr.log"; then fail "password in stderr file"; fi
  if grep -Fq -- "$dummy_password" "$fixture/curl-argv.log"; then fail "password in curl argv"; fi
  if grep -rFq -- "$dummy_password" "$fixture"; then fail "password in temp files"; fi
}

assert_refusal() {
  local label="$1" assignment="$2" expected="$3" bao_before curl_before
  bao_before="$(wc -l <"$fixture/bao-paths.log")"
  curl_before="$(wc -l <"$fixture/curl-argv.log")"
  run "${base_env[@]}" "$assignment" "$script" all
  assert_exit 2 "$label"
  assert_exact_refusal "komga-bootstrap: ${expected}; source is fixed to ${fixed_path}"
  [ "$(wc -l <"$fixture/bao-paths.log")" -eq "$bao_before" ] || fail "$label: BAO was read"
  [ "$(wc -l <"$fixture/curl-argv.log")" -eq "$curl_before" ] || fail "$label: API was called"
  assert_no_password
}

# First run: fixed BAO record is the only credential source.
run "${base_env[@]}" "$script" all
assert_exit 0 "bootstrap all via BAO"
grep -q 'admin claimed' <<<"$out" || fail "claim did not happen: $out"
grep -q 'library created: comics' <<<"$out" || fail "comics library missing: $out"
grep -q 'library created: manga' <<<"$out" || fail "manga library missing: $out"
grep -q 'library created: ebooks' <<<"$out" || fail "ebooks library missing: $out"
assert_fixed_bao_reads
assert_no_password

python3 - "$state" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data['claimed'] is True, 'server was not claimed'
assert sorted(x['name'] for x in data['libraries']) == ['comics', 'ebooks', 'manga']
assert sorted(x['root'] for x in data['libraries']) == [
    '/data/media/books/ebooks',
    '/data/media/comics',
    '/data/media/manga',
]
print('fake API state OK')
PY

# Second run: no POST at all, state unchanged.
posts_before="$(grep -c '^POST ' "$fixture/requests.log" || true)"
state_before="$(sha256sum "$state" | cut -d' ' -f1)"
run "${base_env[@]}" "$script" all
assert_exit 0 "bootstrap all twice"
posts_after="$(grep -c '^POST ' "$fixture/requests.log" || true)"
[ "$posts_after" -eq "$posts_before" ] || fail "second run issued POSTs ($posts_before -> $posts_after)"
[ "$(sha256sum "$state" | cut -d' ' -f1)" = "$state_before" ] || fail "second run changed fake API state"
assert_fixed_bao_reads
assert_no_password

# Overrides are refused before any BAO or API call.
assert_refusal 'KOMGA_BAO_PATH override' 'KOMGA_BAO_PATH=secret/data/other' 'KOMGA_BAO_PATH override is not allowed'
assert_refusal 'KOMGA_EMAIL override' "KOMGA_EMAIL=$email" 'KOMGA_EMAIL override is not allowed'

bao_before="$(wc -l <"$fixture/bao-paths.log")"
curl_before="$(wc -l <"$fixture/curl-argv.log")"
set +e
export KOMGA_PASSWORD="$dummy_password"
out="$(env "${password_env[@]}" "$script" all 2>"$fixture/stderr.log")"
rc=$?
unset KOMGA_PASSWORD
set -e
assert_exit 2 'KOMGA_PASSWORD override'
assert_exact_refusal "komga-bootstrap: KOMGA_PASSWORD override is not allowed; source is fixed to ${fixed_path}"
[ "$(wc -l <"$fixture/bao-paths.log")" -eq "$bao_before" ] || fail "password override: BAO was read"
[ "$(wc -l <"$fixture/curl-argv.log")" -eq "$curl_before" ] || fail "password override: API was called"
assert_no_password

echo "komga-bootstrap credential-source tests PASS"
