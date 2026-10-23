#!/bin/bash
#
# check-namespaces.sh — read-only verifier for
# docs/guides/namespace-label-contract.md (§6 spec).
#
#   1. Zone enum — every namespace.yaml declares athanor.io/network-zone
#      with a value from the locked enum {apps, infra, storage, observability}.
#   2. Capability allowlist — every athanor.io/* key in a namespace labels:
#      block belongs to the §2 allowlist or the §3 non-capability set
#      (typo guard — the cluster fails closed and silent on `s3-cliet`).
#   3. Cross-reference both directions:
#      (a) every long-form selector key (namespace.labels.<key>) used in a
#          CNP/CCNP exists on at least one namespace (dead-selector FAIL);
#      (b) every declared capability label is consumed somewhere
#          (orphan WARNING only).
#   4. Reject the non-canonical `io.kubernetes.pod.namespace.labels.*`
#      variant — canonical long form is `io.cilium.k8s.namespace.labels.*`,
#      canonical short form is `k8s:io.kubernetes.pod.namespace`.
#   5. Reject bare short-form `io.kubernetes.pod.namespace:` without `k8s:`
#      prefix — canonical is `k8s:io.kubernetes.pod.namespace` (docs/adr/
#      excluded, full-line comments excluded).
#
# Scope: apps/ + infrastructure/, *.yaml only, secret-named files excluded
# (names only, never values). Vendored Helm charts (any `charts/` directory,
# per the repo `.ignore`) are out of scope. Labels blocks only — annotations
# are out of scope. Read-only: no network, no cluster access, no writes.
#
# Usage: check-namespaces.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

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
Usage: check-namespaces.sh [--help]

