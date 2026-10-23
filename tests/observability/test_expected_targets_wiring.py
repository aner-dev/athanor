#!/usr/bin/env python3
"""Wiring test for tests/observability/expected-targets.yaml — cluster-free.

Every scrape job this repo OWNS must actually reach the cluster. A file being
listed in a kustomization.yaml proves nothing on its own: if a PARENT
kustomization never includes that directory, the object never exists, Flux stays
green, and the static scrape gate stays green because it scans the repo rather
than the cluster. Five objects were dormant exactly this way when T3.8's live
proof ran (trust-manager's scrape and probe, cert-manager's probe,
trust-manager's probe, blocky's probe).

So this test asserts, for every inventory entry the repo owns:

  1. its `source:` file exists;
  2. that file is transitively reachable from a reconciled root (`apps/`,
     `infrastructure/controllers/core`, `infrastructure/controllers/extended`);
  3. for `required: true`, the file declares the kind and name the entry's
     `target:` promises — otherwise the entry names an object nobody creates.

Entries whose `source:` is `chart:<release>` are EXEMPT from 2 and 3: the repo
does not own that manifest, it only records that the chart publishes it. That is
the documented convention this file shares with unknown-allowlist.yaml.

STDLIB ONLY, no cluster, no network, no rg: it must run in CI.

Usage: python3 tests/observability/test_expected_targets_wiring.py [inventory]
Exit codes: 0 all entries wired, 1 violations (with file:line), 2 usage.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
INVENTORY = ROOT / "tests/observability/expected-targets.yaml"

# The kustomizations Flux reconciles. A file reachable from none of these never
# reaches the cluster, however well-formed it is.
RECONCILED_ROOTS = [
    ROOT / "apps/kustomization.yaml",
    ROOT / "infrastructure/controllers/core/kustomization.yaml",
    ROOT / "infrastructure/controllers/extended/kustomization.yaml",
]

KIND_OF = {
    "serviceScrape": "VMServiceScrape",
    "podScrape": "VMPodScrape",
    "nodeScrape": "VMNodeScrape",
    "probe": "VMProbe",
    "rule": "VMRule",
}

KEYS = ("job", "target", "kind", "namespace", "source", "tier", "required", "notes")


def parse_inventory(path):
    """Flat one-key-per-line subset, as scripts/expected_targets.py defines it."""
    entries, cur, lineno = [], None, 0
    for lineno, line in enumerate(path.read_text().splitlines(), 1):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        m = re.match(r"^- (job): (.+)$", s)
        if m:
            cur = {"_line": lineno, "job": m.group(2).strip()}
            entries.append(cur)
            continue
        m = re.match(r"^(%s): (.+)$" % "|".join(KEYS), s)
        if not m or cur is None:
            continue
        key, val = m.group(1), m.group(2).strip()
        if len(val) >= 2 and val[0] == val[-1] == '"':
            val = val[1:-1]
        cur[key] = val
    return entries


def resources_of(kfile):
    """Entries of the `resources:` block, which is a flat list in this repo."""
    out, in_res = [], False
    for line in kfile.read_text().splitlines():
        if re.match(r"^resources:\s*$", line):
            in_res = True
            continue
        if in_res and re.match(r"^[A-Za-z]", line):  # next top-level key
            in_res = False
        if not in_res:
            continue
        m = re.match(r"^\s+-\s+([^\s#]+)(\s+#.*)?$", line)
        if m:
            out.append(m.group(1).rstrip("/"))
    return out


def reachable_files():
    """Every file a reconciled root's kustomization tree includes."""
    queue = [k for k in RECONCILED_ROOTS]
    seen, files = set(), set()
    while queue:
        kfile = queue.pop()
        if kfile in seen or not kfile.is_file():
            continue
        seen.add(kfile)
        for res in resources_of(kfile):
            target = (kfile.parent / res).resolve()
            if target.is_dir():
                # kustomize accepts a directory as a resource whether or not it
                # carries its own kustomization: without one, every yaml file in
                # it is included. Missing that case made this walk report live
                # objects as dormant.
                sub = target / "kustomization.yaml"
                if sub.is_file():
                    queue.append(sub)
                else:
                    for y in sorted(target.glob("*.yaml")):
                        files.add(y.resolve())
            elif target.is_file():
                files.add(target)
                if target.name == "kustomization.yaml":
                    queue.append(target)
    return files, seen


def main(argv):
    inventory = pathlib.Path(argv[1]) if len(argv) > 1 else INVENTORY
    if not inventory.is_file():
        print(f"FAIL: missing {inventory}", file=sys.stderr)
        return 2

    entries = parse_inventory(inventory)
    if not entries:
        print(f"FAIL: no entries parsed from {inventory}", file=sys.stderr)
        return 2

    missing_roots = [r for r in RECONCILED_ROOTS if not r.is_file()]
    if missing_roots:
        print("FAIL: a reconciled root kustomization is missing:", file=sys.stderr)
        for r in missing_roots:
            print(f"  {r.relative_to(ROOT)}", file=sys.stderr)
        return 1

    reachable, _ = reachable_files()
    problems = []
    owned = 0

    for e in entries:
        source = e.get("source", "")
        where = f"{inventory.relative_to(ROOT)}:{e['_line']}"
        job = e.get("job", "?")
        if source.startswith("chart:"):
            continue  # chart-owned: the repo records it, it does not author it
        owned += 1
        path = (ROOT / source).resolve()
        if not path.is_file():
            problems.append(f"{where}: '{job}' source does not exist: {source}")
            continue
        if path not in reachable:
            # Reachability is only demanded of REQUIRED entries. A
            # `required: false` entry documents an exception and its note
            # explains why the object is not deployed, so dormancy there is the
            # declared state rather than a defect.
            if e.get("required") != "true":
                continue
            problems.append(
                f"{where}: '{job}' source is DORMANT — no kustomization reachable "
                f"from a reconciled root includes {source}, so the object never "
                f"reaches the cluster"
            )
            continue
        if e.get("required") != "true":
            continue
        kind, _, name = e.get("target", "//").partition("/")[0], None, e.get("target", "").split("/")[-1]
        want_kind = KIND_OF.get(kind)
        if not want_kind:
            problems.append(f"{where}: '{job}' has an unknown target kind '{kind}'")
            continue
        text = path.read_text()
        if f"kind: {want_kind}" not in text:
            problems.append(f"{where}: '{job}' requires a {want_kind} but {source} declares none")
        elif not re.search(r"^\s+name: %s\s*$" % re.escape(name), text, re.M):
            problems.append(f"{where}: '{job}' targets '{name}' but {source} declares no such object")

    print(f"expected-targets wiring: {len(entries)} entries, {owned} repo-owned, "
          f"{len(reachable)} files reachable from the reconciled roots")
    if problems:
        print(f"FAIL: {len(problems)} problem(s):")
        for p in problems:
            print(f"  {p}")
        return 1
    print("PASS: every repo-owned entry exists, is reachable, and names the object it promises")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
