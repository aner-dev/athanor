#!/usr/bin/env bash
# Offline harness for src/pansofia_state_pipeline. No external network, no secrets.
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export PYTHONPATH="$REPO/src${PYTHONPATH:+:$PYTHONPATH}"
CLI=(python3 -m pansofia_state_pipeline.cli)

TMP="$(mktemp -d)"
SERVER_PID=""
SERVER2_PID=""
trap 'for pid in ${SERVER_PID:-} ${SERVER2_PID:-}; do kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; done; rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
ok()   { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad()  { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }
check() { if [ "$1" = "$2" ]; then ok "$3"; else bad "$3 (want [$1], got [$2])"; fi; }
has()  { if grep -Fq -- "$2" "$1"; then ok "$3"; else bad "$3 (missing: $2)"; fi; }
lacks() { if grep -Fq -- "$2" "$1"; then bad "$3 (unexpected: $2)"; else ok "$3"; fi; }

SECRET="jellyfin-fake-token-DO-NOT-PRINT"
USER_ID="fake-user-42"
STAMP="2026-11-20T12:00:00Z"

redact_file() {
  python3 - "$1" "$SECRET" "$USER_ID" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(errors="replace")
for value in sys.argv[2:]:
    text = text.replace(value, "<redacted>")
print(text)
PY
}

cat >"$TMP/fixture.json" <<'JSON'
{"Items":[
 {"Id":"m-001","Name":"Fixture Film","Type":"Movie","RunTimeTicks":100,
  "UserData":{"PlaybackPositionTicks":50,"Played":false}},
 {"Id":"s-002","Name":"Fixture Series","Type":"Series","RunTimeTicks":200,
  "UserData":{"PlaybackPositionTicks":0,"Played":false}}
]}
JSON

cat >"$TMP/changed.json" <<'JSON'
{"Items":[
 {"Id":"m-001","Name":"Fixture Film","Type":"Movie","RunTimeTicks":100,
  "UserData":{"PlaybackPositionTicks":100,"Played":true}},
 {"Id":"m-003","Name":"New Film","Type":"Movie","RunTimeTicks":50,
  "UserData":{"PlaybackPositionTicks":0,"Played":false}}
]}
JSON

echo "== T1/T2: source registry, schema, deterministic snapshot =="
if "${CLI[@]}" snapshot --fixture "$TMP/fixture.json" --out "$TMP/snap-a" \
    --source jellyfin --retrieved-at "$STAMP" >"$TMP/a.out" 2>"$TMP/a.err"; then
  ok "fixture snapshot succeeds"
else
  bad "fixture snapshot fails"; redact_file "$TMP/a.err"
fi

if "${CLI[@]}" snapshot --fixture "$TMP/fixture.json" --out "$TMP/snap-b" \
    --source jellyfin --retrieved-at "$STAMP" >"$TMP/b.out" 2>"$TMP/b.err"; then
  ok "repeated snapshot succeeds"
else
  bad "repeated snapshot fails"; redact_file "$TMP/b.err"
fi

if cmp -s "$TMP/snap-a/state.jsonl" "$TMP/snap-b/state.jsonl"; then
  ok "state.jsonl byte-identical on re-snapshot"
else
  bad "state.jsonl changed on re-snapshot"
fi
if cmp -s "$TMP/snap-a/manifest.jsonl" "$TMP/snap-b/manifest.jsonl"; then
  ok "manifest.jsonl byte-identical on re-snapshot"
else
  bad "manifest.jsonl changed on re-snapshot"
fi

if python3 - "$TMP/fixture.json" "$TMP/snap-a/state.jsonl" "$TMP/snap-a/manifest.jsonl" "$STAMP" <<'PY'
import hashlib, json, pathlib, sys
fixture, state_path, manifest_path, stamp = sys.argv[1:]
raw = pathlib.Path(fixture).read_bytes()
expected_sha = hashlib.sha256(raw).hexdigest()
lines = [json.loads(x) for x in pathlib.Path(state_path).read_text().splitlines()]
assert len(lines) == 2, lines
assert [r["identity"]["id"] for r in lines] == ["m-001", "s-002"]
for rec in lines:
    assert set(rec) == {"identity", "state", "derived", "provenance"}, rec
assert lines[0]["identity"]["source"] == "jellyfin"
first = lines[0]
assert "watched_ratio" not in first["state"], first
wr = first["derived"]["watched_ratio"]
assert wr["value"] == 0.5, wr
assert wr["class"] == "derived", wr
assert wr["formula"] == "playback_position_ticks/runtime_ticks", wr
assert wr["inputs"] == ["state.playback_position_ticks", "state.runtime_ticks"], wr
assert lines[1]["derived"]["watched_ratio"]["value"] == 0.0
man = json.loads(pathlib.Path(manifest_path).read_text().splitlines()[0])
assert set(man) == {"url", "retrieved_at", "sha256", "source", "transform_version"}, man
assert man["sha256"] == expected_sha, (man["sha256"], expected_sha)
assert man["retrieved_at"] == stamp
assert man["source"] == "jellyfin"
assert man["transform_version"] == lines[0]["provenance"]["transform_version"]
print("SCHEMA_OK")
PY
then ok "schema, sha256 and derived ratio labels"; else bad "schema/sha/ratio probe"; fi

echo "== T1: allow/deny enforcement =="
if python3 - <<'PY'
from pansofia_state_pipeline.registry import (
    SOURCES, SourcePolicyError, assert_allowed, get_source,
)
by_name = {s.name: s for s in SOURCES}
assert by_name["jellyfin"].decision == "allow"
assert set(by_name["jellyfin"].planes) == {"P0", "P1"}
assert by_name["imdb_datasets"].decision == "allow" and "P2" in by_name["imdb_datasets"].planes
assert by_name["tmdb_exports"].decision == "allow" and "P2" in by_name["tmdb_exports"].planes
assert by_name["open_library"].decision == "conditional"
for denied in ("letterboxd_full_db", "google_books", "goodreads_amazon",
               "denied_acquisition_sources_v1"):
    assert by_name[denied].decision == "deny", denied
    try:
        assert_allowed(denied)
    except SourcePolicyError:
        pass
    else:
        raise AssertionError("denied source was allowed: " + denied)
try:
    assert_allowed("open_library")
except SourcePolicyError:
    pass
else:
    raise AssertionError("conditional source allowed without conditions")
assert_allowed("open_library", conditions=("vendored_snapshot", "identity_resolution_only"))
assert get_source("jellyfin").role == "state_producer"
print("REGISTRY_OK")
PY
then ok "registry allow/conditional/deny metadata"; else bad "registry probe"; fi

for denied in letterboxd_full_db google_books goodreads_amazon denied_acquisition_sources_v1; do
  if "${CLI[@]}" snapshot --source "$denied" --fixture "$TMP/fixture.json" \
      --out "$TMP/denied" --retrieved-at "$STAMP" >"$TMP/denied.out" 2>"$TMP/denied.err"; then
    bad "CLI admits denied source $denied"
  else
    has "$TMP/denied.err" "denied" "CLI denies $denied"
  fi
done

echo "== T2: read-only HTTP connector, auth shape, secret hygiene =="
cat >"$TMP/fake_server.py" <<'PY'
import http.server, pathlib, sys
port_file, marker, expected, fixture = sys.argv[1:5]
body = pathlib.Path(fixture).read_bytes()
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        got = self.headers.get("Authorization", "")
        pathlib.Path(marker).write_text("AUTH_OK" if got == expected else "AUTH_BAD", encoding="utf-8")
        status = 200 if got == expected else 403
        payload = body if status == 200 else b"{}"
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)
    def log_message(self, *_args):
        pass
