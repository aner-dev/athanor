#!/usr/bin/env bash
# test-audiobookshelf-oidc-settings.sh — offline, deterministic: no network, no
# cluster, no real credential. curl is stubbed twice:
#   * a stub that always fails, so a `--dry-run` that touched the network would
#     be visible instead of silently succeeding on a workstation with a session;
#   * a stub that answers `GET /api/auth-settings` with a body the test builds
#     from the repo data file, so `--check`/apply verdicts can be exercised
#     without a live Audiobookshelf.
# The client secret the test injects is a throwaway literal: every assertion
# below is "this value must never appear in stdout or stderr".
set -euo pipefail
cd "$(dirname "$0")/../.."

readonly task="mise/tasks/audiobookshelf/oidc-settings"
readonly spec="apps/media/audiobookshelf/settings/oidc.settings.json"
readonly secret='abs-oidc-t3-throwaway-secret-never-print'

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
export CURL_CALLS="$T/curl-calls"
: >"$CURL_CALLS"

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

[ -f "$task" ] || fail "$task does not exist"
[ -f "$spec" ] || fail "$spec does not exist"

# --- stub 1: a curl that can never succeed -----------------------------------
cat >"$T/bin/curl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${CURL_CALLS}"
exit 99
STUB
chmod +x "$T/bin/curl"

# --- 1. --dry-run: offline, needs no credential, prints both payloads --------
rc=0
out="$(env -u ABS_TOKEN -u ABS_OIDC_CLIENT_SECRET PATH="$T/bin:$PATH" \
  bash "$task" --dry-run 2>"$T/err")" || rc=$?
[ "$rc" -eq 0 ] || fail "--dry-run with no credential exited $rc (must be 0)"
[ ! -s "$CURL_CALLS" ] || fail "--dry-run opened the network: $(tr '\n' ' ' <"$CURL_CALLS")"
printf '%s\n' "$out" | grep -q 'payload 1/2' || fail "--dry-run did not print the phase-1 payload"
printf '%s\n' "$out" | grep -q 'payload 2/2' || fail "--dry-run did not print the phase-2 payload"
printf '%s\n' "$out" | grep -q 'authActiveAuthMethods' || fail "--dry-run payload has no authActiveAuthMethods"
printf '%s\n' "$out" | grep -q '"local"' || fail "--dry-run never shows the local break-glass method"
printf '%s\n' "$out" | grep -q 'authOpenIDClientSecret' || fail "--dry-run payload has no authOpenIDClientSecret field"
printf '%s\n' "$out" | grep -q 'redacted' || fail "--dry-run did not mark the client secret as redacted"

# --- 2. --dry-run with the secret present must still never print it ----------
rc=0
out_env="$(ABS_OIDC_CLIENT_SECRET="$secret" PATH="$T/bin:$PATH" \
  bash "$task" --dry-run 2>"$T/err2")" || rc=$?
[ "$rc" -eq 0 ] || fail "--dry-run with a secret set exited $rc (must be 0)"
[ ! -s "$CURL_CALLS" ] || fail "--dry-run opened the network with a secret set"
case "${out_env}$(cat "$T/err2")" in
  *"$secret"*) fail "--dry-run printed the client secret" ;;
esac
printf '%s\n' "$out_env" | grep -q 'redacted' || fail "--dry-run with a secret set lost the redaction marker"

# --- 3. apply/check refuse, one line, naming the host-plane source -----------
rc=0
err="$(env -u ABS_TOKEN -u ABS_OIDC_CLIENT_SECRET PATH="$T/bin:$PATH" bash "$task" 2>&1 >/dev/null)" || rc=$?
[ "$rc" -eq 1 ] || fail "apply without ABS_TOKEN exited $rc (must be 1)"
[ "$(printf '%s\n' "$err" | grep -c .)" -eq 1 ] || fail "the ABS_TOKEN refusal is not one line: $err"
printf '%s' "$err" | grep -q 'ABS_TOKEN' || fail "the refusal does not name ABS_TOKEN"
printf '%s' "$err" | grep -qE 'host[- ]plane' || fail "the refusal does not name the host-plane source"

rc=0
err="$(ABS_TOKEN=x env -u ABS_OIDC_CLIENT_SECRET PATH="$T/bin:$PATH" bash "$task" --check 2>&1 >/dev/null)" || rc=$?
[ "$rc" -eq 1 ] || fail "--check without ABS_OIDC_CLIENT_SECRET exited $rc (must be 1)"
[ "$(printf '%s\n' "$err" | grep -c .)" -eq 1 ] || fail "the client-secret refusal is not one line: $err"
printf '%s' "$err" | grep -q 'ABS_OIDC_CLIENT_SECRET' || fail "the refusal does not name ABS_OIDC_CLIENT_SECRET"
printf '%s' "$err" | grep -qE 'host[- ]plane' ||
  fail "the client-secret refusal does not name the host-plane source"
