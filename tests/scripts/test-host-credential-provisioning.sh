#!/usr/bin/env bash
# test-host-credential-provisioning.sh — offline proof suite for
# scripts/host-mint.sh and scripts/host-seed.sh (ADR-111, host plane).
#
# Convention: `mise exec -- bash tests/scripts/test-host-credential-provisioning.sh`
# (or plain `bash tests/scripts/test-host-credential-provisioning.sh`).
#
# Offline by construction: `bao` and `curl` are stubs in a per-run mktemp
# sandbox. The suite NEVER hits the network, NEVER opens the real vault, NEVER
# calls the live Forgejo instance, and NEVER handles a real credential — every
# value below is a literal `FAKE-…` marker whose only job is to be grepped for.
#
# Scope: this suite proves the REFUSAL paths (exit code + message, and that a
# refused write leaves the stored data untouched) and the happy paths of the two
# wrappers. It deliberately does not prove the live instance: ADR-111 leaves
# that as a human-gated item, because the :443 front door is down and the ack
# model needs a human present. A green run here is not a live confirmation.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MINT="$REPO_ROOT/scripts/host-mint.sh"
SEED="$REPO_ROOT/scripts/host-seed.sh"
REAL_MANIFEST="$REPO_ROOT/scripts/host-mint.manifest"

SB="$(mktemp -d)" || { echo "suite: mktemp sandbox unusable" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/bin"

PASSED=0
FAILED=0
pass() { PASSED=$((PASSED + 1)); printf 'PASS  %s\n' "$1"; }
fail() { FAILED=$((FAILED + 1)); printf 'FAIL  %s — %s\n' "$1" "$2"; }

# ------------------------------------------------------------------- stubs ---
# Stub `bao`: file-backed KVv2 with the real response shape, stdin-delivered
# values and CAS enforced. FAKE_BAO_MODE=unreadable simulates a vault that
# answers with something other than "record absent".
cat > "$SB/bin/bao" <<'STUB_BAO'
#!/usr/bin/env bash
set -uo pipefail
VAULT="${FAKE_VAULT:?}"
sub=""; path=""; cas=""; pairs=(); got_path=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    kv) sub="${2:-}"; shift 2 ;;
    read) sub="read"; shift ;;  # live T13: wrappers read via `bao read` (direct GET, no mounts preflight)
    -format=*|-mount=*) shift ;;
    -cas=*) cas="${1#-cas=}"; shift ;;
    -*) shift ;;
    *) if [ "$got_path" -eq 0 ]; then path="$1"; got_path=1; else pairs+=("$1"); fi; shift ;;
  esac
done
case "$sub" in
  read|get)
    if [ "${FAKE_BAO_MODE:-}" = "unreadable" ]; then
      printf 'Error making API request: permission denied\n' >&2; exit 2
    fi
    if [ ! -f "$VAULT" ]; then printf 'No value found at %s\n' "$path" >&2; exit 2; fi
    jq -c '{data:{data:.data, metadata:{version:.version}}}' "$VAULT"
    ;;
  put|patch)
    value=""; prop=""
    for p in "${pairs[@]:-}"; do
      prop="${p%%=*}"
      [ "${p#*=}" = "-" ] && value="$(cat)"
    done
    if [ "${FAKE_BAO_MODE:-}" = "casfail" ]; then
      printf 'check-and-set parameter did not match\n' >&2; exit 2
    fi
    if [ -n "${FAKE_BAO_FAIL_ON:-}" ] && [ "${prop}" = "${FAKE_BAO_FAIL_ON}" ]; then
      printf 'check-and-set parameter did not match\n' >&2; exit 2
    fi
    if [ "$sub" = "put" ]; then
      if [ -f "$VAULT" ] && [ "$cas" = "0" ]; then
        printf 'check-and-set parameter did not match\n' >&2; exit 2
      fi
      newver=1; data="{}"
    else
      newver=$(( $(jq -r '.version' "$VAULT") + 1 ))
      if [ "$cas" != "$((newver - 1))" ]; then
        printf 'check-and-set parameter did not match\n' >&2; exit 2
      fi
      data="$(jq -c '.data' "$VAULT")"
    fi
    jq -cn --argjson d "$data" --arg p "$prop" --arg v "$value" --argjson n "$newver" \
      '{version:$n, data:($d + {($p):$v})}' > "$VAULT"
    ;;
  *) printf 'stub bao: unsupported subcommand %s\n' "$sub" >&2; exit 2 ;;
