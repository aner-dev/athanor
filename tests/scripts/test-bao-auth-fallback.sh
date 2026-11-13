#!/usr/bin/env bash
# test-bao-auth-fallback.sh — Offline, falsable suite for mise/tasks/cluster/bao-auth.
#
# Convention: `mise exec -- bash tests/scripts/test-bao-auth-fallback.sh`
# (or plain `bash tests/scripts/test-bao-auth-fallback.sh`).
#
# Offline by construction: `keepassxc-cli` and `secret-tool` are stubs in a
# per-run mktemp sandbox, the machine DB and keyfile are empty placeholder
# files, and PATH is rebuilt from that sandbox so the host's real tools are
# unreachable. The suite NEVER opens the real KeePassXC, NEVER touches D-Bus,
# and NEVER prints a token: every value below is a literal FAKE-… marker whose
# only job is to be asserted on.
#
# Falsability: bao:auth is the only door to the root token, so the silent
# `|| true` that hid a broken machine-DB path (the bug that turned one daily
# KeePassXC pop-up into one pop-up per command) must fail a case. Each
# diagnostic case asserts the distinguishable reason on stderr using names and
# paths only; the fail-closed cases assert KEEPASSXC_REQUIRE_MACHINE_DB=1
# refuses the secret-tool fallback and leaves stdout empty.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TASK="$REPO_ROOT/mise/tasks/cluster/bao-auth"
BASH_BIN="$(command -v bash)"

SB="$(mktemp -d)" || { echo "suite: mktemp sandbox unusable" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/bin" "$SB/nokp" "$SB/core" "$SB/home"

# Core utils the task may call, pinned as symlinks so the sandbox PATH stays
# hermetic (no /usr/bin fallback can leak the real keepassxc-cli in).
for tool in bash mktemp cat rm; do
  ln -s "$(command -v "$tool")" "$SB/core/$tool"
done

# --------------------------------------------------------------- stubs ----
# `keepassxc-cli` stub: one mode per machine-DB failure the task must name.
cat > "$SB/bin/keepassxc-cli" <<'STUB_KP'
#!/usr/bin/env bash
set -uo pipefail
mode="${FAKE_KP_MODE:-ok}"
sub="${1:-}"
db="${*: -2:1}"
case "$mode" in
  ok)
    if [ "$sub" = "ls" ]; then printf 'openbao root token\n'; exit 0; fi
    printf 'FAKE-KP-TOKEN-1\n'
    ;;
  badauth)
    printf 'Enter password to unlock %s:\n' "$db" >&2
    printf 'Invalid credentials (HMAC mismatch)\n' >&2
    exit 1
    ;;
  noentry)
    if [ "$sub" = "ls" ]; then printf 'some other entry\n'; exit 0; fi
    printf "Could not find entry with path '%s'.\n" "${*: -1}" >&2
    exit 1
    ;;
  emptyattr)
    if [ "$sub" = "ls" ]; then printf 'openbao root token\n'; exit 0; fi
    ;;
  crash)
    if [ "$sub" = "ls" ]; then printf 'boom: unexpected read failure\n' >&2; exit 5; fi
    printf 'boom\n' >&2; exit 5
    ;;
esac
exit 0
STUB_KP
chmod +x "$SB/bin/keepassxc-cli"

# `secret-tool` stub: the D-Bus fallback, the path that prompts per call.
cat > "$SB/bin/secret-tool" <<'STUB_ST'
#!/usr/bin/env bash
set -uo pipefail
if [ -n "${FAKE_ST_LOG:-}" ]; then printf '%s\n' "$*" >> "$FAKE_ST_LOG"; fi
case "${FAKE_ST_MODE:-ok}" in
  ok) printf 'FAKE-ST-TOKEN-1\n'; exit 0 ;;
  fail) printf 'no such secret\n' >&2; exit 1 ;;
esac
STUB_ST
chmod +x "$SB/bin/secret-tool"

# Same secret-tool, no keepassxc-cli, for the "CLI absent" case.
cp "$SB/bin/secret-tool" "$SB/nokp/secret-tool"

: > "$SB/machine.kdbx"
: > "$SB/machine.keyx"

# ---------------------------------------------------------- assertions ----
PASSED=0
FAILED=0
pass() { PASSED=$((PASSED + 1)); printf 'PASS  %s\n' "$1"; }
fail() { FAILED=$((FAILED + 1)); printf 'FAIL  %s — %s\n' "$1" "${2:-}"; }

