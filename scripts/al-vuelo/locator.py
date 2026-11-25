#!/usr/bin/env python3
"""Locator contract for al-vuelo captures.

A locator binds a spoken capture to one readable position. ``sha256`` is the
digest of every *other* locator field after canonical JSON serialization; it
is a content identity for the pointer, not a hash of the audio. The digest is
checked before any network call, ASR run or vault write.

This module is data validation only. It never opens a socket, reads a vault
root or imports an ASR library.
"""

from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

KINDS = ("ebook", "pdf", "comic", "manga")
COLORS = ("importante", "idea", "pregunta")
CALLOUTS = {"importante": "important", "idea": "idea", "pregunta": "question"}
PROPERTIES = ("work_id", "kind", "chapter", "page", "fragment", "sha256", "progress_source")
REQUIRED = ("work_id", "kind", "chapter", "page", "sha256", "progress_source")
ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:-]*$")
SHA_RE = re.compile(r"^[0-9a-f]{64}$")
SCHEMA_PATH = Path(__file__).resolve().parent / "schema" / "locator.schema.json"


class LocatorError(Exception):
    """Fail-closed locator validation error; nothing has been written."""


@dataclass(frozen=True)
class Locator:
    work_id: str
    kind: str
    chapter: int
    page: int
    sha256: str
    progress_source: str
    fragment: str | None = None

    @property
    def source_id(self) -> str:
        return f"al-vuelo:{self.sha256}"


def canonical_bytes(data: dict[str, Any]) -> bytes:
    """Canonical form: UTF-8 JSON, sorted keys, no whitespace, no ``sha256``."""
    payload = {key: value for key, value in data.items() if key != "sha256"}
    return json.dumps(
        payload, sort_keys=True, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")


def digest_for(data: dict[str, Any]) -> str:
    return hashlib.sha256(canonical_bytes(data)).hexdigest()


def require_string(data: dict[str, Any], key: str) -> str:
    value = data.get(key)
    if not isinstance(value, str) or not value.strip():
        raise LocatorError(f"invalid locator: {key} must be a non-empty string")
    return value.strip()


def require_positive_int(data: dict[str, Any], key: str) -> int:
    value = data.get(key)
    if isinstance(value, bool) or not isinstance(value, int) or value < 1:
        raise LocatorError(f"invalid locator: {key} must be a positive integer")
    return value


def validate(data: Any) -> Locator:
    if not isinstance(data, dict):
        raise LocatorError("invalid locator: top level must be an object")
    unknown = sorted(set(data) - set(PROPERTIES))
    if unknown:
        raise LocatorError(f"invalid locator: unknown field(s): {', '.join(unknown)}")
    missing = [key for key in REQUIRED if key not in data]
    if missing:
        raise LocatorError(f"invalid locator: missing field(s): {', '.join(missing)}")

    work_id = require_string(data, "work_id")
    if not ID_RE.fullmatch(work_id):
        raise LocatorError(f"invalid locator: work_id {work_id!r} is not a stable id")

    kind = require_string(data, "kind")
    if kind not in KINDS:
        raise LocatorError(f"invalid locator: kind {kind!r} (expected {', '.join(KINDS)})")

    chapter = require_positive_int(data, "chapter")
    page = require_positive_int(data, "page")

    fragment = data.get("fragment")
    if fragment is not None:
        if not isinstance(fragment, str) or not fragment.strip():
            raise LocatorError("invalid locator: fragment must be a non-empty string")
        fragment = fragment.strip()
        if len(fragment) > 120 or any(char.isspace() and char != " " for char in fragment):
            raise LocatorError("invalid locator: fragment must be one short line")

    declared = require_string(data, "sha256")
    if not SHA_RE.fullmatch(declared):
        raise LocatorError("invalid locator: sha256 must be 64 lowercase hex characters")
    canonical = digest_for(data)
    if declared != canonical:
        raise LocatorError(
            f"sha256 mismatch: declared={declared} canonical={canonical}"
        )

    progress_source = require_string(data, "progress_source")
    if any(char.isspace() for char in progress_source) or len(progress_source) > 200:
        raise LocatorError("invalid locator: progress_source must be one short token")
    if not progress_source.startswith("komga:"):
        raise LocatorError("invalid locator: progress_source must name a Komga read path")

    return Locator(
        work_id=work_id,
        kind=kind,
        chapter=chapter,
        page=page,
        sha256=declared,
        progress_source=progress_source,
        fragment=fragment,
    )


def load(path: Path) -> Locator:
    try:
        raw = path.read_bytes()
    except OSError as exc:
        raise LocatorError(f"cannot read locator: {path}") from exc
    try:
        data = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise LocatorError(f"invalid locator JSON: {path}") from exc
    return validate(data)
