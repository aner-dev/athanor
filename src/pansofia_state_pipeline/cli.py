"""Command line interface for the PanSofía state pipeline."""

import argparse
import json
import sys
from pathlib import Path

from . import PipelineError, jellyfin, note, schema


def _snapshot(args: argparse.Namespace) -> int:
    records, manifest = jellyfin.build_snapshot(
        fixture=args.fixture,
        http=args.http,
        retrieved_at=args.retrieved_at,
        source=args.source,
    )
    output = Path(args.out)
    schema.write_jsonl(output / schema.STATE_FILENAME, records)
    schema.write_jsonl(output / schema.MANIFEST_FILENAME, manifest)
    return 0


def _diff(args: argparse.Namespace) -> int:
    old = schema.load_jsonl(Path(args.old) / schema.STATE_FILENAME, "old state")
    new = schema.load_jsonl(Path(args.new) / schema.STATE_FILENAME, "new state")
    result = schema.diff_records(old, new)
    print(json.dumps(result, sort_keys=True, separators=(",", ":")))
    return 0


def _note(args: argparse.Namespace) -> int:
    snapshot = Path(args.snapshot)
    records = schema.load_jsonl(snapshot / schema.STATE_FILENAME, "state")
    manifest = schema.load_jsonl(snapshot / schema.MANIFEST_FILENAME, "manifest")
    if not manifest:
        raise PipelineError("manifest is empty")
    if args.identity:
        selected = [r for r in records if schema.identity_key(r) == args.identity]
        if len(selected) != 1:
            raise PipelineError("identity not found or ambiguous: " + args.identity)
    elif len(records) == 1:
        selected = records
    else:
        raise PipelineError("multiple records in snapshot; pass --identity")
    note.write_note(selected[0], manifest[0], args.staging)
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="pansofia-state-pipeline",
        description="Deterministic, read-only state snapshots and PKM note stubs.",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    snapshot = subparsers.add_parser("snapshot", help="write state.jsonl + manifest.jsonl")
    source = snapshot.add_mutually_exclusive_group(required=True)
    source.add_argument("--fixture", help="local JSON fixture path")
    source.add_argument("--http", action="store_true", help="read from JELLYFIN_* env")
    snapshot.add_argument("--source", default="jellyfin", help="registered source name")
    snapshot.add_argument("--out", required=True, help="output directory")
    snapshot.add_argument(
        "--retrieved-at", help="ISO-8601 observation time (required for fixtures)"
    )
    snapshot.set_defaults(func=_snapshot)

    diff = subparsers.add_parser("diff", help="compare two snapshots by stable identity")
    diff.add_argument("--old", required=True)
    diff.add_argument("--new", required=True)
    diff.set_defaults(func=_diff)

    note_parser = subparsers.add_parser("note", help="emit a note stub to staging")
    note_parser.add_argument("--snapshot", required=True, help="snapshot directory")
    note_parser.add_argument("--staging", help="staging directory (default: repo-local)")
    note_parser.add_argument("--identity", help="stable identity to select one record")
    note_parser.set_defaults(func=_note)
    return parser


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return args.func(args)
    except PipelineError as exc:
        print("error: {}".format(exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
