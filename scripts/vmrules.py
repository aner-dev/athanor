#!/usr/bin/env python3
"""Check the alerting plane's rule contract.

Checks, over every VMRule in the repo. C1-C4 apply to ALERTING rules only:
a recording rule never fires, is not routed, and its `record` name may
legitimately repeat across groups, so those checks key on `alert` and skip
rules that only carry `record`. C5 scans every rule's expression.

  C1 absence-arm      an alerting rule that tests `up{job="X"} == 0` must also carry an
                      `absent(up{job="X"})` arm for the SAME job. A bare
                      `up == 0` cannot fire when the target disappears - the
                      series stops existing, so the comparison never runs.
                      That is the silence B5 exists to end.
  C2 static-job-label an alerting rule with an `absent(up{job="X"})` arm must carry a
                      static `labels: {job: "X"}` on the rule itself, so the
                      absent branch keeps the identity of the job it stands
                      for. Without it the absent branch fires with no job.
  C3 alertgroup       an alerting rule's effective alertgroup (rule label,
                      else group label) must be in the closed enum. A typo
                      would otherwise fall through to the default receiver
                      unnoticed.
  C4 unique-names     an alert name must be unique across all files.
  C5 inventory-cover  every required job in the inventory must be referenced
                      by some rule's `up{job="X"}`.
  C6 rule kind        a rule must carry `alert` or `record`. A typo'd key
                      (`alrt:`) would otherwise be read as a recording rule
                      and skip C1-C4 silently.

Baseline: the repo's CI doctrine is "absolute green not required on a
known-red base, zero NEW failures vs baseline required" (see
.forgejo/workflows/pr-gate.yaml). Findings listed in the baseline are known
and tracked; a finding NOT in the baseline fails. A baseline entry that no
longer matches a finding also fails - that is what makes the baseline shrink
as the rules are repaired, instead of rotting.

Dependencies: yq (per-document field extraction - NEVER `eval-all`) and
python3 stdlib only. Read-only: no network, no cluster access, no writes.
"""

import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from flat_yaml import FlatYamlError, load as load_flat  # noqa: E402
from expected_targets import InventoryError, load as load_inventory  # noqa: E402

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# The closed alertgroup enum: every value in use across the repo. The
# AlertmanagerConfig routes infrastructure|security|networking|storage and
# apps explicitly; the rest fall to the default receiver. A value outside
# this set is a typo, and a typo silently loses its routing.
ALERTGROUPS = (
    "apps",
    "gitops",
    "infrastructure",
    "networking",
    "observability",
    "security",
    "storage",
    "system",
)

# `up{job="X"} == 0` - the exact shape that cannot see an absent series.
BARE_DOWN = re.compile(r'up\s*\{\s*job\s*=\s*"([^"]+)"\s*\}\s*==\s*0')
# `absent(up{job="X"})` - the arm that covers the missing series.
ABSENT_ARM = re.compile(r'absent\s*\(\s*up\s*\{\s*job\s*=\s*"([^"]+)"\s*\}\s*\)')
# any `up{...}` reference, used for the inventory coverage check.
ANY_UP = re.compile(r'up\s*\{\s*job\s*=\s*"([^"]+)"\s*\}')