esac
STUB_BAO

# Stub `curl`: records its argv (so the test can assert the HTTP shape it would
# have sent) and answers from FAKE_CURL_MODE. The wrappers parse
# `body \n http_code` for POST and a bare code for DELETE.
cat > "$SB/bin/curl" <<'STUB_CURL'
#!/usr/bin/env bash
set -uo pipefail
printf '%s\n' "$*" >> "${FAKE_CURL_LOG:?}"
mode="${FAKE_CURL_MODE:-ok}"
method="GET"
args="$*"
case "$args" in *"-X POST"*) method="POST" ;; *"-X DELETE"*) method="DELETE" ;; esac
if [ "$method" = "DELETE" ]; then
  case "$mode" in
    ok) printf '204' ;;
    deletefail) printf '500' ;;
    *) printf '204' ;;
  esac
  exit 0
fi
case "$mode" in
  ok) printf '{"id":7,"name":"host-mint-x","token":"FAKE-MINTED-DO-NOT-USE-0001","scopes":["write:issue"]}\n201' ;;
  unauthorized) printf '{"message":"unauthorized"}\n403' ;;
  noid) printf '{"token":"FAKE-MINTED-DO-NOT-USE-0001"}\n201' ;;
  novalue) printf '{"id":7,"name":"x"}\n201' ;;
  unreachable) exit 7 ;;
  *) printf '{"id":7,"token":"FAKE-MINTED-DO-NOT-USE-0001"}\n201' ;;
esac
STUB_CURL
chmod +x "$SB/bin/bao" "$SB/bin/curl"

# --------------------------------------------------------------- assertions ---
RC=0
OUT=""
ERR=""
run() {
  # run <stdin-file> <command...> — captures stdout, stderr and the exit code.
  local stdin_file="$1"
  shift
  RC=0
  "$@" < "$stdin_file" > "$SB/out" 2> "$SB/err" || RC=$?
  OUT="$(cat "$SB/out")"
  ERR="$(cat "$SB/err")"
}
case_rc() {
  # case_rc <label> <want-rc>
  if [ "$RC" -eq "$2" ]; then
    pass "$1 (exit $2)"
  else
    fail "$1" "wanted exit $2, got $RC; stderr: $(printf '%s' "$ERR" | head -n 2 | tr '\n' ' ')"
  fi
}
case_err_has() {
  # case_err_has <label> <substring>
  if printf '%s' "$ERR" | grep -qF -- "$2"; then
    pass "$1 (message)"
  else
    fail "$1" "stderr lacks '$2'; got: $(printf '%s' "$ERR" | head -n 2 | tr '\n' ' ')"
  fi
}
case_out_is() {
  # case_out_is <label> <exact-stdout>
  if [ "$OUT" = "$2" ]; then
    pass "$1 (stdout exact)"
  else
    fail "$1" "stdout mismatch; got: $(printf '%s' "$OUT" | head -c 200)"
  fi
}
case_no_value_leak() {
  # case_no_value_leak <label> <marker> — the marker must appear in NO stream.
  if printf '%s%s' "$OUT" "$ERR" | grep -qF -- "$2"; then
    fail "$1" "credential marker '$2' appeared in output"
  else
    pass "$1 (no value in any stream)"
  fi
}
case_file_unchanged() {
  # case_file_unchanged <label> <file> <expected-content>
  if [ "$(cat "$2")" = "$3" ]; then
    pass "$1 (stored data untouched)"
  else
    fail "$1" "stored data changed: $(cat "$2")"
  fi
}

