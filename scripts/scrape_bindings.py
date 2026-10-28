#!/usr/bin/env python3
"""Check [5] of check-scrape-labels.sh: the INNER binding of a scrape.

The four layers of a scrape (docs/conventions/scrape-contract.md):

    workload -> Service -> selector -> port name

This module decides layer 3 and layer 4 against the Services the repo owns,
and reports UNKNOWN for the ones it cannot decide because a Helm chart owns
the Service. UNKNOWN is not a pass: it must be registered, owned and dated in
tests/observability/unknown-allowlist.yaml, and an expired entry FAILS.

Verdicts per VMServiceScrape:
  OK       every endpoint port is provided by an in-repo Service that the
           scrape's selector matches - the binding is proven
  UNKNOWN  the repo cannot decide it (the deciding Service is chart-owned,
           or no in-repo Service matches the selector). Requires an
           allowlist entry, otherwise FAIL.

Dependencies: yq (per-document field extraction - NEVER `eval-all`, which
cross-products apiVersion/kind across documents) and python3 stdlib only.
Read-only: no network, no cluster access, no writes.
"""

import datetime
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from flat_yaml import FlatYamlError, load as load_flat  # noqa: E402

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ALLOWLIST_KEYS = ("id", "target", "chart", "reason", "owner", "expires")
SCAN_ROOTS = ("apps", "infrastructure")


def run_yq(path):
    """Return the YAML documents of `path` as a list of dicts.

    `yq eval -o=json -I=0` emits ONE compact JSON document per line, with no
    separators, so the stream splits cleanly. This is per-document field
    extraction; `yq eval-all` is never used (it cross-products documents).
    """
    proc = subprocess.run(
        ["yq", "eval", "-o=json", "-I=0", ".", path],
        capture_output=True, text=True,
    )
    if proc.returncode != 0:
        return []
    docs = []
    for line in proc.stdout.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            doc = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(doc, dict):
            docs.append(doc)
    return docs


def find_files(kind_line, roots=SCAN_ROOTS):
    """Repo-relative paths whose content contains `kind_line`."""
    hits = []
    for root in roots:
        base = os.path.join(REPO_ROOT, root)
        if not os.path.isdir(base):
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = [d for d in dirnames if d not in (".git", "node_modules", "vendor", "charts", "templates")]
            for name in filenames:
                if not name.endswith((".yaml", ".yml")):
                    continue
                full = os.path.join(dirpath, name)
                try:
                    with open(full, "r", encoding="utf-8", errors="replace") as handle:
                        if kind_line not in handle.read():
                            continue
                except OSError:
                    continue
                hits.append(os.path.relpath(full, REPO_ROOT))
    return sorted(hits)


def selector_matches(selector, labels):
    """True when `labels` satisfies the scrape `selector`."""
    if not selector:
        return False
    labels = labels or {}
    for key, value in (selector.get("matchLabels") or {}).items():
        if labels.get(key) != value:
            return False
    for expr in selector.get("matchExpressions") or []:
        key = expr.get("key")
        operator = expr.get("operator")
        values = expr.get("values") or []
        present = key in labels
        if operator == "In":
            if not present or labels.get(key) not in values:
                return False
        elif operator == "NotIn":
            if present and labels.get(key) in values:
                return False
        elif operator == "Exists":
            if not present:
                return False
        elif operator == "DoesNotExist":
            if present:
                return False
        else:
            return False
    return True


def target_namespaces(scrape):
    spec = scrape.get("spec") or {}
    ns_selector = spec.get("namespaceSelector") or {}
    if ns_selector.get("any"):
        return None  # every namespace
    names = ns_selector.get("matchNames")
    if names:
        return list(names)
    meta = scrape.get("metadata") or {}
    return [meta.get("namespace") or ""]


def endpoint_ports(scrape):
    ports = []
    for endpoint in (scrape.get("spec") or {}).get("endpoints") or []:
        port = endpoint.get("port")
        if port is not None:
            ports.append(str(port))
    return ports


