#!/bin/bash
#
# check-label-taxonomy.sh — read-only closed-world checks for
# docs/guides/labels-taxonomy.md (v4).
#
#   1. Closed world — every athanor.io/* + metrics.athanor.local/* +
#      app.kubernetes.io/* key found in YAML has a v4 row (no key without
#      a row, no row without a verdict).
#   2. Enforced-policy — every enforced-policy key has >=1 consumer
#      (selector hit: matchLabels/matchExpressions long/short form,
#      allowedRoutes, *ScrapeSelector/probeSelector/ruleSelector,
#      serviceSelector, Cilium to/fromEndpoints).
#   3. Retired — every retired key has zero hits outside the explicit
#      allowlist (the scrape-pod VMPodScrape consumer + its comment).
#   4. Namespace zones — every namespace.yaml carries athanor.io/network-zone.
#
# Scope: apps/ + infrastructure/ + clusters/, *.yaml only, secret-named
# files excluded (names only, never values). Read-only: no network, no
# cluster access, no writes.
#
# Usage: check-label-taxonomy.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
TAXONOMY_FILE="$REPO_ROOT/docs/guides/labels-taxonomy.md"

usage() {
  cat <<'EOF'
Usage: check-label-taxonomy.sh [--help]

Run read-only closed-world checks over apps/ + infrastructure/ + clusters/
(*.yaml, secret-named files excluded) against docs/guides/labels-taxonomy.md:

  1. Closed world (every governed-domain key has a v4 row)
  2. Enforced-policy keys each have >=1 selector consumer
  3. Retired keys have zero hits (minus explicit allowlist)
  4. Every namespace.yaml carries athanor.io/network-zone

Exits 0 with a PASS summary when all checks hold, non-zero with FAIL
details (file:line) otherwise. No network, no cluster, read-only.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi
if [[ $# -gt 0 ]]; then
  echo "Unknown argument: $1" >&2
  usage >&2
  exit 2
fi

FAILURES=()
fail() { FAILURES+=("$1"); }

if [[ ! -f "$TAXONOMY_FILE" ]]; then
  echo "FAIL: missing $TAXONOMY_FILE" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Load the taxonomy table (rows between taxonomy-table markers).
# Row shape: | `key` | `status` | ... — key may carry a value qualifier
# ("athanor.io/gateway: external", "athanor.io/scrape-target: probe").
# ---------------------------------------------------------------------------
TAX_ROWS="$(awk '/taxonomy-table:start/{on=1;next} /taxonomy-table:end/{on=0} on && /^\| /{ if ($2 ~ /Key/) next; print }' "$TAXONOMY_FILE")"
if [[ -z "$TAX_ROWS" ]]; then
  echo "FAIL: no taxonomy table rows found in $TAXONOMY_FILE" >&2
  exit 1
fi

# Tab-separated: base-key, qualifier-or-empty, status
TAX_PARSED="$(printf '%s\n' "$TAX_ROWS" | awk -F'|' '{
  k=$2; s=$3
  gsub(/[\140 \t]/, "", k); gsub(/[\140 \t]/, "", s)
  qual=""
  if (match(k, /:/)) { qual=substr(k, RSTART+1); k=substr(k, 1, RSTART-1) }
  print k "\x1f" qual "\x1f" s
}')"

for want in enforced-policy metadata-only reserved-pending retired; do
  if ! printf '%s\n' "$TAX_PARSED" | cut -d $'\x1f' -f3 | grep -qx "$want"; then
    : # statuses are validated per-row below; vocab gaps surface in check 1/2/3
  fi
done

# Validate status vocabulary per row.
while IFS=$'\x1f' read -r key qual status; do
  case "$status" in
    enforced-policy|metadata-only|reserved-pending|retired) ;;
    *) fail "[1] vocabulary: taxonomy row '$key' has invalid status '$status'" ;;
  esac
done <<< "$TAX_PARSED"

ENFORCED_KEYS="$(printf '%s\n' "$TAX_PARSED" | awk -F'\x1f' '$3=="enforced-policy"{print $1}' | sort -u)"
RETIRED_ROWS="$(printf '%s\n' "$TAX_PARSED" | awk -F'\x1f' '$3=="retired"{print $1 "\x1f" $2}')"