EMPTY="$SB/stdin-empty"
: > "$EMPTY"

# ============================================================ host-mint ======
export PATH="$SB/bin:$PATH"
ADMIN_RECORD="$SB/admin-record.json"
printf '{"version":1,"data":{"forgejo_admin_token":"FAKE-ADMIN-DO-NOT-USE-0001"}}' > "$ADMIN_RECORD"
export FAKE_VAULT="$ADMIN_RECORD"
export FAKE_BAO_MODE=""
export FAKE_CURL_MODE="ok"
export FAKE_CURL_LOG="$SB/curl-mint.log"
: > "$FAKE_CURL_LOG"

MINT_ARGS=(--account forgejo_admin --scope write:issue --purpose "odd/x T3")

# M1 — no vault unlock, no mint (preflight 1).
env -u BAO_TOKEN "$MINT" request "${MINT_ARGS[@]}" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint/request refuses without BAO_TOKEN" 2
case_err_has "mint/request names the vault gate" "BAO_TOKEN is unset"

# M2 — account absent from the ceiling manifest: deny by default (preflight 2).
export BAO_TOKEN="stub-token-never-used"
run "$EMPTY" "$MINT" request --account ghost --scope write:issue --purpose "odd/x T3"
case_rc "mint refuses an account with no ceiling" 2
case_err_has "mint names the denied account" "account 'ghost' has no ceiling"

# M3 — scope outside the account's ceiling (preflight 3).
run "$EMPTY" "$MINT" request --account renovate-bot --scope write:package --purpose "odd/x T3"
case_rc "mint refuses a scope above the ceiling" 2
case_err_has "mint names the ceiling violation" "is outside the ceiling of account 'renovate-bot'"

# M4 — 'all' is refused structurally, whatever the ceiling says.
run "$EMPTY" "$MINT" request --account forgejo_admin --scope all --purpose "odd/x T3"
case_rc "mint refuses the god-mode scope 'all'" 2
case_err_has "mint names the 'all' refusal" "refusing scope 'all'"

# M5 — a malformed scope is refused before any network call.
run "$EMPTY" "$MINT" request --account forgejo_admin --scope write:repository:extra --purpose "odd/x T3"
case_rc "mint refuses a malformed scope" 2
case_err_has "mint names the scope shape" "expected read:<group> or write:<group>"

# M5b — a smuggled multi-scope value cannot become two scopes.
run "$EMPTY" "$MINT" request --account forgejo_admin --scope "write:issue write:repository" --purpose "odd/x T3"
case_rc "mint refuses a space-joined scope value" 2
case_err_has "mint names the shape for the space-joined value" "expected read:<group> or write:<group>"
run "$EMPTY" "$MINT" request --account forgejo_admin --scope "write:issue,write:repository" --purpose "odd/x T3"
case_rc "mint refuses a comma-joined scope value" 2

# M5c — the admin group is refused structurally, even when a ceiling line lists
# it: a ceiling edited by mistake must not hand out site administration.
ADMIN_MANIFEST="$SB/admin.manifest"
printf '# test\nforgejo_admin: read:issue write:issue write:admin\n' > "$ADMIN_MANIFEST"
HOST_MINT_MANIFEST="$ADMIN_MANIFEST" "$MINT" request --account forgejo_admin --scope write:admin --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint refuses write:admin even when the ceiling permits it" 2
case_err_has "mint names the admin-group refusal" "the admin group is never mintable here"

