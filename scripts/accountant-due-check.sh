#!/usr/bin/env bash
# scripts/accountant-due-check.sh — report-only due-date orchestration (T12).
# Reads a private JSONL ledger and vendored fiscal rules, prints value-free
# due lines only, and never publishes, posts, mints tokens or reads secrets.
# Exit: 0 no due item, 3 one or more due items, 2 usage/IO/validation.
set -euo pipefail

usage() {
  cat <<'EOF'
usage:
  accountant-due-check.sh check --ledger FILE --rules FILE --asof YYYY-MM-DD [--quiet]
  accountant-due-check.sh --help

Report-only: prints MODE/RULES plus DUE lines, or NO_DUE_ITEMS.
--quiet omits NO_DUE_ITEMS but keeps MODE, RULES and every DUE line.
Publishing requires separate per-operation authorization; this CLI refuses
--notify, --publish and any topic flag.
EOF
}

die_usage() {
  printf '%s\n' 'ERROR: invalid invocation' >&2
  exit 2
}

die_io() {
  printf '%s\n' 'ERROR: input unreadable' >&2
  exit 2
}

die_publish() {
  printf '%s\n' 'ERROR: publish requires separate per-operation authorization' >&2
  exit 2
}

refuse_publish() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      --notify*|--publish*|--*topic*) die_publish ;;
    esac
  done
}

cmd_check() {
  local ledger="" rules="" asof="" quiet=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --ledger) [ $# -ge 2 ] || die_usage; ledger="$2"; shift 2 ;;
      --rules)  [ $# -ge 2 ] || die_usage; rules="$2";  shift 2 ;;
      --asof)   [ $# -ge 2 ] || die_usage; asof="$2";   shift 2 ;;
      --quiet)  quiet=1; shift ;;
      -h|--help) usage; return 0 ;;
      *) die_usage ;;
    esac
  done

  [ -n "$ledger" ] && [ -n "$rules" ] && [ -n "$asof" ] || die_usage
  [ -f "$ledger" ] && [ -r "$ledger" ] || die_io
  [ -f "$rules" ] && [ -r "$rules" ] || die_io
  command -v python3 >/dev/null 2>&1 || {
    printf '%s\n' 'ERROR: python3 unavailable' >&2
    exit 2
  }

  exec python3 - "$ledger" "$rules" "$asof" "$quiet" <<'PY'
import json
import re
import sys
from datetime import date

DATE_RE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$")
STATUS_RE = re.compile(r"^[A-Z0-9_]{3,40}$")
KINDS = frozenset({
    "intake_seen", "calculation_candidate", "invoice_draft", "invoice_issued",
    "cae_archived", "vep_due", "escalation_triggered", "human_confirmation",
})
STATUSES = frozenset({"pending", "candidate", "confirmed", "escalated", "done"})
REQUIRED = frozenset({"id", "ts", "kind", "source_pointer", "status"})


class GenericError(Exception):
    def __init__(self, message):
        super().__init__(message)
        self.message = message


def fail(message):
    raise GenericError(message)


def parse_date(value, message):
    if not isinstance(value, str) or not DATE_RE.fullmatch(value):
        fail(message)
    try:
        return date.fromisoformat(value)
    except ValueError:
        fail(message)


def read_json(path, message):
    try:
        with open(path, "r", encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, UnicodeDecodeError, ValueError):
        fail(message)


def load_rules(path):
    root = read_json(path, "ERROR: invalid rules")
    if not isinstance(root, dict):
        fail("ERROR: invalid rules")
    meta = root.get("meta")
    if not isinstance(meta, dict):
        fail("ERROR: invalid rules")
    status = meta.get("status")
    if not isinstance(status, str) or not STATUS_RE.fullmatch(status):
        fail("ERROR: invalid rules")
    derived_on = meta.get("derived_on")
    parse_date(derived_on, "ERROR: invalid rules")
    sources = meta.get("raw_source_files")
    if not isinstance(sources, list) or not sources:
        fail("ERROR: invalid rules")
    for source in sources:
        if not isinstance(source, dict):
            fail("ERROR: invalid rules")
        digest = source.get("sha256")
        if not isinstance(digest, str) or not digest.strip():
            fail("ERROR: invalid rules")

    rec = root.get("recategorizacion")
    if not isinstance(rec, dict):
        fail("ERROR: invalid rules")
    months = rec.get("months")
    if not isinstance(months, list) or not months:
        fail("ERROR: invalid rules")
    for month in months:
        if not isinstance(month, int) or isinstance(month, bool) or not 1 <= month <= 12:
            fail("ERROR: invalid rules")
    day = rec.get("day")
    if not isinstance(day, int) or isinstance(day, bool) or not 1 <= day <= 31:
        fail("ERROR: invalid rules")
    return status, derived_on, set(months), day


def load_ledger(path):
    entries = []
    try:
        with open(path, "r", encoding="utf-8") as handle:
            for line in handle:
                if not line.strip():
                    continue
                try:
                    event = json.loads(line)
                except ValueError:
                    fail("ERROR: invalid ledger")
                if not isinstance(event, dict) or not REQUIRED.issubset(event):
                    fail("ERROR: invalid ledger")
                if any(not isinstance(event[key], str) for key in REQUIRED):
                    fail("ERROR: invalid ledger")
                if event["kind"] not in KINDS or event["status"] not in STATUSES:
                    fail("ERROR: invalid ledger")
                if "due_date" in event:
                    entries.append((event["kind"], parse_date(event["due_date"], "ERROR: invalid ledger")))
    except (OSError, UnicodeDecodeError):
        fail("ERROR: input unreadable")
    return entries


def main():
    if len(sys.argv) != 5:
        fail("ERROR: invalid invocation")
    ledger_path, rules_path, asof_value, quiet_value = sys.argv[1:5]
    asof = parse_date(asof_value, "ERROR: invalid invocation")
    quiet = quiet_value == "1"

    status, derived_on, months, day = load_rules(rules_path)
    events = load_ledger(ledger_path)

    items = []
    if asof.month in months and asof.day <= day:
        try:
            recat_date = date(asof.year, asof.month, day).isoformat()
        except ValueError:
            fail("ERROR: invalid rules")
        items.append("DUE recategorizacion " + recat_date)
    for kind, due in events:
        if due <= asof:
            items.append("DUE event " + kind)

    lines = ["MODE: REPORT_ONLY", "RULES: {} {}".format(status, derived_on)]
    lines.extend(items)
    if not items and not quiet:
        lines.append("NO_DUE_ITEMS")
    sys.stdout.write("\n".join(lines) + "\n")
    return 3 if items else 0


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

refuse_publish "$@"
case "${1:-}" in
  check) shift; cmd_check "$@" ;;
  -h|--help|help) usage ;;
  *) die_usage ;;
esac
