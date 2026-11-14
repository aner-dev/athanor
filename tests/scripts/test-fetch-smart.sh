#!/usr/bin/env bash
# tests/scripts/test-fetch-smart.sh — hermetic tests for scripts/fetch-smart.sh (L3.5)
# and scripts/fetch-l4.sh report (Track A, odd/tasks/fetch-l35-rerank.md T2+T3).
#
# No network, no secrets:
#   - SearXNG/CRW are bypassed through the CANDIDATES_FILE seam.
#   - The rerank response comes from a file:// fixture (RERANK_ENDPOINT seam).
#   - OPENROUTER_API_KEY is a literal dummy value: never read from the environment,
#     never printed. A test asserts the dummy value never reaches stdout/stderr/log.
# Run from the repo root: bash tests/scripts/test-fetch-smart.sh
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FETCH="$REPO/scripts/fetch.sh"
L4="$REPO/scripts/fetch-l4.sh"
SMART="$REPO/scripts/fetch-smart.sh"
SELF="$REPO/tests/scripts/test-fetch-smart.sh"
DUMMY_KEY="dummy-not-a-real-key"

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

# Isolate every state/cache path the scripts may touch.
export XDG_STATE_HOME="$FIX/state"
export XDG_CACHE_HOME="$FIX/cache"
export FETCH_CACHE_DIR="$FIX/cache/fetch-stack"
export FETCH_LOG="$FIX/state/fetch-stack/calls.log"
export FETCH_SMART_LOG="$FIX/state/fetch-smart/calls.log"
export FETCH_TIMEOUT=5
unset CANDIDATES_FILE RERANK_ENDPOINT RERANK_MODEL RERANK_BUDGET_USD RERANK_MAX_CALLS 2>/dev/null || true

OUT=""
ERR=""
CODE=0
capture() { # capture stdout/stderr/exit of "$@" from the repo root
  local errf="$FIX/.stderr"
  CODE=0
  OUT="$( cd "$REPO" && "$@" 2>"$errf" )" || CODE=$?
  ERR="$(cat "$errf")"
}

contains() { # $1=haystack $2=needle $3=label
  if grep -qF -- "$2" <<<"$1"; then ok "$3"; else bad "$3 (missing: $2)"; fi
}

# ---------------------------------------------------------------- (a) syntax
for f in "$FETCH" "$L4" "$SMART" "$SELF"; do
  if bash -n "$f" 2>/dev/null; then ok "bash -n $(basename "$f")"; else bad "bash -n $(basename "$f")"; fi
done
[ -x "$SMART" ] && ok "fetch-smart.sh is executable" || bad "fetch-smart.sh is not executable"
[ -x "$L4" ] && ok "fetch-l4.sh is executable" || bad "fetch-l4.sh is not executable"

# ------------------------------------------------- (b) fetch-l4.sh report
cat > "$FIX/l4.log" <<'EOF'
{"ts":"2026-11-14T10:00:00Z","provider":"exa","model":"auto","queries":1,"credits":7,"latency_ms":450,"exit":0}
{"ts":"2026-11-14T10:05:00Z","provider":"exa","model":"auto","queries":1,"credits":7,"latency_ms":900,"exit":0}
{"ts":"2026-11-14T10:10:00Z","provider":"tavily","model":"basic","queries":1,"credits":8,"latency_ms":1500,"exit":1}
EOF
cat > "$FIX/fintech.log" <<'EOF'
{"ts":"2026-11-14T07:30:00Z","url":"https://x.test/a","layer":"L2","results":1200,"latency_ms":300,"exit":0}
{"ts":"2026-11-14T07:30:05Z","url":"https://x.test/b","layer":"L2-miss","results":0,"latency_ms":200,"exit":1}
EOF
cat > "$FIX/fetch.log" <<'EOF'
{"ts":"2026-11-14T11:00:00Z","cmd":"search","arg":"q","layer":"L3","results":10,"latency_ms":120,"exit":0}
{"ts":"2026-11-14T11:00:01Z","cmd":"search","arg":"q","layer":"L0","results":10,"latency_ms":2,"exit":0}
EOF

