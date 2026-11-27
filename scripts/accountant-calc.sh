#!/usr/bin/env bash
# scripts/accountant-calc.sh — offline, value-free candidate calculator.
# Reads dated rules plus private payload/intake paths supplied by the caller.
# It never emits a legal verdict and never prints payload or intake values.
# Exit: 0 no escalation, 3 escalation trigger, 2 usage/IO/validation.
set -euo pipefail

usage() {
  cat <<'EOF'
usage:
  accountant-calc.sh check --rules FILE --payload FILE --intake FILE [--asof YYYY-MM-DD]
  accountant-calc.sh --help
EOF
}

fail_usage() {
  printf '%s\n' 'ERROR: invalid invocation' >&2
  exit 2
}

fail_io() {
  printf '%s\n' 'ERROR: input unreadable' >&2
  exit 2
}

cmd_check() {
  local rules="" payload="" intake="" asof=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --rules)   [ $# -ge 2 ] || fail_usage; rules="$2";   shift 2 ;;
      --payload) [ $# -ge 2 ] || fail_usage; payload="$2"; shift 2 ;;
      --intake)  [ $# -ge 2 ] || fail_usage; intake="$2";  shift 2 ;;
      --asof)    [ $# -ge 2 ] || fail_usage; asof="$2";    shift 2 ;;
      -h|--help) usage; return 0 ;;
      *) fail_usage ;;
    esac
  done

  [ -n "$rules" ] && [ -n "$payload" ] && [ -n "$intake" ] || fail_usage
  [ -f "$rules" ] && [ -r "$rules" ] || fail_io
  [ -f "$payload" ] && [ -r "$payload" ] || fail_io
  [ -f "$intake" ] && [ -r "$intake" ] || fail_io
  command -v python3 >/dev/null 2>&1 || {
    printf '%s\n' 'ERROR: python3 unavailable' >&2
    exit 2
  }

  python3 - "$rules" "$payload" "$intake" "$asof" <<'PY'
import json
import re
import sys
from datetime import date
from decimal import Decimal, InvalidOperation

LETTERS = tuple("ABCDEFGHIJK")
DATE_RE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$")
STATUS_RE = re.compile(r"^[A-Z0-9_]{3,40}$")


class GenericError(Exception):
    def __init__(self, message):
        super().__init__(message)
        self.message = message


def fail(message):
    raise GenericError(message)


def read_json(path, message):
    try:
        with open(path, "r", encoding="utf-8") as handle:
            return json.load(handle)
    except Exception:
        fail(message)


def decimal_from(value):
    if value is None or isinstance(value, bool):
        return None
    try:
        number = Decimal(str(value))
    except (InvalidOperation, ValueError):
        return None
    return number if number.is_finite() else None


def validate_rules(rules):
    if not isinstance(rules, dict):
        fail("ERROR: invalid rules")
    meta = rules.get("meta")
    if not isinstance(meta, dict):
        fail("ERROR: invalid rules")
    status = meta.get("status")
    derived_on = meta.get("derived_on")
    if not isinstance(status, str) or not STATUS_RE.fullmatch(status):
        fail("ERROR: invalid rules")
    if not isinstance(derived_on, str) or not DATE_RE.fullmatch(derived_on):
        fail("ERROR: invalid rules")
    try:
        date.fromisoformat(derived_on)
    except ValueError:
        fail("ERROR: invalid rules")
    sources = meta.get("raw_source_files")
    if not isinstance(sources, list) or not sources:
        fail("ERROR: invalid rules")
    for source in sources:
        if not isinstance(source, dict):
            fail("ERROR: invalid rules")
        digest = source.get("sha256")
        if not isinstance(digest, str) or not digest.strip():
            fail("ERROR: invalid rules")
    mono = rules.get("monotributo")
    if not isinstance(mono, dict):
        fail("ERROR: invalid rules")
    raw_caps = mono.get("annual_income_cap_ars_by_category")
    if not isinstance(raw_caps, dict) or not set(LETTERS) <= set(raw_caps):
        fail("ERROR: invalid rules")
    caps = {}
    for letter in LETTERS:
        cap = decimal_from(raw_caps[letter])
        if cap is None or cap <= 0:
            fail("ERROR: invalid rules")
        caps[letter] = cap
    return status, derived_on, mono, rules


def parse_asof(value):
    if not value:
        return None
    if not isinstance(value, str) or not DATE_RE.fullmatch(value):
        fail("ERROR: invalid invocation")
    try:
        return date.fromisoformat(value)
    except ValueError:
        fail("ERROR: invalid invocation")


