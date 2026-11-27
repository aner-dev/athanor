"""Canonical state record, manifest, and JSONL helpers."""

import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, Iterable, List

from . import TRANSFORM_VERSION, PipelineError

STATE_FILENAME = "state.jsonl"
MANIFEST_FILENAME = "manifest.jsonl"

MANIFEST_FIELDS = ("url", "retrieved_at", "sha256", "source", "transform_version")
RECORD_FIELDS = ("identity", "state", "derived", "provenance")


def utc_now() -> str:
    """Real observation time for a live retrieval, with second precision."""
    return (
        datetime.now(timezone.utc)
        .replace(microsecond=0)
        .isoformat()
        .replace("+00:00", "Z")
    )


def validate_retrieved_at(value: Any) -> str:
    """Reject absent or malformed dates instead of inventing one."""
    if not isinstance(value, str) or not value.strip():
        raise PipelineError("retrieved_at is required; pass --retrieved-at")
    text = value.strip()
    candidate = text[:-1] + "+00:00" if text.endswith("Z") else text
    try:
        parsed = datetime.fromisoformat(candidate)
    except ValueError:
        raise PipelineError("retrieved_at must be an ISO-8601 timestamp") from None
    if parsed.tzinfo is None:
        raise PipelineError("retrieved_at must include a UTC offset")
    return text


def state_record(
    *,
    identity: dict,
    state: dict,
    derived: dict,
    source: str,
    url: str,
    retrieved_at: str,
    sha256: str,
) -> dict:
    """Build one deterministic record with separated state and derived values."""
    return {
        "identity": identity,
        "state": state,
        "derived": derived,
        "provenance": {
            "source": source,
            "url": url,
            "retrieved_at": validate_retrieved_at(retrieved_at),
            "sha256": sha256,
            "transform_version": TRANSFORM_VERSION,
        },
    }


def manifest_line(
    *, url: str, retrieved_at: str, sha256: str, source: str
) -> dict:
    """Build the one-line provenance record required for every snapshot."""
    return {
        "url": url,
        "retrieved_at": validate_retrieved_at(retrieved_at),
        "sha256": sha256,
        "source": source,
        "transform_version": TRANSFORM_VERSION,
    }


def jsonl_bytes(records: Iterable[dict]) -> bytes:
    """Serialize canonical, stable-order JSONL bytes."""
    chunks: List[str] = []
    for record in records:
        chunks.append(
            json.dumps(record, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
            + "\n"
        )
    return "".join(chunks).encode("utf-8")


def write_jsonl(path: Path, records: Iterable[dict]) -> Path:
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(jsonl_bytes(records))
    return target


def load_jsonl(path: Path, label: str) -> List[dict]:
    source = Path(path)
    if not source.is_file():
        raise PipelineError("missing {}: {}".format(label, source.name))
    records: List[dict] = []
    try:
        lines = source.read_text(encoding="utf-8").splitlines()
    except OSError:
        raise PipelineError("cannot read {}".format(label)) from None
    for number, line in enumerate(lines, 1):
        if not line.strip():
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            raise PipelineError(
                "invalid JSON in {} at line {}".format(source.name, number)
            ) from None
        if not isinstance(record, dict):
            raise PipelineError(
                "{} line {} is not an object".format(source.name, number)
            )
        records.append(record)
    return records


def identity_key(record: dict) -> str:
    """Stable identity from source-acquired keys, never from a file path."""
    identity = record.get("identity")
    if not isinstance(identity, dict):
        raise PipelineError("record has no identity object")
    source, key = identity.get("source"), identity.get("id")
    if not source or not key:
        raise PipelineError("record identity lacks source or id")
    return "{}:{}".format(source, key)


def comparable(record: dict) -> Dict[str, Any]:
    """State/derived content only; provenance changes are not state changes."""
    return {field: record.get(field) for field in ("identity", "state", "derived")}


def diff_records(old: Iterable[dict], new: Iterable[dict]) -> dict:
    """Report added/changed/removed by stable identity."""
    old_by_id = {identity_key(record): record for record in old}
    new_by_id = {identity_key(record): record for record in new}
    old_ids, new_ids = set(old_by_id), set(new_by_id)
    return {
        "added": sorted(new_ids - old_ids),
        "changed": sorted(
            key
            for key in old_ids & new_ids
            if comparable(old_by_id[key]) != comparable(new_by_id[key])
        ),
        "removed": sorted(old_ids - new_ids),
    }