capture env FETCH_L4_LOG="$FIX/l4.log" FINTECH_LOG="$FIX/fintech.log" FETCH_LOG="$FIX/fetch.log" \
  bash "$L4" report
if [ "$CODE" -eq 0 ]; then ok "report exits 0 with fixtures"; else bad "report exits 0 with fixtures (got $CODE)"; fi
contains "$OUT" "records: 7" "report counts all three logs"
contains "$OUT" "provider: exa 2" "report groups by provider"
contains "$OUT" "provider: tavily 1" "report groups by provider (second)"
contains "$OUT" "model: auto 2" "report groups by model"
contains "$OUT" "model: basic 1" "report groups by model (second)"
contains "$OUT" "exit: 0 5" "report groups by exit 0"
contains "$OUT" "exit: 1 2" "report groups by exit 1"
contains "$OUT" "layer: L3 1" "report groups by layer L3"
contains "$OUT" "layer: L0 1" "report groups by layer L0"
contains "$OUT" "layer: L2-miss 1" "report groups by layer L2-miss"
contains "$OUT" "n=7" "report latency sample count"
contains "$OUT" "p50=" "report latency p50"
contains "$OUT" "p99=" "report latency p99"
contains "$OUT" "source: $FIX/l4.log 3" "report names each source"

# p50/p99 must be non-decreasing and come from the sorted sample set.
p50="$(sed -n 's/.*p50=\([0-9]*\).*/\1/p' <<<"$OUT" | head -1)"
p99="$(sed -n 's/.*p99=\([0-9]*\).*/\1/p' <<<"$OUT" | head -1)"
if [ -n "$p50" ] && [ -n "$p99" ] && [ "$p50" -le "$p99" ]; then
  ok "report p50 <= p99 ($p50 <= $p99)"
else
  bad "report p50 <= p99 (p50='$p50' p99='$p99')"
fi

capture env FETCH_L4_LOG="$FIX/none-1.log" FINTECH_LOG="$FIX/none-2.log" FETCH_LOG="$FIX/none-3.log" \
  bash "$L4" report
if [ "$CODE" -eq 0 ] && grep -qF "no data" <<<"$OUT"; then
  ok "report with all sources missing: exit 0 + 'no data'"
else
  bad "report with all sources missing: exit 0 + 'no data' (exit $CODE)"
fi

# Partial sources: only one present, still exit 0.
capture env FETCH_L4_LOG="$FIX/l4.log" FINTECH_LOG="$FIX/none-2.log" FETCH_LOG="$FIX/none-3.log" \
  bash "$L4" report
if [ "$CODE" -eq 0 ] && grep -qF "records: 3" <<<"$OUT"; then
  ok "report skips missing sources without error"
else
  bad "report skips missing sources without error (exit $CODE)"
fi

# ------------------------------------------- (b') fetch-l4.sh preserved CLI
capture env FETCH_L4_LOG="$FIX/keep.log" bash "$L4" log --provider exa --model auto \
  --queries 1 --credits 7 --latency-ms 450 --exit 0
if [ "$CODE" -eq 0 ] && [ -f "$FIX/keep.log" ] \
  && jq -s -e 'length == 1 and (.[0] | .provider == "exa" and .model == "auto" and .queries == 1 and .credits == 7 and .latency_ms == 450 and .exit == 0 and (.ts | type == "string"))' "$FIX/keep.log" >/dev/null 2>&1; then
  ok "log subcommand unchanged (one JSONL record, exit 0)"
else
  bad "log subcommand unchanged (exit $CODE)"
fi

capture bash "$L4" --help
if [ "$CODE" -eq 0 ] && grep -qF "usage:" <<<"$ERR"; then ok "--help exits 0 with usage"; else bad "--help exits 0 with usage (exit $CODE)"; fi

rm -f "$FIX/dry.log"
capture env FETCH_L4_LOG="$FIX/dry.log" bash "$L4" --dry-run
if [ "$CODE" -eq 0 ] && grep -qF "dry-run" <<<"$OUT" && [ ! -e "$FIX/dry.log" ]; then
  ok "--dry-run exits 0 without writing"
else
  bad "--dry-run exits 0 without writing (exit $CODE)"
fi

