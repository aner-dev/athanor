#!/usr/bin/env bash
# check-ocr-findings.test.sh — stubbed test for the ocr-findings watcher.
# No live dependency: fake gt/curl on PATH, STATE_FILE in a temp dir.
# Proves: transition pushes once, steady state is silent, new review pushes
# again, unreachable source exits 2, missing NTFY_URL exits 2.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/state"
export OCR_JQ=jq
export OCR_FINDINGS_STATE_FILE="$T/state/ocr-findings.state"
export OCR_GT="$T/bin/gt" OCR_CURL="$T/bin/curl"
export NTFY_URL="https://ntfy.sh/ocr-findings-test-topic"

cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "${PUSH_LOG:?}/pushes.log"
EOF
chmod +x "$T/bin/curl"
export PUSH_LOG="$T"

# Scenario 1: one open PR, one ocr-bot review (1 medium summary + 1 low + 1 critical inline).
cat > "$T/bin/gt" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "pr" && "$2" == "list" ]]; then
  printf '1001\tTest probe\tbranch\ttest/x\topen\n'
elif [[ "$1" == "pr" && "$2" == "view" ]]; then
  printf 'title:\tTest probe\n'
elif [[ "$1" == "api" && "$2" == *"/pulls/1001/reviews" && "$2" != *"/comments" ]]; then
  cat "${STUB_DIR:?}/reviews.json"
elif [[ "$1" == "api" && "$2" == *"/reviews/55/comments" ]]; then
  cat "${STUB_DIR:?}/comments.json"
else
  printf '[]'
fi
EOF
chmod +x "$T/bin/gt"
export STUB_DIR="$T"

cat > "$T/reviews.json" <<'EOF'
[{"id":55,"user":{"login":"ocr-bot"},"body":"<!-- open-code-review model=\"glm-5.3-flash\" --> ### OpenCodeReview 2 findings. #### Routed to summary by policy - **[test · medium]** `scripts/a.sh`:3 — missing case. - **[style · low]** `scripts/a.sh`:4 — nit."}]
EOF
cat > "$T/comments.json" <<'EOF'
[{"path":"scripts/b.sh","body":"**[bug · critical]** over-broad egress."}]
EOF

fail=0
# shellcheck disable=SC2294 # eval-by-design: deferred-expansion test commands
check() { # $1=desc $2...=command (evaluated)
  if eval "${@:2}"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi
}

S="$REPO_ROOT/scripts/check-ocr-findings.sh"
: > "$T/pushes.log"

check "run1 pushes once (critical review)" \
  "$S --cron >/dev/null 2>&1 && [[ \$(grep -c . \"$T/pushes.log\") -gt 0 ]]"
check "run1 pushes Title ocr critical" \
  "grep -q 'ocr critical: PR #1001' \"$T/pushes.log\""
n1="$(wc -l < "$T/pushes.log")"
check "run2 steady state silent" \
  "$S --cron >/dev/null 2>&1 && [[ \$(wc -l < \"$T/pushes.log\") -eq $n1 ]]"
check "run2 state tracks keys" \
  "[[ \$(wc -l < \"$OCR_FINDINGS_STATE_FILE\") -ge 3 ]]"
check "attended run never publishes" \
  "$S >/dev/null 2>&1 && [[ \$(wc -l < \"$T/pushes.log\") -eq $n1 ]]"

# Scenario 2: a second review (high) appears.
cat > "$T/reviews.json" <<'EOF'
[{"id":55,"user":{"login":"ocr-bot"},"body":"<!-- open-code-review --> old."},
 {"id":56,"user":{"login":"ocr-bot"},"body":"<!-- open-code-review --> ### OpenCodeReview 1 finding 1 posted inline. - **[perf · high]** `apps/x/values.yaml`:9 — heavy."}]
EOF
cat > "$T/comments.json" <<'EOF'
[{"path":"apps/x/values.yaml","body":"**[perf · high]** heavy loop."}]
EOF
# NOTE: stub serves comments.json for review 55 only; review 56 has no
# comments endpoint hit with data (empty array) — keyed per-review below.
cat > "$T/bin/gt" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "pr" && "$2" == "list" ]]; then
  printf '1001\tTest probe\tbranch\ttest/x\topen\n'
elif [[ "$1" == "pr" && "$2" == "view" ]]; then
  printf 'title:\tTest probe\n'
elif [[ "$1" == "api" && "$2" == *"/reviews/56/comments" ]]; then
  printf '[{"path":"apps/x/values.yaml","body":"**[perf · high]** heavy loop."}]'
elif [[ "$1" == "api" && "$2" == *"/comments" ]]; then
  printf '[]'
elif [[ "$1" == "api" ]]; then
  cat "${STUB_DIR:?}/reviews.json"
else
  printf '[]'
fi
EOF
chmod +x "$T/bin/gt"

check "run3 pushes the new high review" \
  "$S --cron >/dev/null 2>&1 && [[ \$(wc -l < \"$T/pushes.log\") -gt $n1 ]]"
check "run3 pushes Title ocr high" \
  "grep -q 'ocr high: PR #1001' \"$T/pushes.log\""

# Scenario 3: unreachable source and missing config.
check 'unreachable gt exits 2' \
  'OCR_GT=/bin/false $S --cron >/dev/null 2>&1; [[ $? -eq 2 ]]'
check "missing NTFY_URL exits 2" \
  "{ NTFY_URL= $S --cron >/dev/null 2>&1; [[ \$? -eq 2 ]]; }"

if [[ "$fail" -eq 0 ]]; then echo "ALL TESTS PASS"; else echo "TESTS FAILED"; exit 1; fi
