#!/usr/bin/env bash
# test-bao-session.sh — Offline, falsable suite for scripts/bao-session.sh.
#
# Convention: `mise exec -- bash tests/scripts/test-bao-session.sh`
# (or plain `bash tests/scripts/test-bao-session.sh`).
#
# Offline by construction: `bao` is a stub in a per-run mktemp sandbox, every
# core tool the script needs is symlinked into that sandbox, and PATH is rebuilt
# from it alone — so the host's real `bao`, the real OpenBao and the real
# KeePassXC are unreachable. Nothing is minted live, nothing is decrypted, no
# network call is made, and every value below is a literal FAKE-… marker whose
# only job is to be asserted on.
#
# Falsability: this script is the difference between "one pop-up per day" and
# "one pop-up per command", so a behavior change in any of these must go red:
#   - a live session is reused instead of re-minted (cache-first, zero calls);
#   - an absent / expired / near-expiry session is re-minted;
#   - the cache file is 0600 and a wrong-mode cache is never trusted;
#   - a session that fails its own lookup is never written (verify-before-write);
#   - the self lookup/revoke calls use the bare form the shipped `bao` accepts
#     (`token lookup` / `token revoke`), never the nonexistent `-self` flag;
#   - minting without the admin token fails closed and names the pop-up command;
#   - no code path prints the token (only accessor, TTL, policy and path).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/bao-session.sh"
BASH_BIN="$(command -v bash)"

SB="$(mktemp -d)" || { echo "suite: mktemp sandbox unusable" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/bin" "$SB/core" "$SB/home" "$SB/run" "$SB/tmp"

# Core utils the script may call, pinned as symlinks so the sandbox PATH stays
# hermetic (no /usr/bin fallback can leak the host's real `bao` in).
for tool in bash mktemp cat rm chmod mv mkdir date dirname stat jq ln sed; do
  src="$(command -v "$tool")" || { echo "suite: host has no $tool" >&2; exit 2; }
  ln -s "$src" "$SB/core/$tool"
done

CACHE="$SB/run/bao-session-token"
TOKEN="FAKE-SESSION-TOKEN-1"
COUNT="$SB/bao.count"
LOG="$SB/bao.log"

# --------------------------------------------------------------- stubs ----
# `bao` stub: one mode per failure the script must name. `token create`
# increments a counter (so "reused" is provable) and never prints a value the
# suite has not planted.
cat > "$SB/bin/bao" <<'STUB_BAO'
#!/usr/bin/env bash
set -uo pipefail
printf '%s\n' "$*" >> "${FAKE_BAO_LOG}"
# The CLI contract, as measured on the shipped build: there is no `-self` flag
# on token subcommands (`bao` prints `flag provided but not defined: -self` and
# exits 2). The self forms are the bare ones — `token lookup` and `token revoke`
# with no target argument hit the lookup-self / revoke-self endpoints. A script
# that passes `-self` is not "slightly off": its verify-before-write step breaks
# and every mint fails, so the stub refuses the flag instead of accepting a
# shape the real binary rejects.
for _arg in "$@"; do
  case "${_arg}" in
    -self)
      printf 'flag provided but not defined: -self\n' >&2
      exit 2
      ;;
  esac
done
case "${1:-}" in
  token)
    case "${2:-}" in
      create)
        [[ "${FAKE_BAO_CREATE_MODE:-ok}" == "ok" ]] || { printf 'Error making API request.\n\nURL: PUT /v1/auth/token/create\nCode: 403\n' >&2; exit 2; }
        n=0
        [[ -f "${FAKE_BAO_COUNT}" ]] && n="$(cat "${FAKE_BAO_COUNT}")"
        printf '%s\n' "$((n + 1))" > "${FAKE_BAO_COUNT}"
        printf '{"auth":{"client_token":"FAKE-SESSION-TOKEN-1","accessor":"fake-accessor-1","lease_duration":21600,"policies":["agent-session-reader"]}}\n'
        ;;
      lookup)
        case "${FAKE_BAO_LOOKUP_MODE:-ok}" in
          ok) printf '{"data":{"ttl":21600,"policies":["agent-session-reader"],"accessor":"fake-accessor-1"}}\n' ;;
          nopolicy) printf '{"data":{"ttl":21600,"policies":["default"],"accessor":"fake-accessor-1"}}\n' ;;
          *) printf 'Error: permission denied\n' >&2; exit 2 ;;
        esac
        ;;
      revoke) [[ -z "${3:-}" || "${3:-}" == "-format=json" ]] || { printf 'stub: unexpected revoke argument %s\n' "$3" >&2; exit 2; }
              exit 0 ;;
      *) printf 'stub: unexpected token subcommand\n' >&2; exit 2 ;;
    esac
    ;;
  *) printf 'stub: unexpected bao command\n' >&2; exit 2 ;;