def run_yq(path):
    """Return the YAML documents of `path` as a list of dicts.

    `yq eval -o=json -I=0` emits ONE compact JSON document per line, with no
    separators, so the stream splits cleanly. This is per-document field
    extraction; `yq eval-all` is never used (it cross-products documents).
    """
    proc = subprocess.run(
        ["yq", "eval", "-o=json", "-I=0", ".", path], capture_output=True, text=True,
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


def rule_files(roots):
    paths = []
    for root in roots:
        base = root if root.startswith("/") else os.path.join(REPO_ROOT, root)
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
                        if "kind: VMRule" not in handle.read():
                            continue
                except OSError:
                    continue
                paths.append(os.path.relpath(full, REPO_ROOT))
    return sorted(paths)


def collect_rules(roots):
    """Return [(file, group, group_labels, alert_name, record_name, labels, expr)].

    `alert_name` is empty for a recording rule; `record_name` is empty for an
    alerting rule. C1/C2 (absence semantics), C3 (routing) and C4 (unique
    names) are alerting-rule checks: a recording rule never fires and its
    `record` name may legitimately repeat across groups, so keying those
    checks on the absent `alert` field reported every recording rule as an
    unnamed duplicate. C5 still scans every rule's expression.
    """
    out = []
    for path in rule_files(roots):
        for doc in run_yq(os.path.join(REPO_ROOT, path)):
            if doc.get("kind") != "VMRule":
                continue
            for group in (doc.get("spec") or {}).get("groups") or []:
                group_name = group.get("name") or ""
                group_labels = group.get("labels") or {}
                for rule in group.get("rules") or []:
                    out.append((
                        path,
                        group_name,
                        group_labels,
                        rule.get("alert") or "",
                        rule.get("record") or "",
                        rule.get("labels") or {},
                        rule.get("expr") or "",
                    ))
    return out


def findings_for(rules, inventory_jobs):
    """Return (findings, referenced_jobs). findings are (id, message)."""
    findings = []
    referenced = set()
    seen_names = {}

    for path, group, group_labels, name, record, labels, expr in rules:
        referenced.update(ANY_UP.findall(expr))

        # A rule with neither key is a misspelled/missing `alert` (or
        # `record`): silently treating it as a recording rule would switch
        # every alerting check off for it (C6).
        if not name and not record:
            findings.append((
                "%s|%s|C6-invalid-rule" % (path, expr[:40]),
                "[C6] %s: rule has neither `alert` nor `record` - a typo'd key disables every "
                "alerting check silently" % path,
            ))
            continue

        # Recording rules: no firing, no route, no alert identity. Only C5
        # (the up{job=...} coverage scan above) is meaningful for them.
        if not name:
            continue

        bare = BARE_DOWN.findall(expr)
        absent = ABSENT_ARM.findall(expr)
        absent_set = set(absent)

        for job in bare:
            if job not in absent_set:
                findings.append((
                    "%s|%s|C1-absence-arm" % (path, name),
                    "[C1] %s (%s): `up{job=\"%s\"} == 0` has no `absent(up{job=\"%s\"})` arm - "
                    "the rule cannot fire when the target disappears" % (name, path, job, job),
                ))

        for job in absent:
            if labels.get("job") != job:
                findings.append((
                    "%s|%s|C2-static-job-label" % (path, name),
                    "[C2] %s (%s): the absent branch covers job %r but the rule carries no static "
                    "labels.job=%r - the absent arm would fire with no identity" % (name, path, job, job),
                ))

        alertgroup = labels.get("alertgroup") or group_labels.get("alertgroup")
        if not alertgroup:
            findings.append((
                "%s|%s|C3-alertgroup" % (path, name),
                "[C3] %s (%s): no alertgroup on the rule or its group - the alert has no routing" % (name, path),
            ))
        elif alertgroup not in ALERTGROUPS:
            findings.append((
                "%s|%s|C3-alertgroup" % (path, name),
                "[C3] %s (%s): alertgroup %r is outside the closed enum (%s)" % (name, path, alertgroup, ", ".join(ALERTGROUPS)),
            ))

        if name in seen_names:
            findings.append((
                "%s|%s|C4-unique-name" % (path, name),
                "[C4] alert name %r is used twice: %s and %s" % (name, seen_names[name], path),
            ))
        else:
            seen_names[name] = path

    for job in sorted(inventory_jobs):
        if job not in referenced:
            findings.append((
                "inventory|%s|C5-inventory-cover" % job,
                "[C5] inventory job %r has no down rule - no rule references up{job=\"%s\"}" % (job, job),
            ))
    return findings, referenced


def load_baseline(path):
    if not path or not os.path.isfile(path):
        return set()
    try:
        data = load_flat(path, list_key="entries", item_keys=("id",))
    except FlatYamlError as exc:
        raise InventoryError(str(exc))
    return {entry["id"] for entry in data.get("entries", [])}


def main(argv):
    args = argv[1:]
    roots = []
    inventory_path = None
    baseline_path = None
    emit_baseline = False
    index = 0
    while index < len(args):
        arg = args[index]
        if arg == "--rules-dir" and index + 1 < len(args):
            roots.append(args[index + 1])
            index += 2
        elif arg == "--inventory" and index + 1 < len(args):
            inventory_path = args[index + 1]
            index += 2
        elif arg == "--baseline" and index + 1 < len(args):
            baseline_path = args[index + 1]
            index += 2
        elif arg == "--emit-baseline":
            emit_baseline = True
            index += 1
        elif arg in ("-h", "--help"):
            print(__doc__.strip())
            return 0
        else:
            print("Unknown argument: %s" % arg, file=sys.stderr)
            return 2

    if not roots:
        roots = ["apps", "infrastructure"]
    inventory_path = inventory_path or os.path.join(REPO_ROOT, "tests", "observability", "expected-targets.yaml")
    baseline_path = baseline_path or os.path.join(REPO_ROOT, "tests", "observability", "rule-baseline.yaml")

    try:
        _, entries = load_inventory(inventory_path)
    except InventoryError as exc:
        print("FAIL: %s" % exc, file=sys.stderr)
        return 1

    required_jobs = {entry["job"] for entry in entries if entry["required"] == "true"}
    rules = collect_rules(roots)
    findings, referenced = findings_for(rules, required_jobs)

    try:
        baseline = load_baseline(baseline_path)
    except InventoryError as exc:
        print("FAIL: %s" % exc, file=sys.stderr)
        return 1

    found_ids = {finding[0] for finding in findings}
    new = [finding for finding in findings if finding[0] not in baseline]
    stale = sorted(baseline - found_ids)

    if emit_baseline:
        print("version: 1")
        print("entries:")
        for finding_id in sorted(found_ids):
            print("  - id: \"%s\"" % finding_id)
        return 0

    print("Rule check: %d rule(s) over %d file(s), %d required inventory job(s)" % (
        len(rules), len({rule[0] for rule in rules}), len(required_jobs)))
    print("Findings: %d total, %d known (baseline), %d NEW, %d stale baseline entr(ies)" % (
        len(findings), len(findings) - len(new), len(new), len(stale)))

    if new:
        print("FAIL: %d NEW finding(s):" % len(new))
        for _, message in new:
            print("  %s" % message)
    if stale:
        print("FAIL: %d stale baseline entr(ies) - the finding is gone, remove it from the baseline:" % len(stale))
        for entry in stale:
            print("  %s" % entry)

    if new or stale:
        return 1
    if findings:
        print("PASS: no NEW findings; %d known finding(s) tracked in the baseline" % len(findings))
        return 0
    print("PASS: every rule satisfies the contract")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
