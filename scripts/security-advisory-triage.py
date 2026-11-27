#!/usr/bin/env python3
"""Deterministic, read-only security advisory triage for the homelab inventory.

This script normalizes Arch advisory Atom input, matches it against the vendored
inventory SSOT, and prints JSON. It never publishes, opens an issue/PR, upgrades
a package, mutates a cluster, or calls an LLM. A Markdown draft is written only
when --report is supplied; the draft always carries an explicit human gate.

Failure discipline (the Python equivalent of `set -euo pipefail`): missing
files, malformed inventory, bad timestamps and report-write failures fail with
exit code 2 and a single stderr line. Unparseable advisory input is a triage
result of `unknown`, never `not_affected`.
"""

from __future__ import annotations

import argparse
import json
import re
import shlex
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

SCHEMA_VERSION = 1
FRESHNESS_DAYS = 30
DEFAULT_INVENTORY = Path(__file__).resolve().parents[1] / "docs" / "inventory" / "rss-watch-targets.yaml"

TOPICS = [
    {
        "topic": "athanor-system",
        "priority": 3,
        "use": "generic kernel, host and infrastructure security advisories",
    },
    {
        "topic": "athanor-services",
        "priority": 2,
        "use": "app-specific advisories declared in the repository",
    },
    {
        "topic": "athanor-critical",
        "priority": 5,
        "use": "KEV, exploited or explicitly critical advisories",
    },
]

APP_PACKAGES = {"forgejo", "miniflux", "nginx", "envoy", "postgres"}
INFRA_PACKAGES = {"linux", "cilium", "openssl", "podman"}
CLASS_RANK = {"not_affected": 0, "unknown": 1, "possible": 2, "affected": 3}


class TriageError(Exception):
    """A fatal, operator-facing input or environment error."""


def _local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1] if "}" in tag else tag


def _strip_yaml_comment(text: str) -> str:
    quote = None
    for index, char in enumerate(text):
        if quote is not None:
            if char == quote:
                quote = None
        elif char in ("'", '"'):
            quote = char
        elif char == "#":
            return text[:index]
    return text


def _split_key_value(content: str, line_number: int) -> tuple[str, str]:
    if ":" not in content:
        raise TriageError(f"inventory line {line_number}: expected 'key: value', got {content!r}")
    key, value = content.split(":", 1)
    return key.strip(), value.strip()


def _parse_scalar(raw: str) -> Any:
    if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in ("'", '"'):
        return raw[1:-1]
    lowered = raw.lower()
    if lowered == "true":
        return True
    if lowered == "false":
        return False
    if re.fullmatch(r"-?\d+", raw):
        return int(raw)
    return raw


