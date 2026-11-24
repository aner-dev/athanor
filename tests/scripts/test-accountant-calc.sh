#!/usr/bin/env bash
# tests/scripts/test-accountant-calc.sh — synthetic-fixture tests for scripts/accountant-calc.sh.
# Nothing real: no CUIT, amount, client, CAE, CBU/CVU, address, credential or network.
set -euo pipefail

SCRIPT="scripts/accountant-calc.sh"
REPO="$(pwd)"
PASS=0
FAIL=0
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

ok()  { PASS=$((PASS + 1)); printf '  ok: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL: %s\n' "$1"; }

OUT="$FIX/stdout"
ERR="$FIX/stderr"
LAST_OUT=""
LAST_ERR=""

SENTINELS=(
  "1357911.11"
  "246802.22"
  "31415926.53"
  "SYNTH_LEAK_JURIS_9001"
  "SYNTH_LEAK_JURIS_9002"
  "SYNTH_LEAK_INTAKE_9003"
)
FIELD_NAMES=(
  "annual_income_12m_ars"
  "monthly_income_ars"
  "iibb_unified"
  "jurisdictions"
  "residence_domicile_stable"
  "missed_deadlines_6m"
  "company_country"
  "payment_currency"
  "evidence_pointer"
)

run_cli() { # $1 = description, $2 = expected exit, rest = CLI args
  local desc="$1" want="$2" got=0
  shift 2
  : > "$OUT"
  : > "$ERR"
  bash "$REPO/$SCRIPT" "$@" >"$OUT" 2>"$ERR" || got=$?
  LAST_OUT="$(cat "$OUT")"
  LAST_ERR="$(cat "$ERR")"
  if [ "$got" -eq "$want" ]; then
    ok "$desc (exit $got)"
  else
    bad "$desc (want exit $want, got $got)"
  fi
}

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
  if line_present "$1" "$2"; then ok "$3"; else bad "$3 (missing exact line)"; fi
}

expect_no_text() {
  if text_present "$1" "$2"; then bad "$3 (unexpected: $2)"; else ok "$3"; fi
}

expect_empty() {
  if [ -z "$1" ]; then ok "$2"; else bad "$2 (non-empty)"; fi
}

last_nonempty_line() {
  local haystack="$1" line last=""
  while IFS= read -r line; do
    if [ -n "$line" ]; then last="$line"; fi
  done <<< "$haystack"
  printf '%s' "$last"
}

assert_no_leak() { # $1 = description
  local desc="$1" needle
  for needle in "${SENTINELS[@]}"; do
    expect_no_text "$LAST_OUT" "$needle" "$desc stdout hides payload sentinel"
    expect_no_text "$LAST_ERR" "$needle" "$desc stderr hides payload sentinel"
  done
  for needle in "${FIELD_NAMES[@]}"; do
    expect_no_text "$LAST_OUT" "$needle" "$desc stdout hides field name"
    expect_no_text "$LAST_ERR" "$needle" "$desc stderr hides field name"
  done
}

# Synthetic rules: fabricated caps, fabricated source-hash labels, no vendored values.
cat > "$FIX/rules.json" <<'JSON'
{
  "meta": {
    "status": "SYNTH_RULES_STATUS",
    "derived_on": "2026-01-02",
    "raw_source_files": [
      {"path": "synthetic/source-alpha", "sha256": "SYNTH_HASH_ALPHA"},
      {"path": "synthetic/source-beta", "sha256": "SYNTH_HASH_BETA"}
    ]
  },
  "monotributo": {
    "annual_income_cap_ars_by_category": {
      "A": "500000.01",
      "B": "1500000.02",
      "C": "2500000.03",
      "D": "3500000.04",
      "E": "4500000.05",
      "F": "5500000.06",
      "G": "6500000.07",
      "H": "7500000.08",
      "I": "8500000.09",
      "J": "9500000.10",
      "K": "9900000.11"
    },
    "category_k": {"monthly_service_quota_ars": "800000.33"}
  },
  "recategorizacion": {"months": [2, 8], "day": 5},
  "iibb": {
    "non_unified_requires_review": true,
    "convenio_multilateral_is_escalation": true
  }
}
JSON

cat > "$FIX/intake.json" <<'JSON'
{
  "intake_id": "synth-intake-001",
  "contract_type": "services",
  "company_country": "SYNTH_LEAK_INTAKE_9003",
  "service_description": "synthetic service concept",
  "payment_currency": "XYZ",
  "payment_date": "2026-01-02",
  "start_date": "2026-01-01",
  "residence_domicile_stable": true,
  "iibb_unified": true,
  "jurisdictions": ["SYNTH_LEAK_JURIS_9001"],
  "evidence_pointer": "~/finances/synthetic/synth-intake-001.json"
}
JSON

cat > "$FIX/payload.json" <<'JSON'
{
  "annual_income_12m_ars": "1357911.11",
  "monthly_income_ars": "246802.22",
  "iibb_unified": true,
  "jurisdictions": ["SYNTH_LEAK_JURIS_9001"],
  "residence_domicile_stable": true,
  "missed_deadlines_6m": 0
}
JSON

cat > "$FIX/payload-above-k.json" <<'JSON'
{
  "annual_income_12m_ars": "31415926.53",
  "monthly_income_ars": "246802.22",
  "iibb_unified": true,
  "jurisdictions": ["SYNTH_LEAK_JURIS_9001"],
  "residence_domicile_stable": true,
  "missed_deadlines_6m": 0
}
JSON

cat > "$FIX/payload-cm.json" <<'JSON'
{
  "annual_income_12m_ars": "1357911.11",
  "monthly_income_ars": "246802.22",
  "iibb_unified": false,
  "jurisdictions": ["SYNTH_LEAK_JURIS_9001", "SYNTH_LEAK_JURIS_9002"],
  "residence_domicile_stable": true,
  "missed_deadlines_6m": 0
}
JSON

