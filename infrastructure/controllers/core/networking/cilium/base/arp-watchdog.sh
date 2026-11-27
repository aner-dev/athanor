#!/usr/bin/env bash
# arp-watchdog.sh — synthetic datapath watchdog for the Cilium L2 announcer.
#
# Probes every L2-announced VIP with TCP against its real service ports and
# pushes to ntfy when the datapath is dark. ARP is diagnostic context ONLY:
# on a single-node cluster our own ARP broadcast never re-enters eth0 ingress,
# so the Cilium BPF responder cannot hear self-probes — ARP SILENT from the
# lease-holder itself is vantage artifact, never verdict (proven 2026-10-30:
# laptop hears 5/5 ANSWER, node hears 0/5, L4/L7 green throughout).
# VIPs AND their ports are DISCOVERED at runtime from the Kubernetes API,
# never hardcoded:
#   Services labelled athanor.io/l2-announced=true
#     (ingress IP + spec.ports)
#   UNION Gateway API statuses (status addresses + spec.listeners ports).
# Extra VIPs can be appended with repeated --vip IP[:port,port]
# (workstation/standalone use); --no-discover skips the API entirely.
#
# Verdict is L4 ONLY: a VIP is green as soon as one of its known service
# ports completes a TCP handshake. Payload health is a SEPARATE, OPTIONAL L7
# diagnostic (`l7_note`) that never flips a verdict. Reason (2026-11-25): the
# TS2021 front ends legitimately answer a bare GET with HTTP 400 or with no
# HTTP at all, because they want `Upgrade: tailscale-control-protocol`
# byte-for-byte — .244 (headscale plaintext :80 -> :8080, apps/headscale/base/
# service-plaintext.yaml) and .245 (HAProxy `mode tcp` TLS front on :443 ->
# headscale:8080, ADR-137/138, apps/headscale/base/haproxy/) were both
# reported DARK by an HTTP-200 expectation no honest probe can satisfy. A
# plaintext listener probed over https:// yields code 000 and an opaque TCP
# front is not an HTTP server at all, so "no HTTP response" is expected there,
# never evidence of a broken datapath.
#
# Contract (report-only, fail-loud, never silent green):
#   exit 0 = every discovered VIP answered TCP on a known service port, OR
#            the node is inside its boot window and the sweep was deferred
#            (an explicit `GRACE:` line says so — never a silent green).
#   exit 1 = one or more VIPs dark (alert pushed, or push attempted),
#            including a VIP with no known service ports (discovery
#            gap — fail-loud, never assumed healthy).
#   exit 2 = state could not be determined: missing tools, no VIPs discovered
#            and none given, API unreachable, or the
#            ntfy push failed.
# A scheduled run with nowhere to push, or nothing checked, is a failure —
# the exact blindness this watchdog exists to prevent.
#
# Boot window (2026-11-27, odd/tasks/arp-watchdog-boot-grace.md): the node
# reboots daily through safeoff (~08:30, ~6 min to come back) and this Job runs
# every 5 minutes, so before the grace EVERY reboot manufactured 1-3 red Jobs
# plus ~20 hours of `Error` pods for a VIP set that was dark only because
# nothing was listening yet — measured mid-boot: `DARK: 192.168.100.247`,
# `RESULT: 4/8 VIP(s) dark or unverifiable`, and `Complete 1/1` 30 seconds
# later. Inside BOOT_GRACE the sweep is skipped BEFORE discovery (the API is
# usually not answering yet either, and a failed discovery is another exit 2)
# and the run prints the grace with its remaining seconds and exits 0. Past the
# window nothing changes: the grace is a time bound, never a weaker probe.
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
#   TIMEOUT       per-probe deadline in seconds, shared by the TCP verdict
#                 and the L7 diagnostic (default: 5).
#   BOOT_GRACE    seconds after node boot during which the sweep is deferred
#                 (default: 900). 900 is the calibration the datapath VMRule
#                 already uses (time() - max(node_boot_time_seconds) < 900,
#                 i.e. 2.5x the 6-minute healthy boot path); 0 disables it.
#   PROC_ROOT     /proc override for tests (default /proc).
#   ALERT_COOLDOWN seconds between repeat alerts for the same VIP (default: 300).
#   COOLDOWN_DIR  cooldown state directory (default: /tmp/arp-watchdog).