esac
STUB_BAO
chmod +x "$SB/bin/bao"

# `keepassxc-cli` / `secret-tool` stubs for the bao-auth cases below: they log
# every invocation and deliver nothing, so "the cache answered" is provable as
# "the keyring was never opened".
cat > "$SB/bin/keepassxc-cli" <<'STUB_KP'
#!/usr/bin/env bash
printf 'keepassxc-cli %s\n' "$*" >> "${FAKE_KR_LOG}"
exit 1
STUB_KP
cat > "$SB/bin/secret-tool" <<'STUB_ST'
#!/usr/bin/env bash
printf 'secret-tool %s\n' "$*" >> "${FAKE_KR_LOG}"
exit 1
STUB_ST
chmod +x "$SB/bin/keepassxc-cli" "$SB/bin/secret-tool"

# ------------------------------------------------------------- harness ----
RC=0
OUT=""
ERR=""
BASE_ENV=()

reset_env() {
  : > "$LOG"
  rm -f "$COUNT"
  BASE_ENV=(
    "PATH=$SB/bin:$SB/core"
    "HOME=$SB/home"
    "XDG_RUNTIME_DIR=$SB/run"
    "TMPDIR=$SB/tmp"
    "FAKE_BAO_LOG=$LOG"
    "FAKE_BAO_COUNT=$COUNT"
    "FAKE_BAO_CREATE_MODE=ok"
    "FAKE_BAO_LOOKUP_MODE=ok"
    "BAO_TOKEN=FAKE-ROOT-TOKEN"
  )
}

run() { # run <args to the script...>
  RC=0
  env -i "${BASE_ENV[@]}" "$BASH_BIN" "$SCRIPT" "$@" > "$SB/out" 2> "$SB/err" || RC=$?
  OUT="$(cat "$SB/out")"
  ERR="$(cat "$SB/err")"
}

AUTH_TASK="$REPO_ROOT/mise/tasks/cluster/bao-auth"
run_auth() { # run_auth <args to bao-auth...>
  RC=0
  : > "$SB/kr.log"
  env -i "${BASE_ENV[@]}" "FAKE_KR_LOG=$SB/kr.log" \
    "$BASH_BIN" "$AUTH_TASK" "$@" > "$SB/out" 2> "$SB/err" || RC=$?
  OUT="$(cat "$SB/out")"
  ERR="$(cat "$SB/err")"
}

mints() { # how many `token create` calls the stub served
  if [[ -f "$COUNT" ]]; then cat "$COUNT"; else printf '0'; fi
}

seed_cache() { # seed_cache <expires-in-seconds> [mode]
  local in_seconds="$1" mode="${2:-600}" now expires
  now="$(date +%s)"
  expires=$((now + in_seconds))
  mkdir -p "$SB/run"
  printf '{"token":"%s","accessor":"seed-accessor","policy":"agent-session-reader","created_at":%s,"expires_at":%s,"ttl_seconds":21600}\n' \
    "$TOKEN" "$now" "$expires" > "$CACHE"
  chmod "$mode" "$CACHE"
}

file_mode() { stat -c '%a' "$1" 2>/dev/null || printf 'absent'; }

