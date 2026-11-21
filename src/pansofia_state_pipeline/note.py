"""PKM note-stub emitter.

Writes only to a staging directory. P3/P4 lines are explicit absence markers,
never invented critique, and identity comes from the snapshot record.
"""

import json
import re
from pathlib import Path

from . import PipelineError, schema
from .registry import assert_allowed

VAULT_PATH = Path("/home/aner/pkm")
STAGING_SUFFIX = Path(".staging") / "pansofia" / "notes"
REQUIRED_MANIFEST_FIELDS = schema.MANIFEST_FIELDS


def default_staging_dir() -> Path:
    """Repo-local staging; never the vault."""
    return Path(__file__).resolve().parents[2] / STAGING_SUFFIX


def resolve_staging_dir(explicit: str = None) -> Path:
    staging = Path(explicit) if explicit else default_staging_dir()
    resolved = staging.resolve()
    vault = VAULT_PATH.resolve()
    if resolved == vault or vault in resolved.parents:
        raise PipelineError("vault writes require a scoped grant; use a staging directory")
    return resolved


def _field(manifest: dict, name: str) -> str:
    value = manifest.get(name)
    if not isinstance(value, str) or not value:
        raise PipelineError("manifest field {} is missing".format(name))
    if "\n" in value or "\r" in value:
        raise PipelineError("manifest field {} is not single-line".format(name))
    return value


def watch_status(record: dict) -> str:
    """Derive a display status from state/derived values only."""
    derived = record.get("derived")
    ratio = None
    if isinstance(derived, dict):
        watched = derived.get("watched_ratio")
        if isinstance(watched, dict):
            candidate = watched.get("value")
            if isinstance(candidate, (int, float)):
                ratio = float(candidate)
    state = record.get("state")
    played = isinstance(state, dict) and bool(state.get("played"))
    if ratio is None:
        return "unknown"
    if ratio >= 1.0 or played:
        return "watched"
    if ratio <= 0:
        return "unwatched"
    return "in_progress"


def render_note(record: dict, manifest: dict) -> str:
    """Render one stub; the only checked claim is the sourced snapshot."""
    for name in REQUIRED_MANIFEST_FIELDS:
        _field(manifest, name)
    source = _field(manifest, "source")
    assert_allowed(source)
    sha256 = _field(manifest, "sha256")
    retrieved_at = schema.validate_retrieved_at(manifest["retrieved_at"])
    transform_version = _field(manifest, "transform_version")
    identity = schema.identity_key(record)
    quoted = lambda value: json.dumps(value, ensure_ascii=False)
    return "\n".join(
        [
            "---",
            "origen: " + quoted(source),
            "identidad: " + quoted(identity),
            "dedup: " + quoted(identity),
            "watch_status: " + quoted(watch_status(record)),
            "---",
            "",
            "# PanSofía state stub",
            "",
            "# verificacion",
            "",
            "- [x] Snapshot claim: source={}; sha256={}; retrieved_at={}; transform_version={}.".format(
                source, sha256, retrieved_at, transform_version
            ),
            "- [!] P3 critique: pending human review; no critique text supplied by this pipeline.",
            "- [!] P4 own reception: pending human review; no reception text supplied by this pipeline.",
            "",
        ]
    )


def write_note(record: dict, manifest: dict, staging: str = None) -> Path:
    """Write a deterministic stub inside staging and return its path."""
    target_dir = resolve_staging_dir(staging)
    identity = schema.identity_key(record)
    slug = re.sub(r"[^A-Za-z0-9_.-]+", "-", identity)
    target = target_dir / (slug + ".md")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(render_note(record, manifest), encoding="utf-8")
    return target
