"""weather-bff: internal-only BFF for public weather APIs (ADR-161).

Proxies Open-Meteo (forecast / air-quality / geocoding) and MET Norway
Locationforecast behind one internal host for Breezy freenet. Upstream
egress rides the in-cluster forward proxy via HTTPS_PROXY (gost :8888,
ADR-122 form 1). Disk cache in CACHE_DIR (emptyDir, reconstructible).

Stdlib only. No third-party deps, ever.
"""

import hashlib
import json
import os
import threading
import time
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("PORT", "8080"))
CACHE_DIR = os.environ.get("CACHE_DIR", "/cache")
UA = os.environ.get(
    "UPSTREAM_USER_AGENT", "athanor-weather-bff/1.0 (homelab internal proxy)"
)
FETCH_TIMEOUT = float(os.environ.get("FETCH_TIMEOUT", "12"))

# endpoint -> (upstream base, allowed params, ttl seconds, attribution)
ENDPOINTS = {
    "forecast": (
        "https://api.open-meteo.com/v1/forecast",
        {"latitude", "longitude", "hourly", "daily", "current", "timezone",
         "forecast_days", "temperature_unit", "wind_speed_unit",
         "precipitation_unit", "past_days"},
        600,
        "Weather data by Open-Meteo.com (CC BY 4.0)",
    ),
    "air-quality": (
        "https://air-quality-api.open-meteo.com/v1/air-quality",
        {"latitude", "longitude", "hourly", "current", "domains", "timezone"},
        1800,
        "Air-quality data by Open-Meteo.com (CC BY 4.0)",
    ),
    "geocoding": (
        "https://geocoding-api.open-meteo.com/v1/search",
        {"name", "count", "language", "format"},
        86400,
        "Geocoding by Open-Meteo.com (CC BY 4.0)",
    ),
    "yr": (
        "https://api.met.no/weatherapi/locationforecast/2.0/complete",
        {"lat", "lon"},
        600,
        "Weather data by MET Norway (NLOD 2.0)",
    ),
}

_locks: dict[str, threading.Lock] = {}
_locks_guard = threading.Lock()


def _lock_for(key: str) -> threading.Lock:
    with _locks_guard:
        return _locks.setdefault(key, threading.Lock())


def normalize_coords(params: dict[str, str]) -> dict[str, str] | str:
    """Round lat/lon pairs to 4 decimals. Returns params or error string."""
    out = dict(params)
    pairs = [("latitude", "longitude"), ("lat", "lon")]
    for lat_k, lon_k in pairs:
        if lat_k in params or lon_k in params:
            try:
                lat = round(float(params[lat_k]), 4)
                lon = round(float(params[lon_k]), 4)
            except (KeyError, ValueError):
                return f"invalid {lat_k}/{lon_k}"
            if not (-90 <= lat <= 90 and -180 <= lon <= 180):
                return f"{lat_k}/{lon_k} out of range"
            out[lat_k] = str(lat)
            out[lon_k] = str(lon)
    if "count" in out:
        try:
            n = int(out["count"])
        except ValueError:
            return "invalid count"
        out["count"] = str(min(max(n, 1), 10))
    return out


def canonical_key(endpoint: str, params: dict[str, str]) -> str:
    canon = "&".join(f"{k}={params[k]}" for k in sorted(params))
    return hashlib.sha256(f"{endpoint}|{canon}".encode()).hexdigest()


def cache_get(key: str, ttl: int) -> tuple[bytes, str] | None:
    try:
        with open(os.path.join(CACHE_DIR, key + ".meta")) as f:
            expires = float(f.read())
        if expires < time.time():
            return None
        with open(os.path.join(CACHE_DIR, key + ".json"), "rb") as f:
            return f.read(), "application/json"
    except (OSError, ValueError):
        return None


def cache_put(key: str, body: bytes, ttl: int) -> None:
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        with open(os.path.join(CACHE_DIR, key + ".json"), "wb") as f:
            f.write(body)
        with open(os.path.join(CACHE_DIR, key + ".meta"), "w") as f:
            f.write(str(time.time() + ttl))
    except OSError:
        pass  # cache is best-effort; upstream already answered


def fetch_upstream(url: str) -> tuple[int, bytes, str]:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=FETCH_TIMEOUT) as resp:  # noqa: S310
        return resp.status, resp.read(), resp.headers.get_content_type()


class Handler(BaseHTTPRequestHandler):
    server_version = "weather-bff/1.0"

    def log_message(self, *args):  # stdout only, one line per request
        pass

    def _json(self, code: int, obj: dict, extra: dict[str, str] | None = None):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):  # noqa: N802
        parsed = urllib.parse.urlparse(self.path)
        name = parsed.path.strip("/")
        if name == "healthz":
            self._json(200, {"ok": True})
            return
        if name not in ENDPOINTS:
            self._json(404, {"error": "unknown endpoint"})
            return
        base, allowed, ttl, attribution = ENDPOINTS[name]
        raw = dict(urllib.parse.parse_qsl(parsed.query))
        rejected = sorted(set(raw) - allowed)
        if rejected:
            self._json(400, {"error": "params not allowed",
                             "rejected": rejected})
            return
        norm = normalize_coords(raw)
        if isinstance(norm, str):
            self._json(400, {"error": norm})
            return
        key = canonical_key(name, norm)
        with _lock_for(key):  # single-flight per cache key
            hit = cache_get(key, ttl)
            if hit is not None:
                body, ctype = hit
                self._send_body(200, body, ctype, "HIT", ttl, attribution)
                return
            url = base + "?" + urllib.parse.urlencode(norm)
            try:
                status, body, ctype = fetch_upstream(url)
            except Exception as exc:  # upstream/proxy down -> honest 502
                self._json(502, {"error": "upstream fetch failed",
                                 "detail": type(exc).__name__})
                return
            if status != 200:
                self._json(502, {"error": "upstream status",
                                 "status": status})
                return
            cache_put(key, body, ttl)
            self._send_body(200, body, ctype, "MISS", ttl, attribution)

    def _send_body(self, code, body, ctype, hit, ttl, attribution):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Weather-Cache", hit)
        self.send_header("X-Data-Source", attribution)
        self.send_header("Cache-Control", f"public, max-age={ttl}")
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
    except OSError:
        pass  # cache is best-effort; emptyDir provides it in-cluster
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