expect_rc() { # label want
  if [ "$RC" -eq "$2" ]; then pass "$1"; else fail "$1" "want exit $2, got $RC"; fi
}
expect_eq() { # label want
  if [ "$2" = "$OUT" ]; then pass "$1"; else fail "$1" "want stdout [$2], got [$OUT]"; fi
}
expect_stdout_empty() {
  if [ -z "$OUT" ]; then pass "$1"; else fail "$1" "want empty stdout, got [$OUT]"; fi
}
expect_stderr_empty() {
  if [ -z "$ERR" ]; then pass "$1"; else fail "$1" "want empty stderr, got [$ERR]"; fi
}
expect_stderr_has() { # label needle
  case "$ERR" in *"$2"*) pass "$1" ;; *) fail "$1" "stderr missing [$2]; got [$ERR]" ;; esac
}
expect_stderr_lacks() { # label needle
  case "$ERR" in *"$2"*) fail "$1" "stderr leaked [$2]" ;; *) pass "$1" ;; esac
}
expect_fallback_calls() { # label want
  if [ "$ST_CALLS" -eq "$2" ]; then pass "$1"; else fail "$1" "want $2 secret-tool call(s), got $ST_CALLS"; fi
}
expect_no_value_leak() { # label
  expect_stderr_lacks "$1: no keepassxc value on stderr" 'FAKE-KP-TOKEN-1'
  expect_stderr_lacks "$1: no secret-tool value on stderr" 'FAKE-ST-TOKEN-1'
  case "$OUT" in
    *bao-auth:*|*Warning:*|*"Error:"*) fail "$1: diagnostics stayed off stdout" "stdout [$OUT]" ;;
    *) pass "$1: diagnostics stayed off stdout" ;;
  esac
}

RC=0
OUT=""
ERR=""
ST_CALLS=0
KP_MODE=ok
ST_MODE=ok
DB_PATH="$SB/machine.kdbx"
KEY_PATH="$SB/machine.keyx"
CLI_PATH="$SB/bin:$SB/core"

reset_modes() {
  KP_MODE=ok
  ST_MODE=ok
  DB_PATH="$SB/machine.kdbx"
  KEY_PATH="$SB/machine.keyx"
  CLI_PATH="$SB/bin:$SB/core"
}

run_task() { # run_task [VAR=value ...]
  : > "$SB/st.log"
  RC=0
  env -i \
    PATH="$CLI_PATH" \
    HOME="$SB/home" \
    FAKE_KP_MODE="$KP_MODE" \
    FAKE_ST_MODE="$ST_MODE" \
    FAKE_ST_LOG="$SB/st.log" \
    KEEPASSXC_MACHINE_DB="$DB_PATH" \
    KEEPASSXC_MACHINE_KEYFILE="$KEY_PATH" \
    "$@" \
    "$BASH_BIN" "$TASK" > "$SB/out" 2> "$SB/err" || RC=$?
  OUT="$(cat "$SB/out")"
  ERR="$(cat "$SB/err")"
  ST_CALLS="$(wc -l < "$SB/st.log" | tr -d ' ')"
}

EXPORT_KP="export BAO_TOKEN='FAKE-KP-TOKEN-1' VAULT_TOKEN='FAKE-KP-TOKEN-1'"
EXPORT_ST="export BAO_TOKEN='FAKE-ST-TOKEN-1' VAULT_TOKEN='FAKE-ST-TOKEN-1'"

# ------------------------------------------------------------- cases ----
# Happy path: the keyfile-only machine DB answers, so the task stays silent on
# stderr, never calls secret-tool, and prints exactly the export line.
reset_modes
run_task
expect_rc "happy path: exits 0" 0
expect_eq "happy path: exports the machine-DB token" "$EXPORT_KP"
expect_stderr_empty "happy path: no warning, no hint (not a tty)"
expect_fallback_calls "happy path: never calls secret-tool" 0
expect_no_value_leak "happy path"

# Happy path under the fail-closed knob: the knob governs the fallback only.
reset_modes
run_task KEEPASSXC_REQUIRE_MACHINE_DB=1
expect_rc "knob + working machine DB: exits 0" 0
expect_eq "knob + working machine DB: exports identically" "$EXPORT_KP"
expect_stderr_empty "knob + working machine DB: silent"
expect_fallback_calls "knob + working machine DB: no secret-tool call" 0
expect_no_value_leak "knob + working machine DB"

# Credentials rejected (the measured bug): keyfile alone cannot open a
# password-protected DB. Without the knob this degrades — loudly.
reset_modes
KP_MODE=badauth
run_task
expect_rc "bad credentials: degrades with exit 0" 0
expect_eq "bad credentials: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "bad credentials: names the rejected composite key" "machine DB rejected keyfile-only credentials"
expect_stderr_has "bad credentials: names the DB path" "$SB/machine.kdbx"
expect_stderr_has "bad credentials: names the keyfile path" "$SB/machine.keyx"
expect_stderr_has "bad credentials: warns about the fallback" "warning: falling back to secret-tool"
expect_stderr_has "bad credentials: names the fail-closed knob" "KEEPASSXC_REQUIRE_MACHINE_DB=1"
expect_fallback_calls "bad credentials: calls secret-tool once" 1
expect_no_value_leak "bad credentials"

