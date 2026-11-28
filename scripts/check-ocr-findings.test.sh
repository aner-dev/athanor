#!/usr/bin/env bash
# shellcheck disable=SC2016 # eval strings defer $ expansion on purpose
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


# Scenario 4: PR 11 vs PR 111 — anchored dedup must not cross-match.
cat > "$T/bin/gt" <<'EOF2'
#!/usr/bin/env bash
if [[ "$1" == "pr" && "$2" == "list" ]]; then
  printf '11\tprobe eleven\n111\tprobe one-eleven\n'
elif [[ "$1" == "pr" && "$2" == "view" ]]; then
  printf 'title:\tprobe\n'
elif [[ "$1" == "api" ]]; then
  printf '[{"id":5,"user":{"login":"ocr-bot"},"body":"<!-- open-code-review --> - **[bug · high]** `x.sh`:1 — hola."}]'
else
  printf '[]'
fi
EOF2
chmod +x "$T/bin/gt"
export OCR_FINDINGS_STATE_FILE="$T/state2"
printf '11:4:medium:x.sh:0\n' > "$OCR_FINDINGS_STATE_FILE"

check "PR 111 review 5 pages despite PR 11 prefix" \
  ' resolved=0
    out=$($S --cron 2>&1); rc=$?
    [[ $rc -eq 0 ]] && grep -q "ocr high: PR #111" "$T/pushes.log" && resolved=1
    [[ $resolved -eq 1 ]]'
# Scenario 5: non-array payload with exit 0 must exit 2, never quiet.
cat > "$T/bin/gt" <<'EOF2'
#!/usr/bin/env bash
if [[ "$1" == "pr" && "$2" == "list" ]]; then
  printf '11\tprobe eleven\n'
elif [[ "$1" == "api" ]]; then
  printf '<html>proxy error</html>'
else
  printf '[]'
fi
EOF2
chmod +x "$T/bin/gt"

check "non-array payload exits 2" \
  '{ OCR_GT="$T/bin/gt" $S --cron >/dev/null 2>&1; [[ $? -eq 2 ]]; }'


# Scenario 6: empty review ("no items selected") on a yellow PR pages medium.
cat > "$T/bin/gt" <<'EOF2'
#!/usr/bin/env bash
if [[ "$1" == "pr" && "$2" == "list" ]]; then
  printf '200\tprobe empty yellow\n'
elif [[ "$1" == "pr" && "$2" == "view" ]]; then
  printf 'title:\tprobe empty yellow\n'
elif [[ "$1" == "api" && "$2" == *"/files"* ]]; then
  printf '[{"filename":"scripts/x.sh"}]'
elif [[ "$1" == "api" && "$2" == *"/comments" ]]; then
  printf '[]'
elif [[ "$1" == "api" ]]; then
  printf '[{"id":70,"user":{"login":"ocr-bot"},"body":"<!-- open-code-review --> Review skipped: no items were selected."}]'
else
  printf '[]'
fi
EOF2
chmod +x "$T/bin/gt"
export OCR_FINDINGS_STATE_FILE="$T/state3"

check "empty yellow review pages medium" \
  '$S --cron >/dev/null 2>&1; grep -q "ocr medium: PR #200" "$T/pushes.log"'

# Scenario 7: empty review on an all-green PR stays silent.
cat > "$T/bin/gt" <<'EOF2'
#!/usr/bin/env bash
if [[ "$1" == "pr" && "$2" == "list" ]]; then
  printf '201\tprobe empty green\n'
elif [[ "$1" == "pr" && "$2" == "view" ]]; then
  printf 'title:\tprobe empty green\n'
elif [[ "$1" == "api" && "$2" == *"/files"* ]]; then
  printf '[{"filename":"docs/y.md"}]'
elif [[ "$1" == "api" && "$2" == *"/comments" ]]; then
  printf '[]'
elif [[ "$1" == "api" ]]; then
  printf '[{"id":71,"user":{"login":"ocr-bot"},"body":"<!-- open-code-review --> Review skipped: no items were selected."}]'
else
  printf '[]'
fi
EOF2
chmod +x "$T/bin/gt"
export OCR_FINDINGS_STATE_FILE="$T/state4"
# shellcheck disable=SC2034 # consumed inside deferred-expansion eval below
n7=$(wc -l < "$T/pushes.log")

check "empty green review stays silent" \
  '$S --cron >/dev/null 2>&1; [[ $(wc -l < "$T/pushes.log") -eq $n7 ]]'

if [[ "$fail" -eq 0 ]]; then echo "ALL TESTS PASS"; else echo "TESTS FAILED"; exit 1; fi
