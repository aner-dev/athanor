#!/usr/bin/env bash
# ocr-status.sh — "che, cómo va OCR": heartbeat del watcher + estado vivo de reviews.
# Read-only, never publishes, no necesita NTFY_URL. La fuente de verdad es la
# workstation (state file + Forgejo en vivo), nunca el teléfono.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GT="${OCR_GT:-$REPO_ROOT/scripts/gt-harness.sh --credential bao run}"
JQ_BIN="${OCR_JQ:-jq}"
REPO_SLUG="${OCR_REPO:-forgejo_admin/athanor}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="${OCR_FINDINGS_STATE_FILE:-$STATE_DIR/ocr-findings.state}"
LOG_FILE="$STATE_DIR/ocr-findings.log"

echo "== watcher heartbeat =="
if [[ -f "$STATE_FILE" ]]; then
  echo "state: $STATE_FILE ($(stat -c '%y' "$STATE_FILE" | cut -d. -f1), $(wc -l < "$STATE_FILE" | tr -d ' ') finding key(s) tracked)"
else
  echo "state: sin correr aún (el cron de 30min lo crea al primer run)"
fi
if [[ -f "$LOG_FILE" ]]; then
  echo "--- última corrida:"
  tail -n 2 "$LOG_FILE" | cut -c1-160
else
  echo "log: todavía sin corridas registradas"
fi

echo ""
echo "== PRs abiertos con review de ocr-bot =="
# shellcheck disable=SC2086
PRS="$($GT pr list --state open --limit 50 2>/dev/null | grep -E '^[0-9]+[[:space:]]' | awk '{print $1}' || true)"
if [[ -z "$PRS" ]]; then echo "(sin PRs abiertos)"; exit 0; fi
found=0
for pr in $PRS; do
  # shellcheck disable=SC2086
  revs="$($GT api "/repos/$REPO_SLUG/pulls/$pr/reviews" 2>/dev/null | "$JQ_BIN" -r '.[]? | select(.user.login=="ocr-bot" and ((.body // "")|contains("open-code-review"))) | "\(.id) \(.submitted_at // "?") \(((.body // "") | gsub("[\n\t]"; " ") | split("---")[0] | cut -c1-120))"' 2>/dev/null || true)"
  if [[ -n "$revs" ]]; then
    found=1
    while IFS= read -r r; do echo "#$pr review: $r"; done <<< "$revs"
  fi
done
[[ "$found" == 0 ]] && echo "(ningún PR abierto tiene review de ocr-bot)"

echo ""
echo "== findings critical/high/medium trackeados (dictamen humano pendiente) =="
if [[ -f "$STATE_FILE" ]] && [[ -s "$STATE_FILE" ]]; then
  grep -E ':(critical|high|medium):' "$STATE_FILE" | cut -d: -f1,3- | sort -u | head -20
else
  echo "(vacío)"
fi
echo ""
echo "Detalle: skill ocr-review + docs/guides/ocr-human-guide.md"
