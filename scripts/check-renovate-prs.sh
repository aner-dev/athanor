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
#     1. ACTIONABLE: open + all checks success. Response: triage session
#        (patch → arm with --auto; minor → release notes; major → own review).
#     2. BACKLOG: open but checks pending/failing. Response: nothing — CI or
#        the bot still owns it; arming now would schedule a merge blind.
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
#   RENOVATE_PRS_BRANCH_RE      branch match, fixed string (default chore/renovate-).
#   RENOVATE_PRS_LIMIT          max PRs listed per query (default 100).
#   RENOVATE_PRS_STATE_FILE     override the state file location (tests use a temp file).
#   BAO_TOKEN                   vault session (cron: served zero-dialog by the
#                               bootstrap below while the 6h child or the keyfile
#                               machine DB is live; otherwise exit 2, never a hang).
# State file (one actionable PR number per line, sorted; empty = none):
#   1234
#   1235
#
# Exit codes (watcher standard): 0 = check completed (any verdict); 2 = state
# could not be determined (mise/gt missing, vault session dead, Forgejo
# unreachable, output unparsable).

set -euo pipefail

REPO="${RENOVATE_PRS_REPO:-forgejo_admin/athanor}"
BRANCH_RE="${RENOVATE_PRS_BRANCH_RE:-chore/renovate-}"
LIMIT="${RENOVATE_PRS_LIMIT:-100}"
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

# --- probe: open PRs on the bot branch contract ---
pr_list=""
pr_list="$(mise run gt:agent -- pr list -R "$REPO" --state open --limit "$LIMIT" 2>/dev/null || true)"
if [[ -z "$pr_list" ]]; then
  echo "ERROR: gt pr list returned nothing (Forgejo unreachable or output unparsable)."
  exit 2
fi

bot_lines="$(grep -F "$BRANCH_RE" <<<"$pr_list" || true)"
if [[ -z "$bot_lines" ]]; then
  log "renovate-prs: OK — no open $BRANCH_RE* PRs."
  mkdir -p "$(dirname "$STATE_FILE")"
  printf '' > "$STATE_FILE"
  exit 0
fi

# --- per-PR checks: actionable = zero pending + zero failing rows ---
actionable=""
backlog=""
while IFS= read -r line; do
  num="${line%%[[:space:]]*}"
  [[ "$num" =~ ^[0-9]+$ ]] || { echo "ERROR: unparsable pr list row: $line"; exit 2; }
  checks_out=""
  checks_out="$(mise run gt:agent -- pr checks -R "$REPO" "$num" 2>/dev/null || true)"
  if [[ -z "$checks_out" ]]; then
    echo "ERROR: gt pr checks returned nothing for #$num (unreachable or unparsable)."
    exit 2
  fi
  pending="$(grep -cP '\tpending\t' <<<"$checks_out" || true)"
  failing="$(grep -cP '\tfailure\t' <<<"$checks_out" || true)"
  if [[ "$pending" == 0 && "$failing" == 0 ]]; then
    actionable+="$num"$'\n'
  else
    backlog+="$num (pending=$pending failing=$failing)"$'\n'
  fi
done <<<"$bot_lines"

actionable="$(echo -n "$actionable" | sort -n -u)"
actionable_count=0
if [[ -n "$actionable" ]]; then actionable_count="$(wc -l <<<"$actionable")"; fi
backlog_count=0
if [[ -n "$backlog" ]]; then backlog_count="$(wc -l <<<"$backlog")"; fi

log "renovate-prs: actionable=$actionable_count backlog=$backlog_count"
if [[ -n "$actionable" ]]; then log "actionable:"; log "$actionable"; fi
if [[ -n "$backlog" ]]; then log "backlog (owned by CI/bot, do not arm):"; log "$backlog"; fi

# --- transition push (cron only): new actionable numbers only ---
previous=""
if [[ -f "$STATE_FILE" ]]; then previous="$(cat "$STATE_FILE" 2>/dev/null || true)"; fi
new_entries="$(comm -13 <(echo -n "$previous" | sort -n -u) <(echo -n "$actionable" | sort -n -u) || true)"

mkdir -p "$(dirname "$STATE_FILE")"
printf '%s\n' "$actionable" > "$STATE_FILE"

if [[ -n "$new_entries" ]]; then
  if [[ "$CRON" == 1 ]]; then
    curl -sS --max-time 15 -H "Title: renovate-prs: $(echo "$new_entries" | wc -l) new actionable" \
      --data-binary "$(printf 'renovate-prs actionable=%s backlog=%s, new: %s' "$actionable_count" "$backlog_count" "$(echo "$new_entries" | tr '\n' ' ')")" \
      "$NTFY_URL" >/dev/null 2>&1 \
      || { echo "ERROR: ntfy push failed."; exit 2; }
    echo "renovate-prs: pushed transition (new actionable: $(echo "$new_entries" | tr '\n' ' '))"
  fi
fi
exit 0