Run read-only namespace-label contract checks over apps/ + infrastructure/
(*.yaml, secret-named files excluded) against
docs/guides/namespace-label-contract.md §6:

  1. network-zone declared with a locked-enum value
  2. namespace athanor.io/* keys in the §2/§3 allowlist (typo guard)
  3. long-form selectors resolve to a live namespace (dead = FAIL);
     declared capability labels are consumed (orphan = warning)
  4. non-canonical io.kubernetes.pod.namespace.labels.* rejected
  5. bare io.kubernetes.pod.namespace without k8s: prefix rejected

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
WARNINGS=()
fail() { FAILURES+=("$1"); }
warn() { WARNINGS+=("$1"); }

# §2 capability inventory + §3 athanor.io non-capability set.
CAPABILITY="athanor.io/network-zone athanor.io/s3-client athanor.io/gateway athanor.io/metrics-scrape"
NONCAP_ATHANOR="athanor.io/environment athanor.io/owner athanor.io/criticality athanor.io/role athanor.io/component athanor.io/layer"
ZONE_ENUM="apps infra storage observability"

YAML_FILES="$(yaml_files apps infrastructure)"
if [[ -z "$YAML_FILES" ]]; then
  echo "FAIL: no YAML files found under apps/ infrastructure/" >&2
  exit 1
fi

NS_FILES="$(printf '%s\n' "$YAML_FILES" | grep -E '(^|/)namespace\.yaml$' || true)"
if [[ -z "$NS_FILES" ]]; then
  echo "FAIL: no namespace.yaml files found" >&2
  exit 1
fi

# Print "file:lineno:key=value" for entries inside the top-level labels:
# block of a namespace.yaml (annotations excluded, comments skipped).
ns_label_entries() {
  local f="$1"
  awk -v F="$f" '
    FNR == 1 { inlabels = 0 }
    /^[[:space:]]*labels:[[:space:]]*(#.*)?$/ { inlabels = 1; next }
    /^[[:space:]]*annotations:/ { inlabels = 0; next }
    /^[^[:space:]#]/ { inlabels = 0; next }
    inlabels && /^[[:space:]]*#/ { next }
    inlabels && /^[[:space:]]*[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+[[:space:]]*:/ {
      line = $0
      sub(/^[[:space:]]+/, "", line)
      key = line; sub(/:.*$/, "", key)
      val = line; sub(/^[^:]*:[[:space:]]*/, "", val)
      sub(/[[:space:]]*#.*$/, "", val)
      gsub(/["'\'']/,"", val)
      sub(/^[[:space:]]+/, "", val); sub(/[[:space:]]+$/, "", val)
      print F ":" FNR ":" key "=" val
    }
  ' "$f"
}

# --- Check 1: zone declared with locked-enum value ---
NS_N=0
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  NS_N=$((NS_N + 1))
  zone="$(ns_label_entries "$f" | grep -E ':athanor\.io/network-zone=' | head -n 1 || true)"
  if [[ -z "$zone" ]]; then
    fail "[1] missing-zone: $f declares no athanor.io/network-zone"
    continue
  fi
  val="${zone##*=}"
  ok=0
  for z in $ZONE_ENUM; do [[ "$val" == "$z" ]] && ok=1; done
  if [[ "$ok" -eq 0 ]]; then
    fail "[1] bad-zone: $f declares network-zone='$val' (locked enum: $ZONE_ENUM)"
  fi
done <<< "$NS_FILES"

# --- Check 2: namespace athanor.io/* keys in §2/§3 allowlist ---
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  while IFS= read -r entry; do
    [[ -z "$entry" ]] && continue
    key="$(printf '%s' "$entry" | sed -e 's/^[^:]*:[^:]*://' -e 's/=.*//')"
    case "$key" in
      athanor.io/*) ;;
      *) continue ;; # §3 machinery/admission/automatic domains pass through
    esac
    ok=0
    for a in $CAPABILITY $NONCAP_ATHANOR; do [[ "$key" == "$a" ]] && ok=1; done
    if [[ "$ok" -eq 0 ]]; then
      fail "[2] unknown-label: $entry not in contract §2/§3 (typo?)"
    fi
  done <<< "$(ns_label_entries "$f")"
done <<< "$NS_FILES"

# Declared capability set (for orphan check 3b).
DECLARED_CAPS="$(while IFS= read -r f; do [[ -z "$f" ]] && continue; ns_label_entries "$f"; done <<< "$NS_FILES" | sed -e 's/^[^:]*:[^:]*://' -e 's/=.*//' | sort -u)"

# --- Check 3a: long-form selector keys resolve to a live namespace ---
# Automatic Kubernetes labels are mirrored by Cilium without declaration.
LONG_KEYS="$(printf '%s\n' "$YAML_FILES" \
  | xargs grep -hoE -- 'namespace\.labels\.[A-Za-z0-9_./-]+' \
  | sed -e 's/^namespace\.labels\.//' | sort -u || true)"
CHECK3A_N=0
while IFS= read -r key; do
  [[ -z "$key" ]] && continue
  case "$key" in
    kubernetes.io/*) continue ;; # automatic, always present
  esac
  CHECK3A_N=$((CHECK3A_N + 1))
  found=0
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    if ns_label_entries "$f" | sed -e 's/^[^:]*:[^:]*://' -e 's/=.*//' | grep -qxF "$key"; then
      found=1; break
    fi
  done <<< "$NS_FILES"
  if [[ "$found" -eq 0 ]]; then
    # `first hit` names the sorted-first matching path. It used to be whatever
    # ripgrep's traversal happened to reach first; grep is handed a sorted argv.
    # Deterministic, and only visible on failing input — but it is a change in a
    # message that existed before, so it is written down rather than assumed.
    first_hit="$(printf '%s\n' "$YAML_FILES" | xargs grep -nF -- "namespace.labels.${key}" | head -n 1 || true)"
    fail "[3] dead-selector: namespace.labels.${key} matches no namespace (first hit: ${first_hit:-?})"
  fi
done <<< "$LONG_KEYS"

# --- Check 3b: declared capability labels are consumed (warning only) ---
while IFS= read -r cap; do
  [[ -z "$cap" ]] && continue
  is_cap=0
  for a in $CAPABILITY; do [[ "$cap" == "$a" ]] && is_cap=1; done
  [[ "$is_cap" -eq 0 ]] && continue
  consumed=0
  if printf '%s\n' "$YAML_FILES" | xargs grep -qF -- "namespace.labels.${cap}"; then
    consumed=1
  elif [[ "$cap" == "athanor.io/gateway" ]] && printf '%s\n' "$YAML_FILES" | xargs grep -qE --exclude=namespace.yaml -- 'athanor\.io/gateway'; then
    consumed=1 # Gateway allowedRoutes namespaceSelector plane
  fi
  if [[ "$consumed" -eq 0 ]]; then
    warn "[3] orphan-capability: $cap declared on a namespace but consumed nowhere"
  fi
done <<< "$DECLARED_CAPS"

# --- Check 4: reject non-canonical variant ---
# Comment mentions don't count (docs legitimately name the forbidden form):
# a hit is real only if the variant survives comment stripping.
BAD_VARIANT="io.kubernetes.pod.namespace.labels."
BAD_HITS="$(printf '%s\n' "$YAML_FILES" | xargs grep -nF -- "$BAD_VARIANT" || true)"
if [[ -n "$BAD_HITS" ]]; then
  while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    file="${hit%%:*}"; rest="${hit#*:}"; lineno="${rest%%:*}"
    line="$(sed -n "${lineno}p" "$file" 2>/dev/null || true)"
    code="${line%%#*}" # strip trailing comment (keys/values never contain #)
    if [[ "$code" == *"$BAD_VARIANT"* ]]; then
      fail "[4] non-canonical: $hit (use io.cilium.k8s.namespace.labels.* or k8s:io.kubernetes.pod.namespace)"
    fi
  done <<< "$BAD_HITS"
fi

# --- Check 5: reject bare short-form without k8s: prefix ---
# Mirrors check 4's comment-stripping pattern: a hit is real only if the bare
# key survives comment stripping and is not the canonical k8s:-prefixed form.
# docs/adr/ excluded (ADRs legitimately quote both forms), full-line comments
# excluded.
BARE_HITS="$(printf '%s\n' "$YAML_FILES" | xargs grep -nP -- '(?<!k8s:)io\.kubernetes\.pod\.namespace\s*:' || true)"
if [[ -n "$BARE_HITS" ]]; then
  while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    file="${hit%%:*}"; rest="${hit#*:}"; lineno="${rest%%:*}"
    case "$file" in docs/adr/*) continue ;; esac
    line="$(sed -n "${lineno}p" "$file" 2>/dev/null || true)"
    if [[ "$line" =~ ^[[:space:]]*# ]]; then continue; fi
    code="${line%%#*}" # strip trailing comment (keys/values never contain #)
    if printf '%s' "$code" | grep -qP -- '(?<!k8s:)io\.kubernetes\.pod\.namespace\s*:'; then
      fail "[5] bare-short-form: $hit (use k8s:io.kubernetes.pod.namespace)"
    fi
  done <<< "$BARE_HITS"
fi

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
echo "Namespace-label check: $NS_N namespace.yaml files, $CHECK3A_N long-form selector keys"
for c in 1 2 3 4 5; do
  n=0
  for m in "${FAILURES[@]}"; do
    [[ "$m" == "[$c]"* ]] && n=$((n + 1))
  done
  case $c in
    1) label="zone enum" ;;
    2) label="capability allowlist" ;;
    3) label="selector cross-reference" ;;
    4) label="canonical long/short forms" ;;
    5) label="k8s: short-form prefix" ;;
  esac
  if [[ "$n" -eq 0 ]]; then
    echo "[$c] $label: OK"
  else
    echo "[$c] $label: $n problem(s)"
  fi
done

if [[ ${#WARNINGS[@]} -gt 0 ]]; then
  echo "Warnings (${#WARNINGS[@]}):"
  for w in "${WARNINGS[@]}"; do
    echo "  $w"
  done
fi

if [[ ${#FAILURES[@]} -eq 0 ]]; then
  echo "PASS: namespace-label contract holds ($NS_N namespaces)"
  exit 0
else
  echo "FAIL: ${#FAILURES[@]} problem(s):"
  for m in "${FAILURES[@]}"; do
    echo "  $m"
  done
  exit 1
fi