def collect():
    services = []
    for path in find_files("kind: Service\n"):
        for doc in run_yq(os.path.join(REPO_ROOT, path)):
            if doc.get("kind") != "Service":
                continue
            meta = doc.get("metadata") or {}
            services.append({
                "file": path,
                "namespace": meta.get("namespace") or "",
                "name": meta.get("name") or "",
                "labels": meta.get("labels") or {},
                "ports": [str(p.get("name")) for p in (doc.get("spec") or {}).get("ports") or [] if p.get("name")],
            })

    releases = {}
    for path in find_files("kind: HelmRelease\n"):
        for doc in run_yq(os.path.join(REPO_ROOT, path)):
            if doc.get("kind") != "HelmRelease":
                continue
            meta = doc.get("metadata") or {}
            releases.setdefault(meta.get("namespace") or "", []).append(meta.get("name") or "")

    scrapes = []
    for path in find_files("kind: VMServiceScrape\n"):
        for doc in run_yq(os.path.join(REPO_ROOT, path)):
            if doc.get("kind") != "VMServiceScrape":
                continue
            meta = doc.get("metadata") or {}
            scrapes.append({
                "file": path,
                "namespace": meta.get("namespace") or "",
                "name": meta.get("name") or "",
                "selector": (doc.get("spec") or {}).get("selector") or {},
                "ports": endpoint_ports(doc),
            })
    return services, releases, scrapes


def allowlist_entries(path):
    try:
        data = load_flat(path, list_key="entries", item_keys=ALLOWLIST_KEYS)
    except FlatYamlError as exc:
        print("FAIL: %s" % exc, file=sys.stderr)
        return None
    entries = {}
    for entry in data.get("entries", []):
        missing = [key for key in ALLOWLIST_KEYS if key not in entry]
        if missing:
            print("FAIL: %s: allowlist entry %r is missing %s" % (path, entry.get("id"), ", ".join(missing)), file=sys.stderr)
            return None
        entries[entry["target"]] = entry
    return entries


def main(argv):
    allowlist_path = argv[1] if len(argv) > 1 else os.path.join(REPO_ROOT, "tests", "observability", "unknown-allowlist.yaml")
    entries = allowlist_entries(allowlist_path)
    if entries is None:
        return 1

    services, releases, scrapes = collect()
    today = datetime.date.today()

    failures = []
    unknowns = []
    proven = 0

    for scrape in scrapes:
        identity = "serviceScrape/%s/%s" % (scrape["namespace"], scrape["name"])
        namespaces = target_namespaces(scrape)
        in_scope = []
        for service in services:
            if namespaces is not None and service["namespace"] not in namespaces:
                continue
            if selector_matches(scrape["selector"], service["labels"]):
                in_scope.append(service)

        ports = scrape["ports"]
        satisfied = []
        for port in ports:
            providers = [s for s in in_scope if port in s["ports"]]
            satisfied.append((port, providers))

        if in_scope and all(providers for _, providers in satisfied):
            proven += 1
            continue

        entry = entries.get(identity)
        if entry is None:
            failures.append("[5] %s (%s): binding UNKNOWN and not allowlisted - the deciding Service is chart-owned or missing from the repo" % (identity, scrape["file"]))
            continue

        try:
            expires = datetime.datetime.strptime(entry["expires"], "%Y-%m-%d").date()
        except ValueError:
            failures.append("[5] %s: allowlist entry %r has an unparseable expiry %r (expected YYYY-MM-DD)" % (identity, entry["id"], entry["expires"]))
            continue
        if expires < today:
            failures.append("[5] %s: allowlist entry %r EXPIRED on %s - renew it or fix the binding" % (identity, entry["id"], entry["expires"]))
            continue

        unknowns.append((identity, entry))

    print("[5] inner binding: %d proven, %d allowlisted unknown(s), %d failure(s)" % (proven, len(unknowns), len(failures)))
    for identity, entry in unknowns:
        print("  UNKNOWN %-58s chart=%-28s owner=%s expires=%s" % (identity, entry.get("chart", "-"), entry.get("owner", "-"), entry.get("expires", "-")))
    if failures:
        print("FAIL: %d problem(s):" % len(failures))
        for failure in failures:
            print("  %s" % failure)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
