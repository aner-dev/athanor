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
# Undetermined is loud here too: a dead bao session must read as
# "can't tell", never as "no hay nada".
# shellcheck disable=SC2086
if ! RAW_PRS="$($GT pr list --state open --limit 50 2>/dev/null)"; then
  echo "Forgejo inalcanzable (¿sesion bao viva?) — indeterminado."; exit 2
fi
PRS="$(printf '%s\n' "$RAW_PRS" | grep -E '^[0-9]+[[:space:]]' | awk '{print $1}' || true)"
if [[ -z "$PRS" ]]; then echo "(sin PRs abiertos)"; exit 0; fi
found=0
for pr in $PRS; do
  # shellcheck disable=SC2086
  if ! RJ="$($GT api "/repos/$REPO_SLUG/pulls/$pr/reviews" 2>/dev/null)"; then
    echo "reviews inalcanzables para PR #$pr — indeterminado."; exit 2
  fi
  revs=""
  if printf '%s' "$RJ" | "$JQ_BIN" -e 'type == "array"' >/dev/null 2>&1; then
    revs="$(printf '%s' "$RJ" | "$JQ_BIN" -r '.[]? | select(.user.login=="ocr-bot" and ((.body // "")|contains("open-code-review"))) | "\(.id) \(.submitted_at // "?") \(((.body // "") | gsub("[\n\t]"; " ") | split("---"))[0][0:120]))"')"
  else
    echo "payload no-JSON-array para PR #$pr — indeterminado."; exit 2
  fi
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
echo "== revisión T (cada 30 días, mínimo 5 datapoints nuevos) =="
T_BASE="2026-11-28"; T_N0=11
now_s=$(date +%s); base_s=$(date -d "$T_BASE" +%s)
elapsed=$(( (now_s - base_s) / 86400 ))
MEAS="$REPO_ROOT/docs/audits/OCR_PILOT_MEASUREMENTS.md"
if [[ -f "$MEAS" ]]; then
  n_total=$(grep -cE '^\| D[0-9]+' "$MEAS" || true)
else
  n_total=$T_N0
fi
n_new=$(( n_total - T_N0 ))
echo "base $T_BASE (N=$T_N0) — hoy día +$elapsed, N=$n_total ($n_new nuevos)"
if [[ "$elapsed" -ge 30 && "$n_new" -ge 5 ]]; then
  echo "TOCA REVISAR: ventana cumplida con muestra suficiente."
elif [[ "$elapsed" -ge 30 ]]; then
  echo "ventana cumplida pero faltan $(( 5 - n_new )) datapoints: rueda al mes siguiente."
else
  echo "faltan $(( 30 - elapsed )) días (y 5 nuevos mínimo)."
fi
echo ""
echo "Detalle: skill ocr-review + docs/guides/ocr-human-guide.md"
