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
# files excluded (names only, never values). Vendored Helm charts (any
# `charts/` directory, per the repo `.ignore`) are out of scope. Read-only:
# no network, no cluster access, no writes.
#
# Usage: check-label-taxonomy.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
TAXONOMY_FILE="$REPO_ROOT/docs/guides/labels-taxonomy.md"

# Every path below is repo-relative: pin the working directory so the checks
# mean the same thing however the script is invoked.
cd "$REPO_ROOT"

# yaml_files <root>... — the manifest set the checks run over.
#
# This used to be `rg --files`, and rg's implicit rules decided what a gate
# verified. They are explicit here, because a verifier's input set has to be a
# decision someone made, not a default inherited from a search tool:
#   - any `charts/` directory is excluded, because the repo `.ignore` says so
#     (vendored Helm charts are never contract surface). If `.ignore` gains a
#     pattern, it must be added here too, or this gate silently stops checking
#     that tree.
#   - secret-named paths are excluded by ANY component, which is what rg's
#     `!*secret*` did: it prunes the directory, not just the file name.
# ripgrep is a dev-only tool in mise.toml and is deliberately absent from the CI
# image (apps/forgejo-runner/Containerfile), so a gate may only use what that
# image guarantees: grep, find, sed, awk, python3.
#
yaml_files() {
  find "$@" -type f -name '*.yaml' \
    -not -path '*/charts/*' \
    -not -path '*secret*' -not -path '*credential*' -not -path '*key*' \
    | sort
}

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
YAML_FILES="$(yaml_files apps infrastructure clusters)"
if [[ -z "$YAML_FILES" ]]; then
  echo "FAIL: no YAML files found under apps/ infrastructure/ clusters/" >&2
  exit 1
fi

REPO_KEYS="$(printf '%s\n' "$YAML_FILES" \
  | xargs grep -hoE -- '[A-Za-z0-9_.-]*(athanor\.io|metrics\.athanor\.local|app\.kubernetes\.io)/[a-z0-9-]+' \
  | grep -E '^(athanor\.io|metrics\.athanor\.local|app\.kubernetes\.io)/' \
  | sort -u)"

# --- Check 1: closed world ---
CHECK1_N=0
while IFS= read -r key; do
  [[ -z "$key" ]] && continue
  CHECK1_N=$((CHECK1_N + 1))
  if ! printf '%s\n' "$TAX_PARSED" | cut -d $'\x1f' -f1 | grep -qxF "$key"; then
    # `first hit` names the sorted-first matching path. It used to be whatever
    # ripgrep's traversal happened to reach first; grep is handed a sorted argv.
    # Deterministic, and only visible on failing input — but it is a change in a
    # message that existed before, so it is written down rather than assumed.
    first_hit="$(printf '%s\n' "$YAML_FILES" | xargs grep -nF -- "$key" | head -n 1 || true)"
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
TMPDIR_BATCH="$(mktemp -d)"
trap 'rm -rf "${TMPDIR_BATCH:-}"' EXIT

