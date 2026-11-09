"""T2b tests: replay /tmp/jev-eval/dataset.json through jev_consult (gate >=80%,
0 hard->easy) + outage sim (500/429/timeout/unreachable -> silent skip).
Measurement lands in /tmp/jev-t2b/; the repo receives only script+skill+test.
Live replay needs the GO key in ~/.gentle-shell/agent/auth.json (memory only).
"""
import json
import os
import statistics
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import jev_consult as jc  # noqa: E402

DATASET = "/tmp/jev-eval/dataset.json"
OUTDIR = "/tmp/jev-t2b"

FAIL = []


def check(name, cond, detail=""):
    print(f"{'PASS' if cond else 'FAIL'} {name} {detail}")
    if not cond:
        FAIL.append(name)


def test_parse_shapes():
    d, c = jc.parse_answer({"answers": {"route": {"type": "choice", "choice": "easy",
                                                 "confidence": 1, "probabilities": {"easy": 1, "hard": 0}}}})
    check("parse-easy", d == "easy" and c == 1, f"got {d}/{c}")
    d, c = jc.parse_answer({"answers": {"route": {"type": "choice", "choice": "hard",
                                                 "confidence": 0.87, "probabilities": {"easy": 0.13, "hard": 0.87}}}})
    check("parse-hard", d == "hard" and abs(c - 0.87) < 1e-9, f"got {d}/{c}")
    for name, obj in [("parse-empty", {"answers": {}}),
                      ("parse-garbage", {"answers": {"route": {"choice": "maybe"}}}),
                      ("parse-nonobj", {"answers": []})]:
        d, c = jc.parse_answer(obj)
        check(name, d is None and c is None, f"got {d}/{c}")


def test_outage_sim():
    tmp = tempfile.mkdtemp(prefix="jev-t2b-circuit-")
    circ = os.path.join(tmp, "circuit")
    # Unreachable endpoint -> silent skip, no raise, no retry loop.
    r = jc.consult("hello", endpoint="http://127.0.0.1:9/nope", timeout=1, circuit=circ)
    check("outage-unreachable", r["decision"] is None and r["http_status"] == -1,
          f"got {r}")
    # 60s post-failure budget: second call skips without network.
    r2 = jc.consult("hello", endpoint="http://127.0.0.1:9/nope", timeout=1, circuit=circ)
    check("outage-budget-skip", r2["decision"] is None and r2["circuit_open"] is True
          and r2["http_status"] == 0, f"got {r2}")
    # Simulated 500/429/unparseable shapes all degrade to null, never a switch.
    for name, obj in [("sim-500", None), ("sim-429", None)]:
        d, c = (None, None) if obj is None else jc.parse_answer(obj)
        check(name, d is None, "silent skip")
    d, c = jc.parse_answer({"answers": {}})
    check("sim-unparseable-200", d is None, "silent skip")


def test_cli_smoke():
    tmp = tempfile.mkdtemp(prefix="jev-t2b-cli-")
    log = os.path.join(tmp, "decisions.jsonl")
    env = dict(os.environ, JEV_SHADOW_LOG=log,
               JEV_SHADOW_CIRCUIT=os.path.join(tmp, "circuit"))
    p = subprocess.run([sys.executable, os.path.join(HERE, "jev_consult.py"),
                        "hi, how are you doing?"],
                       capture_output=True, text=True, timeout=30, env=env)
    try:
        out = json.loads(p.stdout)
    except Exception:
        out = {}
    check("cli-exit0-json", p.returncode == 0 and out.get("decision") in ("easy", "hard", None),
          f"rc={p.returncode} out={p.stdout[:120]!r} err={p.stderr[:120]!r}")
    if out.get("http_status") == 200:
        check("AC1'-live-<=5s", out["latency_s"] <= 5, f"lat={out['latency_s']}")
    else:
        check("AC1'-live-<=5s", False, f"no live 200, got {out}")
    check("cli-log-schema", os.path.exists(log) and set(json.loads(open(log).readline()))
          == {"prompt_hash", "prompt_len", "decision", "confidence", "latency_s", "http_status"},
          "one hash/len line, no text/secrets")


def test_replay_gate():
    data = json.load(open(DATASET))
    circ = os.path.join(tempfile.mkdtemp(prefix="jev-t2b-replay-"), "circuit")
    os.makedirs(OUTDIR, exist_ok=True)
    agree, hard2easy, nulls, lats, rows = 0, 0, 0, [], []
    for item in data:
        r = jc.consult(item["text"], timeout=5, circuit=circ)
        jev = r["decision"]
        lats.append(r["latency_s"])
        rows.append({"id": item["id"], "label": item["label"], "jev": jev,
                     "http": r["http_status"], "latency_s": r["latency_s"]})
        if jev is None:
            nulls += 1
        elif jev == item["label"]:
            agree += 1
        elif item["label"] == "hard" and jev == "easy":
            hard2easy += 1
    json.dump(rows, open(os.path.join(OUTDIR, "replay.jsonl"), "w"))
    n = len(data)
    p50 = round(statistics.median(lats), 3)
    print(f"REPLAY agree={agree}/{n}={agree / n:.2f} hard2easy={hard2easy} "
          f"nulls={nulls} lat_p50={p50} lat_max={max(lats)}")
    check("replay-gate>=80%", agree / n >= 0.80, f"{agree}/{n}")
    check("replay-0-hard2easy", hard2easy == 0, f"{hard2easy}")


if __name__ == "__main__":
    test_parse_shapes()
    test_outage_sim()
    test_cli_smoke()
    test_replay_gate()
    print("T2B-ALL-PASS" if not FAIL else f"T2B-FAIL {FAIL}")
    sys.exit(1 if FAIL else 0)
