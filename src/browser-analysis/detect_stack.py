#!/usr/bin/env python3
"""detect-stack — stack detection for a URL via wappalyzer-python3, one JSON object on stdout.

Contract
    detect_stack.py URL
    exit 0  fetch succeeded; JSON carries technologies (possibly empty)
    exit 1  fetch failed / bad args; JSON carries "error", no traceback
"""

import json
import sys

import requests
from Wappalyzer import Wappalyzer, WebPage

SOURCE = "wappalyzer-python3==0.0.11"
TIMEOUT_S = 15


def _technologies(page: WebPage, wam: Wappalyzer) -> list[dict]:
    """Map analyze_with_versions_and_categories() output to the stable JSON shape."""
    raw = wam.analyze_with_versions_and_categories(page)
    out = []
    for name, info in raw.items():
        versions = (info.get("versions") or [None])
        version = versions[0] if versions and versions[0] is not None else None
        categories = [
            cat["name"] if isinstance(cat, dict) and "name" in cat else str(cat)
            for cat in (info.get("categories") or [])
        ]
        out.append({"name": name, "version": version, "categories": categories})
    out.sort(key=lambda t: t["name"].lower())
    return out


def emit(data: dict, code: int) -> None:
    json.dump(data, sys.stdout, separators=(",", ":"))
    sys.stdout.write("\n")
    # quiet request/urllib noise that does not belong on the JSON channel
    sys.stdout.flush()
    raise SystemExit(code)


def main() -> None:
    if len(sys.argv) != 2:
        emit(
            {"url": None, "detected": False, "technologies": [],
             "error": "usage: detect_stack.py URL", "source": SOURCE},
            1,
        )

    url = sys.argv[1]
    try:
        wm = Wappalyzer.latest()
        page = WebPage.new_from_url(url, timeout=TIMEOUT_S)
        techs = _technologies(page, wm)
        emit(
            {"url": url, "detected": bool(techs), "technologies": techs,
             "error": None, "source": SOURCE},
            0,
        )
    except requests.RequestException as exc:
        emit(
            {"url": url, "detected": False, "technologies": [],
             "error": f"fetch failed: {exc.__class__.__name__}", "source": SOURCE},
            1,
        )
    except Exception as exc:  # library surface: one-line JSON, never a traceback
        emit(
            {"url": url, "detected": False, "technologies": [],
             "error": f"detection failed: {exc.__class__.__name__}", "source": SOURCE},
            1,
        )


if __name__ == "__main__":
    main()