printf '%s' "$err" | grep -q 'oidc_client_audiobookshelf_secret' ||
  fail "the client-secret refusal does not name the host-plane property it comes from"
[ ! -s "$CURL_CALLS" ] || fail "a refusal reached the network: $(tr '\n' ' ' <"$CURL_CALLS")"

# --- stub 2: a GET /api/auth-settings that answers the body the test builds ---
cat >"$T/bin/curl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${CURL_CALLS}"
hdr=""
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
  case "${args[i]}" in
    -D) hdr="${args[i + 1]}" ;;
  esac
done
[ -n "$hdr" ] || { echo "stub curl: no -D file" >&2; exit 64; }
printf 'HTTP/1.1 %s stub\r\nContent-Type: application/json\r\n\r\n' "${CURL_STATUS:-200}" >"$hdr"
cat "$CURL_BODY"
STUB
chmod +x "$T/bin/curl"

# The in-sync body: the repo data file plus the secret, i.e. exactly what a
# converged server returns (the real one echoes authOpenIDClientSecret too).
jq --arg s "$secret" '. + {authOpenIDClientSecret: $s} + {_unmanagedKnob: "ignored"}' \
  "$spec" >"$T/match.json"
export CURL_BODY="$T/match.json"

# Field counts are derived from the spec file: adding a declared setting must not
# silently leave the assertions below measuring the old shape.
n_total=$(( $(jq -r '[keys[] | select(startswith("auth"))] | length' "$spec") + 1 ))

# --- 4. --check in sync: exit 0, one match line per field, no secret ---------
: >"$CURL_CALLS"
rc=0
out_check="$(ABS_TOKEN=t ABS_OIDC_CLIENT_SECRET="$secret" PATH="$T/bin:$PATH" \
  bash "$task" --check 2>"$T/err4")" || rc=$?
[ "$rc" -eq 0 ] || fail "--check on an in-sync server exited $rc (must be 0): $out_check"
printf '%s\n' "$out_check" | grep -q '^  authOpenIDIssuerURL: match$' ||
  fail "--check did not report authOpenIDIssuerURL: match"
printf '%s\n' "$out_check" | grep -q '^  authActiveAuthMethods: match$' ||
  fail "--check did not report authActiveAuthMethods: match"
printf '%s\n' "$out_check" | grep -q '^  authOpenIDClientSecret: match$' ||
  fail "--check did not report authOpenIDClientSecret: match"
case "${out_check}$(cat "$T/err4")" in
  *"$secret"*) fail "--check printed the client secret" ;;
esac

# --- 5. --check on drift: exit 3, prints drift for the changed field only ----
jq '.authOpenIDAutoLaunch = true' "$T/match.json" >"$T/drift.json"
export CURL_BODY="$T/drift.json"
rc=0
out_drift="$(ABS_TOKEN=t ABS_OIDC_CLIENT_SECRET="$secret" PATH="$T/bin:$PATH" \
  bash "$task" --check 2>"$T/err5")" || rc=$?
[ "$rc" -eq 3 ] || fail "--check on a drifting server exited $rc (must be 3)"
printf '%s\n' "$out_drift" | grep -q '^  authOpenIDAutoLaunch: drift$' ||
  fail "--check did not report authOpenIDAutoLaunch: drift"
printf '%s\n' "$out_drift" | grep -q '^  authOpenIDIssuerURL: match$' ||
  fail "--check reported drift for a field that matches"
case "${out_drift}$(cat "$T/err5")" in
  *"$secret"*) fail "--check printed the client secret on drift" ;;
esac

# --- 5b. an ABSENT subfolder key is drift, never a match (regression) --------
# ABS keeps "" for this key specifically because it interpolates it into the
# redirect_uri; an absent key renders /undefined/auth/openid/... and the browser
# login answers 400. A null/absent value must therefore never compare equal to
# the declared "" (measured live 2026-11-19: it did).
jq 'del(.authOpenIDSubfolderForRedirectURLs)' "$T/match.json" >"$T/absent.json"
export CURL_BODY="$T/absent.json"
rc=0
out_absent="$(ABS_TOKEN=t ABS_OIDC_CLIENT_SECRET="$secret" PATH="$T/bin:$PATH" \
  bash "$task" --check 2>"$T/err5b")" || rc=$?
[ "$rc" -eq 3 ] || fail "--check with the subfolder key absent exited $rc (must be 3)"
printf '%s\n' "$out_absent" | grep -q '^  authOpenIDSubfolderForRedirectURLs: drift$' ||
  fail "--check called an absent subfolder key a match (that is the browser-login 400)"

# --- 6. second identical apply: 0 updated / 15 unchanged, no PATCH at all ----
export CURL_BODY="$T/match.json"
: >"$CURL_CALLS"
rc=0
out_apply="$(ABS_TOKEN=t ABS_OIDC_CLIENT_SECRET="$secret" PATH="$T/bin:$PATH" \
  bash "$task" 2>"$T/err6")" || rc=$?