def parse_inventory(path: Path) -> dict[str, Any]:
    """Parse the exact, deliberately small inventory shape authored for this lane."""
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise TriageError(f"cannot read inventory {path}: {exc.strerror or exc}") from exc

    lines: list[tuple[int, str]] = []
    for raw_line in text.splitlines():
        cleaned = _strip_yaml_comment(raw_line.replace("\t", "  ")).rstrip()
        if not cleaned.strip():
            continue
        indent = len(cleaned) - len(cleaned.lstrip(" "))
        lines.append((indent, cleaned.strip()))

    data: dict[str, Any] = {
        "version": None,
        "hosts": [],
        "repo": {"evidence": "", "declared_versions": {}},
    }
    section = None
    host: dict[str, Any] | None = None
    in_packages = False
    in_declared = False

    for line_number, (indent, content) in enumerate(lines, start=1):
        if indent == 0:
            key, value = _split_key_value(content, line_number)
            if key == "version":
                data["version"] = _parse_scalar(value)
            elif key == "hosts":
                section = "hosts"
            elif key == "repo":
                section = "repo"
            else:
                raise TriageError(f"inventory line {line_number}: unexpected top-level key {key!r}")
            host = None
            in_packages = False
            in_declared = False
            continue

        if section == "hosts":
            if indent == 2 and content.startswith("- "):
                key, value = _split_key_value(content[2:], line_number)
                if key != "id":
                    raise TriageError(f"inventory line {line_number}: host item must start with 'id'")
                host = {"id": _parse_scalar(value), "packages": {}}
                data["hosts"].append(host)
                in_packages = False
                continue
            if host is None:
                raise TriageError(f"inventory line {line_number}: host field outside host item")
            if indent == 4:
                key, value = _split_key_value(content, line_number)
                if key == "packages":
                    if value:
                        raise TriageError(f"inventory line {line_number}: 'packages' must be a block")
                    in_packages = True
                else:
                    host[key] = _parse_scalar(value)
                    in_packages = False
                continue
            if indent == 6 and in_packages:
                key, value = _split_key_value(content, line_number)
                host["packages"][key] = _parse_scalar(value)
                continue
            raise TriageError(f"inventory line {line_number}: unexpected hosts indentation")

        if section == "repo":
            if indent == 2:
                key, value = _split_key_value(content, line_number)
                if key == "declared_versions":
                    if value:
                        raise TriageError(
                            f"inventory line {line_number}: 'declared_versions' must be a block"
                        )
                    in_declared = True
                else:
                    data["repo"][key] = _parse_scalar(value)
                continue
            if indent == 4 and in_declared:
                key, value = _split_key_value(content, line_number)
                data["repo"]["declared_versions"][key] = _parse_scalar(value)
                continue
            raise TriageError(f"inventory line {line_number}: unexpected repo indentation")

        raise TriageError(f"inventory line {line_number}: content before a top-level section")

    if data["version"] != 1:
        raise TriageError(f"unsupported inventory version: {data['version']!r}")
    if not data["hosts"]:
        raise TriageError("inventory has no hosts")
    for entry in data["hosts"]:
        for field in ("id", "distro", "package_manager", "collected_at", "packages"):
            if field not in entry:
                raise TriageError(f"host {entry.get('id', '?')!r} is missing {field!r}")
        if entry["distro"].lower() != "arch":
            if entry.get("arch_equivalence") is not False:
                raise TriageError(
                    f"host {entry['id']!r}: arch_equivalence must be explicitly false"
                )
            if str(entry.get("arch_equivalence_status", "")).lower() != "ambiguous":
                raise TriageError(
                    f"host {entry['id']!r}: arch_equivalence_status must be ambiguous"
                )
    if not data["repo"]["declared_versions"]:
        raise TriageError("inventory has no repo.declared_versions")
    return data


def parse_timestamp(value: str, label: str) -> datetime:
    try:
        parsed = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except (TypeError, ValueError) as exc:
        raise TriageError(f"invalid {label} timestamp {value!r}") from exc
    if parsed.tzinfo is None:
        raise TriageError(f"{label} timestamp {value!r} must include a timezone")
    return parsed.astimezone(timezone.utc).replace(microsecond=0)


def _child_text(entry: ET.Element, name: str) -> str:
    for child in entry:
        if _local_name(child.tag) == name:
            return "".join(child.itertext()).strip()
    return ""


def _entry_url(entry: ET.Element, fallback: str) -> str:
    for node in entry.iter():
        if _local_name(node.tag) != "link":
            continue
        href = node.attrib.get("href", "")
        if not href:
            continue
        if node.attrib.get("rel", "alternate") == "alternate":
            return href
    for node in entry.iter():
        if _local_name(node.tag) == "link" and node.attrib.get("href"):
            return node.attrib["href"]
    return fallback if fallback.startswith("http") else ""


def _extract_id(entry: ET.Element, title: str) -> str:
    raw = _child_text(entry, "id") or title
    match = re.search(r"ASA-\d{4}-\d+", raw)
    if match:
        return match.group(0)
    if raw.startswith("http"):
        return raw.rstrip("/").rsplit("/", 1)[-1]
    return raw.split()[0] if raw.split() else ""


def _extract_package(title: str, body: str) -> str:
    patterns = (
        r"(?im)^\s*(?:package|pkgname|product)\s*[:=]\s*([A-Za-z0-9_.+@-]+)",
        r"(?i)\bpackage\s*[:=]\s*([A-Za-z0-9_.+@-]+)",
        r"(?i)\bASA-\d{4}-\d+\s*:\s*([A-Za-z0-9_.+@-]+)",
    )
    for pattern in patterns:
        match = re.search(pattern, body if pattern != patterns[-1] else title)
        if match:
            return match.group(1)
    return ""


