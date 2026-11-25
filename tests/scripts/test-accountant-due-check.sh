#!/usr/bin/env bash
# tests/scripts/test-accountant-due-check.sh — synthetic fixtures only for
# scripts/accountant-due-check.sh. No real ledger, rules, PII, amount, token,
# topic, cluster access or network is used or printed.
set -uo pipefail

REPO="$(pwd)"
SCRIPT="$REPO/scripts/accountant-due-check.sh"
PASS=0
FAIL=0
WORK="$(mktemp -d)"
FIX="$WORK/fixtures"
mkdir -p "$FIX"
OUT="$WORK/stdout"
ERR="$WORK/stderr"
trap 'rm -rf -- "$WORK"' EXIT

ok()  { PASS=$((PASS + 1)); printf '  ok: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL: %s\n' "$1"; }

line_present() {
  local haystack="$1" expected="$2" line
  while IFS= read -r line; do
    if [ "$line" = "$expected" ]; then return 0; fi
  done <<< "$haystack"
  return 1
}

text_present() {
  local haystack="$1" needle="$2"
  [[ "$haystack" == *"$needle"* ]]
}

expect_line() {
  if line_present "$1" "$2"; then ok "$3"; else bad "$3 (missing exact line: $2)"; fi
}

expect_no_text() {
  if text_present "$1" "$2"; then bad "$3 (leaked: $2)"; else ok "$3"; fi
}

expect_empty() {
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (non-empty)"; fi
}

run_cli() { # $1 = description, $2 = expected exit, rest = CLI args
  local desc="$1" want="$2" got=0
  shift 2
  : > "$OUT"
  : > "$ERR"
  bash "$SCRIPT" "$@" >"$OUT" 2>"$ERR" || got=$?
  LAST_OUT="$(<"$OUT")"
  LAST_ERR="$(<"$ERR")"
  if [ "$got" -eq "$want" ]; then
    ok "$desc (exit $got)"
  else
    bad "$desc (want exit $want, got $got)"
  fi
}

assert_no_leak() { # $1 = description
  local desc="$1" needle
  local -a needles=(
    'SYNTH_POINTER_LEAK_9182'
    'SYNTH_POINTER_LEAK_9183'
    'SYNTH_SUMMARY_LEAK_9301'
    'SYNTH_VALUE_LEAK_9401'
    'synth-event-9402'
  )
  for needle in "${needles[@]}"; do
    expect_no_text "$LAST_OUT" "$needle" "$desc stdout hides $needle"
    expect_no_text "$LAST_ERR" "$needle" "$desc stderr hides $needle"
  done
}

snapshot() { # byte-level view of every fixture file, for side-effect checks
  (cd "$FIX" && find . -type f -print | LC_ALL=C sort | while IFS= read -r file; do
    printf '%s ' "$file"
    sha256sum "$file" | cut -d' ' -f1
  done)
}

refuse_case() { # $1 = description, rest = CLI args
  local desc="$1" before after
  shift
  before="$(snapshot)"
  run_cli "$desc" 2 "$@"
  after="$(snapshot)"
  if [ "$before" = "$after" ]; then
    ok "$desc left fixtures byte-identical"
  else
    bad "$desc changed fixture state"
  fi
  expect_empty "$LAST_OUT" "$desc writes no stdout"
  if text_present "$LAST_ERR" 'publish requires separate per-operation authorization'; then
    ok "$desc states the authorization boundary"
  else
    bad "$desc missing authorization message"
  fi
  assert_no_leak "$desc"
}

# Synthetic rules and ledger. Every value here is fabricated; the pointer and
# summary tokens exist only to prove they never reach stdout or stderr.
python3 - "$FIX" <<'PY'
import json
import os
import sys

root = sys.argv[1]

rules = {
    "meta": {
        "status": "SYNTH_RULES_STATUS",
        "derived_on": "2026-02-01",
        "raw_source_files": [{"path": "synthetic/source", "sha256": "SYNTH_HASH_ONLY"}],
    },
    "recategorizacion": {"months": [2, 8], "day": 5, "window_months": 12},
}
with open(os.path.join(root, "rules.json"), "w", encoding="utf-8") as handle:
    json.dump(rules, handle)

with open(os.path.join(root, "rules-broken.json"), "w", encoding="utf-8") as handle:
    handle.write('{"meta": {"status": "SYNTH_RULES_STATUS",')

invalid = {
    "meta": {"status": "SYNTH_RULES_STATUS", "derived_on": "2026-02-01"},
    "recategorizacion": {"months": [2]},
}
with open(os.path.join(root, "rules-invalid.json"), "w", encoding="utf-8") as handle:
    json.dump(invalid, handle)

base = {
    "id": "synth-event-9402",
    "ts": "2026-11-22T00:00:00Z",
    "kind": "intake_seen",
    "source_pointer": "~/finances/private/SYNTH_POINTER_LEAK_9182.json",
    "status": "pending",
    "summary": "SYNTH_SUMMARY_LEAK_9301 SYNTH_VALUE_LEAK_9401",
}
future = dict(
    base,
    id="synth-event-9403",
    kind="vep_due",
    source_pointer="~/finances/private/SYNTH_POINTER_LEAK_9183.json",
    status="candidate",
    due_date="2026-03-01",
)
due = dict(
    base,
    id="synth-event-9404",
    kind="vep_due",
    source_pointer="~/finances/private/SYNTH_POINTER_LEAK_9183.json",
    status="pending",
    due_date="2026-02-03",
)