capture bash "$L4" bogus
if [ "$CODE" -eq 2 ]; then ok "unknown subcommand exits 2"; else bad "unknown subcommand exits 2 (got $CODE)"; fi

# --------------------------------------- (c) budget guard (before any network)
rm -f "$FIX/nobudget.log"
capture env RERANK_MODEL=mongodb/rerank-2.5-lite RERANK_BUDGET_USD=0 \
  OPENROUTER_API_KEY="$DUMMY_KEY" FETCH_SMART_LOG="$FIX/nobudget.log" \
  bash "$SMART" "any query"
if [ "$CODE" -eq 3 ] && grep -qF "RERANK_BUDGET_USD" <<<"$ERR"; then
  ok "paid model without budget exits 3 with budget message"
else
  bad "paid model without budget exits 3 with budget message (exit $CODE)"
fi
if [ ! -e "$FIX/nobudget.log" ] && [ -z "$OUT" ]; then
  ok "budget refusal writes no log and no stdout"
else
  bad "budget refusal writes no log and no stdout"
fi

# A positive budget lets the paid model through — and the fail-closed default
# endpoint (127.0.0.1:1) then fails the call instead of reaching the internet.
cat > "$FIX/candidates.json" <<'EOF'
{"results":[
  {"title":"A","url":"https://a.test/1","content":"alpha"},
  {"title":"B","url":"https://b.test/2","content":"beta"},
  {"title":"C","url":"https://c.test/3","content":"gamma"},
  {"title":"D","url":"https://d.test/4","content":"delta"},
  {"title":"E","url":"https://e.test/5","content":"epsilon"},
  {"title":"F","url":"https://f.test/6","content":"zeta"}
]}
EOF
rm -f "$FIX/paid.log"
capture env RERANK_MODEL=mongodb/rerank-2.5-lite RERANK_BUDGET_USD=0.50 RERANK_TIMEOUT=2 \
  CANDIDATES_FILE="$FIX/candidates.json" OPENROUTER_API_KEY="$DUMMY_KEY" \
  FETCH_SMART_LOG="$FIX/paid.log" bash "$SMART" "any query"
if [ "$CODE" -eq 1 ] && [ -f "$FIX/paid.log" ] \
  && jq -s -e '.[0] | .exit == 1' "$FIX/paid.log" >/dev/null 2>&1; then
  ok "paid model with budget hits fail-closed default endpoint (exit 1, logged)"
else
  bad "paid model with budget hits fail-closed default endpoint (exit $CODE)"
fi

# ---------------------------------------------- (d) pipeline through seams
cat > "$FIX/rerank.json" <<'EOF'
{"results":[{"index":0,"relevance_score":0.11},
            {"index":1,"relevance_score":0.91},
            {"index":2,"relevance_score":0.55},
            {"index":3,"relevance_score":0.77},
            {"index":4,"relevance_score":0.23},
            {"index":5,"relevance_score":0.66}]}
EOF
rm -f "$FIX/smart.log"
capture env CANDIDATES_FILE="$FIX/candidates.json" RERANK_ENDPOINT="file://$FIX/rerank.json" \
  OPENROUTER_API_KEY="$DUMMY_KEY" FETCH_SMART_LOG="$FIX/smart.log" \
  bash "$SMART" "test query"
if [ "$CODE" -eq 0 ]; then ok "pipeline runs through seams (exit 0)"; else bad "pipeline runs through seams (exit $CODE)"; fi
if jq -e '.query == "test query"' >/dev/null 2>&1 <<<"$OUT"; then
  ok "stdout envelope carries the query"
else
  bad "stdout envelope carries the query"
fi
if jq -e '(.results | length) == 5' >/dev/null 2>&1 <<<"$OUT"; then
  ok "top-5 default result count"
else
  bad "top-5 default result count"
fi
want_order="https://b.test/2 https://d.test/4 https://f.test/6 https://c.test/3 https://e.test/5"
got_order="$(jq -r '[.results[].url] | join(" ")' <<<"$OUT" 2>/dev/null || true)"
[ "$got_order" = "$want_order" ] && ok "results ordered by descending score" || bad "results ordered by descending score (got: $got_order)"
if jq -e '[.results[].score] == ([.results[].score] | sort | reverse)' >/dev/null 2>&1 <<<"$OUT"; then
  ok "scores are monotonically descending"