set -euo pipefail

INTERFACE="${INTERFACE:-eth0}"
NTFY_URL="${NTFY_URL:-http://ntfy.ntfy.svc.cluster.local:8080/athanor-flux}"
NTFY_TOKEN="${NTFY_TOKEN:-}"
TIMEOUT="${TIMEOUT:-5}"
ALERT_COOLDOWN="${ALERT_COOLDOWN:-300}"
COOLDOWN_DIR="${COOLDOWN_DIR:-/tmp/arp-watchdog}"
BOOT_GRACE="${BOOT_GRACE:-900}"
PROC_ROOT="${PROC_ROOT:-/proc}"
NO_DISCOVER=0
MANUAL_VIPS=()

usage() {
    cat <<EOF
Usage: $0 [options]
Probes all L2-announced VIPs (API-discovered) with TCP; alerts via ntfy when dark.
Verdict is TCP-only: an L7 (HTTP) response is printed as context and never
changes the result, because TS2021 front ends answer a bare GET with 400.
Inside the node's boot window (BOOT_GRACE, default 900s) the sweep is deferred:
the run prints a GRACE line with the remaining seconds and exits 0.

Options:
  --vip IP[:port,port]  extra VIP to probe (repeatable; appended to discovery)
  --no-discover         skip K8s API discovery, probe --vip entries only
  --interface IFACE     L2 interface for ARP probes (default: eth0)
  --ntfy-url URL        ntfy topic URL (default: in-cluster athanor-flux topic)
  --timeout SEC         per-probe deadline in seconds (default: 5)
  --cooldown SEC        seconds between repeat alerts for one VIP (default: 300)
  --cooldown-dir DIR    alert-cooldown state directory (default: /tmp/arp-watchdog)
  -h, --help            show this help
Exit codes: 0 = all VIPs serve TCP; 1 = one or more dark/unverifiable; 2 = indeterminate.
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
# curl+jq are REQUIRED (probes + discovery). arping is OPTIONAL: since the
# TCP-first flip it is diagnostic context only, so a box without it still
# gets full verdicts (workstation runs, slim images).

for dep in curl jq; do
    if ! command -v "$dep" &>/dev/null; then
        echo "ERROR: required tool '$dep' not found." >&2
        exit 2
    fi
done
if ! command -v arping &>/dev/null; then
    echo "WARN: 'arping' not found; ARP context will be skipped." >&2
fi

# --- boot window: the node's boot age, from inside the pod ---
# Prints the node's uptime in whole seconds, or returns 1 when it cannot be
# measured. Source: /proc/uptime, whose first field is seconds since boot.
# TRADEOFF, in one line: /proc/uptime is NOT namespaced, so a hostNetwork pod
# reads the NODE's real boot age with no API call and no RBAC — but it is a
# Linux /proc detail rather than a declared Kubernetes signal, and it cannot
# tell a young kernel from a young cluster. The two Kubernetes-native
# alternatives are unavailable here and would be worse anyway: the node Ready
# condition's lastTransitionTime needs `get nodes` (this serviceAccount is
# granted only `list services` / `list gateways`) and a Ready flap without a
# reboot reads as young, and a system-pod start time needs `list pods` and
# belongs to the cluster's age, not the node's.
node_uptime_seconds() {
    local raw
    if ! raw="$(cat "$PROC_ROOT/uptime" 2>/dev/null)"; then
        return 1
    fi
    raw="${raw%% *}" # first field only: "seconds_since_boot idle_seconds"
    if [[ ! "$raw" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
        return 1
    fi
    printf '%s\n' "${raw%%.*}"
}

# --- VIP discovery from the Kubernetes API ---

# Prints one "IP port,port,..." line per announced VIP ("IP" bare when no
# ports are discoverable — caller treats that as unverifiable, never healthy).
# Ports come from the same objects that own the address (Service spec.ports
# for LB ingress IPs, Gateway spec.listeners for status addresses), so probes
# track the real datapath. Returns nonzero when discovery was requested but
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
        printf '%s' "$svc_json" | jq -r '
            .items[]
            | (.status.loadBalancer.ingress[]? | select(.ip != null) | .ip) as $ip
            | select($ip != null)
            | "\($ip) \([.spec.ports[]? | select(.port != null) | .port] | unique | map(tostring) | join(","))"'
        printf '%s' "$gw_json" | jq -r '
            .items[]
            | (.status.addresses[]? | select(.type == "IPAddress" and .value != null) | .value) as $addr
            | select($addr != null)
            | "\($addr) \([.spec.listeners[]? | select(.port != null) | .port] | unique | map(tostring) | join(","))"'
    } | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+( |$)' | sort -u || true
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

# --- probing: L4 verdict, L7 diagnostic, ARP context ---

# L4 verdict: true when something accepts on VIP:port within TIMEOUT. This is
# the only thing that decides health.
tcp_open() {
    local vip="$1" port="$2"
    timeout "$TIMEOUT" bash -c "</dev/tcp/$vip/$port" 2>/dev/null
}

# L7 diagnostic ONLY — printed as context and never returned as a verdict.
# A bare GET is not the TS2021 handshake, so for the ports this watchdog cares
# about the honest outcomes are: 400/426 (proxy/payload rejected a request that
# lacks `Upgrade: tailscale-control-protocol` — HEALTHY), 000 (plaintext
# listener probed over TLS, or an opaque TCP front that never speaks HTTP —
# HEALTHY), or any other status (some real HTTP service behind the VIP).
# Callers must not turn this into a health signal; the L4 handshake already
# proved the path.
l7_note() {
    local vip="$1" port="$2"
    local code scheme="http"
    if [[ "$port" == "443" || "$port" == "8443" ]]; then
        scheme="https"
    fi
    # -k because VIPs serve the cluster/leaf cert, never an IP SAN. A curl
    # failure keeps code 000 instead of aborting: this probe cannot fail.
    code="$(curl -sk --max-time "$TIMEOUT" -o /dev/null -w '%{http_code}' \
        "$scheme://$vip:$port/" 2>/dev/null)" || code="000"
    case "$code" in
        000)
            echo "INFO: $vip:$port L7 diagnostic: no HTTP answer to a bare GET (expected behind an opaque TCP/TS2021 front; not a verdict)"
            ;;
        400|426)
            echo "INFO: $vip:$port L7 diagnostic: HTTP $code to a bare GET (expected for TS2021: it requires 'Upgrade: tailscale-control-protocol'; not a verdict)"
            ;;
        *)
            echo "INFO: $vip:$port L7 diagnostic: HTTP $code to a bare GET (context only, not a verdict)"
            ;;
    esac
}

