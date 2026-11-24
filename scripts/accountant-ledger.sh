#!/usr/bin/env bash
# scripts/accountant-ledger.sh — append-only accountant ledger interface.
# Values stay in the private ledger; all audit output is generic.
set -euo pipefail

usage() {
  printf '%s\n' \
    'Usage: accountant-ledger.sh <init|append|report> --ledger <path> [--event <json-file>]' \
    'init: create ledger directory and empty events.jsonl (idempotent)' \
    'append: validate a value-free event and append one compact JSON line' \
    'report: print kind/status counts and EVENTS total only'
}

command_name="${1:-}"
case "$command_name" in
  --help|-h|help)
    usage
    exit 0
    ;;
  init|append|report)
    ;;
  *)
    printf '%s\n' 'LEDGER: invalid command' >&2
    usage >&2
    exit 2
    ;;
esac

exec python3 - "$command_name" "${@:2}" <<'PY'
import datetime
import fcntl
import json
import os
import re
import sys

KINDS = frozenset({
    "intake_seen", "calculation_candidate", "invoice_draft", "invoice_issued",
    "cae_archived", "vep_due", "escalation_triggered", "human_confirmation",
})
STATUSES = frozenset({"pending", "candidate", "confirmed", "escalated", "done"})
REQUIRED = frozenset({"id", "ts", "kind", "source_pointer", "status"})
OPTIONAL = frozenset({"rule_status", "due_date", "summary"})
ALLOWED = REQUIRED | OPTIONAL
ID_RE = re.compile(r"^[a-z0-9-]+$")
POINTER_RE = re.compile(r"^~/finances/[^ ]+$")
TS_RE = re.compile(
    r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$"
)
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
PII_RE = re.compile(
    r"(?i)(?:\b(?:cuit|cbu|cvu|cae|dni|cliente|raz[oó]n\s+social|email|"
    r"e-mail|tel[eé]fono|direcci[oó]n|address|tarjeta|beneficiario|"
    r"recipient|iban|swift)\b|@)"
)


def die(message):
    print("LEDGER: " + message, file=sys.stderr)
    raise SystemExit(2)


def note(message):
    print("LEDGER: " + message)


def parse_options(argv):
    options = {}
    index = 0
    while index < len(argv):
        flag = argv[index]
        if flag not in ("--ledger", "--event") or flag in options:
            die("invalid arguments")
        if index + 1 >= len(argv):
            die("missing argument")
        options[flag] = argv[index + 1]
        index += 2
    if "--ledger" not in options:
        die("missing ledger path")
    return options


def ledger_dir(raw_path):
    directory = os.path.abspath(raw_path)
    if os.environ.get("ACCOUNTANT_LEDGER_TEST") != "1" and "/finances/" not in directory:
        die("ledger path refused")
    return directory


def ensure_state(directory):
    os.makedirs(directory, mode=0o700, exist_ok=True)
    state = os.path.join(directory, "events.jsonl")
    handle = os.open(state, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    os.close(handle)
    return state


def load_event(path):
    try:
        with open(path, "r", encoding="utf-8") as handle:
            event = json.load(handle)
    except (OSError, UnicodeDecodeError, ValueError):
        die("event unreadable")
    if not isinstance(event, dict):
        die("event invalid")
    return event


def validate(event):
    keys = set(event)
    if not REQUIRED.issubset(keys) or not keys.issubset(ALLOWED):
        die("event fields invalid")
    for key in keys:
        if not isinstance(event[key], str):
            die("event fields invalid")
    if not ID_RE.fullmatch(event["id"]):
        die("event field invalid")
    stamp = event["ts"]
    if not TS_RE.fullmatch(stamp):
        die("event field invalid")
    try:
        datetime.datetime.fromisoformat(stamp.replace("Z", "+00:00"))
    except ValueError:
        die("event field invalid")
    if event["kind"] not in KINDS or event["status"] not in STATUSES:
        die("event enum invalid")
    if not POINTER_RE.fullmatch(event["source_pointer"]):
        die("event pointer invalid")
    if "due_date" in event:
        due = event["due_date"]
        if not DATE_RE.fullmatch(due):
            die("event date invalid")
        try:
            datetime.date.fromisoformat(due)
        except ValueError:
            die("event date invalid")
    if "summary" in event:
        summary = event["summary"]
        if len(summary) > 160 or re.search(r"\d", summary) or PII_RE.search(summary):
            die("event summary invalid")


def append_event(state, event):
    line = json.dumps(event, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    handle = os.open(state, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    with os.fdopen(handle, "a", encoding="utf-8") as stream:
        fcntl.flock(stream.fileno(), fcntl.LOCK_EX)
        try:
            stream.write(line + "\n")
            stream.flush()
            os.fsync(stream.fileno())
        finally:
            fcntl.flock(stream.fileno(), fcntl.LOCK_UN)


def report(state):
    counts = {}
    total = 0
    if os.path.exists(state):
        try:
            with open(state, "r", encoding="utf-8") as handle:
                for line in handle:
                    if not line.strip():
                        continue
                    event = json.loads(line)
                    if not isinstance(event, dict):
                        die("ledger state invalid")
                    kind = event.get("kind")
                    status = event.get("status")
                    if kind not in KINDS or status not in STATUSES:
                        die("ledger state invalid")
                    counts[kind] = counts.get(kind, 0) + 1
                    counts[status] = counts.get(status, 0) + 1
                    total += 1
        except (OSError, UnicodeDecodeError, ValueError):
            die("ledger state unreadable")
    for key in sorted(counts):
        print("{}: {}".format(key, counts[key]))
    print("EVENTS: {}".format(total))


def main():
    command = sys.argv[1]
    options = parse_options(sys.argv[2:])
    if command == "append" and "--event" not in options:
        die("missing event path")
    if command != "append" and "--event" in options:
        die("invalid arguments")
    directory = ledger_dir(options["--ledger"])
    state = os.path.join(directory, "events.jsonl")
    if command == "init":
        ensure_state(directory)
        note("init ok")
    elif command == "append":
        event = load_event(options["--event"])
        validate(event)
        append_event(ensure_state(directory), event)
        note("append ok")
    else:
        report(state)


try:
    main()
except SystemExit:
    raise
except Exception:
    die("operation failed")
PY
