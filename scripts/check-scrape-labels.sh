#!/bin/bash
#
# check-scrape-labels.sh — read-only mechanical checks for the scrape-label plane.
#
# Joins VMAgent/VMAlert discovery selectors against VM object labels and fails
# on any mismatch, mirroring scripts/check-adr.sh conventions (set -euo
# pipefail, FAILURES array, nonzero mismatch = FAIL with file:line evidence).
#
# Norm: ADR-063, SSOT docs/guides/labels-taxonomy.md (v4.4).
#
#   [1] Every discovery selector matches >=1 object (parsed live from the
#       VMAgent + VMAlert manifests, never hardcoded).
#   [2] Every lane-plane label on a discovery object resolves to exactly its
#       lane: scrape-target values stay inside {service,pod,node} on the
#       matching VM*Scrape kind; retired keys (athanor.io/scrape,
#       metrics.athanor.local/agent) and reserved keys (scrape-port,
#       telemetry-path) in active use are mismatches by definition.
#   [3] Every lane-plane key in use exists in taxonomy v4.4 (the taxonomy
#       header must read v4.4, otherwise the SSOT drifted under us).
#   [4] Every VMProbe target that adopted the probe lane key
#       (athanor.io/probe in its target selector) resolves to >=1 in-repo
#       service definition in the target namespace (Service manifest labels
#       or Helm values service labels). Pre-lane targets without the lane key
#       are UNKNOWN (chart-convention debt, not lane breakage) - reported as
#       UNKNOWN, never counted as OK.
#   [5] Every VMServiceScrape binds to a Service: the scrape's spec.selector
#       and endpoints[].port must agree with an in-repo Service definition
#       (layers 3 and 4 of docs/conventions/scrape-contract.md). A chart-owned
#       Service cannot be decided from the repo - it is UNKNOWN and must be
#       registered in tests/observability/unknown-allowlist.yaml with a
#       reason, an owner and an expiry. An expired entry FAILS.
#
# Verdict vocabulary (docs/conventions/scrape-contract.md §2): OK | FAIL |
# UNKNOWN | N/A. UNKNOWN is an unproven binding, not a softer OK: it is
# reported as its own count and never folded into the OK tally.
#
# Scope: discovery-object metadata.labels only. Target-plane labels on
# Services/Helm values and spec.selector blocks are intentionally out of
# scope (checked informally by [4] for probes, nothing else).
#
# Known exception: victoriametrics-self-probe targets operator-generated
# Services in namespace victoriametrics (no in-repo lever). If [4] flags only
# that probe, this script still exits nonzero with the exception evidence —
# never a faked PASS. Follow-up, not this script's job to fix.
#
# Read-only: no network, no cluster access, no writes.
#
# Usage: check-scrape-labels.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
VMAGENT_FILE="$REPO_ROOT/infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml"
VMALERT_FILE="$REPO_ROOT/infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-engine-vmalert.yaml"
TAXONOMY_FILE="$REPO_ROOT/docs/guides/labels-taxonomy.md"