check_vip() {
    local vip="$1" ports_csv="${2:-}"
    local cooldown_file="$COOLDOWN_DIR/$vip"
    local fail_reason=""
    local probed=0 tcp_ok=0 open_port=""
    local port
    for port in ${ports_csv//,/ }; do
        probed=1
        if tcp_open "$vip" "$port"; then
            echo "OK: $vip:$port accepts TCP"
            tcp_ok=1
            open_port="$port"
            break
        fi
    done
    # Optional L7 context on the port that answered, AFTER the verdict is
    # already decided: never a branch of it (see l7_note / header).
    if [[ -n "$open_port" ]]; then
        l7_note "$vip" "$open_port"
    fi
    # ARP stays as diagnostic context only (see header: single-node
    # self-probe blindness). Its stderr stays visible so a broken prober
    # (e.g. "socket: Operation not permitted") is never misread as wire
    # silence — but it never flips the verdict.
    if command -v arping &>/dev/null; then
        local arping_out=""
        if arping_out=$(arping -c 3 -w "$TIMEOUT" -I "$INTERFACE" "$vip" 2>&1); then
            echo "INFO: $vip answers ARP on $INTERFACE (context only)"
        else
            echo "DEBUG arping exit=$? output: $arping_out (context only, single-node self-probes cannot hear replies)" >&2
        fi
    fi
    if [[ "$probed" -eq 0 ]]; then
        fail_reason="no known service ports (discovery gap — refusing to assume healthy)"
    elif [[ "$tcp_ok" -eq 0 ]]; then
        fail_reason="no TCP service port answered"
    else
        rm -f "$cooldown_file" 2>/dev/null || true
        echo "OK: $vip datapath live"
        return 0
    fi
    echo "DARK: $vip — $fail_reason" >&2
    local last_alert=0
    local now
    now="$(date +%s)"
    if [[ -f "$cooldown_file" ]]; then
        last_alert="$(cat "$cooldown_file" 2>/dev/null || echo 0)"
    fi
    if (( now - last_alert >= ALERT_COOLDOWN )); then
        if alert "Cilium L2 datapath dark: $vip" \
            "VIP $vip: $fail_reason. Check cilium-agent logs, lease status, and the owning Service/Gateway." \
            "high" "critical,cilium,l2-announcer,datapath"; then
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
    # Boot window FIRST, before discovery: during a boot the API is often not
    # answering yet, and a failed discovery is exit 2 — a second red Job for
    # the same reboot. Failure mode by design: if the boot age cannot be
    # measured, this WARNS and falls through to the normal sweep. The guard
    # fails loud, never silently skipping the one thing it exists to do.
    local uptime
    if uptime="$(node_uptime_seconds)"; then
        if (( uptime < BOOT_GRACE )); then
            echo "GRACE: node is ${uptime}s into boot (grace ${BOOT_GRACE}s); sweep skipped, $((BOOT_GRACE - uptime))s of grace remaining"
            echo "RESULT: boot grace — no verdict, no VIP probed"
            return 0
        fi
    else
        echo "WARN: cannot read node boot age from $PROC_ROOT/uptime; checking VIPs without a boot grace." >&2
    fi

    local discovered=()
    local discovery_failed=0
    if [[ "$NO_DISCOVER" -eq 0 ]]; then
        if mapfile -t discovered < <(discover_vips); then
            :
        else
            discovery_failed=1
        fi
    fi
    # Merge discovery + manual entries into VIP -> union-of-ports, preserving
    # first-seen order. Manual --vip accepts bare IPv4 (unverifiable until
    # ports are known) or IPv4:port,port (verifiable standalone, e.g.
    # --vip 192.168.100.240:443). Anything else passes through as a bare
    # entry (IPv6, hostnames — same fail-loud treatment as before).
    declare -A VIP_PORTS=()
    local order=()
    local seen=" "
    local entry line ip ports p
    for entry in ${discovered[@]+"${discovered[@]}"} ${MANUAL_VIPS[@]+"${MANUAL_VIPS[@]}"}; do
        line="$entry"
        ip="$line"
        ports=""
        if [[ "$line" =~ ^([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+):([0-9,]+)$ ]]; then
            ip="${BASH_REMATCH[1]}"
            ports="${BASH_REMATCH[2]}"
        elif [[ "$line" == *" "* ]]; then
            ip="${line%% *}"
            ports="${line#* }"
        fi
        if [[ -z "$ip" ]]; then
            continue
        fi
        if [[ "$seen" != *" $ip "* ]]; then
            order+=("$ip")
            seen+=" $ip "
        fi
        for p in ${ports//,/ }; do
            if [[ -n "$p" && "${VIP_PORTS[$ip]:-}" != *" $p "* ]]; then
                VIP_PORTS[$ip]="${VIP_PORTS[$ip]:-} $p "
            fi
        done
    done
    if [[ "${#order[@]}" -eq 0 ]]; then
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
    echo "Checking ${#order[@]} VIP(s) on $INTERFACE: ${order[*]}"
    local failed=0
    local vip csv p
    for vip in "${order[@]}"; do
        csv=""
        for p in ${VIP_PORTS[$vip]:-}; do
            if [[ -n "$p" ]]; then
                if [[ -n "$csv" ]]; then csv+=",$p"; else csv="$p"; fi
            fi
        done
        if ! check_vip "$vip" "$csv"; then
            failed=$((failed + 1))
        fi
    done
    if [[ "$failed" -gt 0 ]]; then
        echo "RESULT: $failed/${#order[@]} VIP(s) dark or unverifiable" >&2
        return 1
    fi
    echo "RESULT: all ${#order[@]} VIP(s) serving TCP"
    return 0
}

main "$@"
