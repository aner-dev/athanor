#!/usr/bin/env bash
# Byte-preservation proof for the VPS edge (ODD T3, spec S5).
#
# The claim under test: an L4 `mode tcp` HAProxy carries a ts2021 handshake —
# `POST /ts2021` with `Upgrade: tailscale-control-protocol` — to the backend
# byte for byte, while an HTTP-aware middlebox on the same path does not.
#
# Shape: one probe, two vehicles, one assertion.
#   GREEN  probe -> haproxy (rendered hosts/vps-edge/haproxy.cfg.template) -> backend
#   RED    probe -> stripping middlebox (drops Upgrade/Connection, like Envoy/CF) -> backend
# The RED vehicle exists so a passing GREEN cannot be a broken harness: a check
# that cannot fail proves nothing.
#
# Runs locally. Needs podman and python3 on the workstation; needs no VPS.
set -uo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
template="$repo_root/hosts/vps-edge/haproxy.cfg.template"
HAPROXY_IMAGE="${HAPROXY_IMAGE:-docker.io/library/haproxy:3.1-alpine}"
container="vps-edge-byteproof"

backend_port=18444
edge_port=18443
strip_port=18445

tmp="$(mktemp -d)"
pids=()
# shellcheck disable=SC2329  # invoked indirectly, through the EXIT trap
cleanup() {
    for pid in "${pids[@]:-}"; do
        kill "$pid" 2>/dev/null || true
    done
    podman rm -f "$container" >/dev/null 2>&1 || true
    rm -rf "$tmp"
}
trap cleanup EXIT

status=0
fail() {
    echo "FAIL: $*" >&2
    status=1
}

wait_port() {
    local port=$1
    for _ in $(seq 100); do
        ss -ltn "sport = :$port" 2>/dev/null | grep -q ":$port" && return 0
        sleep 0.1
    done
    return 1
}

# --- the three actors -----------------------------------------------------
cat >"$tmp/actors.py" <<'PY'
import hashlib
import socket
import sys
import time

REQUEST = (
    b"POST /ts2021 HTTP/1.1\r\n"
    b"Host: vpn.athanor.fyi\r\n"
    b"User-Agent: tailscale-control-protocol\r\n"
    b"Upgrade: tailscale-control-protocol\r\n"
    b"Connection: Upgrade\r\n"
    b"Content-Type: application/octet-stream\r\n"
    b"\r\n"
    # Noise handshake opener: binary, NUL-bearing and CRLF-bearing on purpose.
    b"\x00\x01\x02\x10\x00\r\n\x00noise\xff\x7f" + bytes(range(32))
)

RESPONSE = (
    b"HTTP/1.1 101 Switching Protocols\r\n"
    b"Upgrade: tailscale-control-protocol\r\n"
    b"Connection: Upgrade\r\n"
    b"\r\n"
    b"\x00\x01\x02\x00\r\nresponse-bytes"
)


def recv_until_quiet(sock, quiet=0.5):
    """Read until the peer goes quiet instead of until EOF: the probe keeps its
    write side open, so EOF would depend on half-close behaviour and would test
    something other than byte preservation."""
    sock.settimeout(quiet)
    buf = b""
    while True:
        try:
            chunk = sock.recv(65536)
        except (socket.timeout, ConnectionResetError):
            return buf
        if not chunk:
            return buf
        buf += chunk


def backend(port, capture_path):
    """Serve one real request, then stop. Connections that carry no request are
    HAProxy's TCP health check: drop them and keep serving, otherwise the check
    would eat the only accept."""
    with socket.socket() as srv:
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        srv.bind(("127.0.0.1", port))
        srv.listen(8)
        while True:
            conn, _ = srv.accept()
            with conn:
                body = recv_until_quiet(conn, quiet=0.4)
                if b"POST /ts2021" not in body:
                    continue
                with open(capture_path, "wb") as fh:
                    fh.write(body)
                conn.sendall(RESPONSE)
                return


def stripper(port, backend_port):
    """An HTTP-aware middlebox: drops the Upgrade and Connection lines. This is
    the failure mode the edge exists to avoid, reproduced on the same path."""
    with socket.socket() as srv:
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        srv.bind(("127.0.0.1", port))
        srv.listen(8)
        conn, _ = srv.accept()
        with conn:
            raw = recv_until_quiet(conn)
            head, _, body = raw.partition(b"\r\n\r\n")
            kept = [
                line
                for line in head.split(b"\r\n")
                if not line.lower().startswith(b"upgrade:")
                and not line.lower().startswith(b"connection:")
            ]
            rewritten = b"\r\n".join(kept) + b"\r\n\r\n" + body
            with socket.create_connection(("127.0.0.1", backend_port)) as up:
                up.sendall(rewritten)
                reply = recv_until_quiet(up)
            conn.sendall(reply)


def probe(port, response_path, attempts=40):
    """Retry while the edge still reports no available server: the backend is
    marked UP by the health check the unit ships with, not by our first packet."""
    got = b""
    for _ in range(attempts):
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=5) as sock:
                sock.sendall(REQUEST)
                got = recv_until_quiet(sock, quiet=1.5)
        except OSError:
            got = b""
        if b"101 Switching Protocols" in got:
            break
        time.sleep(0.5)
    with open(response_path, "wb") as fh:
        fh.write(got)
    sys.stdout.write(hashlib.sha256(REQUEST).hexdigest())