cat > "$FIX/payload-residence.json" <<'JSON'
{
  "annual_income_12m_ars": "1357911.11",
  "monthly_income_ars": "246802.22",
  "iibb_unified": true,
  "jurisdictions": ["SYNTH_LEAK_JURIS_9001"],
  "residence_domicile_stable": false,
  "missed_deadlines_6m": 0
}
JSON

cat > "$FIX/payload-deadlines.json" <<'JSON'
{
  "annual_income_12m_ars": "1357911.11",
  "monthly_income_ars": "246802.22",
  "iibb_unified": true,
  "jurisdictions": ["SYNTH_LEAK_JURIS_9001"],
  "residence_domicile_stable": true,
  "missed_deadlines_6m": 2
}
JSON

cat > "$FIX/rules-malformed.json" <<'JSON'
{
  "meta": {
    "derived_on": "2026-01-02",
    "raw_source_files": [{"sha256": "SYNTH_HASH_ALPHA"}]
  },
  "monotributo": {
    "annual_income_cap_ars_by_category": {"A": "500000.01"}
  }
}
JSON

BASE_ARGS=(check --rules "$FIX/rules.json" --payload "$FIX/payload.json" --intake "$FIX/intake.json")

# --- valid case: every status line, exit 0, no values ---
run_cli "valid candidate" 0 "${BASE_ARGS[@]}"
expect_line "$LAST_OUT" "RULES: SYNTH_RULES_STATUS 2026-01-02" "RULES line carries only status/date"
expect_line "$LAST_OUT" "CATEGORY: B" "CATEGORY is a token"
expect_line "$LAST_OUT" "TOPE_K: OK" "TOPE_K is OK"
expect_line "$LAST_OUT" "IIBB: UNIFIED_OK" "IIBB is UNIFIED_OK"
expect_line "$LAST_OUT" "RESIDENCE: STABLE" "RESIDENCE is STABLE"
expect_line "$LAST_OUT" "DEADLINES: OK" "DEADLINES is OK"
expect_line "$LAST_OUT" "RECATEGORIZACION: NOT_DUE" "RECATEGORIZACION defaults to NOT_DUE"
if [ "$(last_nonempty_line "$LAST_OUT")" = "CANDIDATE_ONLY" ]; then
  ok "final line is CANDIDATE_ONLY"
else
  bad "final line is not CANDIDATE_ONLY"
fi
assert_no_leak "valid candidate"

# --- above-K is an escalation trigger ---
run_cli "above-K candidate" 3 check --rules "$FIX/rules.json" \
  --payload "$FIX/payload-above-k.json" --intake "$FIX/intake.json"
expect_line "$LAST_OUT" "CATEGORY: ABOVE_K" "above-K reports ABOVE_K"
assert_no_leak "above-K candidate"

# --- multi-jurisdiction non-unified IIBB escalates ---
run_cli "CM candidate" 3 check --rules "$FIX/rules.json" \
  --payload "$FIX/payload-cm.json" --intake "$FIX/intake.json"
expect_line "$LAST_OUT" "IIBB: CM_ESCALATE" "CM reports CM_ESCALATE"
assert_no_leak "CM candidate"

# --- unstable residence escalates ---
run_cli "unstable residence candidate" 3 check --rules "$FIX/rules.json" \
  --payload "$FIX/payload-residence.json" --intake "$FIX/intake.json"
expect_line "$LAST_OUT" "RESIDENCE: T5_ESCALATE" "unstable residence reports T5_ESCALATE"
assert_no_leak "unstable residence candidate"

# --- two missed deadlines escalate ---
run_cli "missed deadlines candidate" 3 check --rules "$FIX/rules.json" \
  --payload "$FIX/payload-deadlines.json" --intake "$FIX/intake.json"
expect_line "$LAST_OUT" "DEADLINES: T6_ESCALATE" "two missed deadlines report T6_ESCALATE"
assert_no_leak "missed deadlines candidate"

# --- recategorizacion month/day is inclusive ---
run_cli "recategorizacion on the day" 0 "${BASE_ARGS[@]}" --asof 2026-02-05
expect_line "$LAST_OUT" "RECATEGORIZACION: DUE" "asof on rule day is DUE"
assert_no_leak "recategorizacion on the day"

run_cli "recategorizacion after the day" 0 "${BASE_ARGS[@]}" --asof 2026-02-06
expect_line "$LAST_OUT" "RECATEGORIZACION: NOT_DUE" "asof after rule day is NOT_DUE"
assert_no_leak "recategorizacion after the day"

# --- malformed rules and usage/IO are generic exit 2 ---
run_cli "malformed rules" 2 check --rules "$FIX/rules-malformed.json" \
  --payload "$FIX/payload.json" --intake "$FIX/intake.json"
expect_empty "$LAST_OUT" "malformed rules writes no stdout"
expect_line "$LAST_ERR" "ERROR: invalid rules" "malformed rules uses generic stderr"
assert_no_leak "malformed rules"

run_cli "missing --rules" 2 check --payload "$FIX/payload.json" --intake "$FIX/intake.json"
expect_empty "$LAST_OUT" "usage error writes no stdout"
assert_no_leak "usage error"

run_cli "unreadable payload" 2 check --rules "$FIX/rules.json" \
  --payload "$FIX/absent.json" --intake "$FIX/intake.json"
expect_empty "$LAST_OUT" "IO error writes no stdout"
assert_no_leak "IO error"

printf 'RESULT: %d failed, %d passed\n' "$FAIL" "$PASS"
[ "$FAIL" -eq 0 ]
