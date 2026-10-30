#!/usr/bin/env bash
# arp-watchdog.sh — synthetic ARP watchdog for the Cilium L2 announcer.
#
# Probes every L2-announced VIP with ARP and pushes to ntfy on silence.
# VIPs are DISCOVERED at runtime from the Kubernetes API, never hardcoded:
#   Services labelled athanor.io/l2-announced=true
#     (.status.loadBalancer.ingress[].ip)
#   UNION Gateway API statuses (.status.addresses[] of type IPAddress).
# Extra VIPs can be appended with repeated --vip (workstation/standalone use);
# --no-discover skips the API entirely (manual list only).
#
# Contract (report-only, fail-loud, never silent green):
#   exit 0 = every discovered VIP answered ARP.
#   exit 1 = one or more VIPs silent (alert pushed, or push attempted).
#   exit 2 = state could not be determined: missing tools, no VIPs discovered
#            and none given, API unreachable, or the ntfy push failed.
# A scheduled run with nowhere to push, or nothing checked, is a failure —
# the exact blindness this watchdog exists to prevent.
#
# State: per-VIP alert cooldown files under $COOLDOWN_DIR (an emptyDir in the
# CronJob so the read-only root filesystem stays intact). State is runtime
# data, never committed.
#
# Environment (values, never secret material, in code):
#   INTERFACE     L2 interface for ARP probes (default: eth0).
#   NTFY_URL      topic URL for alerts
#                 (default: http://ntfy.ntfy.svc.cluster.local:8080/athanor-flux).
#   NTFY_TOKEN    optional Bearer token; when empty the push is anonymous and
#                 must be allowed by the ntfy ACL, else every run exits 2 until
#                 a token is provisioned (fail-loud by design).
#   TIMEOUT       per-VIP arping deadline in seconds (default: 5).
#   ALERT_COOLDOWN seconds between repeat alerts for the same VIP (default: 300).
#   COOLDOWN_DIR  cooldown state directory (default: /tmp/arp-watchdog).

set -euo pipefail

INTERFACE="${INTERFACE:-eth0}"
NTFY_URL="${NTFY_URL:-http://ntfy.ntfy.svc.cluster.local:8080/athanor-flux}"
NTFY_TOKEN="${NTFY_TOKEN:-}"
TIMEOUT="${TIMEOUT:-5}"
ALERT_COOLDOWN="${ALERT_COOLDOWN:-300}"
COOLDOWN_DIR="${COOLDOWN_DIR:-/tmp/arp-watchdog}"
NO_DISCOVER=0
MANUAL_VIPS=()

usage() {
    cat <<EOF
Usage: $0 [options]
Probes all L2-announced VIPs (API-discovered) with ARP; alerts via ntfy on silence.

Options:
  --vip IP              extra VIP to probe (repeatable; appended to discovery)
  --no-discover         skip K8s API discovery, probe --vip entries only
  --interface IFACE     L2 interface for ARP probes (default: eth0)
  --ntfy-url URL        ntfy topic URL (default: in-cluster athanor-flux topic)
  --timeout SEC         per-VIP arping deadline in seconds (default: 5)
  --cooldown SEC        seconds between repeat alerts for one VIP (default: 300)
  --cooldown-dir DIR    alert-cooldown state directory (default: /tmp/arp-watchdog)
  -h, --help            show this help
Exit codes: 0 = all VIPs answer; 1 = one or more silent; 2 = indeterminate.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --vip)
            MANUAL_VIPS+=("${2:?--vip requires an IP argument}")
            shift 2
            ;;
        --no-discover)
            NO_DISCOVER=1
            shift
            ;;
        --interface)
            INTERFACE="${2:?--interface requires an argument}"
            shift 2
            ;;
        --ntfy-url)
            NTFY_URL="${2:?--ntfy-url requires an argument}"
            shift 2
            ;;
        --timeout)
            TIMEOUT="${2:?--timeout requires an argument}"
            shift 2
            ;;
        --cooldown)
            ALERT_COOLDOWN="${2:?--cooldown requires an argument}"
            shift 2
            ;;
        --cooldown-dir)
            COOLDOWN_DIR="${2:?--cooldown-dir requires an argument}"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "ERROR: unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

# --- dependencies: fail exit 2, never limp on ---

for dep in arping curl jq; do
    if ! command -v "$dep" &>/dev/null; then
        echo "ERROR: required tool '$dep' not found." >&2
        exit 2
    fi
done

# --- VIP discovery from the Kubernetes API ---

# Prints one IPv4 per line. Returns nonzero when discovery was requested but
# the API could not be reached (caller decides: manual VIPs may still save it).
discover_vips() {
    if [[ "$NO_DISCOVER" -eq 1 ]]; then
        return 0
    fi
    local token_file=/var/run/secrets/kubernetes.io/serviceaccount/token
    local ca_file=/var/run/secrets/kubernetes.io/serviceaccount/ca.crt
    if [[ -z "${KUBERNETES_SERVICE_HOST:-}" || ! -r "$token_file" ]]; then
        echo "WARN: no in-cluster API credentials; skipping discovery." >&2
        return 1
    fi
    local api="https://${KUBERNETES_SERVICE_HOST}:${KUBERNETES_SERVICE_PORT:-443}"
    local token
    token="$(cat "$token_file")"
    local svc_json gw_json
    if ! svc_json="$(curl -fsS --max-time 10 --cacert "$ca_file" \
            -H "Authorization: Bearer $token" \
            "$api/api/v1/services?labelSelector=athanor.io%2Fl2-announced%3Dtrue")"; then
        echo "WARN: service discovery failed." >&2
        return 1
    fi
    if ! gw_json="$(curl -fsS --max-time 10 --cacert "$ca_file" \
            -H "Authorization: Bearer $token" \
            "$api/apis/gateway.networking.k8s.io/v1/gateways")"; then
        echo "WARN: gateway discovery failed." >&2
        return 1
    fi
    {
        printf '%s' "$svc_json" | jq -r \
            '.items[].status.loadBalancer.ingress[]? | select(.ip != null) | .ip'
        printf '%s' "$gw_json" | jq -r \
            '.items[].status.addresses[]? | select(.type == "IPAddress" and .value != null) | .value'
    } | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | sort -u || true
}

