#!/usr/bin/env bash
# capacity-digest-cron.sh — monthly capacity digest to an EXTERNAL ntfy topic.
#
# The CI monthly workflow (.forgejo/workflows/capacity-review.yaml) publishes
# the digest as a job summary; THIS script is the workstation lane that pushes
# the same digest to your phone. External ntfy.sh topic on purpose: the digest
# must survive a gateway/cluster outage, and no internal credential may live
# in a cron line. The URL never lands in the repo.
#
# Usage:
#   ./scripts/capacity-digest-cron.sh          # verbose human report (dry-run, no POST)
#   ./scripts/capacity-digest-cron.sh --cron   # quiet: POST digest, stdout only on error
#
# Automation (monthly workstation cron, day 1 00:05):
#   5 0 1 * * NTFY_URL=https://ntfy.sh/homelab-capacity-<long-random> /home/aner/workspaces/homelab/scripts/capacity-digest-cron.sh --cron >> /home/aner/.local/state/capacity-digest.log 2>&1
# NTFY_URL is mandatory for scheduled runs (exits 2 without it). Topic minting
# is a human ritual: publish once to a fresh https://ntfy.sh/homelab-capacity-$(random 24)
# URL and subscribe the phone; the URL lives only in the crontab.
#
# Environment:
#   NTFY_URL   REQUIRED in --cron mode (external topic URL).
#
# Exit codes (watcher standard): 0 = digest produced/posted (any verdict);
# 2 = cannot run (tools missing, NTFY_URL absent in --cron, POST failed).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
NTFY_URL="${NTFY_URL:-}"

CRON=0
if [[ "${1:-}" == "--cron" ]]; then CRON=1; fi
if [[ "$CRON" == 1 && -z "$NTFY_URL" ]]; then
  echo "ERROR: NTFY_URL is required in --cron mode."
  exit 2
fi
command -v yq >/dev/null 2>&1 || { echo "ERROR: yq missing (mise install --locked yq)."; exit 2; }
command -v curl >/dev/null 2>&1 || { echo "ERROR: curl missing."; exit 2; }

say() { if [[ "$CRON" == 0 ]]; then echo "$*"; fi; }

INV="$SCRIPT_DIR/capacity-cluster-inventory.sh"
SNAP="$SCRIPT_DIR/../docs/guides/capacity-cluster-plane.md"
CHECK_OUT="$("$INV" --check 2>&1 || true)"
if printf '%s\n' "$CHECK_OUT" | grep -q 'in sync'; then DRIFT='snapshot in sync'; else DRIFT='snapshot CON DRIFT (regenerar)'; fi
GATE_OUT="$("$INV" --gate 2>&1 || true)"

TOTALS="$(grep -A 4 'Steady-state totals' "$SNAP" | grep 'Requests:' || echo 'Requests: unknown')"
CAP_LINE="$(grep -i 'absolute request caps' "$SNAP" || echo 'caps: unknown')"
MISSING_N="$(printf '%s\n' "$GATE_OUT" | grep -cE '^(::error::|- )' || true)"
if printf '%s\n' "$GATE_OUT" | grep -q 'exceed absolute cap'; then VERDICT="ROJO: sobre el cap"; TAGS="rotating_light,chart_decreasing"; else VERDICT="verde: dentro del cap"; TAGS="white_check_mark,chart_with_upwards_trend"; fi

DIGEST="$(printf 'Capacity digest mensual %s\n%s\n%s\n%s\nFindings con evidencia: %s\nDetalle: job summary del workflow capacity-review (Forgejo Actions).' \
  "$(date +%F)" "$TOTALS" "$CAP_LINE" "$DRIFT" "$MISSING_N")"

say "$DIGEST"
say "Verdict: $VERDICT"

if [[ "$CRON" == 1 ]]; then
  if curl -sS --max-time 30 -d "$DIGEST" \
      -H "Title: capacity digest mensual ($VERDICT)" -H "Tags: $TAGS,homelab" \
      "$NTFY_URL" >/dev/null; then
    exit 0
  else
    echo "ERROR: POST to ntfy failed."
    exit 2
  fi
fi
