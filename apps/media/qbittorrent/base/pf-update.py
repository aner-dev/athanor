#!/usr/bin/env python3
"""Keep qBittorrent's listen_port in agreement with AirVPN's static port.

Why this is NOT a port-forwarding handoff (odd/tasks/airvpn-prep.md, T2)
  AirVPN exposes NO port-forwarding API at all: the operator reserves five
  static ports in the Client Area and one of them is the listen port for the
  life of the plan (the reservation is lost when the plan lapses). gluetun
  implements native port forwarding only for PIA / Perfect Privacy /
  PrivateVPN / ProtonVPN -- those providers hand gluetun a port, gluetun
  writes it to /tmp/gluetun/forwarded_port and honours
  VPN_PORT_FORWARDING_UP_COMMAND. For AirVPN neither mechanism exists: no
  handoff file is ever created and no hook command ever runs, so the previous
  stub (cat /tmp/gluetun/forwarded_port, POST if present) posted NOTHING, ever.
  Here the port is a VALUE -- VPN_PORT, populated from the ExternalSecret
  after the purchase slice -- and this sidecar only keeps qBittorrent in
  agreement with it.

Behaviour
  * VPN_PORT unset -> the static ports are not provisioned yet. Log once and
    idle: never POST, never exit (an absent port is a state, not an error, and
    exiting would turn the not-yet-populated Secret into a crash loop).
  * VPN_PORT set -> wait until GET /api/v2/app/version answers, then POST
    /api/v2/app/setPreferences with
      {"listen_port": <port>, "current_network_interface": <iface>,
       "random_port": false, "upnp": false}
    and re-assert every REASSERT_INTERVAL_SECONDS: a qBittorrent restart must
    not silently drop the port, so agreement is re-established, never assumed.
  * Unreachable qBittorrent is "not ready yet" (retried after POLL), never a
    crash.
  * HTTP 403 -> POST /api/v2/auth/login (qBittorrent answers `Ok.`/`Fails.`
    and sets an `SID` cookie), then retry the POST once.

Environment
  VPN_PORT                   static port; empty/unset = idle
  QBIT_BASE_URL              default http://127.0.0.1:8080 (shared netns)
  QBIT_LISTEN_INTERFACE      default wg0
  QBIT_USERNAME/QBIT_PASSWORD  optional WebUI credentials
  POLL_INTERVAL_SECONDS      default 30
  REASSERT_INTERVAL_SECONDS  default 300
  MAX_ITERATIONS             default 0 = forever (tests bound the loop)

Logging: every line is prefixed `pf-update:`. The port and the interface are
the only values ever logged; the password and the SID cookie never are.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

LOG_PREFIX = "pf-update:"
HTTP_TIMEOUT_SECONDS = 10
NETWORK_ERRORS = (urllib.error.URLError, OSError, ValueError)


def log(message):
    """One prefixed line on stdout, flushed (python3 -u tolerant anyway)."""
    print("%s %s" % (LOG_PREFIX, message), flush=True)


def read_env(name, default=""):
    value = os.environ.get(name)
    if value is None:
        return default
    value = value.strip()
    return value if value else default


def read_seconds(name, default):
    raw = read_env(name, "")
    if not raw:
        return float(default)
    try:
        value = float(raw)
    except ValueError:
        log("WARNING %s=%r is not a number, using %s" % (name, raw, default))
        return float(default)
    return value if value >= 0 else 0.0


def read_int(name, default):
    raw = read_env(name, "")
    if not raw:
        return default
    try:
        return int(raw, 10)
    except ValueError:
        log("WARNING %s=%r is not an integer, using %d" % (name, raw, default))
        return default


def sid_from_headers(headers):
    """Extract the SID cookie value from Set-Cookie headers (never logged)."""
    if headers is None:
        return ""
    for raw in headers.get_all("Set-Cookie") or []:
        for part in raw.split(";"):
            name, _, value = part.strip().partition("=")
            if name.strip() == "SID":
                return value.strip()
    return ""


class QbitClient:
    """Minimal qBittorrent WebUI API client (stdlib only, loopback)."""

    def __init__(self, base_url, username, password):
        self.base_url = base_url.rstrip("/")
        self.username = username
        self.password = password
        self.sid = ""

    def _call(self, path, data=None):
        """One HTTP round trip. Returns (status, body, headers).

        Raises the usual network exceptions; callers translate them into
        "not ready, retry after POLL".
        """
        headers = {"User-Agent": "pf-update/1"}
        body = None
        if data is not None:
            body = urllib.parse.urlencode(data).encode()
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        if self.sid:
            headers["Cookie"] = "SID=%s" % self.sid
        request = urllib.request.Request(self.base_url + path, data=body, headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT_SECONDS) as response:
                return response.status, response.read().decode("utf-8", "replace"), response.headers
        except urllib.error.HTTPError as error:
            return error.code, error.read().decode("utf-8", "replace"), error.headers

    def ready(self):
        """True once the WebUI answers /app/version with 200."""
        try:
            status, _body, _headers = self._call("/api/v2/app/version")
        except NETWORK_ERRORS:
            return False
        return status == 200

    def login(self):
        """Authenticate and keep the SID cookie in memory. True on success."""
        if not self.username:
            return False
        try:
            status, body, headers = self._call(
                "/api/v2/auth/login",
                {"username": self.username, "password": self.password},
            )
        except NETWORK_ERRORS:
            log("login attempt could not reach qBittorrent; will retry")
            return False
        if status != 200 or not body.strip().startswith("Ok"):
            # Body is qBittorrent's own `Fails.`/`Ok.` -- never the credential.
            log("login refused by qBittorrent (HTTP %s)" % status)
            return False
        sid = sid_from_headers(headers)
        if not sid:
            log("login answered Ok but set no SID cookie; cannot authenticate")
            return False
        self.sid = sid
        log("authenticated to qBittorrent (SID cookie received)")
        return True

    def apply(self, payload):
        """POST setPreferences; on 403 log in and retry once. True on success."""
        try:
            status, _body, _headers = self._call(
                "/api/v2/app/setPreferences",
                {"json": json.dumps(payload)},
            )
        except NETWORK_ERRORS:
            log("qBittorrent stopped answering during the POST; will retry")
            return False
        if status == 200:
            return True
        if status != 403:
            log("setPreferences answered HTTP %s; will retry" % status)
            return False
        if not self.username:
            log("setPreferences refused (HTTP 403) and no credentials are configured; "
                "will retry (QBIT_USERNAME arrives with the purchase slice)")
            return False
        log("setPreferences refused (HTTP 403); logging in and retrying once")
        if not self.login():
            return False
        try:
            status, _body, _headers = self._call(
                "/api/v2/app/setPreferences",
                {"json": json.dumps(payload)},
            )
        except NETWORK_ERRORS:
            log("qBittorrent stopped answering during the retry; will retry")
            return False
        if status == 200:
            return True
        log("setPreferences retry answered HTTP %s; will retry" % status)
        return False


def parse_port(raw):
    """VPN_PORT -> int, or None when it holds no valid port number."""
    try:
        candidate = int(raw, 10)
    except ValueError:
        return None
    return candidate if 1 <= candidate <= 65535 else None


def main():
    vpn_port_raw = read_env("VPN_PORT", "")
    base_url = read_env("QBIT_BASE_URL", "http://127.0.0.1:8080")
    interface = read_env("QBIT_LISTEN_INTERFACE", "wg0")
    username = read_env("QBIT_USERNAME", "")
    password = os.environ.get("QBIT_PASSWORD", "")
    poll = read_seconds("POLL_INTERVAL_SECONDS", 30)
    reassert = read_seconds("REASSERT_INTERVAL_SECONDS", 300)
    max_iterations = read_int("MAX_ITERATIONS", 0)

    port = None
    if vpn_port_raw:
        port = parse_port(vpn_port_raw)
        if port is None:
            log("ERROR VPN_PORT=%r is not a port number; refusing to post a "
                "listen_port (the static port is populated from the "
                "ExternalSecret after the purchase slice)" % vpn_port_raw)
            return 2

    if port is None:
        log("static port not provisioned yet (VPN_PORT unset); AirVPN has no "
            "port-forwarding API, so there is no handoff file to wait for -- "
            "idling without posting (the static port arrives with the purchase slice)")
        iteration = 0
        while max_iterations == 0 or iteration < max_iterations:
            iteration += 1
            time.sleep(poll)
        return 0

    client = QbitClient(base_url, username, password)
    log("target qBittorrent at %s: listen_port %d on %s, re-assert every %gs"
        % (base_url, port, interface, reassert))
    payload = {
        "listen_port": port,
        "current_network_interface": interface,
        "random_port": False,
        "upnp": False,
    }

    iteration = 0
    last_assert = None
    while max_iterations == 0 or iteration < max_iterations:
        iteration += 1
        if not client.ready():
            log("qBittorrent at %s is not ready yet; retrying in %gs"
                % (base_url, poll))
            time.sleep(poll)
            continue
        if last_assert is None or (time.monotonic() - last_assert) >= reassert:
            if client.apply(payload):
                last_assert = time.monotonic()
                log("listen_port %d / interface %s asserted on qBittorrent"
                    % (port, interface))
        time.sleep(poll)
    return 0


if __name__ == "__main__":
    sys.exit(main())
