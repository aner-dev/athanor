#!/usr/bin/env bash
# check-upstream-threads.sh — report-only watcher for watched upstream threads.
#
# WHAT IT WATCHES
#   Upstream conversations that live outside the cluster, on two lanes that each
#   get their own ntfy topic (one topic per source):
#
#   1. FORGEJO LANE — the threads listed in scripts/upstream-threads.watch
#      (explicit `forgejo <repo> <number>` rows; in Forgejo a PR IS an issue
#      with `pull_request` set, so one endpoint covers issues and PRs) plus the
#      open issues/PRs authored by the watched account (`forgejo <repo>
#      authored`), so a reply on something the human opened is caught without
#      listing each thread. "Activity" = updated_at, comment count or state
#      changed; state is what reports "PR 1031 was merged/closed" rather than
#      relying on updated_at alone. Read through the agent credential path
#      (`scripts/gt-harness.sh --credential bao run api`, i.e. GITEA_TOKEN from
#      OpenBao — never the OS keyring, never a printed token).
#      KNOWN BOUNDARY OF THE SWEEP: it lists OPEN threads only, so a thread the
#      human authored that is closed upstream leaves the sweep list and its
#      open->closed transition is NOT reported by the sweep — the disappearance
#      is silent. A thread whose closure matters is listed explicitly (that is
#      why PR 1031 has its own row).
#
#   2. GITHUB LANE — the EXISTING gh-notify pipeline, reused verbatim:
#      `scripts/gh-harness.sh --credential c3 notify-push` polls the GitHub
#      Notifications API with the C3 classic PAT (`notifications` scope) and
#      pushes every NEW thread, deduped by thread id + updated_at in
#      $XDG_STATE_HOME/gh-harness/notify-seen.tsv. This script does not
#      reimplement or wrap-around that half; it invokes it.
#      `github <repo> <number>` watch rows are the explicit fallback for a
#      thread the notifications lane may not cover: a notification exists only
#      for a SUBSCRIBED thread that is still unread, so a watched discussion is
#      polled directly (GraphQL, same credential class) instead of assuming
#      subscription semantics. If the account is subscribed to a listed thread
#      both lanes can report the same activity — drop the explicit row to
#      silence one of them.
#
# WHAT IT NEVER DOES
#   It never comments, closes, labels, subscribes, retries a delivery or
#   touches the cluster. Report-only: the human decides (watcher-scripts.md
#   rule 1). A merged PR is reported, never acted on.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: watchers are reporters, never gates,
#   and they run from workstation cron against the long-lived checkout — never
#   from a worktree, never in-cluster (a CronJob would couple the alert to the
#   thing being watched, and these sources are external anyway). The push goes
#   to EXTERNAL ntfy topics (pattern `homelab-upstream-<source>`), so the alert
#   path never crosses the Gateway or the cluster it is adjacent to. On that
#   relay plane (no auth, non-sensitive payloads) the topic name is a rotatable
#   identifier, not a capability: the standard's owner ruling lets an agent mint
#   it, and it lives in a 0600 runtime env file on this host. Either way the
#   values never enter this repo, the state file, or a log line.
#
# Usage:
#   ./scripts/check-upstream-threads.sh          # verbose human report
#   ./scripts/check-upstream-threads.sh --cron   # quiet: only transitions/errors
#   mise run upstream:threads                    # same, via the house task
#
#   In verbose mode the Forgejo lane reports WITHOUT pushing (no topic needed);
#   the GitHub lane is the existing gh-notify pipeline and keeps its own
#   contract, so it pushes whenever NTFY_URL is set and is skipped otherwise.
#
# Automation (weekly workstation cron, Monday 11:00 house slot; versioned
# template in scripts/cron/upstream-threads.cron — install that file to
# /etc/cron.d/upstream-threads, never paste the line):
#   0 11 * * 1 aner sh -c 'set -a; f="${XDG_STATE_HOME:-$HOME/.local/state}/upstream-threads.env"; if [ -r "$f" ]; then . "$f"; else echo "ERROR: endpoints file not readable: $f" >&2; fi; exec /home/aner/workspaces/homelab/scripts/check-upstream-threads.sh --cron' >> /home/aner/.local/state/upstream-threads.log 2>&1
#   The entry carries the PATH of ${XDG_STATE_HOME:-~/.local/state}/
#   upstream-threads.env (0600), never the URLs; `set -a` is what exports the
#   sourced values to this process. Mint shape and the status-code-only
#   verification are in the template's header.
#   Both topic URLs are REQUIRED in --cron mode when the watch list has rows
#   for that source (the script exits 2 without them): a scheduled run with
#   nowhere to push is the exact failure watchers exist to prevent, and the
#   guards below are the fail-loud mechanism when the env file is absent.
#   This watcher SUPERSEDES a standalone gh-notify-push cron entry — do not run
#   both (they share the gh-notify dedupe state, so whichever runs first
#   consumes the notification and the other topic stays silent).
#   Credential prerequisite: the Forgejo lane reads the Forgejo credential
#   through scripts/gt-harness.sh, which needs a live OpenBao session
#   (`mise run cluster:bao-session`, 6h TTL) or BAO_TOKEN in the environment.
#   Without one the lane reports "undetermined" (exit 2) instead of pretending
#   upstream is quiet.
#
# Environment:
#   NTFY_URL                     GitHub topic URL (runtime config, never committed)
#   NTFY_URL_FORGEJO             Forgejo topic URL (runtime config, never committed)
#   UPSTREAM_THREADS_WATCH       watch list path (default scripts/upstream-threads.watch)
#   UPSTREAM_THREADS_STATE_FILE  state file (default
#                                ${XDG_STATE_HOME:-~/.local/state}/upstream-threads.state);
#                                STATE_FILE is honored as a fallback name
#   UPSTREAM_THREADS_HARNESS_DIR credential-harness dir (default scripts/; the
#                                test points this at a stub dir, like a fake kubectl)
#   UPSTREAM_FORGEJO_AUTHOR      account for `authored` sweeps
#                                (default ${GT_FORGEJO_USER:-forgejo_admin})
#   NTFY_TITLE_MAX               max characters of the thread title in a push
#                                Title header (default 110)
# State file (runtime data, never committed), one line per watched thread:
#   <id>\t<updated_at>\t<comments>\t<state>
# Exit codes (watcher standard): 0 = check completed (any verdict, including
# "nothing new"); 2 = state could not be determined (watch list unreadable, a
# source unreachable/unparsable, credential unavailable, or a push failed).

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

