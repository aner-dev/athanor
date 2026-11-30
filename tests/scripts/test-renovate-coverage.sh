#!/usr/bin/env bash
# test-renovate-coverage.sh — offline coverage assertions for renovate.json.
#
# Runs entirely on the workstation: no cluster, no Renovate scan, no vault.
# Proves three things the bot cannot prove until a live scan:
#   1. renovate.json is valid for the pinned Renovate (validator via npx).
#   2. The `flux` manager's managerFilePatterns actually match every real
#      HelmRelease / OCIRepository file in the tracked tree — the 69
#      helm-release*.yaml + ~12 repository-oci.yaml the old config never saw.
#   3. No first-party `registry.athanor.local` image line falls inside the
#      paths Renovate scans (Flux image-automation owns those — dedup policy).
#
# Usage:
#   bash tests/scripts/test-renovate-coverage.sh
#   TREE_REF=forgejo/main bash tests/scripts/test-renovate-coverage.sh
#   VALIDATOR=false bash tests/scripts/test-renovate-coverage.sh  # offline-only
#
# Exit: 0 all assertions pass; 1 any assertion failed; 2 prerequisite missing.

set -uo pipefail

repo="$(cd -- "${BASH_SOURCE[0]%/*}/../.." && pwd)"
cd "$repo" || exit 2
TREE_REF="${TREE_REF:-HEAD}"
VALIDATOR="${VALIDATOR:-true}"
fail=0
pass=0

check() {
  local desc="$1" rc="$2"
  if [[ "$rc" -eq 0 ]]; then
    pass=$((pass+1)); printf 'PASS: %s\n' "$desc"
  else
    fail=$((fail+1)); printf 'FAIL: %s\n' "$desc" >&2
  fi
}

need() { command -v "$1" >/dev/null 2>&1 || { echo "ERROR: $1 missing" >&2; exit 2; }; }
need jq; need python3; need git

# 1. Schema validation with the authoritative validator (npx needs network once;
#    CI image has it cached; local runs can set VALIDATOR=false).
if [[ "$VALIDATOR" == "true" ]]; then
  if command -v npx >/dev/null 2>&1; then
    out="$(npx --yes -p renovate renovate-config-validator renovate.json 2>&1)"
    check "renovate-config-validator: config validated" "$([[ "$out" == *"Config validated successfully"* ]] && echo 0 || echo 1)"
  else
    echo "SKIP: npx unavailable (set VALIDATOR=false to suppress)" >&2
  fi
fi

# 2. flux manager enabled + patterns present.
check "flux enabled" "$(jq -e '.enabledManagers | index("flux") != null' renovate.json >/dev/null && echo 0 || echo 1)"
patterns="$(jq -r '.flux.managerFilePatterns[]' renovate.json)"
check "flux managerFilePatterns non-empty" "$([[ -n "$patterns" ]] && echo 0 || echo 1)"

# 3. Every tracked helm-release*.yaml and repository-oci.yaml matches a
#    configured flux pattern. Use python's re against the git ls-tree paths
#    (patterns are JS regex literals: strip leading/trailing slashes).
mapfile -t files < <(git ls-tree -r "$TREE_REF" --name-only | grep -E '(^|/)helm-release[-a-z0-9_]*\.ya?ml$|(^|/)repository-oci\.ya?ml$')
check "flux scope has files to scan" "$([[ ${#files[@]} -gt 0 ]] && echo 0 || echo 1)"
unmatched="$(python3 - "$patterns" <<'PY'
import re,sys
patterns=sys.argv[1].splitlines()
compiled=[re.compile(p.strip('/').replace('\\\\','\\')) for p in patterns if p.strip()]
files=sys.stdin.read().splitlines() if False else []
PY
)"
# Deterministic matching: one python call compiling the patterns.
unmatched="$(python3 - "$TREE_REF" "$patterns" <<'PY'
import re, subprocess, sys
ref, raw_patterns = sys.argv[1], sys.argv[2]
patterns = [p.strip().strip('/') for p in raw_patterns.splitlines() if p.strip()]
rx = [re.compile(p.replace('\\\\', '\\')) for p in patterns]
out = subprocess.check_output(['git','ls-tree','-r',ref,'--name-only'], text=True)
files = [f for f in out.splitlines() if re.search(r'(^|/)helm-release[-a-z0-9_]*\.ya?ml$|(^|/)repository-oci\.ya?ml$', f)]
for f in files:
    if not any(r.search('/'+f) for r in rx):
        print(f)
PY
)"
check "all ${#files[@]} flux-scope files match a pattern" "$([[ -z "$unmatched" ]] && echo 0 || echo 1)"
if [[ -n "$unmatched" ]]; then echo "  unmatched:"; echo "$unmatched" | head -10 | sed 's/^/    /' >&2; fi

# 4. Dedup: first-party image lines must not be in flux-scanned paths.
# portfolio-site is already ignorePaths; personal-site is NOT — detect it.
ignore="$(jq -r '.ignorePaths[]' renovate.json)"
first_party="$(git grep -l 'registry\.athanor\.local' "$TREE_REF" -- 'apps/**/helm-release*.yaml' 2>/dev/null | cut -d: -f2-)"
leaks=""
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  ignored=0
  while IFS= read -r pat; do
    [[ -z "$pat" ]] && continue
    glob="${pat%'**'}"
    [[ "$f" == "$glob"* ]] && ignored=1 && break
  done <<< "$ignore"
  [[ "$ignored" -eq 0 ]] && leaks+="$f"$'\n'
done <<< "$first_party"
# personal-site is known first-party; must be explicitly in ignorePaths or
# the bot will propose updates that collide with Flux image-automation.
check "no first-party registry line in scanned helm-release files" "$([[ -z "$leaks" ]] && echo 0 || echo 1)"
if [[ -n "$leaks" ]]; then echo "  first-party leaks:"; echo "$leaks" | sed 's/^/    /' >&2; fi

printf '\nRESULT: %d passed, %d failed\n' "$pass" "$fail"
[[ "$fail" -eq 0 ]]
