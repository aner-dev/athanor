#!/usr/bin/env bash
# sync-listening-log.sh — cron-job (DOES things): polls Audiobookshelf
# listening progress and appends new facts to the vault listening log.
#
# WHAT IT DOES
#   GET <ABS_URL>/api/authorize (Bearer token) -> user.mediaProgress[] ->
#   diff against the state file -> append one line per new/advanced entry:
#     - 2026-11-18 21:14 | audiobookshelf | <item title> | 33% (1980/6002s)
#   Titles resolve best-effort via /api/items/<id> (falls back to the raw
#   libraryItemId when the lookup fails — the fact is never dropped for a
#   missing title).
#
# WHY IT LIVES ON THE WORKSTATION
#   The vault (~/pkm) and the ABS token (OpenBao host plane) both live on the
#   host; a cluster Job can reach neither. Reporters never gate: this script
#   appends facts, never judges. Cron-job shape (does things), so it is
#   wrapped with scripts/cron-notify.sh, never posting ntfy itself.
#
# Usage:
#   ABS_TOKEN=... ./scripts/sync-listening-log.sh            # verbose report
#   ABS_TOKEN=... ./scripts/sync-listening-log.sh --cron     # quiet: output only on new entries/error
#
# Automation (daily workstation cron, evening slot — progress is a daily grain):
#   0 22 * * * /home/aner/workspaces/homelab/scripts/cron-notify.sh listening-log -- /home/aner/workspaces/homelab/scripts/sync-listening-log.sh --cron >> /home/aner/.local/state/listening-log.log 2>&1
# (ABS_TOKEN exported from the host session, e.g. via `mise run bao:...`
# into the cron environment — never committed, never in this file.)
#
# Environment:
#   ABS_TOKEN                  REQUIRED (Bearer token, host-plane only).
#   ABS_URL                    base URL (default https://audiobookshelf.athanor.local)
#   VAULT_LOG                  listening-log path (default ~/pkm/001 - captura/listening-log.md)
#   LISTENING_LOG_STATE_FILE   override the state file location (tests use a temp file)
# State file (never committed):
#   <itemId>|<episodeId or -> lastUpdate progress isFinished
#
# Exit codes: 0 = sync completed (any verdict); 2 = state undetermined
# (no token, ABS unreachable, output unparsable, vault unwritable).

set -euo pipefail

CRON=0
if [ "${1:-}" = "--cron" ]; then CRON=1; fi

ABS_URL="${ABS_URL:-https://audiobookshelf.athanor.local}"
VAULT_LOG="${VAULT_LOG:-$HOME/pkm/001 - captura/listening-log.md}"
STATE_FILE="${LISTENING_LOG_STATE_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/listening-log.state}"

log() { if [ "$CRON" -eq 0 ]; then printf '%s\n' "$*"; fi; }
die2() { printf 'sync-listening-log: %s\n' "$*" >&2; exit 2; }
[ -n "${ABS_TOKEN:-}" ] || die2 "ABS_TOKEN is not set (host-plane only, never committed)"
command -v jq >/dev/null || die2 "jq is required"
command -v curl >/dev/null || die2 "curl is required"

touch "$STATE_FILE" 2>/dev/null || die2 "state file not writable: $STATE_FILE"
mkdir -p "$(dirname "$VAULT_LOG")" 2>/dev/null || die2 "vault dir not writable"
touch "$VAULT_LOG" 2>/dev/null || die2 "vault log not writable: $VAULT_LOG"

auth="$(curl -sf --max-time 20 -H "Authorization: Bearer $ABS_TOKEN" "$ABS_URL/api/authorize" 2>/dev/null)" \
  || die2 "ABS unreachable: $ABS_URL/api/authorize"
echo "$auth" | jq -e '.user.mediaProgress' >/dev/null 2>&1 \
  || die2 "ABS response has no .user.mediaProgress"

now="$(date '+%Y-%m-%d %H:%M')"
new=0
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

while IFS=$'\t' read -r key last prog fin; do
  [ -n "$key" ] || continue
  stored="$(grep -F "$key " "$STATE_FILE" 2>/dev/null | tail -n 1 || true)"
  # shellcheck disable=SC2086
  set -- $stored
  if [ -n "${2:-}" ] && [ "$last" -le "${2:-0}" ]; then continue; fi
  item="${key%%|*}"
  title="$(curl -sf --max-time 10 -H "Authorization: Bearer $ABS_TOKEN" \
    "$ABS_URL/api/items/$item" 2>/dev/null | jq -r '.media.metadata.title // empty' 2>/dev/null || true)"
  [ -n "$title" ] || title="$item"
  pct="$(awk -v p="$prog" 'BEGIN{printf "%.0f", p*100}')"
  printf -- '- %s | audiobookshelf | %s | %s%%\n' "$now" "$title" "$pct" >> "$VAULT_LOG"
  log "new: $title $pct% (lastUpdate $last)"
  new=$((new + 1))
done < <(echo "$auth" | jq -r '.user.mediaProgress[] | "\(.libraryItemId)|\((.episodeId // "-"))\t\(.lastUpdate)\t\(.progress)\t\(.isFinished)"' 2>/dev/null || true)

# Rewrite state with the latest snapshot (append-only would grow forever).
echo "$auth" | jq -r '.user.mediaProgress[] | "\(.libraryItemId)|\((.episodeId // "-")) \(.lastUpdate) \(.progress) \(.isFinished)"' > "$tmp" 2>/dev/null \
  || die2 "could not render state snapshot"
cat "$tmp" > "$STATE_FILE"

log "sync done: $new new entr$( [ "$new" -eq 1 ] && echo 'y' || echo 'ies' )"
if [ "$CRON" -eq 1 ] && [ "$new" -gt 0 ]; then printf 'sync-listening-log: %d new entries\n' "$new"; fi
exit 0
