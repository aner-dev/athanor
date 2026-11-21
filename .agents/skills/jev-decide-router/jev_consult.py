#!/usr/bin/env python3
"""Shadow consultation of jev-1.13-free via the systemone decision endpoint.

Default path is observe-only: answers easy/hard/null, never acts. Any failure
(non-200, timeout, unparseable, open circuit) degrades to silent skip (decision
null, exit 0) and the process always exits 0, so a consultation can never change
what the caller does.

Opt-in `--gate` (enforcing instrument, never enabled by default) maps the
decision to an exit code instead: 0 = easy, 1 = hard, 2 = fallback (error,
timeout, open circuit, or undecided). Exit 2 is the fail-open branch: the
caller proceeds with its own default, so a broken classifier never blocks.
Exit 1 is a routing signal, not an error — callers use explicit checks, not
`set -e`.

The key is read from ~/.gentle-shell/agent/auth.json into memory only and
never printed or logged. Log lines carry hashes/lengths, never prompt text or
secrets. One human-readable line goes to stderr per consultation
(`jev: hard (conf 0.87, 0.42s, http 200)`, `undecided` when there is no
decision) so usage surfaces in the session transcript; stdout stays JSON.
"""
import argparse
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

ENDPOINT = "https://opencode.ai/inference/systemone/v1/systemone"
AUTH_PATH = os.path.expanduser("~/.gentle-shell/agent/auth.json")
UA = ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/126.0 Safari/537.36")
INSTRUCTIONS = ("Which model tier should handle this user request? Answer easy "
                "for greetings, probes, single facts, trivial generations or "
                "redirects. Answer hard for multi-step implementation, debugging, "
                "reviews, research synthesis, or anything spanning multiple files.")
CRITERIA = {"easy": "Greetings, probes, single facts, trivial generations, redirects",
            "hard": "Multi-step implementation, debugging, reviews, research, multi-file work"}
DEFAULT_LOG = os.path.expanduser("~/.local/share/jev-shadow/decisions.jsonl")
DEFAULT_CIRCUIT = os.path.expanduser("~/.local/share/jev-shadow/.circuit")
BUDGET_S = 60.0
# --gate exit codes: the decision is a routing signal, not an error. Anything
# that is not a usable decision is the fail-open branch (2).
GATE_EXIT = {"easy": 0, "hard": 1}
GATE_ERROR = 2
FALLBACK = {"decision": None, "confidence": None, "latency_s": 0.0,
            "http_status": -1, "circuit_open": False}


def load_key(path=AUTH_PATH):
    try:
        d = json.load(open(path))
        return d.get("opencode-go", {}).get("key") or d.get("opencode", {}).get("key") or ""
    except Exception:
        return ""


def circuit_open(path, budget=BUDGET_S, now=None):
    try:
        t = json.load(open(path)).get("t", 0)
        return (now or time.time()) - t < budget
    except Exception:
        return False


def mark_failure(path):
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        json.dump({"t": time.time()}, open(path, "w"))
    except Exception:
        pass


def clear_circuit(path):
    try:
        os.unlink(path)
    except Exception:
        pass


def parse_answer(obj):
    try:
        ans = obj.get("answers", {}).get("route", {})
    except AttributeError:
        return None, None
    choice = ans.get("choice") if isinstance(ans, dict) else None
    conf = ans.get("confidence") if isinstance(ans, dict) else None
    probs = ans.get("probabilities") if isinstance(ans, dict) else None
    if choice not in ("easy", "hard"):
        choice = ans.get("route") or ans.get("value")  # legacy shapes
        if choice not in ("easy", "hard") and isinstance(probs, dict):
            try:
                choice = max("easy", "hard", key=lambda k: probs.get(k, -1))
            except Exception:
                choice = None
        if choice not in ("easy", "hard"):
            return None, None
    if not isinstance(conf, (int, float)) and isinstance(probs, dict):
        conf = probs.get(choice)
    if not isinstance(conf, (int, float)):
        conf = None
    return choice, conf


