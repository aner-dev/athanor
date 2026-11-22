#!/usr/bin/env bash
# tests/scripts/test-media-rbac.sh — fixtures-only test for scripts/check-media-rbac.sh.
# No cluster, no repo writes; fixtures live in a temp dir removed on exit.
set -euo pipefail

REPO="$(pwd)"
CHECK="scripts/check-media-rbac.sh"
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

if [[ ! -f "$REPO/$CHECK" ]]; then
  bad "checker missing at $CHECK"
  echo "RESULT: $FAIL failed, $PASS passed"
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# resources line is line 8 in every generated fixture, so expected stderr-free
# output can name the exact file:line without depending on the temp path.
role_fixture() {
  local dir="$1" sub="$2"
  mkdir -p "$dir"
  printf '%s\n' \
    'apiVersion: rbac.authorization.k8s.io/v1' \
    'kind: Role' \
    'metadata:' \
    '  name: media-read' \
    '  namespace: media' \
    'rules:' \
    '  - apiGroups: [""]' \
    "    resources: [\"pods\", \"$sub\"]" \
    '    verbs: ["get", "list", "watch"]' > "$dir/rbac.yaml"
}

run_case() {
  local desc="$1" dir="$2" want_rc="$3" expected="$4"
  local out rc=0 problems=0
  if out="$(cd "$REPO" && bash "$CHECK" "$dir" 2>"$TMP/stderr")"; then rc=0; else rc=$?; fi
  if [[ "$rc" -ne "$want_rc" ]]; then
    bad "$desc: exit want $want_rc, got $rc"; problems=1
  fi
  if [[ "$out" != "$expected" ]]; then
    bad "$desc: stdout mismatch"
    echo "  expected:"; printf '%s\n' "$expected" | sed 's/^/    /'
    echo "  got:"; printf '%s\n' "$out" | sed 's/^/    /'
    problems=1
  fi
  if [[ -s "$TMP/stderr" ]]; then
    bad "$desc: unexpected stderr: $(cat "$TMP/stderr")"; problems=1
  fi
  [[ "$problems" -eq 0 ]] && ok "$desc (exit $rc, exact stdout)"
}

# 1. Clean: a media read-only Role plus an exec grant in another namespace.
role_fixture "$TMP/clean" "pods/log"
printf '%s\n' \
  'apiVersion: rbac.authorization.k8s.io/v1' \
  'kind: Role' \
  'metadata:' \
  '  name: other-exec' \
  '  namespace: other' \
  'rules:' \
  '  - apiGroups: [""]' \
  '    resources: ["pods/exec"]' \
  '    verbs: ["create"]' > "$TMP/clean/other.yaml"
run_case "clean fixture accepted" "$TMP/clean" 0 "$(printf '%s\n' \
  'check-media-rbac: 2 manifest(s), 1 media role(s)' \
  '[1] pods/exec: OK' \
  '[2] pods/portforward: OK' \
  '[3] pods/attach: OK' \
  'PASS: no forbidden subresource grants')"

# 2-4. Each forbidden subresource in a media Role is rejected with its own line.
idx=0
for sub in pods/exec pods/portforward pods/attach; do
  idx=$((idx + 1))
  dir="$TMP/dirty-$idx"
  role_fixture "$dir" "$sub"
  lines=(
    'check-media-rbac: 1 manifest(s), 1 media role(s)'
    '[1] pods/exec: OK'
    '[2] pods/portforward: OK'
    '[3] pods/attach: OK'
  )
  lines[$idx]="[$idx] $sub: FAIL (rbac.yaml:8)"
  lines+=('FAIL: 1 forbidden grant(s)')
  run_case "$sub grant rejected" "$dir" 1 "$(printf '%s\n' "${lines[@]}")"
done

# 5. A wildcard resource list grants all three subresources.
role_fixture "$TMP/wildcard" '*'
run_case "wildcard grant rejected" "$TMP/wildcard" 1 "$(printf '%s\n' \
  'check-media-rbac: 1 manifest(s), 1 media role(s)' \
  '[1] pods/exec: FAIL (rbac.yaml:8)' \
  '[2] pods/portforward: FAIL (rbac.yaml:8)' \
  '[3] pods/attach: FAIL (rbac.yaml:8)' \
  'FAIL: 3 forbidden grant(s)')"

if bash "$REPO/$CHECK" --self-test >/dev/null 2>&1; then
  ok "checker --self-test"
else
  bad "checker --self-test"
fi

echo "RESULT: $FAIL failed, $PASS passed"
[[ "$FAIL" -eq 0 ]]