# ---------------------------------------------------------------------------
# Repo key inventory (names only). Full dotted matches are captured first so
# distinct domains (networking.athanor.io/*, io.cilium...labels.athanor.io/*)
# never enter the governed set; only exact-domain keys count.
# ---------------------------------------------------------------------------
YAML_FILES="$(rg --files --glob '*.yaml' \
  --glob '!*secret*' --glob '!*credential*' --glob '!*key*' \
  apps/ infrastructure/ clusters/ | sort)"
if [[ -z "$YAML_FILES" ]]; then
  echo "FAIL: no YAML files found under apps/ infrastructure/ clusters/" >&2
  exit 1
fi

REPO_KEYS="$(printf '%s\n' "$YAML_FILES" \
  | xargs rg -o --no-filename -e '[A-Za-z0-9_.-]*(athanor\.io|metrics\.athanor\.local|app\.kubernetes\.io)/[a-z0-9-]+' -- \
  | grep -E '^(athanor\.io|metrics\.athanor\.local|app\.kubernetes\.io)/' \
  | sort -u)"

# --- Check 1: closed world ---
CHECK1_N=0
while IFS= read -r key; do
  [[ -z "$key" ]] && continue
  CHECK1_N=$((CHECK1_N + 1))
  if ! printf '%s\n' "$TAX_PARSED" | cut -d $'\x1f' -f1 | grep -qxF "$key"; then
    first_hit="$(printf '%s\n' "$YAML_FILES" | xargs rg -n --no-heading -F "$key" 2>/dev/null | head -n 1 || true)"
    fail "[1] closed-world: key '$key' has no taxonomy row (first hit: ${first_hit:-?})"
  fi
done <<< "$REPO_KEYS"

