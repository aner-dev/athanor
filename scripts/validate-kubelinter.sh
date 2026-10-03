#!/bin/bash
set -euo pipefail

# Policy layer (pilot, report-only): kube-linter best-practice signal.
# Odd task: odd/tasks/kubelinter-policy-pilot.md (phase A). kubeconform stays
# the authoritative gate; this harness is SIGNAL, never gate — it ALWAYS exits 0,
# including findings and missing tooling (degrades to SKIP with reason).
#
# Input = raw manifests + vendored charts ONLY (NOT the kustomize bundle,
# NOT HelmRelease CRs as workloads). Rationale:
# - Raw manifests (apps clusters infrastructure, pruning */charts/* and
#   */templates/*) are linted directly: `kube-linter lint <file...>`.
# - Vendored chart dirs found via `find ... -type d -name charts` are linted
#   via kube-linter native Helm support (`kube-linter lint <chart-dir>`
#   renders Helm itself). Do NOT use `fd -t d '^charts$'` — the anchored
#   pattern returns empty.
# - HelmRelease CRs are OPAQUE to workload linting (pod specs live inside
#   charts, rendered server-side by Flux); linting them would only produce
#   sorted-keys noise on the CR envelope, never workload signal. Exclusion is
#   by anchored document kind (`^[[:space:]]*kind: HelmRelease`), NOT by
#   filename and NOT by substring: Alert/Provider manifests reference
#   `- kind: HelmRelease` inside eventSources lists and must still lint.
# - kustomization.yaml files are build descriptors, not manifests: counted
#   as SKIP, never linted.
# - Files whose kinds kube-linter has no checks for (Gateway API routes,
#   monitors, ExternalSecrets, ...) lint clean and count as PASS. PASS means
#   "no findings", not "fully covered".
#
# Never pipes to apply. No --dry-run here (layer 6, server-side).
#
# Usage:
#   scripts/validate-kubelinter.sh [dir...]
#   No args = lint apps clusters infrastructure.
#   With args = lint only those dirs.
#
# Requires: kube-linter on PATH (mise toolchain, 0.8.3). Missing -> SKIP, exit 0.

if [ $# -eq 0 ]; then set -- apps clusters infrastructure; fi
ROOTS=("$@")

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

CONFIG=".kube-linter.yaml"

if ! command -v kube-linter &>/dev/null; then
  echo "SKIP: kube-linter is not installed (mise.toml pins kube-linter 0.8.3)."
  exit 0
fi

CONFIG_ARGS=()
if [ -f "$CONFIG" ]; then
  CONFIG_ARGS=(--config "$CONFIG")
else
  echo "WARN: $CONFIG not found, running with kube-linter defaults" >&2
fi

echo "kube-linter $(kube-linter version 2>/dev/null || echo unknown) (config: ${CONFIG:-defaults})"

# Phase 0: collect raw manifests. Prune vendored charts/templates (linted
# separately via native Helm support); skip kustomization.yaml build
# descriptors and HelmRelease-kind files (opaque to workload linting).
RAW_FILES=()
SKIP_HELMRELEASE=0
SKIP_KUSTOMIZATION=0
while IFS= read -r -d '' f; do
  base="$(basename "$f")"
  if [ "$base" = "kustomization.yaml" ]; then
    SKIP_KUSTOMIZATION=$((SKIP_KUSTOMIZATION + 1))
    continue
  fi
  if grep -qE '^[[:space:]]*kind:[[:space:]]+HelmRelease([[:space:]]|$|#)' "$f" 2>/dev/null; then
    echo "SKIP (HelmRelease CR, opaque to workload linting): $f"
    SKIP_HELMRELEASE=$((SKIP_HELMRELEASE + 1))
    continue
  fi
  RAW_FILES+=("$f")
done < <(find "${ROOTS[@]}" -path '*/charts/*' -prune -o -path '*/templates/*' -prune -o -type f \( -name '*.yaml' -o -name '*.yml' \) -print0 2>/dev/null)

# Vendored charts: each `charts` dir holds versioned chart subdirs
# (e.g. charts/cilium-1.19.1); lint each child via native Helm rendering.
CHART_DIRS=()
while IFS= read -r -d '' chartsdir; do
  for child in "$chartsdir"/*/; do
    [ -d "$child" ] || continue
    CHART_DIRS+=("${child%/}")
  done
done < <(find "${ROOTS[@]}" -type d -name charts -print0 2>/dev/null)

echo "Raw manifests: ${#RAW_FILES[@]} files | Vendored charts: ${#CHART_DIRS[@]} dirs"
if [ "${#RAW_FILES[@]}" -eq 0 ] && [ "${#CHART_DIRS[@]}" -eq 0 ]; then
  echo "SKIP: no lintable inputs under: $*"
  exit 0
fi

REPORT="$(mktemp)"
trap 'rm -f "$REPORT"' EXIT

# Phase 1: single invocation per input class. Report-only: lint exit code is
# signal, never gate. Capture it without tripping `set -e`.
LINT_RC=0
if [ "${#RAW_FILES[@]}" -gt 0 ]; then
  kube-linter lint "${CONFIG_ARGS[@]}" "${RAW_FILES[@]}" > "$REPORT" 2>&1 || LINT_RC=$?
fi
CHART_RC=0
for chart in "${CHART_DIRS[@]}"; do
  echo "Chart: $chart"
  kube-linter lint "${CONFIG_ARGS[@]}" "$chart" >> "$REPORT" 2>&1 || CHART_RC=$?
done
[ "$CHART_RC" -ne 0 ] && LINT_RC=1

cat "$REPORT"

# Phase 2: attribute findings per file. kube-linter plain output carries
# per-file attribution (`<path>: (object...) ... (check: ...)`); group the
# failing paths without re-running the linter.
echo "---"
FAIL_FILES=()
while IFS= read -r f; do
  [ -n "$f" ] && FAIL_FILES+=("$f")
done < <(grep -Eo '^[^ ]+\.ya?ml' "$REPORT" 2>/dev/null | sort -u || true)
for f in "${FAIL_FILES[@]}"; do
  echo "FAIL: ${f#"${REPO_ROOT}/"}"
done

PASS=$(( ${#RAW_FILES[@]} + ${#CHART_DIRS[@]} - ${#FAIL_FILES[@]} ))
echo "---"
if [ "$LINT_RC" -eq 0 ]; then
  echo "kube-linter: CLEAN (validator exit 0)"
else
  echo "kube-linter: FINDINGS (validator exit 1) — signal only, not a gate"
fi
echo "PASS (clean): $PASS | FAIL (findings): ${#FAIL_FILES[@]} | SKIP (HelmRelease): $SKIP_HELMRELEASE | SKIP (kustomization.yaml): $SKIP_KUSTOMIZATION | charts linted: ${#CHART_DIRS[@]}"

# Report-only harness: always exit 0.
exit 0
