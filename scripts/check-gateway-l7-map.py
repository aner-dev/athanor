#!/usr/bin/env python3
"""L7 route inventory gate (T6 structural half).

Offline, deterministic: scans every *.yaml under apps/ and infrastructure/
for HTTPRoute/TCPRoute objects, normalizes one record per
(route, hostname, backend), and diffs against
tests/gateway-l7/expected-routes.yaml (pinned expectation + allowance list
for known anomalies).

Exit codes: 0 = exact match, no unallowed finding; 1 = mismatch/finding not
covered by the allowance list; 2 = cannot evaluate (missing root,
missing expectation file, unparsable YAML).

Python 3 standard library only. PyYAML is NOT importable in this repo's
pinned python (verified 2026-11-06: `mise exec -- python3 -c 'import yaml'`
fails), so this file ships a minimal indentation-aware YAML reader good
enough for these manifests (mappings, lists, quoted scalars, `#` comments,
`---` multi-document files) and reuses the same reader for the expectation
file. Anything outside that subset is exit 2, never a silent pass.
"""

import argparse
import os
import re
import subprocess
import sys

SKIP_FILENAMES = (".sops.yaml", ".teller.yaml", "contracts/contract.yaml")
EXPECTATION_REL = os.path.join("tests", "gateway-l7", "expected-routes.yaml")


class YamlError(Exception):
    """The file is outside the readable subset: caller must exit 2."""


def _strip_comment(line):
    in_single = in_double = False
    for i, ch in enumerate(line):
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif ch == "#" and not in_single and not in_double:
            before = line[:i]
            if before == "" or before[-1] in (" ", "\t"):
                return line[:i].rstrip()
    return line


def _unquote(value):
    value = value.strip()
    if len(value) >= 2 and value[0] == '"' and value[-1] == '"':
        return value[1:-1].replace('\\"', '"').replace("\\\\", "\\")
    if len(value) >= 2 and value[0] == "'" and value[-1] == "'":
        return value[1:-1].replace("''", "'")
    return value


def _check_brackets(value, where):
    if value.count("[") != value.count("]") or value.count("{") != value.count("}"):
        raise YamlError("%s: unbalanced brackets in %r" % (where, value))


def _parse_block(lines, start, indent, path):
    """Parse the mapping/list starting at lines[start] (already known to sit
    at `indent`). Returns (node, next_index)."""
    first = lines[start][1]
    if first.startswith("- ") or first == "-":
        items = []
        i = start
        while i < len(lines):
            ind, text, lineno = lines[i]
            if ind != indent or not (text.startswith("- ") or text == "-"):
                break
            rest = text[1:].strip()
            if rest == "":
                node, i = _parse_block(lines, i + 1, lines[i + 1][0], path)
                items.append(node)
            elif ":" in rest and not rest.startswith("["):
                # '- key: value' opens an inline mapping; continuations are
                # deeper lines belonging to it.
                key, _, value = rest.partition(":")
                item = {}
                key = key.strip()
                value = value.strip()
                if value == "":
                    node, i = _parse_block(lines, i + 1, lines[i + 1][0], path)
                    item[key] = node
                else:
                    _check_brackets(value, "%s line %d" % (path, lineno))
                    item[key] = _unquote(value)
                    i += 1
                while i < len(lines) and lines[i][0] > indent:
                    cind, ctext, clineno = lines[i]
                    if ":" not in ctext:
                        raise YamlError(
                            "%s line %d: expected 'key: value', got %r"
                            % (path, clineno, ctext)
                        )
                    ckey, _, cvalue = ctext.partition(":")
                    ckey = ckey.strip()
                    cvalue = cvalue.strip()
                    if cvalue == "":
                        if i + 1 < len(lines) and lines[i + 1][0] > cind:
                            node, i = _parse_block(
                                lines, i + 1, lines[i + 1][0], path
                            )
                            item[ckey] = node
                        else:
                            item[ckey] = ""
                            i += 1
                    else:
                        _check_brackets(cvalue, "%s line %d" % (path, clineno))
                        item[ckey] = _unquote(cvalue)
                        i += 1
                items.append(item)
            else:
                _check_brackets(rest, "%s line %d" % (path, lineno))
                items.append(_unquote(rest))
                i += 1
        return items, i
    mapping = {}
    i = start
    while i < len(lines):
        ind, text, lineno = lines[i]
        if ind != indent:
            break
        if text.startswith("- ") or text == "-":
            break
        if ":" not in text:
            raise YamlError(
                "%s line %d: expected 'key: value', got %r" % (path, lineno, text)
            )
        key, _, value = text.partition(":")
        key = key.strip()
        value = value.strip()
        if value == "":
            if i + 1 < len(lines) and lines[i + 1][0] > indent:
                node, i = _parse_block(lines, i + 1, lines[i + 1][0], path)
                mapping[key] = node
            else:
                mapping[key] = ""
                i += 1
        else:
            _check_brackets(value, "%s line %d" % (path, lineno))
            mapping[key] = _unquote(value)
            i += 1
    return mapping, i


