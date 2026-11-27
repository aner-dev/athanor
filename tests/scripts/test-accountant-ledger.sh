#!/usr/bin/env bash
# tests/scripts/test-accountant-ledger.sh — synthetic fixtures only for
# scripts/accountant-ledger.sh. No real financial values, no network, no secrets.
set -euo pipefail

SCRIPT="scripts/accountant-ledger.sh"
PASS=0
FAIL=0
LAST_OUT=""

ok()  { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

REPO="$(pwd)"
if [ ! -f "$REPO/$SCRIPT" ]; then
  bad "script missing at $SCRIPT"
  echo "RESULT: $FAIL failed, $PASS passed"
  exit 1
fi

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT
export ACCOUNTANT_LEDGER_TEST=1

check_exit() { # $1 = description, $2 = expected exit, $3 = actual exit
  if [ "$3" -eq "$2" ]; then
    ok "$1 (exit $3)"
  else
    bad "$1 (want exit $2, got $3)"
  fi
}

run_cli() { # $1 = description, $2 = expected exit, rest = CLI args
  local desc="$1" want="$2" got=0
  shift 2
  LAST_OUT="$(bash "$REPO/$SCRIPT" "$@" 2>&1)" || got=$?
  check_exit "$desc" "$want" "$got"
}

run_no_override() { # same, but with the test env override removed
  local desc="$1" want="$2" got=0
  shift 2
  LAST_OUT="$(env -u ACCOUNTANT_LEDGER_TEST bash "$REPO/$SCRIPT" "$@" 2>&1)" || got=$?
  check_exit "$desc" "$want" "$got"
}

expect_line() { # $1 = output, $2 = exact line, $3 = description
  if printf '%s\n' "$1" | grep -qFx -- "$2"; then ok "$3"; else bad "$3"; fi
}

expect_no_text() { # $1 = output, $2 = forbidden substring, $3 = description
  if printf '%s\n' "$1" | grep -qF -- "$2"; then bad "$3 (leaked)"; else ok "$3"; fi
}

state_hash() { sha256sum "$1" | awk '{print $1}'; }

# Synthetic event builder: key=value patches the value-free base event;
# the literal <absent> removes a key. Only synthetic values are used here.
write_event() { # $1 = output path, rest = key=value patches
  python3 - "$1" "${@:2}" <<'PY'
import json
import sys

out = sys.argv[1]
event = {
    "id": "synth-0001",
    "ts": "2026-11-22T12:34:56Z",
    "kind": "intake_seen",
    "source_pointer": "~/finances/intake/synthetic.json",
    "status": "pending",
    "summary": "synthetic intake reviewed",
}
for item in sys.argv[2:]:
    key, value = item.split("=", 1)
    if value == "<absent>":
        event.pop(key, None)
    else:
        event[key] = value
with open(out, "w", encoding="utf-8") as handle:
    json.dump(event, handle)
PY
}

LEDGER_DIR="$FIX/finances/ledger"
LEDGER_FILE="$LEDGER_DIR/events.jsonl"
EVENT="$FIX/event.json"
OUTSIDE="$FIX/outside/state"

# --- usage and command dispatch ---
run_cli "help succeeds" 0 --help
expect_no_text "$LAST_OUT" "$FIX" "help hides paths"
run_cli "missing subcommand is usage error" 2
run_cli "unknown subcommand is usage error" 2 frobnicate
expect_no_text "$LAST_OUT" "frobnicate" "unknown command error is generic"
run_cli "init without --ledger is usage error" 2 init
run_cli "append without --event is usage error" 2 append --ledger "$LEDGER_DIR"

# --- path gate: /finances/ required unless the test override is set ---
run_no_override "outside ledger refused" 2 init --ledger "$OUTSIDE"
if [ ! -e "$OUTSIDE" ]; then ok "refused init wrote nothing"; else bad "refused init wrote state"; fi
write_event "$EVENT"
run_no_override "outside append refused" 2 append --ledger "$OUTSIDE" --event "$EVENT"
if [ ! -e "$OUTSIDE" ]; then ok "refused append wrote nothing"; else bad "refused append wrote state"; fi
run_no_override "outside report refused" 2 report --ledger "$OUTSIDE"

# --- init: structure and idempotence ---
run_cli "init creates ledger structure" 0 init --ledger "$LEDGER_DIR"
if [ -d "$LEDGER_DIR" ] && [ -f "$LEDGER_FILE" ]; then ok "init created directory and events.jsonl"; else bad "init structure missing"; fi
if [ ! -s "$LEDGER_FILE" ]; then ok "init starts empty"; else bad "init state not empty"; fi
run_cli "init is idempotent" 0 init --ledger "$LEDGER_DIR"
if [ ! -s "$LEDGER_FILE" ]; then ok "rerun keeps state empty"; else bad "rerun changed state"; fi

# --- append: valid event writes exactly one compact line ---
write_event "$EVENT" id=synth-0001 kind=invoice_issued status=pending summary="synthetic issuance staged"
run_cli "valid append accepted" 0 append --ledger "$LEDGER_DIR" --event "$EVENT"
LINES="$(wc -l < "$LEDGER_FILE")"
if [ "$LINES" -eq 1 ]; then ok "valid append wrote one line"; else bad "valid append lines: $LINES"; fi
if grep -qF -- '", "' "$LEDGER_FILE" || grep -qF -- '": "' "$LEDGER_FILE"; then
  bad "stored line is not compact"
else
  ok "stored line is compact"
fi
ENTRIES="$(find "$LEDGER_DIR" -mindepth 1 -maxdepth 1 -type f | wc -l)"
if [ "$ENTRIES" -eq 1 ]; then ok "append left no scratch files"; else bad "append left scratch files: $ENTRIES"; fi
expect_no_text "$LAST_OUT" "synth-0001" "append output hides id"
expect_no_text "$LAST_OUT" "$LEDGER_DIR" "append output hides path"

# --- append: every rejection is exit 2 and leaves state byte-identical ---
check_rejection() { # $1 = description; event fixture already in $EVENT
  local desc="$1" before after
  before="$(state_hash "$LEDGER_FILE")"
  run_cli "$desc" 2 append --ledger "$LEDGER_DIR" --event "$EVENT"
  after="$(state_hash "$LEDGER_FILE")"
  if [ "$before" = "$after" ]; then ok "$desc left state unchanged"; else bad "$desc changed state"; fi
  expect_no_text "$LAST_OUT" "synth-0001" "$desc output hides id"
  expect_no_text "$LAST_OUT" "$LEDGER_DIR" "$desc output hides path"
}

write_event "$EVENT" kind=not_a_kind
check_rejection "invalid kind enum rejected"
write_event "$EVENT" status=not_a_status
check_rejection "invalid status enum rejected"
write_event "$EVENT" summary="synthetic invoice number 42 staged"
check_rejection "summary with digits rejected"
write_event "$EVENT" summary="CUIT synthetic marker staged"
check_rejection "summary with CUIT-like marker rejected"
write_event "$EVENT" summary="cliente sintetico"
check_rejection "summary with PII marker rejected"
write_event "$EVENT" extra_field=synthetic
check_rejection "unknown field rejected"
write_event "$EVENT" kind="<absent>"
check_rejection "missing required field rejected"
write_event "$EVENT" source_pointer="~/other/synthetic.json"
check_rejection "source pointer outside finances rejected"
write_event "$EVENT" id="SYNTH-0001"
check_rejection "invalid id format rejected"
write_event "$EVENT" ts="not-a-timestamp"
check_rejection "invalid timestamp rejected"

# --- report: counts only, no payload values ---
write_event "$EVENT" id=synth-0002 kind=vep_due status=escalated summary="synthetic deadline staged"
run_cli "second valid append accepted" 0 append --ledger "$LEDGER_DIR" --event "$EVENT"
run_cli "report succeeds" 0 report --ledger "$LEDGER_DIR"
expect_line "$LAST_OUT" "invoice_issued: 1" "report counts invoice_issued"
expect_line "$LAST_OUT" "vep_due: 1" "report counts vep_due"
expect_line "$LAST_OUT" "pending: 1" "report counts pending"
expect_line "$LAST_OUT" "escalated: 1" "report counts escalated"
expect_line "$LAST_OUT" "EVENTS: 2" "report total is exact"
POINTER_NEEDLE='~'
POINTER_NEEDLE="${POINTER_NEEDLE}/finances/intake/synthetic.json"
for needle in synth-0001 synth-0002 2026-11-22T12:34:56Z "$POINTER_NEEDLE" \
              "synthetic issuance staged" "synthetic deadline staged" "synthetic intake reviewed"; do
  expect_no_text "$LAST_OUT" "$needle" "report hides $needle"
done
BAD_LINES="$(printf '%s\n' "$LAST_OUT" | grep -Ev '^(EVENTS: [0-9]+|[a-z0-9_]+: [0-9]+)$' || true)"
if [ -z "$BAD_LINES" ]; then ok "report contains counts only"; else bad "report contains non-count lines"; fi

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