def write_ledger(name, events):
    with open(os.path.join(root, name), "w", encoding="utf-8") as handle:
        for event in events:
            handle.write(json.dumps(event, separators=(",", ":"), ensure_ascii=False) + "\n")


write_ledger("ledger-no-due.jsonl", [base, future])
write_ledger("ledger-vep.jsonl", [base, due])
PY

RULES="$FIX/rules.json"
NO_DUE="$FIX/ledger-no-due.jsonl"
VEP="$FIX/ledger-vep.jsonl"

# --- no due items: exit 0, report-only markers and NO_DUE_ITEMS ---
run_cli "no-due check" 0 check --ledger "$NO_DUE" --rules "$RULES" --asof 2026-02-06
expect_line "$LAST_OUT" "MODE: REPORT_ONLY" "no-due prints MODE: REPORT_ONLY"
expect_line "$LAST_OUT" "RULES: SYNTH_RULES_STATUS 2026-02-01" "no-due prints RULES status/date"
expect_line "$LAST_OUT" "NO_DUE_ITEMS" "no-due prints NO_DUE_ITEMS"
expect_no_text "$LAST_OUT" "DUE " "no-due prints no DUE line"
assert_no_leak "no-due check"

# --- recategorizacion on the rule day: exit 3 and a dated due line ---
run_cli "recategorizacion day" 3 check --ledger "$NO_DUE" --rules "$RULES" --asof 2026-02-05
expect_line "$LAST_OUT" "MODE: REPORT_ONLY" "recategorizacion prints MODE: REPORT_ONLY"
expect_line "$LAST_OUT" "RULES: SYNTH_RULES_STATUS 2026-02-01" "recategorizacion prints RULES status/date"
expect_line "$LAST_OUT" "DUE recategorizacion 2026-02-05" "recategorizacion prints its exact due date"
expect_no_text "$LAST_OUT" "NO_DUE_ITEMS" "recategorizacion suppresses NO_DUE_ITEMS"
assert_no_leak "recategorizacion day"

# --- ledger event due on or before asof: exit 3, kind only ---
run_cli "due ledger event" 3 check --ledger "$VEP" --rules "$RULES" --asof 2026-02-10
expect_line "$LAST_OUT" "MODE: REPORT_ONLY" "ledger event prints MODE: REPORT_ONLY"
expect_line "$LAST_OUT" "RULES: SYNTH_RULES_STATUS 2026-02-01" "ledger event prints RULES status/date"
expect_line "$LAST_OUT" "DUE event vep_due" "ledger event prints its kind only"
expect_no_text "$LAST_OUT" "NO_DUE_ITEMS" "ledger event suppresses NO_DUE_ITEMS"
assert_no_leak "due ledger event"

# --- quiet keeps the mandatory lines and exit code, drops the empty report ---
run_cli "quiet no-due check" 0 check --ledger "$NO_DUE" --rules "$RULES" --asof 2026-02-06 --quiet
expect_line "$LAST_OUT" "MODE: REPORT_ONLY" "quiet keeps MODE: REPORT_ONLY"
expect_line "$LAST_OUT" "RULES: SYNTH_RULES_STATUS 2026-02-01" "quiet keeps RULES status/date"
expect_no_text "$LAST_OUT" "NO_DUE_ITEMS" "quiet omits NO_DUE_ITEMS"
assert_no_leak "quiet no-due check"

# --- publish surface: refused before any input is read, no side effects ---
refuse_case "--notify refused" check --ledger "$NO_DUE" --rules "$RULES" --asof 2026-02-06 --notify
refuse_case "--publish refused" check --ledger "$NO_DUE" --rules "$RULES" --asof 2026-02-06 --publish
refuse_case "--topic refused" check --ledger "$NO_DUE" --rules "$RULES" --asof 2026-02-06 --topic athanor-services
refuse_case "top-level --publish refused" --publish

# --- malformed rules: generic exit 2, no report, no leaked values ---
run_cli "malformed rules JSON" 2 check --ledger "$NO_DUE" --rules "$FIX/rules-broken.json" --asof 2026-02-06
expect_empty "$LAST_OUT" "malformed rules writes no stdout"
expect_line "$LAST_ERR" "ERROR: invalid rules" "malformed rules uses generic stderr"
assert_no_leak "malformed rules JSON"

run_cli "structurally invalid rules" 2 check --ledger "$NO_DUE" --rules "$FIX/rules-invalid.json" --asof 2026-02-06
expect_empty "$LAST_OUT" "invalid rules writes no stdout"
expect_line "$LAST_ERR" "ERROR: invalid rules" "invalid rules uses generic stderr"
assert_no_leak "structurally invalid rules"

# --- usage and IO stay generic ---
run_cli "missing --asof refused" 2 check --ledger "$NO_DUE" --rules "$RULES"
expect_empty "$LAST_OUT" "usage error writes no stdout"
run_cli "unreadable ledger refused" 2 check --ledger "$FIX/absent.jsonl" --rules "$RULES" --asof 2026-02-06
expect_empty "$LAST_OUT" "IO error writes no stdout"

# --- the mise entrypoint is discoverable without running it ---
if mise task ls 2>/dev/null | grep -qF 'finance:due-check'; then
  ok "mise task ls resolves finance:due-check"
else
  bad "mise task ls does not resolve finance:due-check"
fi

printf 'RESULT: %d failed, %d passed\n' "$FAIL" "$PASS"
[ "$FAIL" -eq 0 ]