def parse_documents(text, path):
    """Split on '---' and parse each document. Returns a list of nodes."""
    docs = []
    raw_docs = []
    current = []
    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.rstrip()
        if line.strip() == "---":
            raw_docs.append(current)
            current = []
            continue
        stripped = _strip_comment(line).rstrip()
        if stripped.strip() == "...":
            continue
        if stripped.strip() == "" or stripped.strip().startswith("#"):
            continue
        if "\t" in line[: len(line) - len(line.lstrip())]:
            raise YamlError("%s line %d: tab indentation" % (path, lineno))
        indent = len(stripped) - len(stripped.lstrip(" "))
        current.append((indent, stripped.strip(), lineno))
    raw_docs.append(current)
    for doc_lines in raw_docs:
        if not doc_lines:
            continue
        node, nxt = _parse_block(doc_lines, 0, doc_lines[0][0], path)
        if nxt != len(doc_lines):
            ind, text, lineno = doc_lines[nxt]
            raise YamlError(
                "%s line %d: unexpected content %r at indent %d" % (path, lineno, text, ind)
            )
        docs.append(node)
    return docs


KIND_RE = re.compile(r"(?m)^kind:\s*(HTTPRoute|TCPRoute)\s*(?:#.*)?$")


def parse_matching_docs(text, path):
    """Parse only documents that declare kind HTTPRoute/TCPRoute.

    Other documents in the same files (PrometheusRules with PromQL,
    CRDs, comments) are outside the readable subset and are skipped
    without parsing -- never a silent pass, since any route document
    itself is still parsed strictly and errors are exit 2."""
    chunks, current = [], []
    for raw in text.splitlines():
        if raw.strip() == "---":
            chunks.append(current)
            current = []
        else:
            current.append(raw)
    chunks.append(current)
    docs = []
    for chunk in chunks:
        chunk_text = "\n".join(chunk)
        if not KIND_RE.search(chunk_text):
            continue
        docs.extend(parse_documents(chunk_text, path))
    return docs


def _find_backend_refs(node, out):
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "backendRefs" and isinstance(value, list):
                for entry in value:
                    if isinstance(entry, dict) and "name" in entry:
                        out.append(
                            "%s:%s" % (entry.get("name", ""), entry.get("port", ""))
                        )
            else:
                _find_backend_refs(value, out)
    elif isinstance(node, list):
        for item in node:
            _find_backend_refs(item, out)


def extract_routes(docs, relpath):
    """Normalize one record per (route, hostname, backend)."""
    records = []
    for doc in docs:
        if not isinstance(doc, dict):
            continue
        kind = doc.get("kind", "")
        if kind not in ("HTTPRoute", "TCPRoute"):
            continue
        meta = doc.get("metadata", {}) or {}
        spec = doc.get("spec", {}) or {}
        name = str(meta.get("name", ""))
        namespace = str(meta.get("namespace", ""))
        parents = []
        for pref in spec.get("parentRefs", []) or []:
            if isinstance(pref, dict) and "name" in pref:
                parents.append(
                    "%s/%s" % (pref.get("name", ""), pref.get("sectionName", ""))
                )
        parents_str = ",".join(sorted(parents))
        if kind == "TCPRoute":
            hostnames = [""]
        else:
            hostnames = [str(h) for h in (spec.get("hostnames", []) or [])] or [""]
        backends = []
        _find_backend_refs(spec.get("rules", []), backends)
        if not backends:
            backends = [":"]
        for hostname in hostnames:
            for backend in backends:
                records.append(
                    {
                        "name": name,
                        "namespace": namespace,
                        "kind": kind,
                        "parents": parents_str,
                        "hostname": hostname,
                        "backend": backend,
                        "file": relpath,
                    }
                )
    return records


def load_expectations(path):
    with open(path, "r", encoding="utf-8") as handle:
        text = handle.read()
    docs = parse_documents(text, path)
    if len(docs) != 1 or not isinstance(docs[0], dict):
        raise YamlError("%s: expected a single mapping document" % path)
    top = docs[0]
    routes = top.get("routes", []) or []
    allowed = top.get("duplicates_allowed", []) or []
    if not isinstance(routes, list) or not isinstance(allowed, list):
        raise YamlError("%s: 'routes' and 'duplicates_allowed' must be lists" % path)
    expected = []
    for entry in routes:
        if not isinstance(entry, dict):
            raise YamlError("%s: route entry must be a mapping" % path)
        for key in ("name", "namespace", "kind", "hostname", "backend", "file"):
            if key not in entry:
                raise YamlError("%s: route entry missing key %r" % (path, key))
        expected.append(
            {
                "name": str(entry.get("name", "")),
                "namespace": str(entry.get("namespace", "")),
                "kind": str(entry.get("kind", "")),
                "parents": str(entry.get("parents", "")),
                "hostname": str(entry.get("hostname", "")),
                "backend": str(entry.get("backend", "")),
                "file": str(entry.get("file", "")),
            }
        )
    allowed_hosts = set()
    for entry in allowed:
        if not isinstance(entry, dict) or "hostname" not in entry:
            raise YamlError("%s: duplicates_allowed entry needs 'hostname'" % path)
        allowed_hosts.add(str(entry["hostname"]))
    return expected, allowed_hosts


