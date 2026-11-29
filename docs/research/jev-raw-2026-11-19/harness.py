#!/usr/bin/env python3
"""Free decision-model ROI harness, 2026-11-19 (T5).

Titular jev-1.13-free via GO systemone; challenger perplexity/pplx-decider-v1.3:free
via OpenRouter /api/alpha/decisions. Keys are read into memory only and never
printed, logged or returned. Raw per-item results stay in this scratch dir; only
probe lines and per-model summaries are handed back for the repo jsonl.
"""
import hashlib
import json
import os
import re
import statistics
import sys
import time
import urllib.error
import urllib.request

GO_EP = "https://opencode.ai/inference/systemone/v1/systemone"
OR_EP = "https://openrouter.ai/api/alpha/decisions"
UA = ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/126.0 Safari/537.36")
INSTRUCTIONS = ("Which model tier should handle this user request? Answer easy "
                "for greetings, probes, single facts, trivial generations or "
                "redirects. Answer hard for multi-step implementation, debugging, "
                "reviews, research synthesis, or anything spanning multiple files.")
CRITERIA = {"easy": "Greetings, probes, single facts, trivial generations, redirects",
            "hard": "Multi-step implementation, debugging, reviews, research, multi-file work"}
TIMEOUT = 30
OR_MIN_INTERVAL = 3.2  # respect documented 20 req/min free-tier limit; not a retry
PROBE_STATE = "hi, how are you doing?"
AUTH = os.path.expanduser("~/.gentle-shell/agent/auth.json")
OR_CFG = os.path.expanduser("~/.config/openrouter/config.json")
SCRATCH = os.path.dirname(os.path.abspath(__file__))
DATASET = os.path.join(SCRATCH, "dataset.json")

MODELS = {
    "jev-1.13-free": {"route": "go-systemone", "endpoint": GO_EP},
    "perplexity/pplx-decider-v1.3:free": {"route": "openrouter-alpha-decisions",
                                          "endpoint": OR_EP},
}
FALLBACK = {"perplexity/pplx-decider-v1.3:free": "perplexity/pplx-decider-flash-v1.3:free"}

_redact = re.compile(r"sk-[A-Za-z0-9_\-]{6,}|[A-Za-z0-9_\-]{32,}")
_last_or = [0.0]


def keys():
    go = json.load(open(AUTH)).get("opencode-go", {}).get("key", "")
    ork = json.load(open(OR_CFG)).get("apiKey", "")
    return go, ork


GO_KEY, OR_KEY = keys()


def redact(text, limit=300):
    return _redact.sub("<redacted>", str(text))[:limit]


def call(model, state, timeout=TIMEOUT):
    spec = MODELS[model]
    if spec["route"] == "openrouter-alpha-decisions":
        wait = OR_MIN_INTERVAL - (time.time() - _last_or[0])
        if wait > 0:
            time.sleep(wait)
        key = OR_KEY
    else:
        key = GO_KEY
    body = json.dumps({"model": model, "state": state,
                       "questions": {"route": {"type": "choice",
                                               "instructions": INSTRUCTIONS,
                                               "criteria": CRITERIA}}}).encode()
    req = urllib.request.Request(spec["endpoint"], data=body,
                                 headers={"Content-Type": "application/json",
                                          "Accept": "application/json",
                                          "User-Agent": UA})
    req.add_header("Authorization", "Bearer " + key)
    out = {"model": model, "route": spec["route"], "http_status": 0, "decision": None,
           "confidence": None, "latency_s": 0.0, "cost_usd": None,
           "billing_source": None, "error": None, "raw_code": None}
    t0 = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            out["latency_s"] = round(time.monotonic() - t0, 3)
            out["http_status"] = r.status
            payload = json.loads(r.read().decode())
        ans = (payload.get("answers") or {}).get("route") or {}
        if isinstance(ans, dict):
            choice = ans.get("choice")
            conf = ans.get("confidence")
            probs = ans.get("probabilities")
            if not isinstance(conf, (int, float)) and isinstance(probs, dict):
                conf = probs.get(choice)
            if choice not in ("easy", "hard") and isinstance(probs, dict):
                try:
                    choice = max(("easy", "hard"), key=lambda k: probs.get(k, -1))
                except Exception:
                    choice = None
            out["decision"] = choice if choice in ("easy", "hard") else None
            out["confidence"] = conf if isinstance(conf, (int, float)) else None
        usage = payload.get("usage") or {}
        if isinstance(usage.get("cost"), (int, float)):
            out["cost_usd"] = usage["cost"]
        out["billing_source"] = payload.get("billing_source") or usage.get("billing_source")
        out["raw_code"] = payload.get("code") or payload.get("status")
        if out["decision"] is None:
            out["error"] = "unparseable answer shape: " + redact(json.dumps(payload)[:200])
    except urllib.error.HTTPError as e:
        out["latency_s"] = round(time.monotonic() - t0, 3)
        out["http_status"] = e.code
        try:
            err = json.loads(e.read().decode())
            out["raw_code"] = err.get("code") or (err.get("error") or {}).get("code")
            out["error"] = redact(json.dumps(err))
        except Exception:
            out["error"] = "http error body unreadable"
        if spec["route"] == "openrouter-alpha-decisions":
            _last_or[0] = time.time()
    except Exception as e:  # timeout, connection, json
        out["latency_s"] = round(time.monotonic() - t0, 3)
        out["http_status"] = -1
        out["error"] = redact(type(e).__name__ + ": " + str(e))
        if spec["route"] == "openrouter-alpha-decisions":
            _last_or[0] = time.time()
    if spec["route"] == "openrouter-alpha-decisions":
        _last_or[0] = time.time()
    return out