[ "$rc" -eq 0 ] || fail "apply on an in-sync server exited $rc (must be 0): $out_apply"
printf '%s\n' "$out_apply" | grep -q "0 field(s) updated / ${n_total} field(s) unchanged" ||
  fail "an in-sync apply did not report '0 field(s) updated / ${n_total} field(s) unchanged'"
grep -q 'PATCH' "$CURL_CALLS" && fail "an in-sync apply still issued a PATCH: $(cat "$CURL_CALLS")"
case "${out_apply}$(cat "$T/err6")" in
  *"$secret"*) fail "apply printed the client secret" ;;
esac

# --- 7. apply on drift: the two PATCHes, in the safe order, secret never shown --
# The stub is stateful: GET answers the drifting body until a PATCH lands, then
# the converged one. It records only the PATCH body's KEY NAMES and the
# (non-secret) authActiveAuthMethods value — never a body value, which is how
# this test can prove the ordering without ever holding the secret.
cat >"$T/bin/curl" <<'STUB'
#!/usr/bin/env bash
args=("$@")
hdr=""
method="GET"
for ((i = 0; i < ${#args[@]}; i++)); do
  case "${args[i]}" in
    -D) hdr="${args[i + 1]}" ;;
    -X) method="${args[i + 1]}" ;;
  esac
done
printf '%s %s\n' "$method" "${args[${#args[@]} - 1]}" >>"${CURL_CALLS}"
case "$method" in
  PATCH)
    body="$(cat)" # in memory only: the stub never writes a body value anywhere
    printf 'PATCH body keys: %s\n' "$(printf '%s' "$body" | jq -r 'keys | join(",")')" >>"${CURL_CALLS}"
    printf 'PATCH body methods: %s\n' "$(printf '%s' "$body" | jq -c '.authActiveAuthMethods // []')" >>"${CURL_CALLS}"
    : >"${T}/patched"
    printf '200'
    ;;
  GET)
    printf 'HTTP/1.1 200 stub\r\nContent-Type: application/json\r\n\r\n' >"$hdr"
    if [ -f "${T}/patched" ]; then cat "${CURL_MATCH}"; else cat "${CURL_DRIFT}"; fi
    ;;
  *) exit 64 ;;
esac
STUB
chmod +x "$T/bin/curl"
export T CURL_MATCH="$T/match.json" CURL_DRIFT="$T/drift.json"
rm -f "$T/patched"
: >"$CURL_CALLS"
rc=0
out_drift_apply="$(ABS_TOKEN=t ABS_OIDC_CLIENT_SECRET="$secret" PATH="$T/bin:$PATH" \
  bash "$task" 2>"$T/err7")" || rc=$?
[ "$rc" -eq 0 ] || fail "apply on a drifting server exited $rc (must be 0): $out_drift_apply"
[ "$(grep -c '^PATCH .*api/auth-settings' "$CURL_CALLS")" -eq 2 ] ||
  fail "apply on drift did not send exactly two PATCHes: $(cat "$CURL_CALLS")"
[ "$(awk -F, '/^PATCH body keys:/ { print NF }' "$CURL_CALLS" | head -1)" -eq "$n_total" ] ||
  fail "the phase-1 body does not carry ${n_total} keys (declared fields + methods + secret)"
[ "$(awk -F, '/^PATCH body keys:/ { print NF }' "$CURL_CALLS" | tail -1)" -eq 1 ] ||
  fail "the phase-2 body is not authActiveAuthMethods alone"
grep -q '^PATCH body keys: .*authOpenIDClientSecret' "$CURL_CALLS" ||
  fail "the phase-1 body does not carry the client secret field"
[ "$(grep -o '^PATCH body methods: .*' "$CURL_CALLS" | head -1)" = 'PATCH body methods: ["local"]' ] ||
  fail "phase 1 did not pin authActiveAuthMethods to [\"local\"]"
[ "$(grep -o '^PATCH body methods: .*' "$CURL_CALLS" | tail -1)" = 'PATCH body methods: ["local","openid"]' ] ||
  fail "phase 2 did not enable openid (with local still present)"
[ "$(grep -c '^GET ' "$CURL_CALLS" || true)" -eq 2 ] ||
  fail "apply did not verify with a second GET: $(cat "$CURL_CALLS")"
printf '%s\n' "$out_drift_apply" | grep -q "1 field(s) updated / $(( n_total - 1 )) field(s) unchanged" ||
  fail "apply on drift did not report 1 updated / $(( n_total - 1 )) unchanged"
case "${out_drift_apply}$(cat "$T/err7")" in
  *"$secret"*) fail "apply on drift printed the client secret" ;;
esac

printf 'PASS: audiobookshelf:oidc-settings (dry-run offline + redacted, refusals named, check 0/3, in-sync apply writes nothing, drift apply orders the two PATCHes)\n'