def consult(state, endpoint=ENDPOINT, timeout=5, circuit=DEFAULT_CIRCUIT):
    if circuit and circuit_open(circuit):
        return {"decision": None, "confidence": None, "latency_s": 0.0,
                "http_status": 0, "circuit_open": True}
    t0 = time.monotonic()
    try:
        body = json.dumps({"model": "jev-1.13-free", "state": state,
                           "questions": {"route": {"type": "choice",
                                               "instructions": INSTRUCTIONS,
                                               "criteria": CRITERIA}}}).encode()
        req = urllib.request.Request(endpoint, data=body,
                                     headers={"Content-Type": "application/json",
                                              "Accept": "application/json",
                                              "User-Agent": UA})
        req.add_header("Authorization", "Bearer " + load_key())
        with urllib.request.urlopen(req, timeout=timeout) as r:
            lat, http = time.monotonic() - t0, r.status
            dec, conf = parse_answer(json.loads(r.read().decode()))
    except urllib.error.HTTPError as e:
        lat, http, dec, conf = time.monotonic() - t0, e.code, None, None
    except Exception:
        lat, http, dec, conf = time.monotonic() - t0, -1, None, None
    bad = dec not in ("easy", "hard")
    (mark_failure if bad else clear_circuit)(circuit) if circuit else None
    return {"decision": None if bad else dec, "confidence": None if bad else conf,
            "latency_s": round(lat, 3), "http_status": http,
            "circuit_open": False}


def gate_exit_code(res):
    """Map a consultation result to the --gate exit code (0 easy, 1 hard, 2 else)."""
    try:
        return GATE_EXIT.get(res.get("decision"), GATE_ERROR)
    except AttributeError:
        return GATE_ERROR


def gated_consult(state, endpoint=ENDPOINT, timeout=5, circuit=DEFAULT_CIRCUIT):
    """consult() behind a fail-open wall: any raise becomes the null fallback."""
    t0 = time.monotonic()
    try:
        return consult(state, endpoint=endpoint, timeout=timeout, circuit=circuit)
    except Exception:
        try:
            if circuit:
                mark_failure(circuit)
        except Exception:
            pass
        return {**FALLBACK, "latency_s": round(time.monotonic() - t0, 3)}


def notice(res):
    """Human-readable one-liner for stderr; decision/conf/latency/http only, never text."""
    conf = res.get("confidence")
    conf = f"{conf:.2f}" if isinstance(conf, (int, float)) else "-"
    return (f"jev: {res.get('decision') or 'undecided'} "
            f"(conf {conf}, {res.get('latency_s')}s, http {res.get('http_status')})")


def main(argv=None):
    ap = argparse.ArgumentParser(
        description="Shadow consult jev-1.13-free (observe-only; --gate is opt-in).")
    ap.add_argument("prompt", nargs="?", help="prompt text (or stdin)")
    ap.add_argument("--log", default=os.environ.get("JEV_SHADOW_LOG", DEFAULT_LOG))
    ap.add_argument("--no-log", action="store_true")
    ap.add_argument("--timeout", type=float, default=5)
    ap.add_argument("--endpoint", default=ENDPOINT)
    ap.add_argument("--circuit", default=os.environ.get("JEV_SHADOW_CIRCUIT", DEFAULT_CIRCUIT))
    ap.add_argument("--gate", action="store_true",
                    help="enforcing instrument: exit 0 easy, 1 hard, 2 fallback "
                         "(error/timeout/undecided); default is shadow, always exit 0")
    a = ap.parse_args(argv)
    state = a.prompt if a.prompt else (sys.stdin.read() if not sys.stdin.isatty() else "")
    if not state or not state.strip():
        ap.error("no prompt text (arg or stdin)")
    if a.gate:
        res = gated_consult(state, endpoint=a.endpoint, timeout=a.timeout,
                            circuit=a.circuit)
    else:
        res = consult(state, endpoint=a.endpoint, timeout=a.timeout, circuit=a.circuit)
    line = {"prompt_hash": hashlib.sha256(state.encode()).hexdigest(),
            "prompt_len": len(state), "decision": res["decision"],
            "confidence": res["confidence"], "latency_s": res["latency_s"],
            "http_status": res["http_status"]}
    if not a.no_log:
        try:
            os.makedirs(os.path.dirname(a.log), exist_ok=True)
            open(a.log, "a").write(json.dumps(line) + "\n")
        except Exception:
            pass  # logging must never break the shadow path
    print(json.dumps({**line, "circuit_open": res["circuit_open"]}))
    try:
        print(notice(res), file=sys.stderr)
    except Exception:
        pass  # the notice never changes stdout or the exit code
    return gate_exit_code(res) if a.gate else 0


if __name__ == "__main__":
    sys.exit(main())
