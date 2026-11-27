#!/usr/bin/env python3
"""Read-only Komga read-state adapter for al-vuelo locators.

Two GETs are required: the book's ``/api/v1/books/{id}/read-progress`` (page
and completed flag) and ``/api/v1/books/{id}/progression`` (tracking
percentage). Both the base URL and the API key come from the process
environment; neither is ever baked into a file, printed, or placed in argv.

There is no annotation API, no write endpoint, no reverse channel and no
fork: this adapter reads state only and fails closed on any inconsistency.
"""

from __future__ import annotations

import json
import re
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from typing import Any, Mapping

BASE_ENV = "AL_VUELO_KOMGA_BASE_URL"
KEY_ENV = "AL_VUELO_KOMGA_API_KEY"
BOOK_ID_RE = re.compile(r"^[A-Za-z0-9_-]+$")
TIMEOUT_SECONDS = 5


class KomgaStateError(Exception):
    """State read failure; no note, transcript or manifest row is written."""

    exit_code = 4


class CredentialError(KomgaStateError):
    """Missing or malformed environment credential; a usage-level failure."""

    exit_code = 2


@dataclass(frozen=True)
class KomgaState:
    book_id: str
    page: int
    percentage: float
    completed: bool
    read_progress_path: str
    progression_path: str

    @property
    def progress_source(self) -> str:
        return f"komga:{self.read_progress_path}"


def credentials(env: Mapping[str, str]) -> tuple[str, str]:
    base = env.get(BASE_ENV, "").strip()
    if not base:
        raise CredentialError(f"{BASE_ENV} is required")
    parsed = urllib.parse.urlsplit(base)
    if (
        parsed.scheme not in ("http", "https")
        or not parsed.hostname
        or parsed.username
        or parsed.password
        or parsed.query
        or parsed.fragment
    ):
        raise CredentialError(
            f"{BASE_ENV} must be a bare http(s) URL without credentials, query or fragment"
        )
    key = env.get(KEY_ENV, "")
    if not key.strip():
        raise CredentialError(f"{KEY_ENV} is required")
    if any(char.isspace() for char in key):
        raise CredentialError(f"{KEY_ENV} must not contain whitespace")
    return base.rstrip("/"), key


def get_json(base: str, key: str, path: str) -> dict[str, Any]:
    request = urllib.request.Request(
        base + path,
        headers={"Authorization": "Bearer " + key, "Accept": "application/json"},
        method="GET",
    )
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
            raw = response.read()
    except urllib.error.HTTPError as exc:
        # Status only: never echo headers, bodies or the credential itself.
        raise KomgaStateError(f"komga GET {path} failed: HTTP {exc.code}") from exc
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        raise KomgaStateError(f"komga GET {path} failed: {type(exc).__name__}") from exc
    try:
        data = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise KomgaStateError(f"komga GET {path} returned invalid JSON") from exc
    if not isinstance(data, dict):
        raise KomgaStateError(f"komga GET {path} returned a non-object")
    return data


def require_page(value: Any, path: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 1:
        raise KomgaStateError(f"komga GET {path} returned no positive page")
    return value


def require_percentage(value: Any, path: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise KomgaStateError(f"komga GET {path} returned no numeric percentage")
    number = float(value)
    if not 0 <= number <= 100:
        raise KomgaStateError(f"komga GET {path} returned an out-of-range percentage")
    return number


def fetch_state(work: Mapping[str, Any], locator: Any, env: Mapping[str, str]) -> KomgaState:
    base, key = credentials(env)
    raw_book_id = work.get("komga_book_id")
    book_id = str(raw_book_id) if raw_book_id is not None else ""
    if not BOOK_ID_RE.fullmatch(book_id):
        raise KomgaStateError("registered komga_book_id is not a usable book id")

    read_path = f"/api/v1/books/{book_id}/read-progress"
    progression_path = f"/api/v1/books/{book_id}/progression"
    progress = get_json(base, key, read_path)
    progression = get_json(base, key, progression_path)

    page = require_page(progress.get("page"), read_path)
    completed = progress.get("completed")
    if not isinstance(completed, bool):
        raise KomgaStateError(f"komga GET {read_path} returned no completed flag")
    percentage = require_percentage(progression.get("percentage"), progression_path)

    if "page" in progression and progression["page"] != page:
        raise KomgaStateError(
            f"progress mismatch: read-progress page={page} progression page={progression['page']}"
        )
    if "completed" in progression and progression["completed"] != completed:
        raise KomgaStateError("progress mismatch: completed flag differs between endpoints")

    expected_source = f"komga:{read_path}"
    if locator.progress_source != expected_source:
        raise KomgaStateError(
            f"progress_source mismatch: locator={locator.progress_source} adapter={expected_source}"
        )
    if not completed and locator.page > page:
        raise KomgaStateError(
            f"progress mismatch: locator page {locator.page} > reported page {page}"
        )

    return KomgaState(
        book_id=book_id,
        page=page,
        percentage=percentage,
        completed=completed,
        read_progress_path=read_path,
        progression_path=progression_path,
    )
