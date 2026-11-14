#!/usr/bin/env bash
# Synthetic ARP Watchdog for Cilium L2 Announcer
# Detects silent L2 announcer (ARP responder not answering) and alerts via ntfy
#
# This script should be run periodically (e.g., every 5 minutes) from a CronJob
# or systemd timer on a separate host in the same L2 segment.
#
# Usage: arp-watchdog.sh [--vip 192.168.100.240] [--interface eth0] [--ntfy-topic <topic>]

set -euo pipefail

# Default VIPs to check (the ones from CiliumLoadBalancerIPPool)
DEFAULT_VIPS=(
    "192.168.100.240"  # external-gateway
    "192.168.100.241"  # internal-gateway
    "192.168.100.242"  # blocky
    "192.168.100.243"  # forgejo-ssh
)

INTERFACE="${INTERFACE:-eth0}"
NTFY_TOPIC="${NTFY_TOPIC:-athanor-ci}"
NTFY_SERVER="${NTFY_SERVER:-https://ntfy.athanor.local}"
TIMEOUT="${TIMEOUT:-5}"
ALERT_COOLDOWN="${ALERT_COOLDOWN:-300}"  # 5 minutes between alerts for same VIP

VIPS=("${DEFAULT_VIPS[@]}")

usage() {
    cat <<EOF
Usage: $0 [options]
Options:
  --vip IP              VIP to check (can be specified multiple times)
  --interface IFACE     Network interface to use (default: eth0)
  --ntfy-topic TOPIC    ntfy topic for alerts (default: athanor-ci)
  --ntfy-server URL     ntfy server URL (default: https://ntfy.athanor.local)
  --timeout SEC         arping timeout in seconds (default: 5)
  --cooldown SEC        Alert cooldown in seconds (default: 300)
  -h, --help            Show this help
EOF
    exit 1
}

while [[ $# -gt 0 ]]; do
    case $1 in
        --vip)
            VIPS+=("$2")
            shift 2
            ;;
        --interface)
            INTERFACE="$2"
            shift 2
            ;;
        --ntfy-topic)
            NTFY_TOPIC="$2"
            shift 2
            ;;
        --ntfy-server)
            NTFY_SERVER="$2"
            shift 2
            ;;
        --timeout)
            TIMEOUT="$2"
            shift 2
            ;;
        --cooldown)
            ALERT_COOLDOWN="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage
            ;;
    esac
done

# Check if arping is available
if ! command -v arping &>/dev/null; then
    echo "ERROR: arping not found. Install iputils-arping or equivalent." >&2
    exit 1
fi

# Check if ntfy is available (or curl)
if ! command -v ntfy &>/dev/null && ! command -v curl &>/dev/null; then
    echo "ERROR: neither ntfy nor curl found. Cannot send alerts." >&2
    exit 1
fi

send_alert() {
    local title="$1"
    local message="$2"
    local priority="${3:-high}"
    local tags="${4:-warning,cilium,l2-announcer}"

    if command -v ntfy &>/dev/null; then
        ntfy publish -t "$tags" -p "$priority" "$NTFY_TOPIC" "$message" 2>/dev/null || true
    elif command -v curl &>/dev/null; then
        curl -s -X POST -H "Title: $title" -H "Priority: $priority" -H "Tags: $tags" -d "$message" "$NTFY_SERVER/$NTFY_TOPIC" 2>/dev/null || true
    fi
}

# Cooldown tracking
COOLDOWN_DIR="/tmp/arp-watchdog-cooldown"
mkdir -p "$COOLDOWN_DIR"

check_vip() {
    local vip="$1"
    local cooldown_file="$COOLDOWN_DIR/$vip"

    # Check cooldown
    if [[ -f "$cooldown_file" ]]; then
        local last_alert now
        last_alert=$(cat "$cooldown_file" 2>/dev/null || echo 0)
        now=$(date +%s)
        if (( now - last_alert < ALERT_COOLDOWN )); then
            return 0  # Still in cooldown, skip alert
        fi
    fi

    # Try ARP request (broadcast) - this tests if the kernel answers ARP
    # arping -c 3 -w "$TIMEOUT" -I "$INTERFACE" "$vip" will send 3 requests and wait for replies
    if arping -c 3 -w "$TIMEOUT" -I "$INTERFACE" "$vip" >/dev/null 2>&1; then
        # ARP response received - VIP is alive
        rm -f "$cooldown_file" 2>/dev/null || true
        return 0
    fi

    # ARP failed - VIP is silent
    echo "ALERT: VIP $vip on $INTERFACE is not responding to ARP!"
    send_alert \
        "Cilium L2 Announcer Silent: $vip" \
        "VIP $vip on interface $INTERFACE is not responding to ARP requests. The Cilium L2 announcer may be silent (ARP responder not answering). This typically happens after node reboot when the agent takes longer than the lease duration to start. Check cilium-agent logs and lease status." \
        "high" \
        "critical,cilium,l2-announcer,arp"

    # Update cooldown
    date +%s > "$cooldown_file"
    return 1
}

main() {
    local failed=0
    local total=${#VIPS[@]}

    echo "Checking ${#VIPS[@]} VIPs on interface $INTERFACE..."

    for vip in "${VIPS[@]}"; do
        if ! check_vip "$vip"; then
            ((failed++))
        else
            echo "OK: $vip responds to ARP"
        fi
    done

    if (( failed > 0 )); then
        echo "RESULT: $failed/$total VIPs failed ARP check"
        exit 1
    else
        echo "RESULT: All $total VIPs responding to ARP"
        exit 0
    fi
}

main "$@"