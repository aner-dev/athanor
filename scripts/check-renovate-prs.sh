#!/usr/bin/env bash
# check-renovate-prs.sh — report-only watcher for open chore/renovate-* PRs awaiting triage.
#
# WHAT IT WATCHES
#   Forgejo PRs on the `chore/renovate-` branch contract
#   (renovate.json branchPrefix, enforced by the branch-name gate) that are
#   open with every check successful — i.e. work a batch triage session can
#   arm today (`gt pr merge --auto`, no UI). Two shapes share the symptom
#   "bot PRs pile up" and this script separates them, because the response
#   differs:
#     1. ACTIONABLE: open + at least one check row + ALL rows success.
#        Response: triage session (patch → arm with --auto; minor → release
#        notes; major → own review).
#     2. BACKLOG: open but checks pending/failing/running/warning/cancelled/
#        skipped, or no check rows at all. Response: nothing — CI or the bot
#        still owns it; arming now would schedule a merge blind.
#   Zero matches never read as green (TIL 2026-11-14 measurement trap #1):
#   an unmeasured PR is backlog, and an empty/unparsable query is exit 2.
#   What it deliberately does NOT do: lane classification (patch/minor/major
#   stays in the triage session with the renovate skill), "unarmed" detection
#   (an armed PR merges itself and leaves the list — self-limiting), merging
#   or arming (report-only, always).
#
# WHY IT LIVES ON THE WORKSTATION
#   docs/conventions/watcher-scripts.md: reporters, never gates; workstation cron
#   against the long-lived checkout, never a worktree, never in-cluster. The push
#   goes to an EXTERNAL ntfy topic so the alert survives a gateway outage.
#
# Usage:
#   ./scripts/check-renovate-prs.sh          # verbose human report
#   ./scripts/check-renovate-prs.sh --cron   # quiet: output only on transition/error
#
# Automation (weekly workstation cron, Monday 11:00 house slot):
#   0 11 * * 1 aner NTFY_URL=https://ntfy.sh/homelab-renovate-prs-<random> /home/aner/.local/bin/mise run -C /home/aner/workspaces/homelab check:renovate-prs -- --cron >> /home/aner/.local/state/renovate-prs.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it). The <random>
# value is minted at install into runtime state only (watcher-scripts.md topic
# rotation (b)) — never repo content.
#
# Environment:
#   NTFY_URL                    REQUIRED in --cron mode (external topic URL).
#   RENOVATE_PRS_REPO           Forgejo repo (default forgejo_admin/athanor).
#   RENOVATE_PRS_BRANCH         branch match, fixed string on the branch column
#                               (default chore/renovate-).
#   RENOVATE_PRS_LIMIT          max PRs listed per query (default 100; gt pages
#                               beyond it — rows present are still classified).
#   RENOVATE_PRS_GT_AGENT       gt entrypoint, wordsplit on purpose
#                               (default `mise run gt:agent --`; tests point it
#                               at a stub).
#   RENOVATE_PRS_STATE_FILE     override the state file location (tests use a temp file).
#   BAO_TOKEN                   vault session (cron: served zero-dialog by the
#                               bootstrap below while the 6h child or the keyfile
#                               machine DB is live; otherwise exit 2, never a hang).
# State file (one actionable PR number per line, lexicographically sorted to
# keep comm(1) aligned; truly empty = none):
#   1234
#   1235
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (mise/gt missing, vault session dead, Forgejo
# unreachable, output unparsable). A failed ntfy push is exit 2 with the
# transition UNCOMMITTED, so the next run retries the same alert.

set -euo pipefail

REPO="${RENOVATE_PRS_REPO:-forgejo_admin/athanor}"
BRANCH="${RENOVATE_PRS_BRANCH:-chore/renovate-}"
LIMIT="${RENOVATE_PRS_LIMIT:-100}"
GT_AGENT="${RENOVATE_PRS_GT_AGENT:-mise run gt:agent --}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${RENOVATE_PRS_STATE_FILE:-$STATE_DIR/renovate-prs.state}"
NTFY_URL="${NTFY_URL:-}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v mise >/dev/null 2>&1 || { echo "ERROR: mise missing."; exit 2; }

log() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

# Serialize overlapping runs (manual + weekly cron): an overlapped run skips
# instead of racing on the state file and double-pushing a transition.
mkdir -p "$(dirname "$STATE_FILE")"
exec 9>"$STATE_FILE.lock"
if ! flock -n 9; then echo "renovate-prs: another run holds the lock, skipping."; exit 0; fi

# --- vault bootstrap (cron-safe): 6h child first, keyfile machine DB next,
# --- secret-tool fallback last (fails clean in cron with no D-Bus session).
# --- Never inline secret-tool here: one lookup lives inside bao:auth. ---
if [[ -z "${BAO_TOKEN:-}" ]]; then
  bao_exports=""
  bao_exports="$(mise run bao:auth 2>/dev/null || true)"
  if [[ -n "$bao_exports" ]]; then eval "$bao_exports"; fi
fi
if [[ -z "${BAO_TOKEN:-}" ]]; then
  echo "ERROR: vault session unavailable (6h child expired and machine DB unreachable?). Re-mint with one pop-up: eval \"\$(mise run bao:auth)\" && mise run cluster:bao-session."
  exit 2
fi

# --- probe: open PRs, branch column anchored (field 3, tab-delimited).
# --- Exit status separates "zero open PRs" (green) from "unreachable". ---
if ! pr_list="$($GT_AGENT pr list -R "$REPO" --state open --limit "$LIMIT" 2>/dev/null)"; then
  echo "ERROR: gt pr list failed (Forgejo unreachable)."
  exit 2
fi
if [[ -z "$pr_list" ]]; then
  log "renovate-prs: OK — no open PRs at all."
  : > "$STATE_FILE"
  exit 0
fi

bot_nums=""
while IFS=$'\t' read -r num _title branch _rest; do
  [[ "$num" =~ ^[0-9]+$ ]] || continue
  if [[ "$branch" == *"$BRANCH"* ]]; then bot_nums+="$num"$'\n'; fi
done <<<"$pr_list"
if [[ -z "$bot_nums" ]]; then
  log "renovate-prs: OK — no open $BRANCH* PRs."
  : > "$STATE_FILE"
  exit 0
fi

# --- per-PR checks (positive proof only): >=1 row AND all rows success. ---
# --- Any other token (pending/failure/running/warning/cancelled/skipped) ---
# --- or zero rows is backlog, never actionable. ---
actionable=""
backlog=""
while IFS= read -r num; do
  [[ -n "$num" ]] || continue
  checks_out=""
  checks_out="$($GT_AGENT pr checks -R "$REPO" "$num" 2>/dev/null || true)"
  total="$(grep -cP '\t\w' <<<"$checks_out" || true)"
  green="$(grep -cP '\tsuccess(\t|$)' <<<"$checks_out" || true)"
  if [[ "$total" -eq 0 ]]; then
    echo "ERROR: no check rows recognized for #$num (format drift?)."
    exit 2
  fi
  if [[ "$green" == "$total" ]]; then
    actionable+="$num"$'\n'
  else
    backlog+="$num (green=$green/$total)"$'\n'
  fi
done <<<"$bot_nums"

actionable="$(echo -n "$actionable" | sort -u)"
actionable_count=0
if [[ -n "$actionable" ]]; then actionable_count="$(wc -l <<<"$actionable")"; fi
backlog_count=0
if [[ -n "$backlog" ]]; then backlog_count="$(wc -l <<<"$backlog")"; fi

log "renovate-prs: actionable=$actionable_count backlog=$backlog_count"
if [[ -n "$actionable" ]]; then log "actionable:"; log "$actionable"; fi
if [[ -n "$backlog" ]]; then log "backlog (owned by CI/bot, do not arm):"; log "$backlog"; fi

# --- transition push (cron only): new actionable numbers only.
# --- Notify BEFORE persisting: a failed push exits 2 uncommitted, so the
# --- next run retries the same alert instead of swallowing it. ---
previous=""
if [[ -s "$STATE_FILE" ]]; then previous="$(cat "$STATE_FILE" 2>/dev/null || true)"; fi
new_entries="$(comm -13 <(echo -n "$previous" | sort -u) <(echo -n "$actionable" | sort -u) || true)"

if [[ -n "$new_entries" && "$CRON" == 1 ]]; then
  if curl -sS --max-time 15 -H "Title: renovate-prs: $(echo "$new_entries" | wc -l) new actionable" \
    --data-binary "$(printf 'renovate-prs actionable=%s backlog=%s, new: %s' "$actionable_count" "$backlog_count" "$(echo "$new_entries" | tr '\n' ' ')")" \
    "$NTFY_URL" >/dev/null 2>&1; then
    echo "renovate-prs: pushed transition (new actionable: $(echo "$new_entries" | tr '\n' ' '))"
  else
    echo "ERROR: ntfy push failed (state not committed — next run retries)."
    exit 2
  fi
fi

if [[ -n "$actionable" ]]; then
  printf '%s\n' "$actionable" > "$STATE_FILE"
else
  : > "$STATE_FILE"
fi
exit 0
