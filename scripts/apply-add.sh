#!/usr/bin/env bash
# Append one row to the apply tracker (docs/guides/apply-tracker.md) without
# hand-editing markdown tables. Auto-assigns the next ID and today's date.
#
#   scripts/apply-add.sh job --company TrueML --role "DevOps Engineer I" --channel vc-board [--cv cv-v1 --msg msg-v1-homelab --notes "..."]
#   scripts/apply-add.sh contact --who "Recruiter fintech" --context "comentó mi post de Cilium" --channel linkedin-dm [--msg v1-homelab --response sí]
#
# Missing required flags are prompted interactively (zsh-safe). Values may not
# contain `|` (breaks md tables) or newlines. `--dry-run` prints the row without
# appending. Override the tracker location with TRACKER_FILE (used by tests).
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  apply-add.sh job --company NAME --role ROLE --channel CHAN [opts]
  apply-add.sh contact --who WHO --context CTX --channel CHAN [opts]

job opts:      --cv V (default cv-v1) --msg V (default msg-v1)
               --stage S (default applied) --response-type T (default none)
               --notes TEXT --next-step DATE --date YYYY-MM-DD (default today)
contact opts:  --msg V (default v1) --response no|sí (default no)
               --notes TEXT --date YYYY-MM-DD (default today)
common:        --dry-run (print row, do not append) --help

channels: linkedin-assisted getonboard vc-board torre referral directa
          (+ networking: linkedin-dm email comunidad)
stages:   applied response screen interview offer reject ghost (+interview-N…)
response-types (job): none screen assessment interview offer
EOF
}

die() { echo "apply-add: $*" >&2; exit 1; }
need() { # need VAR "flag" — prompt if empty (zsh-safe form works in bash too)
  local _v="$1" _f="$2" _val="${!1:-}"
  if [ -z "$_val" ]; then
    printf '%s: ' "$_f" >&2
    IFS= read -r "$1" < /dev/tty || die "need $_f"
    _val="${!1:-}"
    [ -n "$_val" ] || die "need $_f"
  fi
  printf '%s' "$_val"
}
clean() { # reject table-breaking values
  case "$1" in
    *'|'*) die "value may not contain '|': $1" ;;
    *$'\n'*) die "value may not contain newlines" ;;
  esac
  printf '%s' "$1"
}

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a git repo"
TRACKER="${TRACKER_FILE:-$ROOT/docs/guides/apply-tracker.md}"
[ -f "$TRACKER" ] || die "tracker not found: $TRACKER"

[ "${1:-}" = "--help" ] || [ $# -eq 0 ] && { usage; exit 0; }
MODE="${1:-}"; shift || true
[ "$MODE" = "job" ] || [ "$MODE" = "contact" ] || { usage >&2; die "first arg must be job|contact"; }

COMPANY=""; ROLE=""; CHANNEL=""; CV="cv-v1"; MSG="v1"; STAGE="applied"
RTYPE="none"; NOTES=""; NEXT="-"; DATE="$(date +%F)"
WHO=""; CONTEXT=""; RESPONSE="no"
DRY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --company) COMPANY="${2:-}"; shift 2 ;;
    --role) ROLE="${2:-}"; shift 2 ;;
    --who) WHO="${2:-}"; shift 2 ;;
    --context) CONTEXT="${2:-}"; shift 2 ;;
    --channel) CHANNEL="${2:-}"; shift 2 ;;
    --cv) CV="${2:-}"; shift 2 ;;
    --msg) MSG="${2:-}"; shift 2 ;;
    --stage) STAGE="${2:-}"; shift 2 ;;
    --response-type) RTYPE="${2:-}"; shift 2 ;;
    --response) RESPONSE="${2:-}"; shift 2 ;;
    --notes) NOTES="${2:-}"; shift 2 ;;
    --next-step) NEXT="${2:-}"; shift 2 ;;
    --date) DATE="${2:-}"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --help) usage; exit 0 ;;
    *) die "unknown flag: $1 (see --help)" ;;
  esac
done

case "$CHANNEL" in
  linkedin-assisted|getonboard|vc-board|torre|referral|directa|linkedin-dm|email|comunidad) ;;
  "") CHANNEL="$(need CHANNEL "--channel (linkedin-assisted getonboard vc-board torre referral directa)")" ;;
  *) die "unknown channel: $CHANNEL" ;;
esac

next_id() { # next_id PREFIX -> e.g. A-004
  local p="$1" n
  n="$(grep -o -E "^\| $p-[0-9]+" "$TRACKER" | grep -o -E "[0-9]+$" | sort -n | tail -1)"
  printf '%s-%03d' "$p" "$(( ${n:-0} + 1 ))"
}

if [ "$MODE" = "job" ]; then
  COMPANY="$(need COMPANY "--company")"; ROLE="$(need ROLE "--role")"
  for v in "$COMPANY" "$ROLE" "$CHANNEL" "$CV" "$MSG" "$STAGE" "$RTYPE" "$NOTES" "$NEXT" "$DATE"; do clean "$v" > /dev/null; done
  ID="$(next_id A)"
  ROW="| $ID | $DATE | $COMPANY | $ROLE | $CHANNEL | $CV | $MSG | $STAGE | $RTYPE | $NOTES | $NEXT |"
else
  WHO="$(need WHO "--who")"; CONTEXT="$(need CONTEXT "--context")"
  for v in "$WHO" "$CONTEXT" "$CHANNEL" "$MSG" "$RESPONSE" "$NOTES" "$DATE"; do clean "$v" > /dev/null; done
  case "$RESPONSE" in no|sí) ;; *) die "--response must be no|sí" ;; esac
  ID="$(next_id N)"
  ROW="| $ID | $DATE | $WHO | $CONTEXT | $CHANNEL | $MSG | $RESPONSE | $NOTES |"
fi

if [ "$DRY" -eq 1 ]; then
  echo "$ROW"
else
  printf '%s\n' "$ROW" >> "$TRACKER"
  echo "appended $ID to $TRACKER" >&2
  echo "$ROW"
fi
