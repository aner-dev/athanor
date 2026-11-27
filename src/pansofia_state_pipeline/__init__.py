"""Deterministic host-side state pipeline for PanSofía.

The package publishes state snapshots derived from a read-only source and emits
PKM note stubs. It never writes back to a source and never places notes in the
vault without a scoped grant.
"""

TRANSFORM_VERSION = "1"


class PipelineError(Exception):
    """Base class for fail-closed pipeline errors."""


class SourcePolicyError(PipelineError):
    """Raised when a source is unknown, denied, or lacks required conditions."""
