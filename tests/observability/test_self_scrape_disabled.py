#!/usr/bin/env python3
"""Self-scrape suppression test — cluster-free.

The VictoriaMetrics operator auto-generates a self-scrape for every CR it
manages. This repo turns that off on the four plane components
(`disableSelfServiceScrape: true`) and authors ONE shared scrape object instead,
so the plane is scraped under a single stable job identity.

The inventory records the consequence: each component's own `-self` job is a
documented exception (`required: false`). This test pins that pairing, because
the two halves live in different files and nothing else connects them — turn the
suppression off, or flip an entry to `required: true`, and the plane gains a
duplicate job that no alert rule can name.

Its limit is deliberate and stated: these entries carry
`source: chart:victoriametrics`, because the object the operator would generate
is chart-owned, so the flag cannot be checked per entry. What is checked is that
no entry claims to be required and that the repo still sets the flag.

STDLIB ONLY, no cluster, no network, no rg.

Usage: python3 tests/observability/test_self_scrape_disabled.py [inventory]
Exit codes: 0 consistent, 1 violations (with file:line), 2 usage.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
INVENTORY = ROOT / "tests/observability/expected-targets.yaml"
KEYS = ("job", "target", "kind", "namespace", "source", "tier", "required", "notes")


def parse_inventory(path):
    entries, cur = [], None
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
        if m and cur is not None:
            val = m.group(2).strip()
            if len(val) >= 2 and val[0] == val[-1] == '"':
                val = val[1:-1]
            cur[m.group(1)] = val
    return entries


def main(argv):
    inventory = pathlib.Path(argv[1]) if len(argv) > 1 else INVENTORY
    if not inventory.is_file():
        print(f"FAIL: missing {inventory}", file=sys.stderr)
        return 2

    self_jobs = [e for e in parse_inventory(inventory) if e.get("job", "").endswith("-self")]
    if not self_jobs:
        print(f"FAIL: no '*-self' entries found in {inventory} — this test would pass vacuously",
              file=sys.stderr)
        return 1

    problems = []
    for e in self_jobs:
        where = f"{inventory.relative_to(ROOT)}:{e['_line']}"
        if e.get("required") != "false":
            problems.append(
                f"{where}: '{e['job']}' is required={e.get('required')} — a suppressed "
                f"self-scrape must be a documented exception (required: false)"
            )

    # The suppression itself lives in the CR manifests, and these entries carry
    # `source: chart:victoriametrics` because the OBJECT the operator would
    # generate is chart-owned. So the file cannot be checked per entry; what can
    # be checked is that the repo still sets the flag at all, once per entry.
    occurrences = 0
    for base in ("infrastructure", "apps"):
        for path in (ROOT / base).rglob("*.yaml"):
            try:
                occurrences += path.read_text().count("disableSelfServiceScrape: true")
            except OSError:
                continue
    if occurrences < len(self_jobs):
        problems.append(
            f"the repo sets disableSelfServiceScrape: true {occurrences} time(s) for "
            f"{len(self_jobs)} '*-self' entries — the suppression these entries document "
            f"is missing"
        )

    print(f"self-scrape suppression: {len(self_jobs)} '*-self' entries, "
          f"{occurrences} suppression flag(s) in the repo")
    if problems:
        print(f"FAIL: {len(problems)} problem(s):")
        for p in problems:
            print(f"  {p}")
        return 1
    print("PASS: every suppressed self-scrape is a documented exception, and the suppression is real")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
