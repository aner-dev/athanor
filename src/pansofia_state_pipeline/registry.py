"""Read-only source registry.

This module is pure metadata and policy: it performs no fetching, credential
handling, or repository writes. Admission is explicit; a source is never
inferred from a path, a URL, or a fixture name.
"""

from dataclasses import dataclass
from typing import Dict, Iterable, Tuple

from . import SourcePolicyError


@dataclass(frozen=True)
class SourceRule:
    name: str
    decision: str  # allow | conditional | deny
    planes: Tuple[str, ...]
    role: str
    access: str
    conditions: Tuple[str, ...] = ()
    reason: str = ""

    def as_dict(self) -> dict:
        return {
            "name": self.name,
            "decision": self.decision,
            "planes": list(self.planes),
            "role": self.role,
            "access": self.access,
            "conditions": list(self.conditions),
            "reason": self.reason,
        }


SOURCES: Tuple[SourceRule, ...] = (
    SourceRule(
        name="jellyfin",
        decision="allow",
        planes=("P0", "P1"),
        role="state_producer",
        access="local_read_only_api_or_json_fixture",
        reason="Own library manager owns identity and replayable playback state; read only.",
    ),
    SourceRule(
        name="imdb_datasets",
        decision="allow",
        planes=("P2",),
        role="vendored_snapshot",
        access="vendored_public_dataset",
        reason="Public datasets can be vendored as text with manifest provenance.",
    ),
    SourceRule(
        name="tmdb_exports",
        decision="allow",
        planes=("P2",),
        role="vendored_snapshot",
        access="vendored_export",
        reason="Export snapshots are acceptable; live enrichment is a separate flow.",
    ),
    SourceRule(
        name="open_library",
        decision="conditional",
        planes=("P0", "P1"),
        role="identity_resolution",
        access="vendored_snapshot_only",
        conditions=("vendored_snapshot", "identity_resolution_only"),
        reason="Allowed only for offline ISBN/OLID identity resolution, not bulk reception.",
    ),
    SourceRule(
        name="letterboxd_full_db",
        decision="deny",
        planes=("P4",),
        role="prohibited_corpus",
        access="prohibited_bulk_export",
        reason="Full-database export is not licensed; only a personal P4 export may be human-supplied.",
    ),
    SourceRule(
        name="google_books",
        decision="deny",
        planes=("P1", "P2"),
        role="prohibited_corpus",
        access="prohibited_offline_copy",
        reason="API terms do not permit the durable offline corpus this pipeline requires.",
    ),
    SourceRule(
        name="goodreads_amazon",
        decision="deny",
        planes=("P4",),
        role="prohibited_corpus",
        access="prohibited_scrape",
        reason="No public API; consumer ratings are P4 reception, not a P2 instrument.",
    ),
    SourceRule(
        name="denied_acquisition_sources_v1",
        decision="deny",
        planes=(),
        role="prohibited_corpus",
        access="prohibited_denied_acquisition",
        reason="See XREF-007 / XREF-017 in docs/research/external-research-index.md",
    ),
)

SOURCES_BY_NAME: Dict[str, SourceRule] = {rule.name: rule for rule in SOURCES}


def get_source(name: str) -> SourceRule:
    """Return a registered rule or fail closed."""
    rule = SOURCES_BY_NAME.get(name)
    if rule is None:
        raise SourcePolicyError("unknown source {!r}; not in registry".format(name))
    return rule


def assert_allowed(name: str, *, conditions: Iterable[str] = ()) -> SourceRule:
    """Validate that a source may be used under the supplied conditions."""
    rule = get_source(name)
    if rule.decision == "deny":
        raise SourcePolicyError(
            "source {} is denied by the registry: {}".format(name, rule.reason)
        )
    if rule.decision not in ("allow", "conditional"):
        raise SourcePolicyError("source {} has unknown decision {}".format(name, rule.decision))
    supplied = set(conditions)
    missing = tuple(c for c in rule.conditions if c not in supplied)
    if missing:
        raise SourcePolicyError(
            "source {} is conditional; missing conditions: {}".format(
                name, ", ".join(missing)
            )
        )
    return rule


def describe_sources() -> list:
    """Return plain-data metadata for all registered sources."""
    return [rule.as_dict() for rule in SOURCES]