def _extract_labelled(body: str, labels: str) -> str:
    match = re.search(rf"(?im)^\s*(?:{labels})\s*[:=]\s*(.+)$", body)
    return match.group(1).strip() if match else ""


def _extract_severity(entry: ET.Element, body: str) -> str:
    for node in entry.iter():
        if _local_name(node.tag) == "category" and node.attrib.get("term"):
            return node.attrib["term"].strip().lower()
    match = re.search(r"(?im)^\s*severity\s*[:=]\s*([A-Za-z0-9_-]+)", body)
    return match.group(1).lower() if match else "unspecified"


def normalize_advisories(feed_text: str) -> tuple[list[dict[str, Any]], list[str]]:
    """Normalize every advisory to the fixed seven-field shape."""
    if not feed_text.strip():
        return [], ["empty advisory input: feed unavailable or degraded"]
    try:
        root = ET.fromstring(feed_text)
    except ET.ParseError as exc:
        return [], [f"unparseable advisory input: {exc}"]

    entries = [node for node in root.iter() if _local_name(node.tag) == "entry"]
    if not entries:
        return [], ["no advisory entries found: feed unavailable or degraded"]

    normalized: list[dict[str, Any]] = []
    for entry in entries:
        title = _child_text(entry, "title")
        summary = _child_text(entry, "summary") or _child_text(entry, "content")
        body = "\n".join(part for part in (title, summary) if part)
        advisory_id = _extract_id(entry, title)
        advisory = {
            "id": advisory_id,
            "package": _extract_package(title, summary),
            "affected_range": _extract_labelled(
                summary, r"affected(?:[ _](?:range|versions))?"
            ),
            "fixed_version": _extract_labelled(summary, r"fixed(?:[ _](?:in|version))?"),
            "severity": _extract_severity(entry, summary),
            "date": _child_text(entry, "updated") or _child_text(entry, "published"),
            "url": _entry_url(entry, _child_text(entry, "id")),
        }
        problems = []
        if not advisory["id"]:
            problems.append("advisory id missing")
        if not advisory["package"]:
            problems.append("package missing")
        if not advisory["affected_range"] and not advisory["fixed_version"]:
            problems.append("no affected range or fixed version")
        normalized.append({"advisory": advisory, "parse_error": "; ".join(problems) or None})
    return normalized, []


def _version_key(value: Any) -> tuple[tuple[tuple[int, Any], ...], bool] | None:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    tokens = re.findall(r"\d+|[A-Za-z]+", text.lstrip("v"))
    if not tokens:
        return None
    exact = all(token.isdigit() for token in tokens)
    key = tuple(
        (0, int(token)) if token.isdigit() else (1, token.lower()) for token in tokens
    )
    return key, exact


def _compare_versions(left: Any, right: Any) -> int | None:
    left_key = _version_key(left)
    right_key = _version_key(right)
    if left_key is None or right_key is None:
        return None
    left_value, _ = left_key
    right_value, _ = right_key
    return (left_value > right_value) - (left_value < right_value)


def _parse_bounds(advisory: dict[str, str]) -> dict[str, Any] | None:
    raw = advisory.get("affected_range", "").strip()
    lower = upper = None
    lower_inclusive = True
    upper_inclusive = False

    if raw:
        match = re.search(r"(?i)(?:>=|\u2265)\s*([\w.+:-]+)", raw)
        if match:
            lower = match.group(1)
        else:
            match = re.search(r"(?<![<>=])>\s*([\w.+:-]+)", raw)
            if match:
                lower = match.group(1)
                lower_inclusive = False
        upper_match = re.search(r"(?i)(?:<=|\u2264|<)\s*([\w.+:-]+)", raw)
        if upper_match:
            upper = upper_match.group(1)
            upper_inclusive = "≤" in upper_match.group(0) or "<=" in upper_match.group(0)
        if lower is None and upper is None:
            parts = re.split(r"\s+(?:\.\.|-|to)\s+", raw.strip())
            if len(parts) == 2:
                lower, upper = parts[0].strip(), parts[1].strip()
                upper_inclusive = True

    if advisory.get("fixed_version") and upper is None:
        upper = advisory["fixed_version"]
        upper_inclusive = False

    if lower is None and upper is None:
        return None
    return {
        "raw": raw,
        "lower": lower,
        "upper": upper,
        "lower_inclusive": lower_inclusive,
        "upper_inclusive": upper_inclusive,
    }