HARNESS_DIR="${UPSTREAM_THREADS_HARNESS_DIR:-${script_dir}}"
WATCH_LIST="${UPSTREAM_THREADS_WATCH:-${script_dir}/upstream-threads.watch}"
STATE_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}"
STATE_FILE="${UPSTREAM_THREADS_STATE_FILE:-${STATE_FILE:-${STATE_DIR}/upstream-threads.state}}"
FORGEJO_AUTHOR="${UPSTREAM_FORGEJO_AUTHOR:-${GT_FORGEJO_USER:-forgejo_admin}}"
NTFY_TITLE_MAX="${NTFY_TITLE_MAX:-110}"
NTFY_URL="${NTFY_URL:-}"
NTFY_URL_FORGEJO="${NTFY_URL_FORGEJO:-}"

CRON=0
case "${1:-}" in
  --cron) CRON=1 ;;
  -h|--help)
    sed -n '2,/^set -euo pipefail$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//; $d'
    exit 0 ;;
  "") ;;
  *) echo "ERROR: unknown argument '$1' (the only option is --cron)." >&2; exit 2 ;;
esac

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required (mise has it)." >&2; exit 2; }
command -v curl >/dev/null 2>&1 || { echo "ERROR: curl is required." >&2; exit 2; }

log() { if [[ "${CRON}" == 0 ]]; then printf '%s\n' "$*"; fi; }

# --- watch list ------------------------------------------------------------
# Lines: `<source> <repo> <thread> <note...>`; `#` starts a comment.
if [[ ! -r "${WATCH_LIST}" ]]; then
  echo "ERROR: watch list not readable: ${WATCH_LIST}" >&2
  exit 2
fi

