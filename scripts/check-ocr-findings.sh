#!/usr/bin/env bash
# check-ocr-findings.sh — report-only watcher for ocr-bot critical/high/medium findings.
#
# WHAT IT WATCHES
#   ocr-bot reviews (marker <!-- open-code-review -->) on OPEN PRs.
#   Incident classes: NEW-CRITICAL, NEW-HIGH, NEW-MEDIUM — one review id
#   unseen in the state file. Lows stay silent by design (they already live
#   in the review summary) and green skips post no review at all.
#   Plus NEW-EMPTY-REVIEW: ocr ran on a yellow/red PR but selected 0 files
#   ("no items were selected") — an expected review went missing. The PR
#   file list is re-classified locally; green stays silent, yellow/red page
#   medium. Legit-negative "0 findings across N selected" reviews never
#   trigger this (something WAS reviewed).
#   WHAT IT NEVER DOES: mutate, auto-fix, close, label, merge — report only.
#   The fix happens in an agent session with human authorization, never here.
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation
#   cron against the long-lived checkout, never a worktree, never in-cluster.
#   The Forgejo lane reads through scripts/gt-harness.sh (OpenBao session
#   cache, never the keyring); without a live session it reports undetermined
#   (exit 2) instead of pretending upstream is quiet.
#
# Usage:
#   ./scripts/check-ocr-findings.sh          # verbose human report, never publishes
#   ./scripts/check-ocr-findings.sh --cron   # quiet: publish only on new findings
#
# Automation (workstation cron, every 30 min — 2026-11-28 decision):
#   */30 * * * * NTFY_URL=https://ntfy.sh/<unguessable-topic> /home/aner/workspaces/homelab/scripts/check-ocr-findings.sh --cron >> /home/aner/.local/state/ocr-findings.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it).
#
# Severity → ntfy routing (severity is a message property, never a topic):
#   critical → priority 5 (rings the phone), high → 4, medium → 3.
#   One push per new review: severity + path + anchor metadata only, no
#   finding snippets (review bodies may quote flagged content — never
#   exfiltrate it to the external topic; full detail is one chat question
#   away via the skill).
#
# Environment:
#   NTFY_URL                   REQUIRED in --cron mode (external topic URL).
#   OCR_FINDINGS_STATE_FILE    override the state file location (tests use a temp file).
#   OCR_GT                     override the Forgejo command (tests point at a stub).
#   OCR_CURL                   override curl (tests capture pushes).
#   OCR_JQ                     override jq.
#   OCR_REPO                   repo slug (default forgejo_admin/athanor).
# State file (runtime data, never committed): one finding key per line,
#   <pr>:<review-id>:<severity>:<path>:<anchor>. Seen-review check anchors
#   at line start (PR 11 vs PR 111 regression covered in the test). Keys
#   are appended crash-safely right after each successful push; the final
#   rebuild only ages out closed-PR keys. A reopened PR re-alerts (correct —
#   it needs a re-review). Concurrent runs serialize on a lock file next to
#   the state file (non-blocking: an overlapped run skips loudly).
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (no bao session, API unreachable, output unparsable).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GT="${OCR_GT:-$REPO_ROOT/scripts/gt-harness.sh --credential bao run}"
CURL_BIN="${OCR_CURL:-curl}"
JQ_BIN="${OCR_JQ:-jq}"
REPO_SLUG="${OCR_REPO:-forgejo_admin/athanor}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${OCR_FINDINGS_STATE_FILE:-$STATE_DIR/ocr-findings.state}"
NTFY_URL="${NTFY_URL:-}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v "$JQ_BIN" >/dev/null 2>&1 || { echo "ERROR: jq missing."; exit 2; }

# Serialize concurrent runs (attended + cron overlap). Non-blocking: the
# loser skips with a loud line instead of double-pushing.
exec 9>"$STATE_FILE.lock"
if ! flock -n 9; then echo "ocr-findings: another run holds the lock, skipping."; exit 0; fi

log() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

# --- forgejo reads (undetermined, never quiet, on any failure) ---
# NOTE: empty output with exit 0 (zero open PRs, no reviews) is a valid
# reading; only a non-zero harness/API status means undetermined.
forgeh() { # "$@" = gt args; prints stdout, returns the real status
  local out rc=0
  # shellcheck disable=SC2086
  out="$($GT "$@" 2>/dev/null)" || rc=$?
  printf '%s' "$out"
  return $rc
}