# S8 — structural refusals fire BEFORE the vault gate: with BAO_TOKEN unset the
# impossible request is still refused by name, never by the gate.
env -u BAO_TOKEN "$MINT" request --account ghost --scope write:issue --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint (no BAO_TOKEN) refuses an account with no ceiling" 2
case_err_has "mint (no BAO_TOKEN) names the denied account" "account 'ghost' has no ceiling"
env -u BAO_TOKEN "$MINT" request --account renovate-bot --scope write:package --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint (no BAO_TOKEN) refuses a scope above the ceiling" 2
case_err_has "mint (no BAO_TOKEN) names the ceiling violation" "is outside the ceiling of account 'renovate-bot'"
env -u BAO_TOKEN "$MINT" request --account forgejo_admin --scope all --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint (no BAO_TOKEN) refuses the god-mode scope 'all'" 2
case_err_has "mint (no BAO_TOKEN) names the 'all' refusal" "refusing scope 'all'"
env -u BAO_TOKEN "$MINT" request --account forgejo_admin --scope write:repository:extra --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint (no BAO_TOKEN) refuses a malformed scope" 2
case_err_has "mint (no BAO_TOKEN) names the scope shape" "expected read:<group> or write:<group>"
env -u BAO_TOKEN "$MINT" request --account forgejo_admin --scope "write:issue,write:repository" --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint (no BAO_TOKEN) refuses a comma-joined scope value" 2
HOST_MINT_MANIFEST="$ADMIN_MANIFEST" env -u BAO_TOKEN "$MINT" request --account forgejo_admin --scope write:admin --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint (no BAO_TOKEN) refuses write:admin even when the ceiling permits it" 2
case_err_has "mint (no BAO_TOKEN) names the admin-group refusal" "the admin group is never mintable here"
# and the manifest itself must be present before anything else:
env -u BAO_TOKEN HOST_MINT_MANIFEST=/no/such/manifest "$MINT" request --account forgejo_admin --scope write:issue --purpose "odd/x T3" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "mint (no BAO_TOKEN) refuses a missing manifest" 2
case_err_has "mint (no BAO_TOKEN) names the missing manifest" "ceiling manifest not found"

# M6 — request has no side effects: it prints a plan and a nonce, mints nothing.
run "$EMPTY" "$MINT" request "${MINT_ARGS[@]}"
case_rc "mint/request is read-only" 0
NONCE="$(printf '%s' "$OUT" | sed -n 's/^ *nonce: *//p')"
if [ "${#NONCE}" -eq 12 ]; then pass "mint/request prints a 12-hex nonce"; else fail "mint/request prints a 12-hex nonce" "got '$NONCE'"; fi
if [ -s "$FAKE_CURL_LOG" ]; then fail "mint/request sends no request" "curl was invoked"; else pass "mint/request sends no request"; fi

# M7 — mint without an ack cannot run unattended (D2 + D1).
run "$EMPTY" "$MINT" mint "${MINT_ARGS[@]}"
case_rc "mint refuses without --ack" 2
case_err_has "mint names the missing ack" "missing --ack"

# M8 — a changed request cannot ride on an earlier yes.
run "$EMPTY" "$MINT" mint --account forgejo_admin --scope write:repository --purpose "odd/x T3" --ack "$NONCE"
case_rc "mint refuses an ack from another request" 2
case_err_has "mint names the nonce mismatch" "does not match this request"

# M9 — the admin credential must exist in OpenBao (preflight 4).
printf '{"version":1,"data":{}}' > "$ADMIN_RECORD"
run "$EMPTY" "$MINT" mint "${MINT_ARGS[@]}" --ack "$NONCE"
case_rc "mint refuses when the admin credential is absent" 2
case_err_has "mint names the missing admin property" "property 'forgejo_admin_token' not found"
printf '{"version":1,"data":{"forgejo_admin_token":"FAKE-ADMIN-DO-NOT-USE-0001"}}' > "$ADMIN_RECORD"

# M10 — happy path: the value reaches stdout exactly once, the audit line goes
# to stderr with the token id, and neither stream carries the value twice.
: > "$FAKE_CURL_LOG"
run "$EMPTY" "$MINT" mint "${MINT_ARGS[@]}" --ack "$NONCE"
case_rc "mint succeeds with a matching ack" 0
case_out_is "mint puts exactly the value on stdout" "FAKE-MINTED-DO-NOT-USE-0001"
if [ "$(printf '%s' "$OUT" | wc -l)" -eq 0 ]; then pass "mint stdout is one line"; else fail "mint stdout is one line" "stdout has extra lines"; fi
if printf '%s' "$ERR" | grep -qE '^host-mint: audit account=forgejo_admin scopes=write:issue purpose=odd/x T3 token_id=7 fingerprint=[0-9a-f]{12}$'; then
  pass "mint audit line carries account, scopes, purpose, token id and a short fingerprint"
