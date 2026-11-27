#!/usr/bin/env bash
# test-sync-listening-log.sh — stubbed-source test, no live ABS, no vault writes.
#   green→green silent in --cron; transition→loud once; unreachable→exit 2.
set -euo pipefail
cd "$(dirname "$0")/../.."

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/vault"
export LISTENING_LOG_STATE_FILE="$T/state" VAULT_LOG="$T/vault/listening-log.md"

# Stub curl: /api/authorize returns 2 progress entries; /api/items/* a title.
cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in
  *"/api/authorize") cat "$FIX/auth.json"; exit 0 ;;
  *"/api/items/"*) printf '{"media":{"metadata":{"title":"Stub Show"}}}\n'; exit 0 ;;
esac; done
exit 22
EOF
chmod +x "$T/bin/curl"
export PATH="$T/bin:$PATH" FIX="$T"

cat > "$T/auth.json" <<'EOF'
{"user":{"mediaProgress":[
  {"libraryItemId":"li_1","episodeId":null,"progress":0.33,"lastUpdate":1000,"isFinished":false},
  {"libraryItemId":"li_2","episodeId":"ep_9","progress":1.0,"lastUpdate":2000,"isFinished":true}
]}}
EOF

export ABS_TOKEN=test-token ABS_URL=https://stub.invalid
out1="$(./scripts/sync-listening-log.sh --cron)"; rc1=$?
[ "$rc1" -eq 0 ] || { echo "FAIL: first run rc=$rc1"; exit 1; }
echo "$out1" | grep -q "2 new entries" || { echo "FAIL: transition not loud once"; printf '%s\n' "$out1"; exit 1; }
[ "$(wc -l < "$T/vault/listening-log.md")" -eq 2 ] || { echo "FAIL: log lines != 2"; exit 1; }

out2="$(./scripts/sync-listening-log.sh --cron)"; rc2=$?
[ "$rc2" -eq 0 ] || { echo "FAIL: second run rc=$rc2"; exit 1; }
[ -z "$out2" ] || { echo "FAIL: steady state not silent"; printf '%s\n' "$out2"; exit 1; }

# Unreachable source -> exit 2.
cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
exit 7
EOF
chmod +x "$T/bin/curl"
if ./scripts/sync-listening-log.sh --cron >/dev/null 2>&1; then echo "FAIL: unreachable did not exit 2"; exit 1; fi

echo "PASS: sync-listening-log (transition loud once, steady silent, unreachable exit 2)"
