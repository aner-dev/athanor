"""Read-only Jellyfin snapshot connector.

Accepts a local JSON fixture or JELLYFIN_URL + JELLYFIN_USER_ID +
JELLYFIN_API_KEY from the environment. The key is used in one Authorization
header and is never included in output, errors, or provenance URLs.
"""

import hashlib
import json
import os
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import List, Tuple

from . import PipelineError, schema
from .registry import assert_allowed

REQUIRED_ENV = ("JELLYFIN_URL", "JELLYFIN_USER_ID", "JELLYFIN_API_KEY")
REDACTED_HTTP_URL = "jellyfin://items"
RATIO_FORMULA = "playback_position_ticks/runtime_ticks"


class JellyfinError(PipelineError):
    """Raised when a snapshot cannot be built safely."""


def _decode_items(raw: bytes) -> list:
    try:
        payload = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise JellyfinError("source payload is not valid JSON") from None
    if isinstance(payload, dict):
        items = payload.get("Items")
    elif isinstance(payload, list):
        items = payload
    else:
        items = None
    if not isinstance(items, list):
        raise JellyfinError("source payload must be a list or an object with Items")
    return items


def _read_fixture(path: str) -> Tuple[bytes, list, str]:
    fixture = Path(path)
    if not fixture.is_file():
        raise JellyfinError("fixture not found: " + fixture.name)
    raw = fixture.read_bytes()
    url = "fixture://jellyfin/" + urllib.parse.quote(fixture.name, safe="")
    return raw, _decode_items(raw), url


def _fetch_http() -> Tuple[bytes, list]:
    missing = [name for name in REQUIRED_ENV if not os.environ.get(name)]
    if missing:
        raise JellyfinError("missing environment variables: " + ", ".join(missing))
    base_url = os.environ["JELLYFIN_URL"].strip().rstrip("/")
    user_id = os.environ["JELLYFIN_USER_ID"]
    api_key = os.environ["JELLYFIN_API_KEY"]
    endpoint = "{}/Users/{}/Items".format(
        base_url, urllib.parse.quote(user_id, safe="")
    )
    request = urllib.request.Request(
        endpoint,
        method="GET",
        headers={
            "Accept": "application/json",
            "Authorization": "MediaBrowser Token={}".format(api_key),
        },
    )
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(request, timeout=10) as response:
            raw = response.read()
    except urllib.error.HTTPError as exc:
        raise JellyfinError("Jellyfin request failed with HTTP {}".format(exc.code)) from None
    except (urllib.error.URLError, TimeoutError, OSError):
        raise JellyfinError("Jellyfin request failed: host unreachable") from None
    return raw, _decode_items(raw)


def _ticks(value: object):
    if value is None:
        return None
    try:
        number = int(value)
    except (TypeError, ValueError):
        return None
    return number if number >= 0 else None


def _watched_ratio(position, runtime):
    if position is None or runtime is None or runtime <= 0:
        return None
    return round(min(position / runtime, 1.0), 6)


def normalize_item(item: dict) -> Tuple[dict, dict, dict]:
    """Map one source item into identity, P0/P1 state, and derived values."""
    if not isinstance(item, dict):
        raise JellyfinError("Jellyfin item is not an object")
    item_id = str(item.get("Id") or "").strip()
    if not item_id:
        raise JellyfinError("Jellyfin item missing Id")
    user_data = item.get("UserData")
    if not isinstance(user_data, dict):
        user_data = {}
    position = _ticks(user_data.get("PlaybackPositionTicks", item.get("PlaybackPositionTicks")))
    runtime = _ticks(item.get("RunTimeTicks", user_data.get("RunTimeTicks")))
    ratio = _watched_ratio(position, runtime)
    identity = {
        "source": "jellyfin",
        "id": item_id,
        "kind": str(item.get("Type") or "unknown"),
    }
    state = {
        "title": item.get("Name"),
        "playback_position_ticks": position,
        "runtime_ticks": runtime,
        "played": bool(user_data.get("Played", False)),
    }
    derived = {
        "watched_ratio": {
            "value": ratio,
            "class": "derived",
            "formula": RATIO_FORMULA,
            "inputs": ["state.playback_position_ticks", "state.runtime_ticks"],
        }
    }
    return identity, state, derived


def build_snapshot(
    *, fixture: str = None, http: bool = False, retrieved_at: str = None,
    source: str = "jellyfin",
) -> Tuple[List[dict], List[dict]]:
    """Return deterministic records and manifest entries, without source writes."""
    assert_allowed(source)
    if source != "jellyfin":
        raise JellyfinError("no read-only connector for allowed source " + source)
    if bool(fixture) == bool(http):
        raise JellyfinError("choose exactly one of --fixture or --http")

    if http:
        raw, items = _fetch_http()
        url = REDACTED_HTTP_URL
        if retrieved_at is None:
            retrieved_at = schema.utc_now()
    else:
        raw, items, url = _read_fixture(fixture)
        if retrieved_at is None:
            raise JellyfinError("fixture snapshots require --retrieved-at")

    retrieved_at = schema.validate_retrieved_at(retrieved_at)
    digest = hashlib.sha256(raw).hexdigest()
    records = []
    for item in items:
        identity, state, derived = normalize_item(item)
        records.append(
            schema.state_record(
                identity=identity,
                state=state,
                derived=derived,
                source=source,
                url=url,
                retrieved_at=retrieved_at,
                sha256=digest,
            )
        )
    records.sort(key=schema.identity_key)
    manifest = [
        schema.manifest_line(
            url=url, retrieved_at=retrieved_at, sha256=digest, source=source
        )
    ]
    return records, manifest