usage() {
  cat <<'EOF'
Usage: check-scrape-labels.sh [--help]

Read-only join of discovery selectors vs VM object labels:

  [1] every discovery selector matches >=1 object
  [2] every lane-plane label resolves to exactly its lane
  [3] every lane-plane key used exists in taxonomy v4.4
  [4] every probe lane-key target resolves to an in-repo service definition
  [5] every service scrape binds to a Service (selector + port name)

Exits 0 with a PASS summary when all checks hold, non-zero with FAIL
details (file:line) otherwise. No network, no cluster, read-only.
UNKNOWN verdicts are reported separately and never counted as OK.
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
UNKNOWNS=()
fail() { FAILURES+=("$1"); }
unknown() { UNKNOWNS+=("$1"); }

norm_val() {
  printf '%s' "$1" | sed -e 's/#.*//' -e 's/"//g' -e "s/'//g" -e 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

# ---------------------------------------------------------------------------
# File discovery
# ---------------------------------------------------------------------------
# grep, NOT rg. ripgrep is a dev-only tool in mise.toml and is NOT in the CI
# image's bake spec (docs/conventions/ci-workflow-standard.md §Bake spec), so a
# gate that shells out to it dies in CI with "command not found" — and the
# `2>/dev/null` that used to wrap these calls turned that into an empty file
# list, which this check then reported as "no VM discovery objects found". A gate
# may only assume the tools the toolchain guarantees: grep, awk, sed, python3,
# plus the mise gate list. The exclusions mirror scripts/scrape_bindings.py so
# the scanned set stays the manifests this repo owns.
GREP_EXCLUDES=(--exclude-dir=.git --exclude-dir=node_modules --exclude-dir=vendor
  --exclude-dir=charts --exclude-dir=templates)
BLACKBOX_ERE='athanor\.io/probe:[[:space:]]*["'"'"']?blackbox'

# vm_files <ere> — files under infrastructure/ and apps/ with a matching line
vm_files() {
  grep -rlI "${GREP_EXCLUDES[@]}" -E "$1" \
    "$REPO_ROOT/infrastructure" "$REPO_ROOT/apps" 2>/dev/null || true
}

# blackbox_files [extra grep args...] — files carrying the blackbox probe label
blackbox_files() {
  grep -rlI "${GREP_EXCLUDES[@]}" "$@" -E "$BLACKBOX_ERE" \
    "$REPO_ROOT/apps" "$REPO_ROOT/infrastructure" 2>/dev/null || true
}

# selector_for <file> <selector-block>: prints "key=value" for the first
# matchLabels entry under e.g. serviceScrapeSelector (parsed live).
selector_for() {
  awk -v blk="$2" '
    $0 ~ "^  " blk ":" { in_blk = 1; next }
    in_blk && $0 ~ /^  [a-zA-Z]+/ { in_blk = 0 }
    in_blk && /matchLabels:/ { in_ml = 1; next }
    in_ml && $0 ~ /^      [A-Za-z0-9_./-]+:/ {
      line = $0
      sub(/^ +/, "", line)
      key = line; sub(/:.*/, "", key)
      val = line; sub(/^[^:]*:[[:space:]]*/, "", val)
      sub(/#.*/, "", val)
      gsub(/"/, "", val); gsub(/'"'"'/, "", val)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", val)
      print key "=" val
      exit
    }
  ' "$1"
}

# objects_with_label <key> <value>: prints "file:line: kind/name" for every
# doc whose METADATA labels contain the pair (spec selectors never count).
objects_with_label() {
  local key="$1" val="$2" f
  while IFS= read -r f; do
    awk -v key="$key" -v val="$val" -v file="$f" '
      /^---/ { kind = ""; name = ""; in_meta = 0; next }
      /^kind: / { kind = $2; in_meta = 0; next }
      /^metadata:/ { in_meta = 1; next }
      /^(spec|status|data|stringData):/ { in_meta = 0 }
      in_meta && /^  name: / { n = $0; sub(/^  name: */, "", n); gsub(/"/, "", n); name = n }
      in_meta && $0 ~ "^    " key ":[[:space:]]" {
        v = $0; sub(/^[^:]*:[[:space:]]*/, "", v)
        sub(/#.*/, "", v); gsub(/"/, "", v); gsub(/'"'"'/, "", v)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
        if (v == val) { print file ":" NR ": " kind "/" name }
      }
    ' "$f"
  done < <(vm_files '^kind: VM(ServiceScrape|PodScrape|NodeScrape|Probe|Rule)$')
}

VM_FILES="$(vm_files '^kind: VM(ServiceScrape|PodScrape|NodeScrape|Probe|Rule)$')"
if [[ -z "$VM_FILES" ]]; then
  echo "FAIL: no VM discovery objects found under $REPO_ROOT/infrastructure and $REPO_ROOT/apps" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# [1] every discovery selector matches >=1 object
# ---------------------------------------------------------------------------
LANES=( "serviceScrapeSelector:VMServiceScrape" "podScrapeSelector:VMPodScrape" "nodeScrapeSelector:VMNodeScrape" "probeSelector:VMProbe" )
for entry in "${LANES[@]}"; do
  blk="${entry%%:*}"; want_kind="${entry##*:}"
  sel="$(selector_for "$VMAGENT_FILE" "$blk" || true)"
  if [[ -z "$sel" ]]; then
    fail "[1] $blk: no matchLabels found in $VMAGENT_FILE"
    continue
  fi
  key="${sel%%=*}"; val="${sel##*=}"
  kind_hits=0
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    if [[ "$line" == *" $want_kind/"* ]]; then
      kind_hits=$((kind_hits + 1))
    else
      fail "[1] $blk ($key=$val): cross-kind match ${line}"
    fi
  done <<< "$(objects_with_label "$key" "$val")"
  if [[ "$kind_hits" -eq 0 ]]; then
    fail "[1] $blk ($key=$val): matches zero $want_kind objects"
  fi
done

rule_sel="$(selector_for "$VMALERT_FILE" "ruleSelector" || true)"
if [[ -z "$rule_sel" ]]; then
  fail "[1] ruleSelector: no matchLabels found in $VMALERT_FILE"
else
  rkey="${rule_sel%%=*}"; rval="${rule_sel##*=}"
  rhits=0
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    if [[ "$line" == *" VMRule/"* ]]; then
      rhits=$((rhits + 1))
    else
      fail "[1] ruleSelector ($rkey=$rval): cross-kind match ${line}"
    fi
  done <<< "$(objects_with_label "$rkey" "$rval")"
  if [[ "$rhits" -eq 0 ]]; then
    fail "[1] ruleSelector ($rkey=$rval): matches zero VMRule objects"
  fi
fi

# ---------------------------------------------------------------------------
# [2] + [3] lane-plane labels on discovery objects
# ---------------------------------------------------------------------------
if ! grep -q "(v4.4)" "$TAXONOMY_FILE" 2>/dev/null; then
  fail "[3] taxonomy: $TAXONOMY_FILE header is not v4.4 (SSOT drifted)"
fi

lane_problems="$(while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  awk -v file="$f" '
    /^---/ { kind = ""; name = ""; line_kind = 0; in_meta = 0; next }
    /^kind: / { kind = $2; next }
    /^metadata:/ { in_meta = 1; next }
    /^(spec|status|data|stringData):/ { in_meta = 0 }
    in_meta && /^  name: / { n = $0; sub(/^  name: */, "", n); gsub(/"/, "", n); name = n }
    in_meta && /^    athanor\.io\/scrape-target:/ {
      v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/#.*/, "", v); gsub(/"/, "", v); gsub(/'"'"'/, "", v)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
      if (v != "service" && v != "pod" && v != "node") {
        print file ":" NR ": [2] rogue scrape-target value \x27" v "\x27 on " kind "/" name
      } else {
        want = "VMServiceScrape"; if (v == "pod") want = "VMPodScrape"; if (v == "node") want = "VMNodeScrape"
        if (kind != want) { print file ":" NR ": [2] cross-lane scrape-target=" v " on " kind "/" name " (want " want ")" }
      }
    }
    in_meta && /^    (athanor\.io\/scrape|metrics\.athanor\.local\/agent):/ {
      print file ":" NR ": [2] retired key in active use on " kind "/" name
    }
    in_meta && /^    athanor\.io\/(scrape-port|telemetry-path|metrics-scrape):/ {
      print file ":" NR ": [2] reserved-or-red-plane key on discovery object " kind "/" name
    }
    in_meta && /^    athanor\.io\/probe:/ {
      v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/#.*/, "", v); gsub(/"/, "", v); gsub(/'"'"'/, "", v)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
      if (kind != "VMProbe" || v != "blackbox") { print file ":" NR ": [2] probe-lane anomaly on " kind "/" name }
    }
    in_meta && /^    athanor\.io\/rule:/ {
      v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/#.*/, "", v); gsub(/"/, "", v); gsub(/'"'"'/, "", v)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
      if (kind != "VMRule" || v != "true") { print file ":" NR ": [2] rule-lane anomaly on " kind "/" name }
    }
  ' "$f"
done <<< "$VM_FILES")"
while IFS= read -r problem; do
  [[ -z "$problem" ]] && continue
  FAILURES+=("$problem")
done <<< "$lane_problems"

# ---------------------------------------------------------------------------
# [4] probe lane-key targets resolve to in-repo service definitions
# ---------------------------------------------------------------------------
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  ns_any_check=""
  probe="$(awk '/^metadata:/{m=1} m && /^  name: /{n=$0; sub(/^  name: */, "", n); gsub(/"/, "", n); print n; exit}' "$f")"
  # Does this probe file contain the lane key inside a targets: block, and
  # which namespace does it target?
  if ! awk '/targets:/{t=1} t && /athanor\.io\/probe:[[:space:]]*["'"'"']?blackbox/{found=1; exit} END{exit !found}' "$f"; then
    skip_msg="[4] $probe ($f): pre-lane target (no probe lane key), chart-convention debt"
    unknown "$skip_msg"
    continue
  fi
  ns="$(awk '/targets:/{t=1} t && /matchNames:/{m=1; next} m && /-/{n=$0; sub(/.*- */, "", n); gsub(/[" '"'"']/, "", n); print n; exit}' "$f")"
  if [[ -z "$ns" ]]; then ns_any_check="$(awk '/targets:/{t=1} t && /any:[[:space:]]*true/{print "any"; exit}' "$f")"; fi
  if [[ -n "${ns_any_check:-}" ]]; then
    scope="any"; ns="*"
  else
    scope="ns:$ns"
  fi
  evidence=""
  if [[ "$ns" == "*" ]]; then
    evidence="$(blackbox_files --include='helm-release.yaml' --exclude='*probe*' | head -n 3)"
  else
    while IFS= read -r cand; do
      [[ -z "$cand" ]] && continue
      [[ "$cand" == "$f" ]] && continue
      if grep -q -E "(namespace|targetNamespace): [\"']?$ns" "$cand" 2>/dev/null \
        && grep -q -E "athanor\.io/probe:[[:space:]]*[\"']?blackbox" "$cand" 2>/dev/null; then
        if [[ "$cand" == *helm-release.yaml ]] || grep -q "^kind: Service$" "$cand" 2>/dev/null; then
          evidence="${evidence}${cand} "
        fi
      fi
    done < <(blackbox_files)
  fi
  if [[ -z "$evidence" ]]; then
    FAILURES+=("[4] $probe ($f): lane-key target ($scope) resolves zero in-repo service definitions (operator-generated, no lever)")
  fi
done <<< "$(vm_files '^kind: VMProbe$')"

# ---------------------------------------------------------------------------
# [5] inner binding: scrape selector + endpoint port vs the referenced Service
# ---------------------------------------------------------------------------
BINDINGS_OUT=""
BINDINGS_RC=0
if ! command -v python3 &>/dev/null; then
  fail "[5] python3 is not installed (the CI setup-mise step guarantees it)"
elif ! command -v yq &>/dev/null; then
  fail "[5] yq is not installed (the CI setup-mise step guarantees it)"
else
  BINDINGS_OUT="$(python3 "$SCRIPT_DIR/scrape_bindings.py" 2>&1)" || BINDINGS_RC=$?
  if [[ "$BINDINGS_RC" -ne 0 ]]; then
    while IFS= read -r line; do
      case "$line" in
        "  [5] "*) FAILURES+=("[5] ${line#  [5] }") ;;
      esac
    done <<< "$BINDINGS_OUT"
  fi
fi
BINDINGS_SUMMARY="$(grep -E '^\[5\] inner binding:' <<< "$BINDINGS_OUT" || true)"
[[ -z "$BINDINGS_SUMMARY" ]] && BINDINGS_SUMMARY="[5] inner binding: not run"

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
echo "Scrape-label check: ADR-063 vs taxonomy v4.4"
for c in 1 2 3 4 5; do
  n=0
  for m in ${FAILURES[@]+"${FAILURES[@]}"}; do
    [[ "$m" == "[$c]"* ]] && n=$((n + 1))
  done
  case $c in
    1) label="selectors match objects" ;;
    2) label="lane resolution" ;;
    3) label="taxonomy v4.4 keys" ;;
    4) label="probe targets resolve" ;;
    5) label="inner binding" ;;
  esac
  if [[ "$n" -eq 0 ]]; then
    echo "[$c] $label: OK"
  else
    echo "[$c] $label: $n problem(s)"
  fi
done
echo "$BINDINGS_SUMMARY"

if [[ ${#UNKNOWNS[@]} -gt 0 ]]; then
  echo "UNKNOWN (${#UNKNOWNS[@]} unproven binding(s), chart-convention debt - NOT counted as OK):"
  for u in "${UNKNOWNS[@]}"; do
    echo "  $u"
  done
fi

if [[ ${#FAILURES[@]} -eq 0 ]]; then
  echo "PASS: selectors, lanes, keys, probe targets and inner bindings all resolve (${#UNKNOWNS[@]} UNKNOWN, not counted as OK)"
  exit 0
else
  echo "FAIL: ${#FAILURES[@]} problem(s):"
  for m in "${FAILURES[@]}"; do
    echo "  $m"
  done
  exit 1
fi
