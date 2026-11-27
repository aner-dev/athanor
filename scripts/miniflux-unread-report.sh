#!/usr/bin/env bash
# scripts/miniflux-unread-report.sh — read-only Miniflux unread/backlog report.
#
# Uses three GET endpoints: /v1/categories, /v1/feeds and
# /v1/entries?status=unread&limit=1 (X-Total-Count gives the unread total).
# Never marks entries read, changes feeds or writes to the repo. The API key is
# read from the environment and sent through curl's config stream, never argv.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: miniflux-unread-report.sh [--report|--check] [--days N]

Read-only report of Miniflux unread backlog and feed/category shape.

Modes:
  --report   Print the full report (default).
  --check    Print the report plus consistency=ok|mismatch; exit 1 if
             X-Total-Count disagrees with the sum of feed unread counts.

Options:
  --days N   Backlog-clearing window, 1..3650, default 30.
  -h, --help Print this help.

Environment:
  MINIFLUX_API_KEY  Required. Sent as X-Auth-Token via curl config stdin;
                    never accepted as an argument, printed or stored here.
  MINIFLUX_URL      Optional base URL, default https://miniflux.athanor.local.

The entries/day figure is total_unread / window_days (ceiling), i.e. the rate
needed to clear the existing backlog. It is NOT a measured forward arrival
rate; see docs/guides/miniflux-reading-workflow.md for that measurement.
USAGE
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

MODE=report
DAYS=30
while (($#)); do
  case $1 in
    --report) MODE=report; shift ;;
    --check) MODE=check; shift ;;
    --days)
      shift
      (($#)) || die '--days requires an integer'
      DAYS=$1
      shift
      ;;
    --days=*) DAYS=${1#*=}; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done
if [[ ! $DAYS =~ ^[0-9]+$ ]] || ((DAYS < 1 || DAYS > 3650)); then
  die '--days must be an integer between 1 and 3650'
fi

# Disable xtrace while the credential is inspected and turned into curl config.
old_flags="$-"
[[ $old_flags == *x* ]] && set +x
[[ -n ${MINIFLUX_API_KEY:-} ]] || die 'MINIFLUX_API_KEY is required; export it from the environment, never pass it as an argument'
[[ $MINIFLUX_API_KEY != *$'\n'* && $MINIFLUX_API_KEY != *$'\r'* ]] || die 'MINIFLUX_API_KEY must not contain line breaks'
[[ $old_flags == *x* ]] && set -x

for tool in curl jq mktemp; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is required"
done

BASE_URL=${MINIFLUX_URL:-https://miniflux.athanor.local}
BASE_URL=${BASE_URL%/}

HEADER_FILE=$(mktemp)
trap 'rm -f "$HEADER_FILE"' EXIT

auth_config() {
  local old_flags="$-" escaped
  [[ $old_flags == *x* ]] && set +x
  escaped=${MINIFLUX_API_KEY//\\/\\\\}
  escaped=${escaped//\"/\\\"}
  printf 'header = "X-Auth-Token: %s"\n' "$escaped"
  [[ $old_flags == *x* ]] && set -x
  return 0
}

get_json() {
  local path=$1 response code payload
  : >"$HEADER_FILE"
  response=$(auth_config | curl -sS --config - -X GET -D "$HEADER_FILE" \
    -w $'\n%{http_code}' "$BASE_URL$path") || die "API request failed: GET $path"
  code=${response##*$'\n'}
  payload=${response%$'\n'*}
  [[ $code =~ ^2[0-9][0-9]$ ]] || {
    printf 'API error: GET %s -> HTTP %s\n' "$path" "$code" >&2
    exit 1
  }
  printf '%s' "$payload"
}

categories_json=$(get_json /v1/categories)
feeds_json=$(get_json /v1/feeds)
entries_json=$(get_json '/v1/entries?status=unread&limit=1')
total_unread=$(awk 'tolower($1)=="x-total-count:" {v=$2} END {gsub(/\r/, "", v); print v}' "$HEADER_FILE")
[[ $total_unread =~ ^[0-9]+$ ]] || die 'entries response has no numeric X-Total-Count'

jq -e 'type == "array"' >/dev/null <<<"$entries_json" || die 'entries response is not a JSON array'
jq -e 'type == "array"' >/dev/null <<<"$categories_json" || die 'categories response is not a JSON array'
jq -e 'type == "array"' >/dev/null <<<"$feeds_json" || die 'feeds response is not a JSON array'

# Titles are display-only; strip control characters, quotes and backslashes so
# a hostile feed title cannot forge extra fields in the report.
title_filter='((.title // "") | gsub("[\\t\\r\\n\"\\\\]"; " "))'

declare -a CAT_IDS=() FEED_LINES=()
declare -A CAT_TITLE=() CAT_FEEDS=() CAT_UNREAD=()
while IFS=$'\t' read -r c_id c_title; do
  [[ $c_id =~ ^[0-9]+$ ]] || die 'category response has a non-numeric id'
  [[ -z ${CAT_TITLE[$c_id]+x} ]] || die "duplicate category id=$c_id"
  CAT_IDS+=("$c_id")
  CAT_TITLE[$c_id]=$c_title
  CAT_FEEDS[$c_id]=0
  CAT_UNREAD[$c_id]=0
done < <(jq -r ".[] | [(.id | tostring), ($title_filter)] | @tsv" <<<"$categories_json")

feed_sum=0
while IFS=$'\t' read -r f_id f_cat f_title f_unread; do
  [[ $f_id =~ ^[0-9]+$ && $f_cat =~ ^[0-9]+$ && $f_unread =~ ^[0-9]+$ ]] || die 'feed response has a malformed row'
  [[ -n ${CAT_TITLE[$f_cat]+x} ]] || die "feed id=$f_id references unknown category_id=$f_cat"
  CAT_FEEDS[$f_cat]=$((CAT_FEEDS[$f_cat] + 1))
  CAT_UNREAD[$f_cat]=$((CAT_UNREAD[$f_cat] + f_unread))
  feed_sum=$((feed_sum + f_unread))
  FEED_LINES+=("feed id=$f_id category_id=$f_cat title=\"$f_title\" unread=$f_unread")
done < <(jq -r ".[] | [(.id | tostring), (.category_id | tostring), ($title_filter), ((.unread // .unread_count // 0) | tostring)] | @tsv" <<<"$feeds_json")

entries_per_day=$(((total_unread + DAYS - 1) / DAYS))
budget_num=$((total_unread * 110))
budget_den=$((DAYS * 100))
triage_budget=$(((budget_num + budget_den - 1) / budget_den))

printf 'total_unread=%s\n' "$total_unread"
for c_id in "${CAT_IDS[@]}"; do
  printf 'category id=%s title="%s" feeds=%s unread=%s\n' \
    "$c_id" "${CAT_TITLE[$c_id]}" "${CAT_FEEDS[$c_id]}" "${CAT_UNREAD[$c_id]}"
done
if ((${#FEED_LINES[@]} > 0)); then
  printf '%s\n' "${FEED_LINES[@]}"
fi
printf 'window_days=%s\n' "$DAYS"
printf 'entries_per_day=%s\n' "$entries_per_day"
printf 'triage_budget_per_day=%s\n' "$triage_budget"

if [[ $MODE == check ]]; then
  if ((feed_sum == total_unread)); then
    printf 'consistency=ok\n'
  else
    printf 'consistency=mismatch\n'
    exit 1
  fi
fi