must_be_array() { # $1=json $2=what: exit 2 unless it parses as a JSON array
  printf '%s' "$1" | "$JQ_BIN" -e 'type == "array"' >/dev/null 2>&1 \
    || { echo "ERROR: $2 is not a JSON array (proxy/harness output?)."; exit 2; }
}

if ! RAW_PRS="$(forgeh pr list --state open --limit 50)"; then
  echo "ERROR: Forgejo unreachable (pr list)."; exit 2
fi
PRS="$(printf '%s\n' "$RAW_PRS" | grep -E '^[0-9]+[[:space:]]' | awk '{print $1}' || true)"
if [[ -z "$PRS" ]]; then log "ocr-findings: no open PRs."; exit 0; fi

# --- scan: alert records as pr:rev:sev:path:anchor|snippet (one per finding) ---
TMP_ALERTS="$(mktemp)"; TMP_KEYS="$(mktemp)"
trap 'rm -f "$TMP_ALERTS" "$TMP_KEYS"' EXIT

squash() { tr '\n' ' ' | tr -s ' ' | cut -c1-120; }

record() { # $1=pr $2=rev $3=sev $4=path $5=anchor $6=snippet
  printf '%s:%s:%s:%s:%s|%s\n' "$1" "$2" "$3" "$4" "$5" "$6" >> "$TMP_ALERTS"
  printf '%s:%s:%s:%s:%s\n' "$1" "$2" "$3" "$4" "$5" >> "$TMP_KEYS"
}

scan_review() { # $1=pr $2=review-id $3=review-body
  local pr="$1" rev="$2" body="$3" entry sev path anchor snippet
  # Summary-routed entries:  - **[sev · cat]** `path[:line]` — ...
  # shellcheck disable=SC2016 # regexes below match literal backticks + marker
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    sev="$(printf '%s' "$entry" | grep -oE '\*\*\[[a-z]+ · [a-z]+' | head -1 | sed -E 's/.* · //')"
    # shellcheck disable=SC2016 # regex matches literal backticks
    path="$(printf '%s' "$entry" | grep -oE '`[^`]+`' | head -1 | tr -d '`')"
    if [[ "$path" == *:* ]]; then anchor="${path##*:}"; else anchor="0"; fi
    snippet="$(printf '%s' "$entry" | squash)"
    case "$sev" in critical|high|medium|low) record "$pr" "$rev" "$sev" "$path" "$anchor" "$snippet" ;; esac
  done < <(printf '%s' "$body" | grep -oE -- '- \*\*\[[a-z]+ · [a-z]+\]\*\* `[^`]+`' || true)
  # Inline comments carry the path in JSON, not in the body.
  local cjson cbody cpath
  if ! cjson="$(forgeh api "/repos/$REPO_SLUG/pulls/$pr/reviews/$rev/comments")"; then
    echo "ERROR: comments unreachable for PR #$pr review $rev."; exit 2
  fi
  must_be_array "$cjson" "comments for PR #$pr review $rev"
  # Empty-review guard: ocr ran but selected nothing. "0 findings across N
  # selected" is a legit negative and stays silent; "no items were
  # selected" on a yellow/red PR means an expected review went missing.
  if printf '%s' "$body" | grep -qiE 'no items (were )?selected'; then
    if ! grep -qE -- "^${pr}:${rev}:" "$TMP_KEYS" 2>/dev/null; then
      if ! fjson="$(forgeh api "/repos/$REPO_SLUG/pulls/$pr/files?limit=100")"; then
        echo "ERROR: file list unreachable for PR #$pr."; exit 2
      fi
      must_be_array "$fjson" "file list for PR #$pr"
      fclass="$(printf '%s' "$fjson" | "$JQ_BIN" -r '.[]?.filename // empty' | "$REPO_ROOT/scripts/classify-ocr-review.sh" --files - 2>/dev/null | grep '^class=' | cut -d= -f2 || true)"
      if [[ -n "$fclass" && "$fclass" != "green" ]]; then
        record "$pr" "$rev" "medium" "(pipeline)" "empty-review" "ocr selected 0 files on class=$fclass"
      fi
    fi
  fi
  while IFS=$'\t' read -r cpath cbody; do
    [ -n "$cbody" ] || continue
    [[ "$cbody" == *'**['* ]] || continue
    sev="$(printf '%s' "$cbody" | grep -oE '\*\*\[[a-z]+ · [a-z]+' | head -1 | sed -E 's/.* · //')"
    snippet="$(printf '%s' "$cbody" | squash)"
    case "$sev" in critical|high|medium|low) record "$pr" "$rev" "$sev" "$cpath" "inline" "$snippet" ;; esac
  done < <(printf '%s' "$cjson" | "$JQ_BIN" -r '.[]? | "\(.path // "?")\t\(((.body // "") | gsub("[\n\t]"; " ")))"')
}