server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
pathlib.Path(port_file).write_text(str(server.server_port), encoding="utf-8")
server.serve_forever()
PY

python3 "$TMP/fake_server.py" "$TMP/port" "$TMP/auth_marker" \
  "MediaBrowser Token=$SECRET" "$TMP/fixture.json" >"$TMP/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 100); do [ -s "$TMP/port" ] && break; sleep 0.05; done
if [ -s "$TMP/port" ]; then
  ok "loopback fake server started"
else
  bad "loopback fake server did not start"; exit 1
fi
PORT="$(cat "$TMP/port")"

if JELLYFIN_URL="http://127.0.0.1:$PORT" JELLYFIN_USER_ID="$USER_ID" \
    JELLYFIN_API_KEY="$SECRET" "${CLI[@]}" snapshot --http --out "$TMP/http" \
    --retrieved-at "$STAMP" >"$TMP/http.out" 2>"$TMP/http.err"; then
  ok "HTTP snapshot succeeds against fake server"
else
  bad "HTTP snapshot failed"; redact_file "$TMP/http.err"
fi
has "$TMP/auth_marker" "AUTH_OK" "Authorization header is MediaBrowser Token=<key>"

if python3 - "$TMP/http" "$TMP/http.out" "$TMP/http.err" "$TMP/server.log" "$SECRET" "$USER_ID" <<'PY'
import pathlib, sys
files = [pathlib.Path(p) for p in sys.argv[1:5]]
secrets = sys.argv[5:]
for path in files:
    text = path.read_text(errors="replace") if path.is_file() else ""
    for value in secrets:
        assert value not in text, (str(path), value)
