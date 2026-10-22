#!/bin/bash
set -euo pipefail

# Layer 2+3 validation, SCOPED to the directories this branch actually changed.
# Local fail-fast twin of the CI `render` + `schema` GATE jobs, which run the
# full tree.
#
# Why scoped and not full: this repo follows the scoped-gate doctrine
# (docs/guides/testing-and-validation.md) — the merge question is "did I add
# ZERO new failures vs baseline", never "is the whole tree green". The baseline
# is green as of the known-red closure (#107), so this hook is now a fail-fast
# subset of CI's full run: it answers in seconds what CI answers
# authoritatively. The doctrine still holds if the base goes red again, and
# scoping is what keeps the hook usable in that state — a hook that can never
# pass is a hook everyone learns to bypass.
#
# Usage:
#   scripts/validate-changed.sh [base]
#   base defaults to $BASE, then forgejo/main. Compares base against the
#   WORKING TREE, so committed and uncommitted work are both covered.
#   Exit 0 when the branch changes no manifest scope (e.g. a docs-only branch).

BASE="${1:-${BASE:-forgejo/main}}"
ROOTS=(apps clusters infrastructure)

if ! git rev-parse --verify --quiet "${BASE}^{commit}" >/dev/null; then
  echo "Error: base '${BASE}' does not resolve to a commit." >&2
  echo "Hint: git fetch forgejo, then pass a ref such as forgejo/main." >&2
  exit 2
fi

# Manifest candidates only: kustomize rendering is driven by YAML/JSON. A
# docs-only or tooling-only branch reaches the early exit below. Untracked
# files are included deliberately — a brand-new manifest mid-work is the most
# common case a bare `git diff` would miss.
mapfile -t CHANGED < <({
  git diff --name-only "$BASE" -- '*.yaml' '*.yml' '*.json'
  git ls-files --others --exclude-standard -- '*.yaml' '*.yml' '*.json'
} 2>/dev/null | sort -u)

if [ "${#CHANGED[@]}" -eq 0 ]; then
  echo "No manifest changed vs ${BASE} — L2/L3 have nothing to prove on this branch."
  exit 0
fi

# Map each changed manifest to the nearest ancestor holding a kustomization.yaml,
# bounded by the validation roots. A file outside every root is not manifest
# scope (schemas/, docs/, mirrors/).
declare -A SCOPE=()
for f in "${CHANGED[@]}"; do
  root_hit=""
  for r in "${ROOTS[@]}"; do
    if [[ "$f" == "$r"/* ]]; then root_hit="$r"; break; fi
  done
  [ -n "$root_hit" ] || continue
  d="$(dirname "$f")"
  while :; do
    if [ -f "$d/kustomization.yaml" ]; then SCOPE["$d"]=1; break; fi
    [ "$d" = "$root_hit" ] && break
    d="$(dirname "$d")"
  done
done

if [ "${#SCOPE[@]}" -eq 0 ]; then
  echo "Changed manifests touch no kustomization scope vs ${BASE} — nothing to prove."
  exit 0
fi

mapfile -t DIRS < <(printf '%s\n' "${!SCOPE[@]}" | sort)
echo "Scoped L2+L3 over ${#DIRS[@]} directory(ies) vs ${BASE}:"
printf '  %s\n' "${DIRS[@]}"

status=0
scripts/validate-kustomize.sh "${DIRS[@]}" || status=1
scripts/validate-kubeconform.sh "${DIRS[@]}" || status=1

if [ "$status" -eq 0 ]; then
  echo "Scoped L2+L3 PASS — zero failures in the scopes this branch changes."
else
  echo "Scoped L2+L3 FAIL — at least one changed scope fails. Compare against the base before blaming the branch (scoped-gate doctrine)." >&2
fi
exit "$status"