def boolean_from(value):
    return value if isinstance(value, bool) else None


def missed_from(value):
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, str) and re.fullmatch(r"[0-9]+", value):
        return int(value)
    return None


def main():
    if len(sys.argv) != 5:
        fail("ERROR: invalid invocation")
    rules_path, payload_path, intake_path, asof_value = sys.argv[1:5]
    asof = parse_asof(asof_value)

    rules = read_json(rules_path, "ERROR: invalid rules")
    status, derived_on, mono, rules_root = validate_rules(rules)
    payload = read_json(payload_path, "ERROR: invalid payload")
    intake = read_json(intake_path, "ERROR: invalid intake")
    if not isinstance(payload, dict) or not isinstance(intake, dict):
        fail("ERROR: invalid input")

    annual = decimal_from(payload.get("annual_income_12m_ars"))
    if annual is None or annual < 0:
        category = "UNKNOWN"
    elif annual > caps_letter(mono, "K"):
        category = "ABOVE_K"
    else:
        category = next(letter for letter in LETTERS if annual <= caps_letter(mono, letter))

    monthly = decimal_from(payload.get("monthly_income_ars"))
    category_k = mono.get("category_k")
    quota = decimal_from(category_k.get("monthly_service_quota_ars")) if isinstance(category_k, dict) else None
    if category in ("UNKNOWN",):
        tope_k = "UNKNOWN"
    elif category in ("K", "ABOVE_K"):
        tope_k = "RISK"
    elif monthly is not None and quota is not None and monthly >= quota:
        tope_k = "RISK"
    else:
        tope_k = "OK"

    unified = boolean_from(payload.get("iibb_unified", intake.get("iibb_unified")))
    jurisdictions = payload.get("jurisdictions", intake.get("jurisdictions"))
    jurisdiction_count = len(jurisdictions) if isinstance(jurisdictions, list) else 0
    iibb_rules = rules_root.get("iibb")
    cm_escalates = isinstance(iibb_rules, dict) and iibb_rules.get("convenio_multilateral_is_escalation") is True
    if unified is True:
        iibb = "UNIFIED_OK"
    elif jurisdiction_count > 1 and cm_escalates:
        iibb = "CM_ESCALATE"
    else:
        iibb = "REVIEW"

    stable = boolean_from(payload.get("residence_domicile_stable", intake.get("residence_domicile_stable")))
    residence = "STABLE" if stable is True else "T5_ESCALATE"

    missed = missed_from(payload.get("missed_deadlines_6m"))
    deadlines = "T6_ESCALATE" if missed is not None and missed >= 2 else "OK"

    rec = rules_root.get("recategorizacion")
    rec_months = rec.get("months") if isinstance(rec, dict) else None
    rec_day = rec.get("day") if isinstance(rec, dict) else None
    months_ok = isinstance(rec_months, list) and all(
        isinstance(month, int) and not isinstance(month, bool) for month in rec_months
    )
    day_ok = isinstance(rec_day, int) and not isinstance(rec_day, bool)
    recategorizacion = "NOT_DUE"
    if asof is not None and months_ok and day_ok and asof.month in rec_months and asof.day <= rec_day:
        recategorizacion = "DUE"

    escalation = (
        category == "ABOVE_K"
        or iibb == "CM_ESCALATE"
        or residence == "T5_ESCALATE"
        or deadlines == "T6_ESCALATE"
    )
    lines = [
        f"RULES: {status} {derived_on}",
        f"CATEGORY: {category}",
        f"TOPE_K: {tope_k}",
        f"IIBB: {iibb}",
        f"RESIDENCE: {residence}",
        f"DEADLINES: {deadlines}",
        f"RECATEGORIZACION: {recategorizacion}",
        "CANDIDATE_ONLY",
    ]
    sys.stdout.write("\n".join(lines) + "\n")
    return 3 if escalation else 0


def caps_letter(mono, letter):
    caps = mono.get("annual_income_cap_ars_by_category", {})
    cap = decimal_from(caps.get(letter))
    if cap is None:
        fail("ERROR: invalid rules")
    return cap


try:
    code = main()
except GenericError as exc:
    print(exc.message, file=sys.stderr)
    code = 2
except Exception:
    print("ERROR: invalid input", file=sys.stderr)
    code = 2
sys.exit(code)
PY
}

case "${1:-}" in
  check) shift; cmd_check "$@" ;;
  --help|-h|help) usage; exit 0 ;;
  *) fail_usage ;;
esac