for pr in $PRS; do
  if ! rjson="$(forgeh api "/repos/$REPO_SLUG/pulls/$pr/reviews")"; then
    echo "ERROR: review list unreachable for PR #$pr."; exit 2
  fi
  must_be_array "$rjson" "review list for PR #$pr"
  while IFS=$'\t' read -r rev rbody; do
    [ -n "$rev" ] || continue
    scan_review "$pr" "$rev" "$rbody"
  done < <(printf '%s' "$rjson" | "$JQ_BIN" -r '.[]? | select(.user.login=="ocr-bot" and ((.body // "")|contains("open-code-review"))) | "\(.id)\t\(((.body // "") | gsub("[\n\t]"; " ")))"')
done

# --- transition: new review ids vs state, one push per new review ---
touch "$STATE_FILE"
NEW_REVIEWS="$(cut -d'|' -f1 "$TMP_ALERTS" | cut -d: -f1,2 | sort -u || true)"
pushed=0
if [[ -n "$NEW_REVIEWS" ]]; then
  while IFS= read -r prrev; do
    [ -n "$prrev" ] || continue
    if grep -qE -- "^${prrev}:" "$STATE_FILE" 2>/dev/null; then continue; fi
    pr="${prrev%%:*}"
    line="$(grep -E -- "^${prrev}:" "$TMP_ALERTS" | head -6)"
    if printf '%s\n' "$line" | cut -d: -f3 | grep -qx 'critical'; then maxsev=critical; prio=5;
    elif printf '%s\n' "$line" | cut -d: -f3 | grep -qx 'high'; then maxsev=high; prio=4;
    elif printf '%s\n' "$line" | cut -d: -f3 | grep -qx 'medium'; then maxsev=medium; prio=3;
    else continue; fi  # lows-only review: tracked, never paged
    # shellcheck disable=SC2086
    title="$($GT pr view "$pr" 2>/dev/null | grep -m1 '^title:' | cut -c8- | cut -c1-80 || echo "PR #$pr")"
    # Metadata only: severity + path + anchor, never finding snippets.
    body="$(printf '%s\n' "$line" | cut -d: -f3- | cut -d'|' -f1 | cut -c1-400)"
    if [[ "$CRON" == 1 ]]; then
      "$CURL_BIN" -sS --max-time 15 \
        -H "Title: ocr $maxsev: PR #$pr" -H "Priority: $prio" -H "Tags: ocr,$maxsev" \
        --data-binary "$title
$body" \
        "$NTFY_URL" >/dev/null 2>&1 \
        || { echo "ERROR: ntfy push failed."; exit 2; }
    fi
    log "ocr-findings NEW $maxsev PR #$pr ($prrev): $title"
    # Crash-safe: mark seen right after the push succeeded, before the loop
    # continues (a later push failure must not re-page this one).
    grep -E -- "^${prrev}:" "$TMP_KEYS" >> "$STATE_FILE"
    pushed=$((pushed + 1))
  done <<< "$NEW_REVIEWS"
fi

# Rebuild state from open PRs (closed PR keys age out). Unmasked: an
# unwritable state file must be loud, never a silent re-page loop.
cp "$TMP_KEYS" "$STATE_FILE"
log "ocr-findings: $pushed new review(s) pushed; $(wc -l < "$STATE_FILE" | tr -d ' ') finding key(s) tracked."
exit 0
