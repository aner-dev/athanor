#!/usr/bin/env bash
# tests/test-check-runner-path.sh — focused restart-delta probe tests.
#
# Convention: `bash tests/test-check-runner-path.sh`.
#
# Offline by construction: kubectl and curl are stubbed via PATH override in a
# per-run mktemp dir (no live cluster, no network). State isolation follows the
# script's CHECK_RUNNER_STATE_FILE env override (one temp file per case).
#
# Three cases, one per spec item:
#   1. restart-delta + Declare-503 in --previous logs -> RECOVERED-RACE with
#      KNOWN-RACE detail (folds into existing RECOVERED-RACE semantics).
#   2. restart-delta + OOMKilled reason (no log access at all) -> distinct
#      OOMKILLED alert, not RECOVERED-RACE.
#   3. steady state (same UID, same restartCount) in --cron -> silent
#      (no stdout) and exit 0.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/check-runner-path.sh"

SB="$(mktemp -d)"
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/bin"

# ---- stub kubectl: answers from $STUB_* env, never touches a cluster ----
cat > "$SB/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
args="$*"
if [[ "$args" == *"get pods"* ]]; then
  if [[ "$args" == *"podIP"* ]]; then
    printf '%s' "${STUB_PODIP:-}"  # empty: skip the conntrack probe
    exit 0
  fi
  # restart-delta jsonpath: uid restartCount lastReason lastExit
  printf '%s %s %s %s' "${STUB_UID:-}" "${STUB_RESTARTS:-}" "${STUB_REASON:-}" "${STUB_EXIT:-}"
  exit 0
fi
if [[ "$args" == *"logs"* ]]; then
  if [[ "$args" == *"--previous"* ]]; then
    printf '%s\n' "${STUB_PREV_LOGS:-}"
    exit 0
  fi
  printf '%s\n' "${STUB_LOGS:-}"  # default clean: no fetch/declare failures
  exit 0
fi
exit 0  # conntrack/identity lookups: empty output
STUB
chmod +x "$SB/bin/kubectl"

# ---- stub curl: healthz always up, pushes recorded, never network ----
cat > "$SB/bin/curl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CURL_LOG:-/dev/null}"
exit 0
STUB
chmod +x "$SB/bin/curl"

export PATH="$SB/bin:$PATH"
export NTFY_URL="https://ntfy.sh/dummy-test-topic"
export CURL_LOG="$SB/curl.log"
: > "$CURL_LOG"

pass=0
check() { # check <label> <needle> <haystack>
  if grep -qF "$2" <<<"$3"; then
    pass=$((pass + 1)); echo "ok: $1"
  else
    echo "FAIL: $1 (missing [$2] in: $3)"; exit 1
  fi
}

# --- case 1: new pod with restarts>0 + Declare-503 -> KNOWN-RACE / RECOVERED-RACE ---
S1="$SB/state1"
printf 'OK\nuid=uid-old\nrestarts=0\n' > "$S1"
export CHECK_RUNNER_STATE_FILE="$S1"
export STUB_UID="uid-new" STUB_RESTARTS="1" STUB_REASON="Error" STUB_EXIT="1"
export STUB_LOGS="polling ok"
export STUB_PREV_LOGS='E1031 fail to invoke Declare: rpc error: code = Unavailable desc = 503 Service Unavailable'
out="$(bash "$SCRIPT" 2>&1)"; rc=$?
[[ "$rc" == 0 ]] || { echo "FAIL: case1 rc=$rc: $out"; exit 1; }
check "case1 race verdict" "RECOVERED-RACE" "$out"
check "case1 known-race detail" "KNOWN-RACE" "$out"
check "case1 state persisted" "RECOVERED-RACE" "$(head -n 1 "$S1")"
check "case1 tracking persisted" "uid=uid-new" "$(cat "$S1")"

# --- case 2: restartCount increase + OOMKilled, no logs -> distinct OOMKILLED ---
S2="$SB/state2"
printf 'OK\nuid=uid-A\nrestarts=2\n' > "$S2"
export CHECK_RUNNER_STATE_FILE="$S2"
export STUB_UID="uid-A" STUB_RESTARTS="3" STUB_REASON="OOMKilled" STUB_EXIT="137"
export STUB_PREV_LOGS=""
out="$(bash "$SCRIPT" 2>&1)"; rc=$?
[[ "$rc" == 0 ]] || { echo "FAIL: case2 rc=$rc: $out"; exit 1; }
check "case2 oom alert" "OOMKILLED" "$out"
if grep -qF "RECOVERED-RACE" <<<"$out"; then
  echo "FAIL: case2 must not fold OOM into RECOVERED-RACE: $out"; exit 1
fi
pass=$((pass + 1)); echo "ok: case2 not folded into race"
check "case2 state persisted" "OOMKILLED" "$(head -n 1 "$S2")"

# --- case 3: steady state in --cron -> silent, exit 0, no push ---
S3="$SB/state3"
printf 'OK\nuid=uid-A\nrestarts=3\n' > "$S3"
export CHECK_RUNNER_STATE_FILE="$S3"
export STUB_UID="uid-A" STUB_RESTARTS="3" STUB_REASON="" STUB_EXIT=""
: > "$CURL_LOG"
out="$(bash "$SCRIPT" --cron 2>&1)"; rc=$?
[[ "$rc" == 0 ]] || { echo "FAIL: case3 rc=$rc: $out"; exit 1; }
[[ -z "$out" ]] || { echo "FAIL: case3 not silent in --cron: $out"; exit 1; }
pass=$((pass + 1)); echo "ok: case3 silent in --cron"
if grep -q "Title:" "$CURL_LOG"; then
  echo "FAIL: case3 pushed on steady state"; exit 1
fi
pass=$((pass + 1)); echo "ok: case3 no push on steady state"

echo "PASS: $pass checks green"