else
  fail "mint audit line shape" "got: $(printf '%s' "$ERR" | head -n 1)"
fi
if printf '%s' "$ERR" | grep -qF 'FAKE-MINTED-DO-NOT-USE-0001'; then
  fail "mint never writes the value to stderr" "value found on stderr"
else
  pass "mint never writes the value to stderr"
fi
if grep -q 'Authorization: token FAKE-ADMIN-DO-NOT-USE-0001' "$FAKE_CURL_LOG"; then
  pass "mint authenticates with the admin credential from OpenBao"
else
  fail "mint authenticates with the admin credential" "no Authorization header in the recorded call"
fi
if grep -q '/api/v1/admin/users/forgejo_admin/tokens' "$FAKE_CURL_LOG"; then
  pass "mint calls the v17 admin token route"
else
  fail "mint calls the v17 admin token route" "url mismatch: $(head -n 1 "$FAKE_CURL_LOG")"
fi

# M11 — a 2xx without a token id is an unrecorded mint, not a success.
export FAKE_CURL_MODE="noid"
run "$EMPTY" "$MINT" mint "${MINT_ARGS[@]}" --ack "$NONCE"
case_rc "mint fails closed when the instance returns no id" 1
case_err_has "mint names the unrecorded-mint risk" "without a token id"
case_no_value_leak "mint/noid leaks nothing" "FAKE-MINTED-DO-NOT-USE-0001"

# M12 — a 2xx without a value must be deleted, not retried.
export FAKE_CURL_MODE="novalue"
run "$EMPTY" "$MINT" mint "${MINT_ARGS[@]}" --ack "$NONCE"
case_rc "mint fails closed when the instance returns no value" 1
case_err_has "mint hands back the delete command" "revoke"

# M13 — an authorization refusal is a refusal, not a retry.
export FAKE_CURL_MODE="unauthorized"
run "$EMPTY" "$MINT" mint "${MINT_ARGS[@]}" --ack "$NONCE"
case_rc "mint fails on HTTP 403" 1
case_err_has "mint names the authorization hint" "not authorized for the admin token routes"
export FAKE_CURL_MODE="ok"

# M14 — revoke deletes by id through the same admin route, no ack needed.
: > "$FAKE_CURL_LOG"
run "$EMPTY" "$MINT" revoke --account forgejo_admin --id 7
case_rc "revoke succeeds by id" 0
if grep -q -- '-X DELETE' "$FAKE_CURL_LOG" && grep -q '/api/v1/admin/users/forgejo_admin/tokens/7' "$FAKE_CURL_LOG"; then
  pass "revoke calls DELETE on the token id"
else
  fail "revoke calls DELETE on the token id" "recorded: $(head -n 1 "$FAKE_CURL_LOG")"
fi

# M15 — a non-numeric id is a usage error, never a path segment.
run "$EMPTY" "$MINT" revoke --account forgejo_admin --id ../../sys
case_rc "revoke refuses a non-numeric id" 2
case_err_has "revoke names the id shape" "--id must be numeric"

# M16 — a refused delete is reported with the code, and says the token may live.
export FAKE_CURL_MODE="deletefail"
run "$EMPTY" "$MINT" revoke --account forgejo_admin --id 7
case_rc "revoke fails on a refused delete" 1
case_err_has "revoke does not claim success" "refused the revoke"
export FAKE_CURL_MODE="ok"