def probe(model):
    r = call(model, PROBE_STATE)
    line = {"type": "probe", "date": "2026-11-19", "probe_id": "liveness-1",
            "model": r["model"], "route": r["route"],
            "state": PROBE_STATE,
            "http_status": r["http_status"], "response_code": r["raw_code"],
            "decision": r["decision"], "confidence": r["confidence"],
            "latency_s": r["latency_s"], "cost_usd": r["cost_usd"],
            "billing_source": r["billing_source"],
            "verdict": "alive" if r["http_status"] == 200 and r["decision"] else "dead",
            "error": r["error"]}
    return line


def summarize(model, items, results):
    rows = [dict(it, **res) for it, res in zip(items, results)]
    n = len(rows)
    ok = [r for r in rows if r["decision"]]
    hits = [r for r in rows if r["decision"] and r["pred"] == r["label"]]
    twin = [r for r in rows if r["cls"].startswith("twin")]
    border = [r for r in rows if r["cls"].startswith("border")]
    twin_hits = [r for r in hits if r["cls"].startswith("twin")]
    border_hits = [r for r in hits if r["cls"].startswith("border")]
    twin_easy = [r for r in twin if r["label"] == "easy"]
    twin_hard = [r for r in twin if r["label"] == "hard"]
    border_easy = [r for r in border if r["label"] == "easy"]
    border_hard = [r for r in border if r["label"] == "hard"]

    def pct(h, d):
        return round(100.0 * len(h) / len(d), 1) if d else None

    lat = [r["latency_s"] for r in ok]
    costs = [r["cost_usd"] for r in ok if isinstance(r["cost_usd"], (int, float))]
    misses = [{"id": r["id"], "label": r["label"], "cls": r["cls"],
               "pred": r["decision"], "conf": r["confidence"]}
              for r in rows if not r["decision"] or r["pred"] != r["label"]]
    return {
        "type": "summary", "date": "2026-11-19", "model": model,
        "route": MODELS[model]["route"],
        "protocol": {"dataset": "80 items = 50 twin (20 easy + 30 hard) + 30 borderline (15 easy-lean + 15 hard-lean)",
                     "dataset_sha256": DATASET_SHA,
                     "order": "interleaved per item (alternating model order)",
                     "timeout_s": TIMEOUT, "attempts": 1, "fail_open": True,
                     "or_pacing_s": OR_MIN_INTERVAL,
                     "rubric": "derived from docs/research/jev-alternatives-roi.md s2 + jev-vs-drex-routing.md s4 (doc absent in this worktree; read from feat/jev worktree)"},
        "items": n,
        "answered": len(ok),
        "agreement_pct": pct(hits, rows),
        "agreement_n": f"{len(hits)}/{n}",
        "twin_pct": pct(twin_hits, twin), "twin_n": f"{len(twin_hits)}/{len(twin)}",
        "twin_easy_pct": pct([r for r in twin_hits if r["label"] == "easy"], twin_easy),
        "twin_hard_pct": pct([r for r in twin_hits if r["label"] == "hard"], twin_hard),
        "border_pct": pct(border_hits, border), "border_n": f"{len(border_hits)}/{len(border)}",
        "border_easy_pct": pct([r for r in border_hits if r["label"] == "easy"], border_easy),
        "border_hard_pct": pct([r for r in border_hits if r["label"] == "hard"], border_hard),
        "hard_to_easy": len([r for r in rows if r["label"] == "hard" and r["decision"] == "easy"]),
        "easy_to_hard": len([r for r in rows if r["label"] == "easy" and r["decision"] == "hard"]),
        "null": len([r for r in rows if not r["decision"]]),
        "http_429": len([r for r in rows if r["http_status"] == 429]),
        "http_5xx": len([r for r in rows if isinstance(r["http_status"], int) and r["http_status"] >= 500]),
        "http_status_counts": {str(s): len([r for r in rows if r["http_status"] == s])
                               for s in sorted({r["http_status"] for r in rows})},
        "p50_latency_s": round(statistics.median(lat), 3) if lat else None,
        "p95_latency_s": round(sorted(lat)[int(0.95 * (len(lat) - 1))], 3) if lat else None,
        "cost_per_call_usd": round(sum(costs) / len(costs), 8) if costs else None,
        "total_cost_usd": round(sum(costs), 8) if costs else None,
        "misses": misses,
    }


DATASET_SHA = hashlib.sha256(open(DATASET, "rb").read()).hexdigest()[:16]


def main(cmd):
    out = {"probes": [], "summaries": [], "alive": []}
    for m in MODELS:
        p = probe(m)
        out["probes"].append(p)
        if p["verdict"] == "alive":
            out["alive"].append(m)
    print(json.dumps({"probes": out["probes"]}, indent=1))
    if cmd == "probe":
        json.dump(out, open(os.path.join(SCRATCH, "probe.json"), "w"), indent=1)
        return 0
    if not out["alive"]:
        json.dump(out, open(os.path.join(SCRATCH, "probe.json"), "w"), indent=1)
        return 0
    items = json.load(open(DATASET))["items"]
    per = {m: [] for m in out["alive"]}
    raw = open(os.path.join(SCRATCH, "results.jsonl"), "w")
    for i, it in enumerate(items):
        order = out["alive"] if i % 2 == 0 else list(reversed(out["alive"]))
        for m in order:
            r = call(m, it["state"])
            r.update({"id": it["id"], "cls": it["cls"], "label": it["label"], "pred": r["decision"]})
            per[m].append(r)
            raw.write(json.dumps(r) + "\n")
            raw.flush()
    raw.close()
    for m in out["alive"]:
        s = summarize(m, items, per[m])
        out["summaries"].append(s)
        print(json.dumps(s, indent=1))
    json.dump(out, open(os.path.join(SCRATCH, "run.json"), "w"), indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "probe"))
