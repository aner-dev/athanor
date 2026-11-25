#!/usr/bin/env bash
# Test the komga-bootstrap public interface: API claim, libraries, idempotency,
# and no credential in argv, output or temp files. Local fake API, stub BAO,
# real curl. Dummy values only.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
cd "$repo_root"
script="$repo_root/scripts/komga-bootstrap.sh"
fixed_path='secret/data/host/agent/komga'
dummy_password='DUMMY_NOT_SECRET'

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
mkdir -p "$fixture/tmp"
: >"$fixture/argv.log"
: >"$fixture/bao-paths.log"
: >"$fixture/stderr.log"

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

# Stub BAO: the only accepted credential source. Password is assembled at
# runtime so the full dummy value is absent from every fixture file.
cat >"$fixture/bao" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
[ -n "${BAO_TOKEN:-}" ] || { printf 'stub bao: BAO_TOKEN unset\n' >&2; exit 1; }
path="${@: -1}"
printf '%s\n' "$path" >>"@FIXTURE@/bao-paths.log"
printf '{"data":{"data":{"email":"admin@example.invalid","password":"DUMMY_%s"}}}\n' 'NOT_SECRET'
SH

# Record argv only; stdin (curl --config -) goes straight to the real curl.
cat >"$fixture/curl" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"@FIXTURE@/argv.log"
exec /usr/bin/curl "$@"
SH

sed -i "s|@FIXTURE@|$fixture|g" "$fixture/bao" "$fixture/curl"
chmod +x "$fixture/bao" "$fixture/curl"

python3 "$fixture/server.py" "$state" "$port" &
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
tokenless_env=(-u KOMGA_EMAIL -u KOMGA_PASSWORD -u KOMGA_BAO_PATH -u BAO_TOKEN "${shared_env[@]}")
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
assert_no_password() {
  if grep -Fq -- "$dummy_password" <<<"$out"; then fail "credential leaked into output"; fi
  if grep -rFq -- "$dummy_password" "$fixture"; then fail "credential leaked into temp files"; fi
}

run "${base_env[@]}" "$script" status
assert_exit 0 "status unclaimed"
grep -q 'unclaimed' <<<"$out" || fail "status did not report unclaimed: $out"

run "${base_env[@]}" "$script" all
assert_exit 0 "bootstrap all"
grep -q 'claimed' <<<"$out" || fail "bootstrap did not report claim: $out"
assert_no_password
[ -s "$fixture/bao-paths.log" ] || fail "BAO was not read"
if grep -vFxq "$fixed_path" "$fixture/bao-paths.log"; then fail "BAO read another path"; fi

python3 - "$state" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data['claimed'] is True, 'server was not claimed'
by_name = {x['name']: x for x in data['libraries']}
names = sorted(by_name)
roots = sorted(x['root'] for x in data['libraries'])
assert len(data['libraries']) == 3, data['libraries']
assert names == ['comics', 'ebooks', 'manga'], names
assert roots == [
    '/data/media/books/ebooks',
    '/data/media/comics',
    '/data/media/manga',
], roots
assert by_name['ebooks']['root'] == '/data/media/books/ebooks'
assert by_name['ebooks']['scanCbx'] is False
assert by_name['ebooks']['scanEpub'] is True, 'ADR-130: EPUB is the working representation'
assert by_name['ebooks']['scanPdf'] is True, 'ADR-130: PDF stays archival but readable'
assert by_name['ebooks']['convertToCbz'] is False, 'ADR-130: no conversion'
for name in ('comics', 'manga'):
    assert by_name[name]['scanCbx'] is True, name
    assert by_name[name]['scanEpub'] is False, name
    assert by_name[name]['scanPdf'] is False, name
print('fake API state OK')
PY

before="$(sha256sum "$state" | cut -d' ' -f1)"
run "${base_env[@]}" "$script" all
assert_exit 0 "bootstrap all twice"
after="$(sha256sum "$state" | cut -d' ' -f1)"
[ "$before" = "$after" ] || fail "second run duplicated state"
assert_no_password

! grep -Fq 'DUMMY_NOT_SECRET' "$fixture/argv.log" || fail "credential leaked into curl argv"

# Reset to unclaimed so claim must reach the credential read (an already
# claimed server legitimately exits 0 without credentials).
printf '{"claimed":false,"libraries":[]}' >"$state"
run "${tokenless_env[@]}" "$script" claim
assert_exit 2 "claim without credential source"
has_text 'BAO_TOKEN is unset' || fail "missing-token refusal text: $out"
assert_no_password

echo "komga-bootstrap interface tests PASS"