def scan_root(root):
    records = []
    for base in ("apps", "infrastructure"):
        basedir = os.path.join(root, base)
        for dirpath, _dirnames, filenames in os.walk(basedir):
            for filename in sorted(filenames):
                if not filename.endswith(".yaml"):
                    continue
                full = os.path.join(dirpath, filename)
                rel = os.path.relpath(full, root)
                if rel in SKIP_FILENAMES or os.path.basename(full) in SKIP_FILENAMES:
                    continue
                with open(full, "r", encoding="utf-8") as handle:
                    text = handle.read()
                if "\nsops:" in text or text.startswith("sops:"):
                    continue  # material-unreadable: skip, never print
                docs = parse_matching_docs(text, rel)
                records.extend(extract_routes(docs, rel))
    return records


def main(argv):
    parser = argparse.ArgumentParser(description="L7 route inventory gate.")
    parser.add_argument("--root", default=None, help="repository root to scan")
    args = parser.parse_args(argv)

    if args.root:
        root = os.path.abspath(args.root)
    else:
        try:
            root = subprocess.check_output(
                ["git", "rev-parse", "--show-toplevel"], text=True
            ).strip()
        except Exception:
            print("ERROR cannot determine repository root (not a git checkout?)")
            return 2
    if not os.path.isdir(root):
        print("ERROR missing root: %s" % root)
        return 2

    expectation_path = os.path.join(root, EXPECTATION_REL)
    if not os.path.isfile(expectation_path):
        print("ERROR missing expectation file: %s" % EXPECTATION_REL)
        return 2
    try:
        expected, allowed_hosts = load_expectations(expectation_path)
    except (YamlError, OSError) as exc:
        print("ERROR cannot parse expectation file: %s" % exc)
        return 2
    try:
        actual = scan_root(root)
    except (YamlError, OSError) as exc:
        print("ERROR cannot parse manifests: %s" % exc)
        return 2

    def key(rec):
        return (rec["namespace"], rec["name"], rec["hostname"])

    def detail(rec):
        return "backend=%s parents=%s file=%s" % (
            rec["backend"],
            rec["parents"],
            rec["file"],
        )

    exp_by_key = {}
    for rec in expected:
        exp_by_key.setdefault(key(rec), []).append(rec)
    act_by_key = {}
    for rec in actual:
        act_by_key.setdefault(key(rec), []).append(rec)

    new_count = missing_count = changed_count = 0
    allowed_count = 0
    findings = []

    for k in sorted(set(act_by_key) | set(exp_by_key)):
        acts = sorted([detail(r) for r in act_by_key.get(k, [])])
        exps = sorted([detail(r) for r in exp_by_key.get(k, [])])
        ns, name, hostname = k
        if acts == exps:
            continue
        if acts and exps:
            changed_count += 1
            findings.append(
                "CHANGED route=%s/%s hostname=%s expected=[%s] actual=[%s]"
                % (ns, name, hostname, "; ".join(exps), "; ".join(acts))
            )
        elif acts:
            new_count += 1
            findings.append(
                "NEW route=%s/%s hostname=%s actual=[%s]"
                % (ns, name, hostname, "; ".join(acts))
            )
        else:
            missing_count += 1
            findings.append(
                "MISSING route=%s/%s hostname=%s expected=[%s]"
                % (ns, name, hostname, "; ".join(exps))
            )

    # Duplicate hostnames across distinct routes (TCP "" hostnames excluded:
    # one backend per port is the documented shape, not a claim conflict).
    dup_count = 0
    claimants = {}
    for rec in actual:
        if rec["hostname"] == "":
            continue
        # Distinct (namespace, name, file) triples: two objects sharing one
        # metadata.name in one namespace still compete for the hostname
        # (the blocky/blocky-ui class), so the file disambiguates them.
        claimants.setdefault(rec["hostname"], set()).add(
            (rec["namespace"], rec["name"], rec["file"])
        )
    for hostname in sorted(claimants):
        routes = sorted(claimants[hostname])
        if len(routes) < 2:
            continue
        label = "DUPLICATE hostname=%s routes=%s" % (
            hostname,
            ",".join("%s/%s@%s" % r for r in routes),
        )
        if hostname in allowed_hosts:
            allowed_count += 1
            findings.append("ALLOWED " + label[len("DUPLICATE "):])
        else:
            dup_count += 1
            findings.append(label)

    for line in sorted(findings):
        print(line)
    result = "OK" if (new_count + missing_count + changed_count + dup_count) == 0 else "FAIL"
    print(
        "%s new=%d missing=%d changed=%d duplicate=%d allowed=%d"
        % (result, new_count, missing_count, changed_count, dup_count, allowed_count)
    )
    return 0 if result == "OK" else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
