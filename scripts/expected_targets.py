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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from flat_yaml import FlatYamlError, load as load_flat  # noqa: E402

KEYS = ("job", "target", "kind", "namespace", "source", "tier", "required", "notes")
KINDS = ("service", "pod", "node", "probe", "static")
TIERS = ("platform", "controller", "app", "synthetic")
REQUIRED_TRUE = ("true", "false")


class InventoryError(Exception):
    """A contract violation in the inventory file."""


def default_path():
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.join(os.path.dirname(here), "tests", "observability", "expected-targets.yaml")


def load(path=None):
    """Parse the inventory. Returns (version, [entry, ...]).

    Raises InventoryError with a file:line prefix on any violation.
    """
    path = path or default_path()
    try:
        data = load_flat(path, list_key="jobs", item_keys=KEYS)
    except FlatYamlError as exc:
        raise InventoryError(str(exc))

    version = data.get("version")
    if version is None:
        raise InventoryError("%s: missing 'version:'" % path)
    if not version.isdigit():
        raise InventoryError("%s: version must be an integer, got %r" % (path, version))
    version = int(version)

    entries = data.get("jobs") or []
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