def _inside_bounds(version: Any, bounds: dict[str, Any]) -> bool | None:
    """Return True/False, or None when a bound cannot be compared."""
    if bounds["lower"] is not None:
        lower_key = _version_key(bounds["lower"])
        if lower_key is None or not lower_key[1]:
            return None
        comparison = _compare_versions(version, bounds["lower"])
        if comparison is None:
            return None
        if comparison < 0 or (comparison == 0 and not bounds["lower_inclusive"]):
            return False
    if bounds["upper"] is not None:
        upper_key = _version_key(bounds["upper"])
        if upper_key is None or not upper_key[1]:
            return None
        comparison = _compare_versions(version, bounds["upper"])
        if comparison is None:
            return None
        if comparison > 0 or (comparison == 0 and not bounds["upper_inclusive"]):
            return False
    return True


def build_targets(advisory: dict[str, str], inventory: dict[str, Any]) -> list[dict[str, Any]]:
    package = advisory["package"]
    targets = []
    for host in inventory["hosts"]:
        if package not in host["packages"]:
            continue
        targets.append(
            {
                "source": "host",
                "target": host["id"],
                "package": package,
                "version": host["packages"][package],
                "distro": host["distro"],
                "arch_equivalence_verified": bool(host.get("arch_equivalence")),
                "equivalence_status": str(host.get("arch_equivalence_status", "unspecified")),
            }
        )
    for package_name, version in inventory["repo"]["declared_versions"].items():
        if package_name != package:
            continue
        targets.append(
            {
                "source": "repo",
                "target": "homelab",
                "package": package_name,
                "version": version,
                "distro": "gitops-manifests",
                "arch_equivalence_verified": True,
                "equivalence_status": "not-applicable",
            }
        )
    return sorted(targets, key=lambda item: (item["source"], item["target"], item["package"]))


def _classify_target(
    advisory: dict[str, str], target: dict[str, Any], stale: bool, inventory: dict[str, Any]
) -> dict[str, str]:
    reasons: list[str] = []
    if stale:
        reasons.append(
            "inventory is stale relative to as_of "
            f"(collected_at={inventory['hosts'][0]['collected_at']}, "
            f"freshness_days={FRESHNESS_DAYS})"
        )
    if target["source"] == "host" and not target["arch_equivalence_verified"]:
        reasons.append(
            f"{target['distro'].capitalize()} package: Arch/advisory equivalence unverified "
            f"(arch_equivalence=false, status={target['equivalence_status']})"
        )
    version = target["version"]
    has_version = version is not None and str(version).strip() != ""
    if not has_version:
        reasons.append("no version evidence for package in inventory")

    if reasons:
        return {"classification": "possible", "reason": "; ".join(reasons), "version": version}

    bounds = _parse_bounds(advisory)
    if bounds is None:
        return {
            "classification": "unknown",
            "reason": "advisory has no parseable affected range or fixed version",
            "version": version,
        }
    version_key = _version_key(version)
    if version_key is None or not version_key[1]:
        return {
            "classification": "possible",
            "reason": "version has non-numeric/distro-specific tokens; exact comparison unavailable",
            "version": version,
        }
    inside = _inside_bounds(version, bounds)
    if inside is None:
        return {
            "classification": "unknown",
            "reason": f"affected range has an unparseable bound: {bounds['raw']}",
            "version": version,
        }
    if not inside:
        return {
            "classification": "not_affected",
            "reason": f"version {version} is outside affected range {bounds['raw'] or advisory['fixed_version']}",
            "version": version,
        }
    return {
        "classification": "affected",
        "reason": f"version {version} is inside affected range {bounds['raw'] or 'fixed-version inference'}",
        "version": version,
    }