# M17 — drift: a measured scope outside the ceiling is a failed status, not a
# style opinion (D3 anti-drift assertion).
DRIFT_MANIFEST="$SB/drift.manifest"
printf '# test\nforgejo_admin: read:issue\n' > "$DRIFT_MANIFEST"
HOST_MINT_MANIFEST="$DRIFT_MANIFEST" "$MINT" status > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "status fails when granted exceeds the ceiling" 1
case_err_has "status names the drifting account" "holds scopes outside the ceiling"

# M18 — status is offline: no curl, no mint.
: > "$FAKE_CURL_LOG"
HOST_MINT_MANIFEST="$REAL_MANIFEST" "$MINT" status > "$SB/out" 2> "$SB/err" || true
if [ -s "$FAKE_CURL_LOG" ]; then fail "status never calls the API" "curl was invoked"; else pass "status never calls the API"; fi

# M19 — a ceiling without a measurement is named, not dropped (S9).
HOST_MINT_MANIFEST="$REAL_MANIFEST" "$MINT" status > "$SB/out" 2> "$SB/err" || true
OUT="$(cat "$SB/out")"
if printf '%s' "$OUT" | grep -q 'renovate-bot.*drift unknown'; then
  pass "status names a ceiling without a measurement"
else
  fail "status names a ceiling without a measurement" "got: $(printf '%s' "$OUT" | grep -i renovate)"
fi

# ============================================================ host-seed ======
unset FAKE_BAO_MODE
SEED_VAULT="$SB/seed-record.json"
export FAKE_VAULT="$SEED_VAULT"
rm -f "$FAKE_VAULT"
SEED_PATH="secret/data/host/agent/gt"
SEED_ARGS=(--path "$SEED_PATH" --property forgejo_admin_token)
VALUES_FILE="$SB/values.txt"
printf '%s\n' "forgejo_admin_token=FAKE-SEED-DO-NOT-USE-0001" > "$VALUES_FILE"

# S1 — no vault unlock, no seeding.
env -u BAO_TOKEN "$SEED" request "${SEED_ARGS[@]}" > "$SB/out" 2> "$SB/err"
RC=$?; OUT="$(cat "$SB/out")"; ERR="$(cat "$SB/err")"
case_rc "seed/request refuses without BAO_TOKEN" 2
case_err_has "seed names the vault gate" "BAO_TOKEN is unset"
export BAO_TOKEN="stub-token-never-used"

# S2 — a mount-relative key would resolve to a different record: refuse it.
run "$EMPTY" "$SEED" request --path "host/agent/gt" --property x
case_rc "seed refuses a path without the KVv2 /data/ segment" 2
case_err_has "seed explains the path trap" "not a KVv2 API path"

# S3 — D6: the host plane never writes an ESO payload path.
run "$EMPTY" "$SEED" request --path "secret/data/k8s/renovate/renovate" --property x
case_rc "seed refuses a k8s payload path" 2
case_err_has "seed names the contract boundary" "cluster payload"

# S4 — dry plan on an absent record: nothing written.
run "$EMPTY" "$SEED" request "${SEED_ARGS[@]}"
case_rc "seed/request plans an absent record" 0
if printf '%s' "$OUT" | grep -q 'record:      absent'; then pass "seed plan reports the record as absent"; else fail "seed plan reports the record as absent" "got: $(printf '%s' "$OUT" | sed -n '4p')"; fi
if [ -f "$FAKE_VAULT" ]; then fail "seed/request writes nothing" "record file appeared"; else pass "seed/request writes nothing"; fi
SEED_NONCE="$(printf '%s' "$OUT" | sed -n 's/^ *nonce: *//p')"

# S5 — create without an ack cannot run unattended.
run "$VALUES_FILE" "$SEED" seed "${SEED_ARGS[@]}"
case_rc "seed refuses without --ack" 2
case_err_has "seed names the missing ack" "missing --ack"

# S6 — a half-written batch is a refusal, never a partial write.
HALF_NONCE="$("$SEED" request "${SEED_ARGS[@]}" --property forgejo_registry_token | sed -n 's/^ *nonce: *//p')"
run "$VALUES_FILE" "$SEED" seed "${SEED_ARGS[@]}" --property forgejo_registry_token --ack "$HALF_NONCE"
case_rc "seed refuses a batch with no stdin value for a property" 2
case_err_has "seed names the half batch" "is in the batch but has no stdin value"