if __name__ == "__main__":
    command = sys.argv[1]
    if command == "backend":
        backend(int(sys.argv[2]), sys.argv[3])
    elif command == "stripper":
        stripper(int(sys.argv[2]), int(sys.argv[3]))
    elif command == "probe":
        probe(int(sys.argv[2]), sys.argv[3])
    else:
        raise SystemExit(f"unknown command {command}")
PY

# --- render the template under test ---------------------------------------
echo "=== rendering hosts/vps-edge/haproxy.cfg.template ==="
# shellcheck disable=SC2016  # single quotes are required: envsubst reads the literal names
VPS_EDGE_BIND="127.0.0.1:$edge_port" VPS_TS_BACKEND_ADDR="127.0.0.1:$backend_port" \
    envsubst '${VPS_EDGE_BIND} ${VPS_TS_BACKEND_ADDR}' <"$template" >"$tmp/haproxy.cfg"
grep -q '^[[:space:]]*mode tcp' "$tmp/haproxy.cfg" || {
    fail "rendered config is not mode tcp"
    exit 1
}

# The admin socket path needs its directory to exist. On the VPS the systemd
# unit creates it (RuntimeDirectory=haproxy); here the mount stands in for it,
# so the check exercises the same config the unit will run.
mkdir -p "$tmp/run"
# The official image runs as uid 99 (`haproxy`); on the VPS the unit's
# RuntimeDirectory=haproxy owns this path as the same user.
chmod 0777 "$tmp/run"

echo "=== starting the L4 edge under test (podman, host network) ==="
podman rm -f "$container" >/dev/null 2>&1 || true
podman run -d --rm --network=host --name "$container" \
    -v "$tmp/haproxy.cfg:/usr/local/etc/haproxy/haproxy.cfg:ro,Z" \
    -v "$tmp/run:/run/haproxy:Z" \
    "$HAPROXY_IMAGE" >/dev/null
wait_port "$edge_port" || {
    fail "haproxy never listened on $edge_port"
    podman logs "$container" 2>&1 | tail -20
    exit 1
}

# --- GREEN: through the edge ---------------------------------------------
echo
echo "=== GREEN: probe -> haproxy -> backend ==="
python3 "$tmp/actors.py" backend "$backend_port" "$tmp/captured-green" &
pids+=($!)
wait_port "$backend_port" || { fail "backend never listened"; exit 1; }
green_sent="$(python3 "$tmp/actors.py" probe "$edge_port" "$tmp/response-green")"
wait "${pids[-1]}" 2>/dev/null

# --- RED: through an HTTP-aware middlebox --------------------------------
echo "=== RED: probe -> stripping middlebox -> backend ==="
python3 "$tmp/actors.py" backend "$backend_port" "$tmp/captured-red" &
pids+=($!)
python3 "$tmp/actors.py" stripper "$strip_port" "$backend_port" &
pids+=($!)
wait_port "$backend_port" || { fail "backend never listened"; exit 1; }
wait_port "$strip_port" || { fail "stripper never listened"; exit 1; }
red_sent="$(python3 "$tmp/actors.py" probe "$strip_port" "$tmp/response-red")"
sleep 0.6

green_sha="$(sha256sum "$tmp/captured-green" 2>/dev/null | cut -d' ' -f1)"
red_sha="$(sha256sum "$tmp/captured-red" 2>/dev/null | cut -d' ' -f1)"
green_bytes="$(wc -c <"$tmp/captured-green" 2>/dev/null || echo 0)"
red_bytes="$(wc -c <"$tmp/captured-red" 2>/dev/null || echo 0)"

echo
echo "probe sent                       : $green_sent"
echo "backend saw (haproxy, GREEN)     : ${green_sha:-<none>}  ${green_bytes}B"
echo "backend saw (stripper, RED)      : ${red_sha:-<none>}  ${red_bytes}B"

[[ "$red_sent" == "$green_sent" ]] || fail "the two probes sent different requests"

if [[ "$green_sha" == "$green_sent" ]]; then
    echo "PASS green: the edge delivered the request byte for byte"
else
    fail "green: bytes differ (sent $green_sent, got ${green_sha:-<none>})"
fi

if grep -aq 'Upgrade: tailscale-control-protocol' "$tmp/captured-green"; then
    echo "PASS green: backend saw 'Upgrade: tailscale-control-protocol' intact"
else
    fail "green: backend did not see the Upgrade header"
fi

if grep -aq 'HTTP/1.1 101 Switching Protocols' "$tmp/response-green"; then
    echo "PASS green: the 101 response travelled back through the edge"
else
    fail "green: no 101 response came back through the edge"
fi

if [[ "$red_sha" != "$red_sent" ]] && ! grep -aq 'Upgrade:' "$tmp/captured-red"; then
    echo "PASS red: the harness detects an HTTP-aware middlebox stripping the header"
else
    fail "red: the stripping vehicle changed nothing — the harness cannot fail, so it proves nothing"
fi

echo
if [[ $status -eq 0 ]]; then
    echo "RESULT: PASS — L4 edge is byte-preserving, and the check is capable of failing."
else
    echo "RESULT: FAIL"
fi
exit $status
