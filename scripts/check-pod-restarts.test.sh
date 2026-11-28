#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034 # deferred-expansion eval strings below; vars read inside eval
# check-pod-restarts.test.sh — stubbed test for the pod-restart watcher.
# No live dependency: fake kubectl/curl on PATH, state files in a temp dir.
# Proves: green→green silent in --cron, churn/crashloop/absolute page once,
# unreachable kubectl exits 2, missing NTFY_URL exits 2, attended never pushes.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/state"
export STUB_DIR="$T" PUSH_LOG="$T"
export POD_RESTARTS_STATE_FILE="$T/state/a.state"
export POD_RESTARTS_KUBECTL="$T/bin/kubectl"
export POD_RESTARTS_CURL="$T/bin/curl"
export NTFY_URL="https://ntfy.sh/pod-restarts-test-topic"

cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
# One line per push, with embedded newlines folded so wc -l counts pushes.
line="$(printf '%s' "$*" | tr '\r\n\t' '   ')"
printf '%s\n' "$line" >> "${PUSH_LOG:?}/pushes.log"
EOF
chmod +x "$T/bin/curl"

cat > "$T/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
[[ "${STUB_KUBECTL_FAIL:-0}" == "1" ]] && exit 1
cat "${STUB_DIR:?}/pods.json"
EOF
chmod +x "$T/bin/kubectl"
: > "$T/pushes.log"

cat > "$T/green.json" <<'EOF'
{"items":[
  {"metadata":{"namespace":"default","name":"api-1"},"status":{"containerStatuses":[{"name":"api","restartCount":0,"state":{"running":{}}}]}},
  {"metadata":{"namespace":"kube-system","name":"dns-2"},"status":{"containerStatuses":[{"name":"dns","restartCount":1,"state":{"running":{}},"lastState":{"terminated":{"reason":"Completed","exitCode":0}}}]}}
]}
EOF
cat > "$T/churn.json" <<'EOF'
{"items":[
  {"metadata":{"namespace":"default","name":"api-1"},"status":{"containerStatuses":[{"name":"api","restartCount":4,"state":{"running":{}},"lastState":{"terminated":{"reason":"Error","exitCode":1}}}]}},
  {"metadata":{"namespace":"kube-system","name":"dns-2"},"status":{"containerStatuses":[{"name":"dns","restartCount":1,"state":{"running":{}},"lastState":{"terminated":{"reason":"Completed","exitCode":0}}}]}}
]}
EOF
cat > "$T/crash.json" <<'EOF'
{"items":[
  {"metadata":{"namespace":"default","name":"worker-7"},"status":{"containerStatuses":[{"name":"worker","restartCount":2,"state":{"waiting":{"reason":"CrashLoopBackOff"}},"lastState":{"terminated":{"reason":"Error","exitCode":1}}}]}},
  {"metadata":{"namespace":"default","name":"api-1"},"status":{"containerStatuses":[{"name":"api","restartCount":0,"state":{"running":{}}}]}}
]}
EOF
cat > "$T/crash-gone.json" <<'EOF'
{"items":[
  {"metadata":{"namespace":"default","name":"worker-7"},"status":{"containerStatuses":[{"name":"worker","restartCount":2,"state":{"running":{}},"lastState":{"terminated":{"reason":"Error","exitCode":1}}}]}},
  {"metadata":{"namespace":"default","name":"api-1"},"status":{"containerStatuses":[{"name":"api","restartCount":0,"state":{"running":{}}}]}}
]}
EOF
cat > "$T/absolute.json" <<'EOF'
{"items":[
  {"metadata":{"namespace":"default","name":"db-0"},"status":{"containerStatuses":[{"name":"db","restartCount":30,"state":{"running":{}},"lastState":{"terminated":{"reason":"OOMKilled","exitCode":137}}}]}}
]}
EOF

set_pods() { cp "$1" "$T/pods.json"; }
set_pods "$T/green.json"

S="$REPO_ROOT/scripts/check-pod-restarts.sh"
fail=0
check() { # $1=description, $2=command evaluated in this shell
  local desc="$1"; shift
  if eval "$*"; then printf 'PASS: %s\n' "$desc"; else printf 'FAIL: %s\n' "$desc"; fail=1; fi
}
cron_run() { set +e; "$S" --cron > "$T/out" 2>&1; RC=$?; set -e; }
pushes() { wc -l < "$T/pushes.log" | tr -d ' '; }

# --- green / green: no output, no pushes, state is the required 3-field shape ---
check "green run 1 silent in --cron" \
  'cron_run; [[ $RC -eq 0 && ! -s "$T/out" && $(pushes) -eq 0 ]]'