print("SECRETS_ABSENT")
PY
then ok "no key or user id in stdout/stderr/artifacts/server log"; else bad "secret hygiene probe"; fi

cat >"$TMP/fake_server2.py" <<'PY'
import http.server, pathlib, sys
port_file, marker, fixture = sys.argv[1:4]
body = pathlib.Path(fixture).read_bytes()
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        got = self.headers.get("Authorization", "")
        pathlib.Path(marker).write_text("AUTH_OK" if got.startswith("MediaBrowser Token=") else "AUTH_BAD", encoding="utf-8")
        payload = body if got.startswith("MediaBrowser Token=") else b"{}"
        self.send_response(200 if payload == body else 403)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)
    def log_message(self, *_args):
        pass
server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
pathlib.Path(port_file).write_text(str(server.server_port), encoding="utf-8")
server.serve_forever()
PY
python3 "$TMP/fake_server2.py" "$TMP/port2" "$TMP/auth_marker2" "$TMP/fixture.json" >"$TMP/server2.log" 2>&1 &
SERVER2_PID=$!
for _ in $(seq 1 100); do [ -s "$TMP/port2" ] && break; sleep 0.05; done
PORT2="$(cat "$TMP/port2")"
if JELLYFIN_URL="http://127.0.0.1:$PORT2" JELLYFIN_USER_ID="$USER_ID" \
    JELLYFIN_API_KEY="$SECRET" "${CLI[@]}" snapshot --http --out "$TMP/http2" \
    --retrieved-at "$STAMP" >"$TMP/http2.out" 2>"$TMP/http2.err" && \
    [ "$(cat "$TMP/auth_marker2")" = "AUTH_OK" ]; then
  ok "second HTTP snapshot reuses the exact header contract"
else
  bad "second HTTP snapshot failed header contract"
fi
kill "$SERVER2_PID" 2>/dev/null || true
wait "$SERVER2_PID" 2>/dev/null || true

if env -u JELLYFIN_URL -u JELLYFIN_USER_ID -u JELLYFIN_API_KEY \
    "${CLI[@]}" snapshot --http --out "$TMP/missing" --retrieved-at "$STAMP" \
    >"$TMP/missing.out" 2>"$TMP/missing.err"; then
  bad "missing env did not fail closed"