# ---------------------------------------------------------------------------
# Consumer scan: a governed key counts as consumed when it appears
#  (a) in long namespace-label form (always consumer-side), or
#  (b) as a matchExpressions `- key:` entry, or
#  (c) inside a selector block (*Selector except endpointSelector,
#      toEndpoints, fromEndpoints, allowedRoutes).
# ---------------------------------------------------------------------------
consumer_hits() {
  local key="$1" esc hit_a hit_b hit_c
  esc="$(printf '%s' "$key" | sed -e 's/\./\\./g')"
  hit_a="$(printf '%s\n' "$YAML_FILES" | xargs rg -n --no-heading -F "namespace.labels.${key}" 2>/dev/null || true)"
  hit_b="$(printf '%s\n' "$YAML_FILES" | xargs rg -n --no-heading -E -- "-\s*key:\s*\S*${esc}([\"']|[[:space:]]|$)" 2>/dev/null || true)"
  hit_c="$(printf '%s\n' "$YAML_FILES" | xargs awk -v KEY="$key" '
    FNR == 1 { top = 0 }
    /^---([[:space:]]|$)/ { top = 0; next }
    /^[[:space:]]*#/ { next }
    {
      line = $0
      if (match(line, /[A-Za-z0-9_.\/-]+:[[:space:]]*(#.*)?$/)) {
        kstart = RSTART
        hdr = substr(line, RSTART, RLENGTH)
        sub(/:[[:space:]]*(#.*)?$/, "", hdr)
        n = split(hdr, parts, /[[:space:]-]/)
        hdr = parts[n]
        while (top > 0 && spos[top] >= kstart) top--
        top++; spos[top] = kstart; skey[top] = hdr
      } else if (match(line, /[A-Za-z0-9_.\/-]+:/)) {
        kstart = RSTART
        while (top > 0 && spos[top] >= kstart) top--
      }
      in_cons = 0; has_ep = 0
      for (i = 1; i <= top; i++) {
        k = skey[i]
        if (k == "endpointSelector") has_ep = 1
        else if (k == "toEndpoints" || k == "fromEndpoints" || k == "allowedRoutes") in_cons = 1
        else if (k ~ /[Ss]elector$/) in_cons = 1
      }
      if (in_cons && !has_ep && index(line, KEY)) print FILENAME ":" FNR ":" line
    }
  ' 2>/dev/null || true)"
  printf '%s\n%s\n%s\n' "$hit_a" "$hit_b" "$hit_c" | grep -v '^$' | sort -u || true
}

# --- Check 2: enforced-policy keys each have >=1 consumer ---
while IFS= read -r key; do
  [[ -z "$key" ]] && continue
  if [[ -z "$(consumer_hits "$key")" ]]; then
    fail "[2] orphaned-enforced: '$key' is enforced-policy but has no selector consumer"
  fi
done <<< "$ENFORCED_KEYS"

# --- Check 3: retired keys have zero hits (minus allowlist) ---
# Allowlist: consumer-side lines only, never setters.
ALLOWLIST="scrape-pod.yaml:7 scrape-pod.yaml:18"
retired_hits() {
  local key="$1" qual="$2" pat
  if [[ -n "$qual" ]]; then
    esc="$(printf '%s' "$key" | sed -e 's/\./\\./g')"
    pat="${esc}[\"']?[[:space:]]*:[[:space:]]*[\"']?${qual}([^A-Za-z0-9_-]|\$)"
    printf '%s\n' "$YAML_FILES" | xargs rg -n --no-heading -E -- "$pat" 2>/dev/null || true
  else
    printf '%s\n' "$YAML_FILES" | xargs rg -n --no-heading -E -- "$(printf '%s' "$key" | sed -e 's/\./\\./g')([^A-Za-z0-9_-]|\$)" 2>/dev/null || true
  fi
}
while IFS=$'\x1f' read -r key qual; do
  [[ -z "$key" ]] && continue
  while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    file="${hit%%:*}"; rest="${hit#*:}"; lineno="${rest%%:*}"
    base="$(basename "$file")"
    allowed=0
    for a in $ALLOWLIST; do
      if [[ "$base:$lineno" == "$a" ]]; then allowed=1; break; fi
    done
    if [[ "$allowed" -eq 0 ]]; then
      label="$key"; [[ -n "$qual" ]] && label="$key: $qual"
      fail "[3] retired-hit: '$label' must not appear ($hit)"
    fi
  done <<< "$(retired_hits "$key" "$qual")"
done <<< "$RETIRED_ROWS"

# --- Check 4: every namespace.yaml carries network-zone ---
NS_FILES="$(printf '%s\n' "$YAML_FILES" | grep -E '(^|/)namespace\.yaml$' || true)"
NS_N=0
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  NS_N=$((NS_N + 1))
  if ! rg -q -F "athanor.io/network-zone" "$f"; then
    fail "[4] missing-zone: $f carries no athanor.io/network-zone"
  fi
done <<< "$NS_FILES"

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
N_ENFORCED="$(printf '%s\n' "$ENFORCED_KEYS" | grep -c . || true)"
N_RETIRED="$(printf '%s\n' "$RETIRED_ROWS" | grep -c . || true)"
echo "Label-taxonomy check: $CHECK1_N keys inventoried, $N_ENFORCED enforced, $N_RETIRED retired, $NS_N namespace.yaml files"
for c in 1 2 3 4; do
  n=0
  for m in "${FAILURES[@]}"; do
    [[ "$m" == "[$c]"* ]] && n=$((n + 1))
  done
  case $c in
    1) label="closed world + vocabulary" ;;
    2) label="enforced-policy consumers" ;;
    3) label="retired zero-hits" ;;
    4) label="namespace network-zone" ;;
  esac
  if [[ "$n" -eq 0 ]]; then
    echo "[$c] $label: OK"
  else
    echo "[$c] $label: $n problem(s)"
  fi
done

if [[ ${#FAILURES[@]} -eq 0 ]]; then
  echo "PASS: closed world holds ($CHECK1_N keys, $NS_N namespaces with network-zone)"
  exit 0
else
  echo "FAIL: ${#FAILURES[@]} problem(s):"
  for m in "${FAILURES[@]}"; do
    echo "  $m"
  done
  exit 1
fi