check "green run 2 silent in --cron" \
  'cron_run; [[ $RC -eq 0 && ! -s "$T/out" && $(pushes) -eq 0 ]]'
check "state lines are <ns>/<pod> <restarts> <0|1>" \
  '[[ -f "$POD_RESTARTS_STATE_FILE" ]] && [[ $(wc -l < "$POD_RESTARTS_STATE_FILE") -eq 2 ]] && grep -qE "^default/api-1 [0-9]+ [01]$" "$POD_RESTARTS_STATE_FILE"'

# --- HIGH-CHURN: +4 restarts pages once, then quiet ---
set_pods "$T/churn.json"
before="$(pushes)"
check "churn transition pages once" \
  'cron_run; [[ $RC -eq 0 ]] && [[ $(pushes) -eq $((before + 1)) ]] && grep -q "HIGH-CHURN: default/api-1" "$T/pushes.log" && grep -q "Priority: 3" "$T/pushes.log"'
check "churn push carries metadata only" \
  'grep -q "restarts 0 -> 4" "$T/pushes.log" && grep -q "reason=Error exit=1" "$T/pushes.log"'
check "churn steady state quiet" \
  'cron_run; [[ $RC -eq 0 && $(pushes) -eq $((before + 1)) ]]'
check "attended report never publishes" \
  'set +e; $S >"$T/out" 2>&1; RC=$?; set -e; [[ $RC -eq 0 && $(pushes) -eq $((before + 1)) ]] && grep -q "pod-restarts" "$T/out"'

# --- NEW-CRASHLOOP: entry, steady state, exit, re-entry ---
export POD_RESTARTS_STATE_FILE="$T/state/b.state"
set_pods "$T/crash.json"
before="$(pushes)"
check "crashloop entry pages once at priority 4" \
  'cron_run; [[ $RC -eq 0 ]] && [[ $(pushes) -eq $((before + 1)) ]] && grep -q "NEW-CRASHLOOP: default/worker-7" "$T/pushes.log" && grep -q "Priority: 4" "$T/pushes.log"'
check "crashloop push carries last terminated metadata" \
  'grep -q "restarts ? -> 2" "$T/pushes.log" && grep -q "reason=Error exit=1" "$T/pushes.log"'
check "crashloop steady state quiet" \
  'cron_run; [[ $RC -eq 0 && $(pushes) -eq $((before + 1)) ]]'
set_pods "$T/crash-gone.json"
check "leaving crashloop quiet" \
  'cron_run; [[ $RC -eq 0 && $(pushes) -eq $((before + 1)) ]]'
set_pods "$T/crash.json"
check "crashloop re-entry pages again" \
  'cron_run; [[ $RC -eq 0 ]] && [[ $(pushes) -eq $((before + 2)) ]]'

# --- HIGH-ABSOLUTE: first sighting at 30 pages once, flag recorded ---
export POD_RESTARTS_STATE_FILE="$T/state/c.state"
set_pods "$T/absolute.json"
before="$(pushes)"
check "absolute threshold pages once at priority 3" \
  'cron_run; [[ $RC -eq 0 ]] && [[ $(pushes) -eq $((before + 1)) ]] && grep -q "HIGH-ABSOLUTE: default/db-0" "$T/pushes.log" && grep -q "Priority: 3" "$T/pushes.log"'
check "absolute alerted flag recorded" \
  'grep -q "^default/db-0 30 1$" "$POD_RESTARTS_STATE_FILE"'
check "absolute steady state quiet" \
  'cron_run; [[ $RC -eq 0 && $(pushes) -eq $((before + 1)) ]]'

# --- undetermined source and configuration: exit 2, state untouched ---
snapshot="$(cksum < "$POD_RESTARTS_STATE_FILE" 2>/dev/null || true)"
before="$(pushes)"
export STUB_KUBECTL_FAIL=1
check "unreachable kubectl exits 2, no push, no state change" \
  'cron_run; [[ $RC -eq 2 ]] && [[ $(pushes) -eq $before ]] && [[ $(cksum < "$POD_RESTARTS_STATE_FILE") == "$snapshot" ]]'
unset STUB_KUBECTL_FAIL
check "missing NTFY_URL exits 2" \
  'set +e; NTFY_URL= "$S" --cron >"$T/out" 2>&1; RC=$?; set -e; [[ $RC -eq 2 ]]'
check "non-array kubectl output exits 2" \
  'printf "<html>proxy error</html>" > "$T/pods.json"; cron_run; RC2=$RC; set_pods "$T/green.json"; [[ $RC2 -eq 2 ]]'

if [[ "$fail" -eq 0 ]]; then echo "ALL TESTS PASS"; else echo "TESTS FAILED"; exit 1; fi