else
  bad "scores are monotonically descending"
fi
if [ -f "$FIX/smart.log" ] \
  && jq -s -e 'length == 1 and (.[0] | .provider == "openrouter" and .layer == "L3.5" and .model == "nvidia/nemotron-3.5-rerank-8b:free" and .candidates == 6 and .documents == 6 and .results == 5 and .exit == 0 and (.latency_ms | type == "number"))' "$FIX/smart.log" >/dev/null 2>&1; then
  ok "JSONL call logged (provider/model/layer/exit/latency)"
else
  bad "JSONL call logged (provider/model/layer/exit/latency)"
fi
if ! grep -qF "$DUMMY_KEY" <<<"$OUT$ERR" && ! grep -qF "$DUMMY_KEY" "$FIX/smart.log" 2>/dev/null; then
  ok "API key never printed nor logged"
else
  bad "API key never printed nor logged"
fi

# --top N
capture env CANDIDATES_FILE="$FIX/candidates.json" RERANK_ENDPOINT="file://$FIX/rerank.json" \
  OPENROUTER_API_KEY="$DUMMY_KEY" FETCH_SMART_LOG="$FIX/smart-top.log" \
  bash "$SMART" "test query" --top 2
if [ "$CODE" -eq 0 ] && jq -e '(.results | length) == 2 and .results[0].url == "https://b.test/2"' >/dev/null 2>&1 <<<"$OUT"; then
  ok "--top 2 limits and keeps ordering"
else
  bad "--top 2 limits and keeps ordering (exit $CODE)"
fi

# RERANK_MAX_CALLS ceiling: one call already logged today blocks the next.
capture env CANDIDATES_FILE="$FIX/candidates.json" RERANK_ENDPOINT="file://$FIX/rerank.json" \
  OPENROUTER_API_KEY="$DUMMY_KEY" FETCH_SMART_LOG="$FIX/smart.log" RERANK_MAX_CALLS=1 \
  bash "$SMART" "test query"
if [ "$CODE" -eq 3 ] && grep -qF "RERANK_MAX_CALLS" <<<"$ERR"; then
  ok "daily call ceiling exits 3 before network"
else
  bad "daily call ceiling exits 3 before network (exit $CODE)"
fi

# -------------------------------------------------- (e) key guard + dry-run
rm -f "$FIX/nokey.log"
capture env -u OPENROUTER_API_KEY CANDIDATES_FILE="$FIX/candidates.json" \
  RERANK_ENDPOINT="file://$FIX/rerank.json" FETCH_SMART_LOG="$FIX/nokey.log" \
  bash "$SMART" "any query"
if [ "$CODE" -eq 2 ] && grep -qF "OPENROUTER_API_KEY" <<<"$ERR"; then
  ok "missing OPENROUTER_API_KEY exits 2"
else
  bad "missing OPENROUTER_API_KEY exits 2 (exit $CODE)"
fi
[ ! -e "$FIX/nokey.log" ] && ok "key guard writes no log" || bad "key guard writes no log"

rm -f "$FIX/dry-smart.log"
capture env -u OPENROUTER_API_KEY FETCH_SMART_LOG="$FIX/dry-smart.log" bash "$SMART" "any query" --dry-run
if [ "$CODE" -eq 0 ] && grep -qF "dry-run" <<<"$OUT" && [ ! -e "$FIX/dry-smart.log" ]; then
  ok "--dry-run exits 0 without key and without log"
else
  bad "--dry-run exits 0 without key and without log (exit $CODE)"
fi

capture env -u OPENROUTER_API_KEY bash "$SMART" --help
if [ "$CODE" -eq 0 ] && grep -qF "usage:" <<<"$ERR"; then ok "--help exits 0 with usage"; else bad "--help exits 0 with usage (exit $CODE)"; fi

capture env -u OPENROUTER_API_KEY bash "$SMART"
if [ "$CODE" -eq 2 ]; then ok "missing query exits 2"; else bad "missing query exits 2 (got $CODE)"; fi

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