# --- alerting: curl --fail so a dead push is exit 2, never silent ---

send_alert() {
    local title="$1"
    local message="$2"
    local priority="${3:-high}"
    local tags="${4:-warning,cilium,l2-announcer}"
    local curl_args=(curl -fsS --max-time 15
        -H "Title: $title" -H "Priority: $priority" -H "Tags: $tags")
    if [[ -n "$NTFY_TOKEN" ]]; then
        curl_args+=(-H "Authorization: Bearer $NTFY_TOKEN")
    fi
    if ! "${curl_args[@]}" -d "$message" "$NTFY_URL" >/dev/null; then
        echo "ERROR: ntfy push to $NTFY_URL failed." >&2
        return 1
    fi
}

alert() {
    local title="$1"
    local message="$2"
    local priority="${3:-high}"
    local tags="${4:-warning,cilium,l2-announcer}"
    echo "ALERT: $title — $message" >&2
    send_alert "$title" "$message" "$priority" "$tags"
}

# --- probing ---

check_vip() {
    local vip="$1"
    local cooldown_file="$COOLDOWN_DIR/$vip"
    local arping_out=""
    if arping_out=$(arping -c 3 -w "$TIMEOUT" -I "$INTERFACE" "$vip" 2>&1); then
        rm -f "$cooldown_file" 2>/dev/null || true
        echo "OK: $vip answers ARP on $INTERFACE"
        return 0
    fi
    # arping failed: keep its stderr visible. A capability/environment error
    # (e.g. "socket: Operation not permitted") looks identical to silence
    # without this, and must never be misread as an L2 outage.
    echo "DEBUG arping exit=$? output: $arping_out" >&2
    echo "SILENT: $vip is not answering ARP on $INTERFACE" >&2
    local last_alert=0
    local now
    now="$(date +%s)"
    if [[ -f "$cooldown_file" ]]; then
        last_alert="$(cat "$cooldown_file" 2>/dev/null || echo 0)"
    fi
    if (( now - last_alert >= ALERT_COOLDOWN )); then
        if alert "Cilium L2 announcer silent: $vip" \
                "VIP $vip on $INTERFACE is not answering ARP. The Cilium L2 announcer may be silent after a reboot (agent slower than the lease). Check cilium-agent logs and lease status." \
                "high" "critical,cilium,l2-announcer,arp"; then
            printf '%s' "$now" > "$cooldown_file"
        else
            return 1
        fi
    else
        echo "INFO: alert for $vip still in cooldown; staying red without re-push." >&2
    fi
    return 1
}

main() {
    local discovered=()
    local discovery_failed=0
    if [[ "$NO_DISCOVER" -eq 0 ]]; then
        if mapfile -t discovered < <(discover_vips); then
            :
        else
            discovery_failed=1
        fi
    fi
    local vips=()
    if [[ "${#discovered[@]}" -gt 0 ]]; then
        vips+=("${discovered[@]}")
    fi
    if [[ "${#MANUAL_VIPS[@]}" -gt 0 ]]; then
        vips+=("${MANUAL_VIPS[@]}")
    fi
    # Deduplicate while preserving order.
    local uniq_vips=()
    local seen=" "
    local vip
    for vip in ${vips[@]+"${vips[@]}"}; do
        if [[ "$seen" != *" $vip "* ]]; then
            uniq_vips+=("$vip")
            seen+=" $vip "
        fi
    done
    if [[ "${#uniq_vips[@]}" -eq 0 ]]; then
        if [[ "$discovery_failed" -eq 1 ]]; then
            alert "ARP watchdog blind: VIP discovery failed" \
                "Could not reach the K8s API and no --vip entries were given. Nothing was checked." \
                "high" "warning,cilium,l2-announcer,watchdog"
        else
            alert "ARP watchdog blind: no L2 VIPs discovered" \
                "API discovery returned zero VIPs and no --vip entries were given. Either nothing is announced (label drift?) or discovery is broken." \
                "high" "warning,cilium,l2-announcer,watchdog"
        fi
        return 2
    fi

    mkdir -p "$COOLDOWN_DIR"
    echo "Checking ${#uniq_vips[@]} VIP(s) on $INTERFACE: ${uniq_vips[*]}"
    local failed=0
    for vip in "${uniq_vips[@]}"; do
        if ! check_vip "$vip"; then
            failed=$((failed + 1))
        fi
    done
    if [[ "$failed" -gt 0 ]]; then
        echo "RESULT: $failed/${#uniq_vips[@]} VIP(s) silent" >&2
        return 1
    fi
    echo "RESULT: all ${#uniq_vips[@]} VIP(s) answering ARP"
    return 0
}

main "$@"