def _route(advisory: dict[str, str], targets: list[dict[str, Any]]) -> dict[str, Any]:
    text = " ".join(str(value) for value in advisory.values()).lower()
    if any(token in text for token in ("kev", "exploited", "critical")):
        topic = TOPICS[2]
        reason = "KEV/exploited/critical signal in advisory text"
    elif any(target["source"] == "repo" for target in targets) or advisory["package"] in APP_PACKAGES:
        topic = TOPICS[1]
        reason = "app-specific advisory declared in the repository"
    else:
        topic = TOPICS[0]
        reason = "host or infrastructure advisory"
    return {
        "topic": topic["topic"],
        "priority": topic["priority"],
        "reason": reason,
        "published": False,
    }


def _verification_commands(targets: list[dict[str, Any]]) -> list[str]:
    commands: list[str] = []
    for target in targets:
        package = shlex.quote(target["package"])
        if target["source"] == "host":
            commands.extend(
                [f"pacman -Q {package}", f"pacman -Qi {package}", f"pactree -r {package}"]
            )
        else:
            commands.append(
                f"git -C . grep -n -F -- {package} -- apps infrastructure"
            )
    commands.append("sha256sum docs/inventory/rss-watch-targets.yaml")
    return list(dict.fromkeys(commands))


def triage(
    normalized: list[dict[str, Any]],
    feed_errors: list[str],
    inventory: dict[str, Any],
    inventory_path: Path,
    as_of: datetime,
) -> dict[str, Any]:
    collected_at = parse_timestamp(
        inventory["hosts"][0]["collected_at"], "inventory collected_at"
    )
    stale = as_of - collected_at > timedelta(days=FRESHNESS_DAYS)

    findings = []
    for item in normalized:
        advisory = item["advisory"]
        targets = build_targets(advisory, inventory)
        if item["parse_error"]:
            classification = "unknown"
            reason = f"unparseable advisory: {item['parse_error']}"
            target_results = []
        else:
            target_results = [
                _classify_target(advisory, target, stale, inventory) for target in targets
            ]
            if target_results:
                winner = max(target_results, key=lambda result: CLASS_RANK[result["classification"]])
                classification = winner["classification"]
                reason = "; ".join(
                    f"{target['source']}:{target['package']}: {result['reason']}"
                    for target, result in zip(targets, target_results)
                )
            elif stale:
                classification = "possible"
                reason = (
                    "package absent from inventory, but inventory is stale "
                    f"(collected_at={inventory['hosts'][0]['collected_at']}, "
                    f"freshness_days={FRESHNESS_DAYS})"
                )
            else:
                classification = "not_affected"
                reason = "package absent from the vendored watch inventory"

        findings.append(
            {
                "advisory": advisory,
                "classification": classification,
                "reason": reason,
                "targets": [
                    {
                        **target,
                        "evaluated_version": result["version"],
                        "classification": result["classification"],
                        "reason": result["reason"],
                    }
                    for target, result in zip(targets, target_results)
                ],
                "verification": _verification_commands(targets),
                "routing": _route(advisory, targets),
            }
        )
    findings.sort(key=lambda finding: finding["advisory"]["id"])

    for error in feed_errors:
        findings.append(
            {
                "advisory": {
                    "id": "",
                    "package": "",
                    "affected_range": "",
                    "fixed_version": "",
                    "severity": "unspecified",
                    "date": "",
                    "url": "",
                },
                "classification": "unknown",
                "reason": error,
                "targets": [],
                "verification": ["sha256sum docs/inventory/rss-watch-targets.yaml"],
                "routing": {
                    "topic": TOPICS[0]["topic"],
                    "priority": TOPICS[0]["priority"],
                    "reason": "degraded input; no publication",
                    "published": False,
                },
            }
        )
    findings.sort(key=lambda finding: finding["advisory"]["id"])

    return {
        "schema_version": SCHEMA_VERSION,
        "as_of": as_of.isoformat().replace("+00:00", "Z"),
        "inventory": {
            "path": str(inventory_path),
            "collected_at": inventory["hosts"][0]["collected_at"],
            "stale": stale,
            "freshness_days": FRESHNESS_DAYS,
            "host_count": len(inventory["hosts"]),
        },
        "routing": {
            "available_topics": TOPICS,
            "publish": False,
            "publisher": "none",
            "human_gate": True,
        },
        "findings": findings,
        "errors": list(feed_errors),
    }