FORGEJO_THREADS=()   # repo<TAB>number
FORGEJO_SWEEPS=()    # repo
GITHUB_THREADS=()    # repo<TAB>number
while IFS= read -r line || [[ -n "${line}" ]]; do
  [[ "${line}" =~ ^[[:space:]]*# ]] && continue
  [[ -n "${line//[[:space:]]/}" ]] || continue
  read -r src repo ref _rest <<<"${line}"
  case "${src}" in
    forgejo)
      if [[ "${ref}" == "authored" ]]; then FORGEJO_SWEEPS+=("${repo}")
      elif [[ "${ref}" =~ ^[0-9]+$ ]]; then FORGEJO_THREADS+=("${repo}"$'\t'"${ref}")
      else echo "ERROR: bad forgejo watch row in ${WATCH_LIST}: ${line}" >&2; exit 2
      fi ;;
    github)
      if [[ "${ref}" =~ ^[0-9]+$ ]]; then GITHUB_THREADS+=("${repo}"$'\t'"${ref}")
      else echo "ERROR: bad github watch row in ${WATCH_LIST}: ${line}" >&2; exit 2
      fi ;;
    *) echo "ERROR: unknown watch source '${src}' in ${WATCH_LIST}" >&2; exit 2 ;;
  esac
done <"${WATCH_LIST}"