FAILS=0
CASES=0
fail() { FAILS=$((FAILS + 1)); printf 'FAIL %s\n' "$*"; }
pass() { printf 'ok   %s\n' "$*"; }
expect_rc() { CASES=$((CASES + 1)); if [[ "$RC" -eq "$2" ]]; then pass "$1"; else fail "$1 (rc=$RC want $2; stderr: $ERR)"; fi; }
expect_eq() { CASES=$((CASES + 1)); if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1 (got '$2' want '$3')"; fi; }
expect_has() { CASES=$((CASES + 1)); if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1 (missing '$3' in: ${2:0:400})"; fi; }
expect_hasnt() { CASES=$((CASES + 1)); if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1 (unexpected '$3')"; fi; }
expect_empty() { CASES=$((CASES + 1)); if [[ -z "$2" ]]; then pass "$1"; else fail "$1 (not empty: ${2:0:200})"; fi; }
expect_no_token_printed() { # expect_no_token_printed <label>
  expect_hasnt "$1: stdout carries no token value" "$OUT" "$TOKEN"
  expect_hasnt "$1: stderr carries no token value" "$ERR" "$TOKEN"
  expect_hasnt "$1: the stub log carries no token value" "$(cat "$LOG" 2>/dev/null)" "$TOKEN"
}

# ---------------------------------------------------------------- cases ----
# Mint: a fresh session is created, cached 0600, and reported as shapes only.
reset_env
rm -f "$CACHE"
run mint
expect_rc "mint: exits 0" 0
expect_eq "mint: created exactly one token" "$(mints)" "1"
expect_eq "mint: cache mode is 0600" "$(file_mode "$CACHE")" "600"
expect_has "mint: names the accessor, never the value" "$OUT" "fake-accessor-1"
expect_has "mint: names the policy" "$OUT" "agent-session-reader"
expect_has "mint: names the cache path" "$OUT" "$CACHE"
expect_has "mint: reports the remaining TTL" "$OUT" "6h"
expect_has "mint: the mint used the scoped policy" "$(cat "$LOG")" "token create -policy=agent-session-reader"
expect_has "mint: the mint used the 6h TTL" "$(cat "$LOG")" "-ttl=6h"
expect_has "mint: verifies the child token before writing it" "$(cat "$LOG")" "token lookup"
expect_hasnt "mint: the verify lookup carries no -self flag" "$(cat "$LOG")" "-self"
expect_no_token_printed "mint"
expect_eq "mint: the cache holds the token" "$(jq -r '.token' < "$CACHE")" "$TOKEN"

# Cache-first: a live session is reused, so no mint and no pop-up.
reset_env
run mint
expect_rc "reuse: exits 0" 0
expect_eq "reuse: served by the existing cache (no mint)" "$(mints)" "0"
expect_has "reuse: says it reused the session" "$OUT" "reused"
expect_no_token_printed "reuse"

# Reading the cache never calls `bao` at all — that is zero KeePassXC, zero
# network, zero latency.
reset_env
run token
expect_rc "token: exits 0 with a live cache" 0
expect_eq "token: prints exactly the token" "$OUT" "$TOKEN"
expect_eq "token: never invokes bao" "$(wc -l < "$LOG" | tr -d ' ')" "0"

# Absent cache: the reader fails closed and prints nothing.
reset_env
rm -f "$CACHE"
run token
expect_rc "token: no cache exits non-zero" 1
expect_empty "token: no cache prints nothing" "$OUT"
expect_eq "token: no cache never mints" "$(mints)" "0"

# Expired cache: the reader refuses and the minter replaces it.
reset_env
seed_cache -60
run token
expect_rc "token: expired cache exits non-zero" 1
expect_empty "token: expired cache prints nothing" "$OUT"
reset_env
seed_cache -60
run mint
expect_rc "mint: expired cache re-mints" 0
expect_eq "mint: expired cache caused one mint" "$(mints)" "1"
expect_eq "mint: cache rewritten with the new token" "$(jq -r '.token' < "$CACHE")" "$TOKEN"

# The reuse floor: a session with less than 30 minutes left is not handed out,
# because it would die mid-command.
reset_env
seed_cache 1200
run token
expect_rc "token: 20m left is below the reuse floor" 1
expect_empty "token: 20m left prints nothing" "$OUT"
reset_env
seed_cache 1200
run mint
expect_eq "mint: 20m left re-mints instead of reusing" "$(mints)" "1"

# A cache whose mode is not 0600 is never trusted, and minting heals it.
reset_env
seed_cache 21600 644
run token
expect_rc "token: refuses a world-readable cache" 1
expect_empty "token: world-readable cache prints nothing" "$OUT"
run status
expect_has "status: names the wrong mode" "$OUT" "644"
reset_env
seed_cache 21600 644
run mint
expect_rc "mint: heals a world-readable cache" 0
expect_eq "mint: re-minted over the wrong-mode cache" "$(mints)" "1"
expect_eq "mint: healed cache is 0600" "$(file_mode "$CACHE")" "600"

# Minting needs the admin token from the one authorized pop-up: without it the
# script refuses, names the command, and never reaches the vault.
reset_env
rm -f "$CACHE"
BASE_ENV=("${BASE_ENV[@]:0:8}")
run mint
expect_rc "mint: no BAO_TOKEN exits 2" 2
expect_has "mint: no BAO_TOKEN names the pop-up command" "$ERR" "mise run bao:auth"
expect_eq "mint: no BAO_TOKEN never mints" "$(mints)" "0"
expect_eq "mint: no BAO_TOKEN writes no cache" "$(file_mode "$CACHE")" "absent"
expect_no_token_printed "mint without BAO_TOKEN"

# token create refused (the caller cannot mint, or the policy is missing):
# fail closed, name the policy, write nothing.
reset_env
rm -f "$CACHE"
BASE_ENV+=("FAKE_BAO_CREATE_MODE=fail")
run mint
expect_rc "mint: a refused create exits 1" 1
expect_has "mint: a refused create names the policy" "$ERR" "agent-session-reader"
expect_eq "mint: a refused create writes no cache" "$(file_mode "$CACHE")" "absent"
expect_empty "mint: a refused create prints nothing on stdout" "$OUT"

# Verify-before-write: the new token must pass its own lookup first.
reset_env
rm -f "$CACHE"
BASE_ENV+=("FAKE_BAO_LOOKUP_MODE=fail")
run mint
expect_rc "mint: a failed self-lookup exits 1" 1
expect_eq "mint: a failed self-lookup writes no cache" "$(file_mode "$CACHE")" "absent"
expect_has "mint: a failed self-lookup revokes the orphan token" "$(cat "$LOG")" "token revoke"
expect_hasnt "mint: the orphan revoke carries no -self flag" "$(cat "$LOG")" "-self"
expect_no_token_printed "mint with a failed self-lookup"

# A child token without the expected policy is not cached either.
reset_env
rm -f "$CACHE"
BASE_ENV+=("FAKE_BAO_LOOKUP_MODE=nopolicy")
run mint
expect_rc "mint: a token without the policy exits 1" 1
expect_has "mint: names the missing policy" "$ERR" "agent-session-reader"
expect_eq "mint: a token without the policy writes no cache" "$(file_mode "$CACHE")" "absent"

# Cache location fallback: no XDG_RUNTIME_DIR means TMPDIR, same 0600 mode.
reset_env
BASE_ENV=(
  "PATH=$SB/bin:$SB/core"
  "HOME=$SB/home"
  "TMPDIR=$SB/tmp"
  "FAKE_BAO_LOG=$LOG"
  "FAKE_BAO_COUNT=$COUNT"
  "FAKE_BAO_CREATE_MODE=ok"
  "FAKE_BAO_LOOKUP_MODE=ok"
  "BAO_TOKEN=FAKE-ROOT-TOKEN"
)
rm -f "$CACHE" "$SB/tmp/bao-session-token"
run mint
expect_rc "fallback: mints without XDG_RUNTIME_DIR" 0
expect_eq "fallback: cache lands in TMPDIR" "$(file_mode "$SB/tmp/bao-session-token")" "600"

# status is a report: shapes only, never a mint.
reset_env
seed_cache 21600
run status
expect_rc "status: exits 0 with a live cache" 0
expect_eq "status: never mints" "$(mints)" "0"
expect_has "status: names the policy" "$OUT" "agent-session-reader"
expect_has "status: names the cache path" "$OUT" "$CACHE"
expect_no_token_printed "status"

# ---- the CLI contract itself ------------------------------------------------
# The stub's job is to be the shipped binary, not a wishful one. If it accepted
# `-self` the suite would stay green on a script that cannot mint at all, which
# is exactly the bug this case exists for: nothing above proves the *shape* of
# the call unless the stub refuses the shape the real `bao` refuses.
reset_env
env -i "${BASE_ENV[@]}" "$SB/bin/bao" token lookup > "$SB/out" 2> "$SB/err"
RC=$?
OUT="$(cat "$SB/out")"
ERR="$(cat "$SB/err")"
expect_rc "cli: bare 'token lookup' is the self form" 0
env -i "${BASE_ENV[@]}" "$SB/bin/bao" token lookup -self > "$SB/out" 2> "$SB/err"
RC=$?
OUT="$(cat "$SB/out")"
ERR="$(cat "$SB/err")"
expect_rc "cli: 'token lookup -self' is rejected like the real build" 2
expect_has "cli: names the undefined flag" "$ERR" "flag provided but not defined: -self"
env -i "${BASE_ENV[@]}" "$SB/bin/bao" token revoke > "$SB/out" 2> "$SB/err"
RC=$?
OUT="$(cat "$SB/out")"
ERR="$(cat "$SB/err")"
expect_rc "cli: bare 'token revoke' is the self form" 0
env -i "${BASE_ENV[@]}" "$SB/bin/bao" token revoke -self > "$SB/out" 2> "$SB/err"
RC=$?
OUT="$(cat "$SB/out")"
ERR="$(cat "$SB/err")"
expect_rc "cli: 'token revoke -self' is rejected like the real build" 2

# path prints the resolved cache path (the only way a caller learns it without
# duplicating the resolution rule).
reset_env
run path
expect_rc "path: exits 0" 0
expect_eq "path: prints the cache path" "$OUT" "$CACHE"

# usage is discoverable and carries no value.
reset_env
run --help
expect_rc "help: exits 0" 0
expect_has "help: documents the subcommands" "$OUT" "mint"
expect_no_token_printed "help"

# ---- consumers: `bao-auth` serves the cache, and --root bypasses it ----------
# This is the pop-up claim itself: with a live child, the task that used to open
# KeePassXC resolves the credential without opening it.
reset_env
seed_cache 21600
run_auth
EXPECTED_EXPORT="export BAO_TOKEN='${TOKEN}' VAULT_TOKEN='${TOKEN}'"
expect_rc "bao-auth: exits 0 from the cache" 0
expect_eq "bao-auth: exports the cached child" "$OUT" "$EXPECTED_EXPORT"
expect_eq "bao-auth: never opens KeePassXC" "$(wc -l < "$SB/kr.log" | tr -d ' ')" "0"
expect_eq "bao-auth: never mints" "$(mints)" "0"

# `--root` is the explicit opt-out: the cache is bypassed and the machine-DB /
# secret-tool path runs exactly as before (it fails in this sandbox, which is
# the proof that it ran).
reset_env
seed_cache 21600
run_auth --root
expect_rc "bao-auth --root: bypasses the cache" 1
expect_empty "bao-auth --root: prints no export line" "$OUT"
expect_has "bao-auth --root: reached the keyring path (secret-tool, cache bypassed)" "$(cat "$SB/kr.log")" "secret-tool lookup Title openbao root token"

# An unknown flag is a refusal, not a silent fallback to either path.
reset_env
seed_cache 21600
run_auth --mint
expect_rc "bao-auth: an unknown flag exits 2" 2
expect_empty "bao-auth: an unknown flag prints nothing" "$OUT"

printf '\n%d asserts, %d failed\n' "$CASES" "$FAILS"
[[ "$FAILS" -eq 0 ]] || exit 1