def render_report(payload: dict[str, Any]) -> str:
    lines = [
        "# Security advisory triage draft",
        "",
        f"- As of: `{payload['as_of']}`",
        f"- Inventory: `{payload['inventory']['path']}` "
        f"(collected_at `{payload['inventory']['collected_at']}`, "
        f"stale: `{str(payload['inventory']['stale']).lower()}`)",
        "- Matching: deterministic normalization before any LLM enrichment; no LLM was invoked.",
        "- Scope: `not_affected` means absent from the vendored watch inventory or clearly "
        "outside the affected range. It is not a claim about unwatched systems.",
        "",
        "## HUMAN GATE: NO ISSUE, PR, NTFY PUBLICATION OR REMEDIATION HAS BEEN CREATED.",
        "",
        "## Routing metadata only (nothing published)",
        "",
    ]
    for topic in payload["routing"]["available_topics"]:
        lines.append(
            f"- `{topic['topic']}` (priority {topic['priority']}): {topic['use']}"
        )
    lines.extend(
        [
            "",
            "A standing agent publisher is not granted by this draft. Any issue, PR, "
            "publication or package/cluster change requires explicit human approval.",
            "",
            "## Findings",
            "",
        ]
    )
    if not payload["findings"]:
        lines.append("No advisories were available; this is degraded input, not a clean result.")
    for finding in payload["findings"]:
        advisory = finding["advisory"]
        lines.extend(
            [
                f"### {advisory['id'] or 'UNPARSEABLE-ADVISORY'} — {advisory['package'] or 'unknown package'}",
                "",
                f"- Classification: `{finding['classification']}`",
                f"- Reason: {finding['reason']}",
                f"- Advisory: id `{advisory['id']}`, package `{advisory['package']}`, "
                f"affected `{advisory['affected_range']}`, fixed `{advisory['fixed_version']}`, "
                f"severity `{advisory['severity']}`, date `{advisory['date']}`, "
                f"url `{advisory['url']}`",
                f"- Routing candidate: `{finding['routing']['topic']}` priority "
                f"{finding['routing']['priority']} — {finding['routing']['reason']} (not published)",
                "- Proposed read-only verification commands:",
            ]
        )
        lines.extend(f"  - `{command}`" for command in finding["verification"])
        if not finding["verification"]:
            lines.append("  - `sha256sum docs/inventory/rss-watch-targets.yaml`")
        lines.append("")
    lines.extend(
        [
            "Remediation is deliberately not proposed or executed here. After a human gate, "
            "an attended review may propose a change; this script never applies one.",
            "",
        ]
    )
    return "\n".join(lines)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Deterministic read-only Arch advisory triage against the vendored inventory."
    )
    parser.add_argument("--input", type=Path, help="Advisory Atom file; stdin when omitted")
    parser.add_argument(
        "--inventory",
        type=Path,
        default=DEFAULT_INVENTORY,
        help="Vendored inventory YAML (default: repository SSOT)",
    )
    parser.add_argument("--report", type=Path, help="Optional Markdown draft path; no artifact without this flag")
    parser.add_argument(
        "--now",
        help="Explicit UTC ISO-8601 'as of' timestamp for deterministic stale checks",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        as_of = (
            parse_timestamp(args.now, "--now")
            if args.now
            else datetime.now(timezone.utc).replace(microsecond=0)
        )
        inventory = parse_inventory(args.inventory)
        if args.input is None:
            feed_text = sys.stdin.read()
        else:
            try:
                feed_text = args.input.read_text(encoding="utf-8")
            except OSError as exc:
                raise TriageError(f"cannot read advisory input {args.input}: {exc.strerror or exc}") from exc
        advisories, errors = normalize_advisories(feed_text)
        payload = triage(advisories, errors, inventory, args.inventory, as_of)
        output = json.dumps(payload, ensure_ascii=False, indent=2)
        if args.report is not None:
            try:
                args.report.write_text(render_report(payload), encoding="utf-8")
            except OSError as exc:
                raise TriageError(f"cannot write report {args.report}: {exc.strerror or exc}") from exc
        print(output)
        return 0
    except TriageError as exc:
        print(f"security-advisory-triage: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