# Same failure under KEEPASSXC_REQUIRE_MACHINE_DB=1: fail closed, no token.
reset_modes
KP_MODE=badauth
run_task KEEPASSXC_REQUIRE_MACHINE_DB=1
expect_rc "fail-closed: exits 1" 1
expect_stdout_empty "fail-closed: prints no export"
expect_stderr_has "fail-closed: still names the reason" "machine DB rejected keyfile-only credentials"
expect_stderr_has "fail-closed: says the fallback is forbidden" "forbids the secret-tool fallback"
expect_fallback_calls "fail-closed: never calls secret-tool" 0
expect_no_value_leak "fail-closed"

# The knob is exactly "1"; any other value keeps today's degradation.
reset_modes
KP_MODE=badauth
run_task KEEPASSXC_REQUIRE_MACHINE_DB=0
expect_rc "knob=0: degrades with exit 0" 0
expect_eq "knob=0: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "knob=0: still warns" "warning: falling back to secret-tool"
expect_fallback_calls "knob=0: calls secret-tool once" 1
expect_no_value_leak "knob=0"

# DB opens but the entry is absent: distinguishable from bad credentials.
reset_modes
KP_MODE=noentry
run_task
expect_rc "entry absent: degrades with exit 0" 0
expect_eq "entry absent: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "entry absent: says the entry is missing" "entry not found: 'openbao root token'"
expect_stderr_has "entry absent: names the DB" "$SB/machine.kdbx"
expect_stderr_lacks "entry absent: does not blame credentials" "rejected keyfile-only credentials"
expect_no_value_leak "entry absent"

# Entry present, Password attribute unreadable/empty.
reset_modes
KP_MODE=emptyattr
run_task
expect_rc "empty attribute: degrades with exit 0" 0
expect_eq "empty attribute: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "empty attribute: names the missing Password attribute" "has no readable Password attribute"
expect_no_value_leak "empty attribute"

# Generic keepassxc-cli failure: a reason, not a swallowed exit status.
reset_modes
KP_MODE=crash
run_task
expect_rc "generic failure: degrades with exit 0" 0
expect_eq "generic failure: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "generic failure: names the unreadable DB" "keepassxc-cli could not read machine DB"
expect_stderr_has "generic failure: names the DB path" "$SB/machine.kdbx"
expect_no_value_leak "generic failure"

# DB file absent.
reset_modes
DB_PATH="$SB/absent.kdbx"
run_task
expect_rc "DB absent: degrades with exit 0" 0
expect_eq "DB absent: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "DB absent: names the DB path" "machine DB missing or unreadable: $SB/absent.kdbx"
expect_no_value_leak "DB absent"

# Keyfile absent.
reset_modes
KEY_PATH="$SB/absent.keyx"
run_task
expect_rc "keyfile absent: degrades with exit 0" 0
expect_eq "keyfile absent: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "keyfile absent: names the keyfile path" "machine keyfile missing or unreadable: $SB/absent.keyx"
expect_no_value_leak "keyfile absent"

# keepassxc-cli absent from PATH.
reset_modes
CLI_PATH="$SB/nokp:$SB/core"
run_task
expect_rc "CLI absent: degrades with exit 0" 0
expect_eq "CLI absent: falls back to secret-tool" "$EXPORT_ST"
expect_stderr_has "CLI absent: names the missing binary" "keepassxc-cli not found on PATH"
expect_no_value_leak "CLI absent"

# Fail-closed also covers the skip cases (CLI absent is a broken machine-DB
# path, not an excuse to prompt).
reset_modes
CLI_PATH="$SB/nokp:$SB/core"
run_task KEEPASSXC_REQUIRE_MACHINE_DB=1
expect_rc "CLI absent + knob: exits 1" 1
expect_stdout_empty "CLI absent + knob: prints no export"
expect_stderr_has "CLI absent + knob: names the missing binary" "keepassxc-cli not found on PATH"
expect_fallback_calls "CLI absent + knob: never calls secret-tool" 0
expect_no_value_leak "CLI absent + knob"

# PRESERVE: when both paths fail the pre-existing error stays exactly as it was.
reset_modes
KP_MODE=badauth
ST_MODE=fail
run_task
expect_rc "both paths fail: exits 1" 1
expect_stdout_empty "both paths fail: prints no export"
expect_stderr_has "both paths fail: keeps the historical message" "Error: failed to fetch 'openbao root token' from KeePassXC."
expect_no_value_leak "both paths fail"

# ------------------------------------------------------------- summary ----
printf '\n%s passed, %s failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ] || exit 1