else
  for name in JELLYFIN_URL JELLYFIN_USER_ID JELLYFIN_API_KEY; do
    has "$TMP/missing.err" "$name" "missing env error names $name"
  done
fi

echo "== T2: diff by stable identity =="
if "${CLI[@]}" snapshot --fixture "$TMP/changed.json" --out "$TMP/snap-c" \
    --retrieved-at "$STAMP" >"$TMP/c.out" 2>"$TMP/c.err"; then
  ok "changed fixture snapshot succeeds"
else
  bad "changed fixture snapshot failed"; redact_file "$TMP/c.err"
fi
"${CLI[@]}" diff --old "$TMP/snap-a" --new "$TMP/snap-c" >"$TMP/diff.json" 2>"$TMP/diff.err"
if python3 - "$TMP/diff.json" <<'PY'
import json, pathlib, sys
actual = json.loads(pathlib.Path(sys.argv[1]).read_text())
expected = {
    "added": ["jellyfin:m-003"],
    "changed": ["jellyfin:m-001"],
    "removed": ["jellyfin:s-002"],
}
assert actual == expected, (actual, expected)
print("DIFF_OK")
PY
then ok "diff added/changed/removed by stable identity"; else bad "diff probe"; fi

"${CLI[@]}" diff --old "$TMP/snap-a" --new "$TMP/snap-b" >"$TMP/diff-same.json" 2>/dev/null
if python3 - "$TMP/diff-same.json" <<'PY'
import json, pathlib, sys
assert json.loads(pathlib.Path(sys.argv[1]).read_text()) == {"added": [], "changed": [], "removed": []}
print("DIFF_IDEMPOTENT")
PY
then ok "diff of identical snapshots is empty"; else bad "idempotent diff probe"; fi

echo "== T3: note stub staging and # verificacion contract =="
if "${CLI[@]}" note --snapshot "$TMP/snap-a" --staging "$TMP/staging" \
    --identity jellyfin:m-001 >"$TMP/note.out" 2>"$TMP/note.err"; then
  ok "note stub emitted to explicit staging dir"
else
  bad "note emission failed"; redact_file "$TMP/note.err"
fi
NOTE="$TMP/staging/jellyfin-m-001.md"
if [ -f "$NOTE" ]; then ok "staging note exists"; else bad "staging note missing"; fi
if python3 - "$NOTE" "$STAMP" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
stamp = sys.argv[2]
for key in ("origen", "identidad", "dedup", "watch_status"):
    assert any(line.startswith(key + ":") for line in text.splitlines()), key
assert 'identidad: "jellyfin:m-001"' in text, text
assert 'dedup: "jellyfin:m-001"' in text, text
assert 'origen: "jellyfin"' in text, text
assert 'watch_status: "in_progress"' in text, text
assert "# verificacion" in text, text
claimed = [line for line in text.splitlines() if "[x]" in line]
assert len(claimed) == 1, claimed
for token in ("jellyfin", stamp, "sha256="):
    assert token in claimed[0], claimed[0]
pending = [line for line in text.splitlines() if "[!]" in line]
assert len(pending) >= 2, pending
assert any("P3" in line for line in pending), pending
assert any("P4" in line for line in pending), pending
assert "/home/aner/pkm" not in text
assert "/" not in text.split("identidad:", 1)[1].splitlines()[0]
print("NOTE_OK")
PY
then ok "note frontmatter and verification block shape"; else bad "note probe"; fi
if find "$TMP/snap-a" -name '*.md' -print -quit | grep -q .; then
  bad "note wrote into snapshot output directory"
else
  ok "note writes only to staging"
fi

if "${CLI[@]}" note --snapshot "$TMP/snap-a" --staging "$TMP/staging" \
    >"$TMP/note-bulk.out" 2>"$TMP/note-bulk.err"; then
  bad "multi-record note without --identity did not fail closed"
else
  has "$TMP/note-bulk.err" "--identity" "bulk note refused without explicit identity"
fi

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
