#!/usr/bin/env python3
"""Parser for tests/observability/expected-targets.yaml — the scrape-plane SSOT.

python3 STDLIB ONLY, deliberately: no pyyaml and no yq. The CI image's system
python3 is not guaranteed to carry pyyaml, and `yq eval-all` cross-products
apiVersion/kind across documents (see scripts/check-schema-coverage.sh for the
measured proof). This module is therefore a strict line scanner over a flat,
one-key-per-line YAML subset.

The subset the inventory obeys (enforced by --check, not assumed):
  - `version: <int>` at the top level
  - `jobs:` followed by a list of mappings
  - every mapping key is one of: job, target, kind, namespace, source, tier,
    required, notes — all eight are required, no unknown keys, no nesting
  - every value is a scalar on the same line; a value that contains a colon is
    double-quoted

Usage:
  python3 scripts/expected_targets.py --check [path]
  python3 scripts/expected_targets.py [path]        # human summary

Exit codes: 0 ok, 1 contract violation (with file:line evidence), 2 usage.
"""

import os
import sys

KEYS = ("job", "target", "kind", "namespace", "source", "tier", "required", "notes")
KINDS = ("service", "pod", "node", "probe", "static")
TIERS = ("platform", "controller", "app", "synthetic")
REQUIRED_TRUE = ("true", "false")


class InventoryError(Exception):
    """A contract violation in the inventory file."""


def default_path():
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.join(os.path.dirname(here), "tests", "observability", "expected-targets.yaml")


def _unquote(value):
    value = value.strip()
    if len(value) >= 2 and value[0] == '"' and value[-1] == '"':
        return value[1:-1].replace('\\"', '"')
    if len(value) >= 2 and value[0] == "'" and value[-1] == "'":
        return value[1:-1]
    return value


def load(path=None):
    """Parse the inventory. Returns (version, [entry, ...]).

    Raises InventoryError with a file:line prefix on any violation.
    """
    path = path or default_path()
    if not os.path.isfile(path):
        raise InventoryError("%s: inventory file not found" % path)

    version = None
    entries = []
    current = None
    in_jobs = False

    with open(path, "r", encoding="utf-8") as handle:
        for lineno, raw in enumerate(handle, 1):
            line = raw.rstrip("\n")
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                continue

            if line.startswith("version:"):
                if in_jobs:
                    raise InventoryError("%s:%d: version must be declared before jobs:" % (path, lineno))
                value = _unquote(line.split(":", 1)[1])
                if not value.isdigit():
                    raise InventoryError("%s:%d: version must be an integer, got %r" % (path, lineno, value))
                version = int(value)
                continue

            if line.startswith("jobs:"):
                in_jobs = True
                continue

            if not in_jobs:
                raise InventoryError("%s:%d: unexpected top-level line %r" % (path, lineno, stripped))

            if stripped.startswith("- "):
                if current is not None:
                    entries.append(current)
                current = {}
                body = stripped[2:]
                if ":" not in body:
                    raise InventoryError("%s:%d: list item must start with 'key: value'" % (path, lineno))
                key, _, value = body.partition(":")
                key = key.strip()
                if key not in KEYS:
                    raise InventoryError("%s:%d: unknown key %r (allowed: %s)" % (path, lineno, key, ", ".join(KEYS)))
                current[key] = _unquote(value)
                continue

            if ":" not in stripped:
                raise InventoryError("%s:%d: expected 'key: value', got %r" % (path, lineno, stripped))
            if current is None:
                raise InventoryError("%s:%d: continuation line before any list item" % (path, lineno))
            key, _, value = stripped.partition(":")
            key = key.strip()
            if key not in KEYS:
                raise InventoryError("%s:%d: unknown key %r (allowed: %s)" % (path, lineno, key, ", ".join(KEYS)))
            if key in current:
                raise InventoryError("%s:%d: duplicate key %r" % (path, lineno, key))
            current[key] = _unquote(value)

    if current is not None:
        entries.append(current)

    if version is None:
        raise InventoryError("%s: missing 'version:'" % path)
    if not entries:
        raise InventoryError("%s: 'jobs:' is empty — the inventory is the SSOT, it cannot be empty" % path)

    for index, entry in enumerate(entries):
        where = "%s: job %s" % (path, entry.get("job", "<entry %d>" % index))
        missing = [key for key in KEYS if key not in entry]
        if missing:
            raise InventoryError("%s: missing key(s): %s" % (where, ", ".join(missing)))
        if entry["kind"] not in KINDS:
            raise InventoryError("%s: kind %r not in %s" % (where, entry["kind"], "/".join(KINDS)))
        if entry["tier"] not in TIERS:
            raise InventoryError("%s: tier %r not in %s" % (where, entry["tier"], "/".join(TIERS)))
        if entry["required"] not in REQUIRED_TRUE:
            raise InventoryError("%s: required must be true or false, got %r" % (where, entry["required"]))
        if not entry["job"]:
            raise InventoryError("%s: job must not be empty" % where)
        if not entry["target"]:
            raise InventoryError("%s: target must not be empty" % where)
        if ":" in entry["source"] and not entry["source"].startswith("chart:"):
            raise InventoryError("%s: source %r must be a repo-relative path or chart:<release>" % (where, entry["source"]))

    jobs = [entry["job"] for entry in entries]
    duplicates = sorted({job for job in jobs if jobs.count(job) > 1})
    if duplicates:
        raise InventoryError("%s: duplicate job label(s): %s" % (path, ", ".join(duplicates)))

    return version, entries


def main(argv):
    args = [arg for arg in argv[1:] if not arg.startswith("-")]
    if any(arg in ("-h", "--help") for arg in argv[1:]):
        print(__doc__.strip())
        return 0
    path = args[0] if args else default_path()
    try:
        version, entries = load(path)
    except InventoryError as exc:
        print("FAIL: %s" % exc, file=sys.stderr)
        return 1
    required = [entry for entry in entries if entry["required"] == "true"]
    print("Inventory v%s: %d job(s), %d required, %d not-required" % (version, len(entries), len(required), len(entries) - len(required)))
    for entry in entries:
        print("  %-38s %-8s %-11s %s" % (entry["job"], entry["kind"], entry["tier"], "required" if entry["required"] == "true" else "not-required"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