# Batched consumer scan (perf fix for the 99%-CPU single awk incident).
# Check 2 used to run 3 full-tree scans PER enforced key (11 keys => ~33
# passes, one single-thread `xargs awk` over ~500 YAMLs). Now: 3 scans total
# over the tree, then cheap per-key filtering of the small result files.
# Semantics are unchanged: each batch file is a superset of the per-key
# matches, and consumer_hits() re-applies the exact per-key predicate.
BAT_A="$TMPDIR_BATCH/hit_a_all.txt"
BAT_B="$TMPDIR_BATCH/hit_b_all.txt"
BAT_C="$TMPDIR_BATCH/hit_c_all.txt"
: > "$BAT_A"; : > "$BAT_B"; : > "$BAT_C"
if [[ -n "${ENFORCED_KEYS:-}" ]]; then
  LC_ALL=C printf '%s\n' "$ENFORCED_KEYS" | sed 's/^/namespace.labels./' > "$TMPDIR_BATCH/ns_patterns.txt"
  LC_ALL=C printf '%s\n' "$YAML_FILES" | LC_ALL=C xargs grep -nF -f "$TMPDIR_BATCH/ns_patterns.txt" > "$BAT_A" 2>/dev/null || true
  # Superset of every per-key hit_b: any `- key:` line qualifies, the exact
  # per-key regex is re-applied in consumer_hits().
  LC_ALL=C printf '%s\n' "$YAML_FILES" | LC_ALL=C xargs grep -nE -- '-\s*key:' > "$BAT_B" 2>/dev/null || true
  # Candidate files for the selector awk: must contain a selector-shape token
  # ([Ss]elector covers `selector:` and `*Selector`; endpointSelector files
  # stay in as a harmless superset, awk still excludes them) AND one of the
  # enforced keys (literal). A file lacking either can never emit a hit.
  LC_ALL=C printf '%s\n' "$YAML_FILES" \
    | LC_ALL=C xargs grep -lE -- 'toEndpoints|fromEndpoints|allowedRoutes|[Ss]elector' 2>/dev/null \
    | LC_ALL=C xargs grep -lF -f <(LC_ALL=C printf '%s\n' "$ENFORCED_KEYS") 2>/dev/null > "$TMPDIR_BATCH/cand.txt" || true
  if [[ -s "$TMPDIR_BATCH/cand.txt" ]]; then
    ENFORCED_NL="$(printf '%s' "$ENFORCED_KEYS")"
    LC_ALL=C xargs -a "$TMPDIR_BATCH/cand.txt" awk -v KEYS="$ENFORCED_NL" '
      BEGIN { n = split(KEYS, arr, "\n") }
      FNR == 1 { top = 0 }
      /^---([[:space:]]|$)/ { top = 0; next }
      /^[[:space:]]*#/ { next }
      {
        line = $0
        if (match(line, /[A-Za-z0-9_.\/-]+:[[:space:]]*(#.*)?$/)) {
          kstart = RSTART
          hdr = substr(line, RSTART, RLENGTH)
          sub(/:[[:space:]]*(#.*)?$/, "", hdr)
          m = split(hdr, parts, /[[:space:]-]/)
          hdr = parts[m]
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
        if (in_cons && !has_ep) {
          for (j = 1; j <= n; j++) {
            if (index(line, arr[j])) print arr[j] "\x1f" FILENAME ":" FNR ":" line
          }
        }
      }
    ' > "$BAT_C" 2>/dev/null || true
  fi
fi

consumer_hits() {
  local key="$1" esc hit_a hit_b hit_c
  esc="$(printf '%s' "$key" | sed -e 's/\./\\./g')"
  hit_a="$(LC_ALL=C grep -F -- "namespace.labels.${key}" "$BAT_A" || true)"
  # hit_b is a latent-bug fix that rode on the rg→grep port, and it is written
  # down rather than left silent. At baseline this line was
  #   rg -n --no-heading -E -- "$pat" 2>/dev/null
  # and it NEVER RAN: ripgrep's -E means --encoding, not "extended", so it died
  # with `rg: error parsing flag -E: grep config error: unknown encoding: --`
  # and the 2>/dev/null hid the message — the same "a suppressed error becomes an
  # empty result" shape as the CI failure this port exists to fix. The `- key:`
  # consumer path was therefore dead code. `grep -nE` makes it live, which is
  # what this function's docstring above already documents as consumer form (b).
  hit_b="$(LC_ALL=C grep -E -- "-\s*key:\s*\S*${esc}([\"']|[[:space:]]|$)" "$BAT_B" || true)"
  hit_c="$(LC_ALL=C awk -F'\x1f' -v K="$key" '$1==K { sub(/^[^\x1f]*\x1f/, ""); print }' "$BAT_C" || true)"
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
BAT_R="$TMPDIR_BATCH/retired_all.txt"
: > "$BAT_R"
if [[ -n "${RETIRED_ROWS:-}" ]]; then
  RET_ALT="$(printf '%s\n' "$RETIRED_ROWS" | cut -d $'\x1f' -f1 | sed -e 's/\./\\./g' | LC_ALL=C sort -u | paste -sd '|' -)"
  if [[ -n "$RET_ALT" ]]; then
    LC_ALL=C printf '%s\n' "$YAML_FILES" | LC_ALL=C xargs grep -nE -- "(${RET_ALT})([^A-Za-z0-9_-]|$)" > "$BAT_R" 2>/dev/null || true
  fi
fi
retired_hits() {
  local key="$1" qual="$2" pat
  if [[ -n "$qual" ]]; then
    esc="$(printf '%s' "$key" | sed -e 's/\./\\./g')"
    pat="${esc}[\"']?[[:space:]]*:[[:space:]]*[\"']?${qual}([^A-Za-z0-9_-]|\$)"
    LC_ALL=C grep -E -- "$pat" "$BAT_R" || true
  else
    LC_ALL=C grep -E -- "$(printf '%s' "$key" | sed -e 's/\./\\./g')([^A-Za-z0-9_-]|\$)" "$BAT_R" || true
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
  if ! grep -qF -- "athanor.io/network-zone" "$f"; then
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