# S7 — create is plumbing: an acked create writes the record.
run "$VALUES_FILE" "$SEED" seed "${SEED_ARGS[@]}" --ack "$SEED_NONCE"
case_rc "seed creates an absent record with an ack" 0
if printf '%s' "$OUT" | grep -q 'created path='; then pass "seed reports the create"; else fail "seed reports the create" "got: $(printf '%s' "$OUT" | head -n 1)"; fi
case_no_value_leak "seed never echoes the value" "FAKE-SEED-DO-NOT-USE-0001"
if [ "$(jq -r '.data.forgejo_admin_token' "$FAKE_VAULT")" = "FAKE-SEED-DO-NOT-USE-0001" ]; then
  pass "seed stored the value in the record"
else
  fail "seed stored the value in the record" "record: $(jq -c .data "$FAKE_VAULT")"
fi

# S8 — overwrite is rotation: the guard refuses, and the stored value survives.
BEFORE="$(cat "$FAKE_VAULT")"
printf '%s\n' "forgejo_admin_token=FAKE-SEED-ROTATED-0002" > "$SB/values2.txt"
run "$SB/values2.txt" "$SEED" seed "${SEED_ARGS[@]}" --ack "$SEED_NONCE"
case_rc "seed refuses to overwrite a present property" 2
case_err_has "seed names the rotation guard" "already exists in $SEED_PATH"
case_file_unchanged "seed refusal left the record untouched" "$FAKE_VAULT" "$BEFORE"

# S9 — an unattributed overwrite cannot ride on the create nonce.
run "$SB/values2.txt" "$SEED" seed "${SEED_ARGS[@]}" --rotate --ack "$SEED_NONCE"
case_rc "seed refuses an ack from the non-rotate batch" 2
case_file_unchanged "seed nonce mismatch left the record untouched" "$FAKE_VAULT" "$BEFORE"

# S10 — rotate with --rotate + its own ack: the value changes, siblings survive.
VALUES_REG="$SB/values-registry.txt"
printf '%s\n' "forgejo_registry_token=FAKE-REGISTRY-0001" > "$VALUES_REG"
ADD_NONCE="$("$SEED" request --path "$SEED_PATH" --property forgejo_registry_token | sed -n 's/^ *nonce: *//p')"
run "$VALUES_REG" "$SEED" seed --path "$SEED_PATH" --property forgejo_registry_token --ack "$ADD_NONCE"
case_rc "seed adds a second property to an existing record" 0
ROT_NONCE="$("$SEED" request "${SEED_ARGS[@]}" --rotate | sed -n 's/^ *nonce: *//p')"
run "$SB/values2.txt" "$SEED" seed "${SEED_ARGS[@]}" --rotate --ack "$ROT_NONCE"
case_rc "seed rotates with --rotate and an ack" 0
if printf '%s' "$OUT" | grep -q 'rotated path='; then pass "seed reports the rotation"; else fail "seed reports the rotation" "got: $(printf '%s' "$OUT" | head -n 1)"; fi
if [ "$(jq -r '.data.forgejo_admin_token' "$FAKE_VAULT")" = "FAKE-SEED-ROTATED-0002" ] \
   && [ "$(jq -r '.data.forgejo_registry_token' "$FAKE_VAULT")" = "FAKE-REGISTRY-0001" ]; then
  pass "rotation changed one property and preserved the sibling"
else
  fail "rotation preserved the sibling" "record: $(jq -c .data "$FAKE_VAULT")"
fi

# S11 — a stdin name outside the batch is a typo, not a new property.
BEFORE="$(cat "$FAKE_VAULT")"
printf '%s\n' "undeclared_property=x" > "$SB/values3.txt"
run "$SB/values3.txt" "$SEED" seed "${SEED_ARGS[@]}" --rotate --ack "$ROT_NONCE"
case_rc "seed refuses a stdin name outside the batch" 2
case_err_has "seed names the undeclared property" "not in the --property batch"
case_file_unchanged "seed name refusal left the record untouched" "$FAKE_VAULT" "$BEFORE"

