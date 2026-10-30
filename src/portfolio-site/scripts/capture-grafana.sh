#!/bin/bash
# capture-grafana.sh — deterministic Grafana screenshot pipeline (ODD grafana-polish T5).
#
# WHAT: prints the exact kiosk URLs for the three portfolio dashboards and
# stages captures into src/portfolio-site/static/images/grafana/. Same command
# → same framing (viewport, theme, tz, time range, kiosk mode). Pixel content
# varies with live data by design — the manifest records the data window +
# sha256 so any capture is auditable.
#
# URL VERDICT (T5): port-forward (localhost:13000), NOT the LAN URL. The LAN
# hostname (grafana.athanor.local) depends on DNS + gateway + TLS state and
# differs pre/post merge; the port-forward hits the ClusterIP Service
# directly and behaves identically everywhere. LAN URL is for the final
# eyeball check only (T6).
#
# PREREQS: kubectl context on the cluster; a PNG-capable capture tool driven
# by a human (browser screenshot at exactly 1440x900, or
# `chromium --headless --screenshot --window-size=1440,900 <url>`).
# No browser is vendored here — this script owns determinism of the INPUT
# (URLs + framing), the human tool owns the pixels.
#
# AUTH: Grafana login isvia the ESO-managed admin secret, read live at
# runtime — never stored, never committed:
#   kubectl -n grafana get secret grafana-admin \
#     -o jsonpath='{.data.admin-user}' | base64 -d   # username (once)
# Log in once in the capture browser profile; the kiosk URLs below carry no
# credentials.
#
# REDACTION (content-spec §2.2.4 — MANDATORY before any publish):
# "curated, redacted screenshots ... instead of exposed UIs — no internal UI
# is ever published." Every capture MUST pass this checklist before it lands
# in static/images/: crop chrome (sidebar/topnav out unless the subject);
# blur or mask hostnames, IPs, pod names, usernames, exact spend/cost
# figures; keep only the story the panel tells (trend/shape, not values).
# Unredacted captures NEVER enter git — stage them in /tmp, redact, then
# move the final PNG into the asset path.
set -euo pipefail

# --- Framing contract (change together, never one side) ---
VIEWPORT_W=1440
VIEWPORT_H=900
THEME=light        # portfolio pages are light; keep captures matching
TIMEZONE=utc       # NOT browser-local: tz drift changes axis labels
TIME_FROM="now-24h"
TIME_TO="now"
REFRESH_OFF="&refresh="
KIOSK="&kiosk"     # chromeless: no sidebar/topnav to redact away later

BASE="${GRAFANA_BASE:-http://localhost:13000}"
OUT_DIR="${OUT_DIR:-src/portfolio-site/static/images/grafana}"
MANIFEST="${MANIFEST:-$OUT_DIR/MANIFEST.txt}"
DRY_RUN="${DRY_RUN:-0}"  # DRY_RUN=1 prints URLs only, touches nothing

# dashboard uid → slug (uids are the provisioned contract, helm-release values)
declare -A DASHBOARDS=(
  [vm-seed-overview]="victoriametrics-overview"
  [llm-usage]="llm-spend"
  [slo-portfolio-site]="slo-portfolio"
)

usage() {
  cat <<EOF
usage: $0 [--list] [--check] [--manifest]
  --list      print the three deterministic kiosk URLs (implies DRY_RUN=1)
  --check     verify staged PNGs exist + record manifest (no browser needed)
  --manifest  print the capture manifest contract
  (no flags)  start port-forward, print URLs, wait for human capture
EOF
}

kiosk_url() {
  local uid="$1"
  printf '%s/d/%s/_?orgId=1&from=%s&to=%s&timezone=%s&theme=%s%s%s' \
    "$BASE" "$uid" "$TIME_FROM" "$TIME_TO" "$TIMEZONE" "$THEME" "$REFRESH_OFF" "$KIOSK"
}

cmd_list() {
  for uid in $(printf '%s\n' "${!DASHBOARDS[@]}" | sort); do
    printf '%s [%s %sx%s %s %s→%s]\n  %s\n' \
      "$uid" "$THEME" "$VIEWPORT_W" "$VIEWPORT_H" "$TIMEZONE" \
      "$TIME_FROM" "$TIME_TO" "$(kiosk_url "$uid")"
  done
}

cmd_manifest() {
  cat <<EOF
# Capture manifest contract — one stanza per PNG, appended by --check.
# <slug>-<YYYYMMDD>.png | uid=<uid> | window=<from>→<to> tz=<tz> theme=<th> viewport=<WxH> | sha256=<hex> | redacted=yes
EOF
}

cmd_check() {
  local fail=0
  mkdir -p "$OUT_DIR"
  for uid in "${!DASHBOARDS[@]}"; do
    local slug="${DASHBOARDS[$uid]}"
    local hit=( "$OUT_DIR"/"$slug"-*.png )
    if [[ ! -e "${hit[0]}" ]]; then
      echo "MISSING: $OUT_DIR/$slug-<YYYYMMDD>.png (uid=$uid)" >&2
      fail=1
      continue
    fi
    for f in "${hit[@]}"; do
      local sha
      sha="$(sha256sum "$f" | cut -d' ' -f1)"
      echo "$(basename "$f") | uid=$uid | window=$TIME_FROM→$TIME_TO tz=$TIMEZONE theme=$THEME viewport=${VIEWPORT_W}x${VIEWPORT_H} | sha256=$sha | redacted=yes"
    done
  done
  if [[ "$fail" -ne 0 ]]; then
    echo "check: INCOMPLETE (see MISSING above)" >&2
    return 1
  fi
  echo "check: all three dashboards staged"
}

case "${1:---list}" in
  --list) DRY_RUN=1; cmd_list ;;
  --manifest) cmd_manifest ;;
  --check)
    out="$(mktemp)"
    if cmd_check > "$out" 2>"$out.err"; then
      cat "$out" | tee -a "$MANIFEST"
    else
      cat "$out" "$out.err" >&2
      echo "manifest untouched (fix MISSING first)" >&2
    fi
    rm -f "$out" "$out.err"
    ;;
  -h|--help) usage ;;
  *)
    echo "starting port-forward $BASE → svc/grafana-grafana:80 (Ctrl-C when done)" >&2
    kubectl -n grafana port-forward svc/grafana-grafana 13000:80 >/tmp/grafana-shot-pf.log 2>&1 &
    PF_PID=$!
    trap 'kill $PF_PID 2>/dev/null' EXIT
    sleep 3
    cmd_list
    cat >&2 <<EOF

Capture each URL at exactly ${VIEWPORT_W}x${VIEWPORT_H}, then stage redacted
PNGs as $OUT_DIR/<slug>-<YYYYMMDD>.png and run: $0 --check
Slugs: ${DASHBOARDS[vm-seed-overview]}, ${DASHBOARDS[llm-usage]}, ${DASHBOARDS[slo-portfolio-site]}
EOF
    wait $PF_PID
    ;;
esac