# --- push endpoint guard (rule 4): a scheduled run with nowhere to push ----
# The GitHub lane is the reused notifications pipeline and always runs; the
# Forgejo lane only needs a topic when the watch list gives it rows.
if [[ "${CRON}" == 1 ]]; then
  if [[ -z "${NTFY_URL}" ]]; then
    echo "ERROR: NTFY_URL is required in --cron mode (the GitHub notifications lane)." >&2
    echo "A scheduled run with nowhere to push would fail silently — the exact failure this watcher prevents." >&2
    exit 2
  fi
  if [[ $(( ${#FORGEJO_THREADS[@]} + ${#FORGEJO_SWEEPS[@]} )) -gt 0 ]] && [[ -z "${NTFY_URL_FORGEJO}" ]]; then
    echo "ERROR: NTFY_URL_FORGEJO is required in --cron mode (the watch list has Forgejo rows)." >&2
    echo "One topic per source (watcher-scripts.md rule 6): the Forgejo lane never borrows the GitHub topic." >&2
    exit 2
  fi
fi

# --- record store ----------------------------------------------------------
# id -> "updated_at<TAB>comments<TAB>state<TAB>title<TAB>url"
declare -A REC=()
ORDER=()
FAILURES=()

add_record() {  # $1 = id\tupdated\tcomments\tstate\ttitle\turl
  local id updated comments state title url
  IFS=$'\t' read -r id updated comments state title url <<<"$1"
  [[ -n "${id}" && -n "${updated}" ]] || return 0
  if [[ -z "${REC[${id}]+set}" ]]; then ORDER+=("${id}"); fi
  REC[${id}]="${updated}"$'\t'"${comments}"$'\t'"${state}"$'\t'"${title}"$'\t'"${url}"
}

# --- Forgejo lane ----------------------------------------------------------
# One HTTP GET per explicit thread (deterministic for closed threads too), one
# list GET per `authored` sweep. The credential comes from the harness; a
# failure is reported as undetermined, never as "quiet".
forgejo_get() {  # $1 = endpoint -> JSON on stdout, non-zero on failure
  bash "${HARNESS_DIR}/gt-harness.sh" --credential bao run api "$1" 2>/dev/null
}

# shellcheck disable=SC2016  # the jq program is deliberately single-quoted
FORGEJO_TSV='[ "forgejo:" + $repo + "#" + (.number|tostring),
  (.updated_at // ""),
  ((.comments // 0)|tostring),
  (if .pull_request != null then (if (.pull_request.merged // false) then "merged" else (.state // "unknown") end) else (.state // "unknown") end),
  ((.title // "")|gsub("[\\t\\n\\r]+"; " ")),
  (.html_url // "") ] | @tsv'

for row in "${FORGEJO_THREADS[@]:-}"; do
  [[ -n "${row}" ]] || continue
  repo="${row%%$'\t'*}"; num="${row##*$'\t'}"
  endpoint="repos/${repo}/issues/${num}"
  if ! json="$(forgejo_get "${endpoint}")"; then
    FAILURES+=("${endpoint}: unreachable (Forgejo API or credential unavailable — check \`mise run gt:doctor\` and the live 6h OpenBao session)")
    continue
  fi
  if ! rec="$(printf '%s' "${json}" | jq -r --arg repo "${repo}" "${FORGEJO_TSV}" 2>/dev/null)" || [[ -z "${rec}" ]]; then
    FAILURES+=("${endpoint}: response unparsable")
    continue
  fi
  add_record "${rec}"
done

for repo in "${FORGEJO_SWEEPS[@]:-}"; do
  [[ -n "${repo}" ]] || continue
  endpoint="repos/${repo}/issues?state=open&limit=50&sort=recentupdate"
  if ! json="$(forgejo_get "${endpoint}")"; then
    FAILURES+=("${endpoint}: unreachable (Forgejo API or credential unavailable — check \`mise run gt:doctor\` and the live 6h OpenBao session)")
    continue
  fi
  if ! recs="$(printf '%s' "${json}" | jq -r --arg repo "${repo}" --arg acct "${FORGEJO_AUTHOR}" \
        ".[]? | select((.user.login // \"\") == \$acct) | ${FORGEJO_TSV}" 2>/dev/null)"; then
    FAILURES+=("${endpoint}: response unparsable")
    continue
  fi
  while IFS= read -r rec; do add_record "${rec}"; done <<<"${recs}"
done

# --- GitHub explicit rows (fallback when a subscription may not exist) -----
# GraphQL is the only API that exposes discussions; the C3 credential is the
# same one the notifications lane uses, never the keyring.
# shellcheck disable=SC2016  # the GraphQL document is deliberately single-quoted
GH_DISCUSSION_QUERY='query($owner:String!,$name:String!,$num:Int!){repository(owner:$owner,name:$name){discussion(number:$num){updatedAt title url closed comments{totalCount}}}}'
for row in "${GITHUB_THREADS[@]:-}"; do
  [[ -n "${row}" ]] || continue
  repo="${row%%$'\t'*}"; num="${row##*$'\t'}"
  owner="${repo%%/*}"; name="${repo#*/}"
  what="github:${repo}#${num}"
  if ! json="$(bash "${HARNESS_DIR}/gh-harness.sh" --credential c3 run api graphql \
        -f "query=${GH_DISCUSSION_QUERY}" -f "owner=${owner}" -f "name=${name}" -F "num=${num}" 2>/dev/null)"; then
    FAILURES+=("${what}: GraphQL unreachable (GitHub API or C3 credential unavailable)")
    continue
  fi
  if ! rec="$(printf '%s' "${json}" | jq -r --arg id "${what}" '
        .data.repository.discussion as $d
        | if $d == null then empty else
            [ $id, ($d.updatedAt // ""), (($d.comments.totalCount // 0)|tostring),
              (if $d.closed then "closed" else "open" end),
              (($d.title // "")|gsub("[\\t\\n\\r]+"; " ")),
              ($d.url // "") ] | @tsv
          end' 2>/dev/null)"; then
    FAILURES+=("${what}: response unparsable")
    continue
  fi
  if [[ -z "${rec}" ]]; then FAILURES+=("${what}: not found or not readable with this credential"); continue; fi
  add_record "${rec}"
done

# --- GitHub notifications lane (the existing pipeline, reused verbatim) ----
# notify-push owns its own dedupe (thread id + updated_at) and its own push; it
# refuses to run without NTFY_URL, so an attended run without a topic skips the
# lane and says so instead of consuming the dedupe state without a delivery.
if [[ -n "${NTFY_URL}" ]]; then
  gh_rc=0
  gh_out="$(bash "${HARNESS_DIR}/gh-harness.sh" --credential c3 notify-push 2>&1)" || gh_rc=$?
  if [[ "${gh_rc}" -ne 0 ]]; then
    FAILURES+=("github notifications lane: exit ${gh_rc}")
    log "github notifications lane failed:"
    log "${gh_out}"
  else
    log "github notifications lane: ${gh_out:-ok}"
  fi
else
  log "github notifications lane: skipped (NTFY_URL unset) — the notifications pipeline pushes only where a topic exists"
fi

# --- diff against the last-seen state --------------------------------------
declare -A PREV=()
OLD_ORDER=()
if [[ -f "${STATE_FILE}" ]]; then
  while IFS=$'\t' read -r id updated comments state _rest; do
    [[ -n "${id}" ]] || continue
    if [[ -z "${PREV[${id}]+set}" ]]; then OLD_ORDER+=("${id}"); fi
    PREV[${id}]="${updated}"$'\t'"${comments}"$'\t'"${state}"
  done <"${STATE_FILE}"
fi

CHANGED=()   # id<TAB>reason
for id in "${ORDER[@]:-}"; do
  [[ -n "${id}" ]] || continue
  IFS=$'\t' read -r updated comments state title url <<<"${REC[${id}]}"
  prev="${PREV[${id}]:-}"
  if [[ -z "${prev}" ]]; then
    CHANGED+=("${id}"$'\t'"first-seen")
    continue
  fi
  IFS=$'\t' read -r p_updated p_comments p_state <<<"${prev}"
  if [[ "${state}" != "${p_state}" ]]; then
    CHANGED+=("${id}"$'\t'"state ${p_state} -> ${state}")
  elif [[ "${comments}" != "${p_comments}" ]]; then
    CHANGED+=("${id}"$'\t'"comments ${p_comments} -> ${comments}")
  elif [[ "${updated}" != "${p_updated}" ]]; then
    CHANGED+=("${id}"$'\t'"updated_at ${p_updated} -> ${updated}")
  fi
done

# --- report ----------------------------------------------------------------
log "upstream-threads: ${#ORDER[@]} thread(s) watched (${#FORGEJO_THREADS[@]} forgejo explicit, ${#FORGEJO_SWEEPS[@]} forgejo sweep, ${#GITHUB_THREADS[@]} github explicit)"
if [[ "${CRON}" == 0 ]]; then
  for id in "${ORDER[@]:-}"; do
    [[ -n "${id}" ]] || continue
    IFS=$'\t' read -r updated comments state title url <<<"${REC[${id}]}"
    marker="="
    for c in "${CHANGED[@]:-}"; do [[ "${c%%$'\t'*}" == "${id}" ]] && marker="*"; done
    log "  ${marker} ${id}  state=${state}  updated=${updated}  comments=${comments}  ${title}"
  done
fi

# --- push transitions (cron) + persist -------------------------------------
PUSH_FAILED=0
for change in "${CHANGED[@]:-}"; do
  [[ -n "${change}" ]] || continue
  id="${change%%$'\t'*}"; reason="${change#*$'\t'}"
  IFS=$'\t' read -r updated comments state title url <<<"${REC[${id}]}"
  if [[ "${id}" == forgejo:* ]]; then topic="${NTFY_URL_FORGEJO}"; tags="forgejo"; tag="Forgejo"
  else topic="${NTFY_URL}"; tags="github"; tag="GitHub"; fi
  printf '%s — %s\n  %s\n  %s\n' "${id}" "${reason}" "${title}" "${url}" >&2
  if [[ "${CRON}" == 1 && -n "${topic}" ]]; then
    short_title="${title}"
    if [[ "${#short_title}" -gt "${NTFY_TITLE_MAX}" ]]; then short_title="${short_title:0:${NTFY_TITLE_MAX}}…"; fi
    curl_args=(-sS --max-time 15
      -H "Title: ${tag}: ${short_title}"
      -H "Priority: default"
      -H "Tags: ${tags}"
      -d "${id} — ${reason}
${title}
${url}
state=${state} comments=${comments}")
    [[ -n "${url}" ]] && curl_args+=(-H "Click: ${url}")
    if ! curl "${curl_args[@]}" "${topic}" >/dev/null 2>&1; then
      echo "ERROR: ntfy push failed for ${id} (the state entry is kept: no retry loop, this log line IS the alert)." >&2
      PUSH_FAILED=1
    fi
  fi
done

write_state() {
  local dir tmp id updated comments state
  dir="$(dirname -- "${STATE_FILE}")"
  mkdir -p "${dir}"
  tmp="$(mktemp -p "${dir}")"
  {
    for id in "${ORDER[@]:-}" "${OLD_ORDER[@]:-}"; do
      [[ -n "${id}" ]] || continue
      if [[ -n "${REC[${id}]+set}" ]]; then
        IFS=$'\t' read -r updated comments state _t _u <<<"${REC[${id}]}"
        printf '%s\t%s\t%s\t%s\n' "${id}" "${updated}" "${comments}" "${state}"
      elif [[ -n "${PREV[${id}]+set}" ]]; then
        printf '%s\t%s\n' "${id}" "${PREV[${id}]}"
      fi
    done
  } | awk '!seen[$1]++' >"${tmp}"
  mv -f "${tmp}" "${STATE_FILE}"
}
write_state

# --- verdict --------------------------------------------------------------
if [[ ${#FAILURES[@]} -gt 0 ]]; then
  for f in "${FAILURES[@]}"; do echo "ERROR: ${f}" >&2; done
  echo "ERROR: state could not be determined for ${#FAILURES[@]} source(s)/thread(s)." >&2
  exit 2
fi
if [[ "${PUSH_FAILED}" == 1 ]]; then exit 2; fi
exit 0