# S12 — an empty value is not a credential.
printf '%s\n' "forgejo_admin_token=" > "$SB/values4.txt"
run "$SB/values4.txt" "$SEED" seed "${SEED_ARGS[@]}" --rotate --ack "$ROT_NONCE"
case_rc "seed refuses an empty value" 2
case_err_has "seed names the empty value" "empty credential"
case_file_unchanged "seed empty-value refusal left the record untouched" "$FAKE_VAULT" "$BEFORE"

# S13 — a lost CAS race is a refusal with the reason, never a silent overwrite.
export FAKE_BAO_MODE="casfail"
run "$SB/values2.txt" "$SEED" seed "${SEED_ARGS[@]}" --rotate --ack "$ROT_NONCE"
case_rc "seed refuses when the CAS precondition fails" 1
case_err_has "seed names the CAS guard" "the record was rotated since the plan"
case_file_unchanged "seed CAS refusal left the record untouched" "$FAKE_VAULT" "$BEFORE"
unset FAKE_BAO_MODE

# S13b — documented mid-batch behaviour: the properties already written stay
# written, each one printed its own line before the failure, and the exit code
# says so. Pinned so a future refactor cannot turn it into a silent partial
# batch. FAKE_BAO_FAIL_ON makes the SECOND property fail, which is the only way
# to reach a partial batch.
MB_VAULT="$SB/midbatch.json"
printf '{"version":1,"data":{"a":"FAKE-A"}}' > "$MB_VAULT"
MB_PROPS=(--path secret/data/host/agent/mb --property a --property b)
MB_NONCE="$(FAKE_VAULT="$MB_VAULT" "$SEED" request "${MB_PROPS[@]}" --rotate | sed -n 's/^ *nonce: *//p')"
printf '%s\n' 'a=FAKE-A2' 'b=FAKE-B' > "$SB/values-mb.txt"
export FAKE_VAULT="$MB_VAULT"
export FAKE_BAO_FAIL_ON="b"
run "$SB/values-mb.txt" "$SEED" seed "${MB_PROPS[@]}" --rotate --ack "$MB_NONCE"
unset FAKE_BAO_FAIL_ON
case_rc "seed mid-batch vault failure exits 1" 1
case_err_has "seed mid-batch failure names the CAS guard" "the record was rotated since the plan"
if printf '%s' "$OUT" | grep -q 'rotated path=.* property=a'; then
  pass "seed mid-batch failure reports the property that did land"
else
  fail "seed mid-batch failure reports the property that did land" "got: $(printf '%s' "$OUT" | head -n 1)"
fi
if [ "$(jq -r '.data.b // "absent"' "$MB_VAULT")" = "absent" ]; then
  pass "seed mid-batch failure left the failed property unwritten"
else
  fail "seed mid-batch failure left the failed property unwritten" "record: $(jq -c .data "$MB_VAULT")"
fi
export FAKE_VAULT="$SEED_VAULT"

# S14 — an unreadable vault is not "record absent": refuse instead of creating.
export FAKE_BAO_MODE="unreadable"
run "$EMPTY" "$SEED" request --path "secret/data/host/agent/other" --property tok
case_rc "seed refuses when the vault answers with an error" 2
case_err_has "seed distinguishes unreachable from absent" "is not 'record absent'"
unset FAKE_BAO_MODE

# ================================================================ summary ====
printf '\n%s\n' "------------------------------------------------------------"
printf 'host credential provisioning: %d passed, %d failed\n' "$PASSED" "$FAILED"
if [ "$FAILED" -gt 0 ]; then
  exit 1
fi
printf 'note: offline proofs only. The live mint/seed/revoke confirmation is a\nhuman-gated close-out item (ADR-111), never simulated here.\n'
exit 0
