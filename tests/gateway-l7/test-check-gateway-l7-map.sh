#!/usr/bin/env bash
# tests/gateway-l7/test-check-gateway-l7-map.sh
#
# Fixture harness for scripts/check-gateway-l7-map.py (T6 structural half:
# offline, deterministic, no cluster, no network).
#
# Every case builds a fixture tree in mktemp -d and asserts the observable
# effect (exit code + greppable class token + counts line):
#   (a) fixture matching its expectation -> 0 + counts line
#   (b) added route -> 1 + NEW naming it
#   (c) changed backend port -> 1 + CHANGED
#   (d) removed route -> 1 + MISSING
#   (e) second route claiming a claimed hostname -> 1 + DUPLICATE
#   (f) same duplicate listed in the allowance -> 0 + ALLOWED
#   (g) missing expectation file -> 2
#   (h) malformed YAML -> 2
# Plus a smoke assertion: the checker against the real repo exits 0.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHECK="$ROOT/scripts/check-gateway-l7-map.py"

pass=0
fail=0

report() { # name, ok(0/1), detail
  if [ "$1" -eq 0 ]; then
    echo "ok   [$2]"
    pass=$((pass + 1))
  else
    echo "FAIL [$2]: $3"
    fail=$((fail + 1))
  fi
}

# make_fixture DIR: one HTTPRoute (demo/demo, demo.athanor.local -> demo:8080)
make_fixture() {
  local dir="$1"
  mkdir -p "$dir/apps/demo/base/networking" "$dir/tests/gateway-l7"
  cat >"$dir/apps/demo/base/networking/route-http.yaml" <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: demo
  namespace: demo
spec:
  parentRefs:
    - name: internal-gateway
      namespace: kube-system
      sectionName: websecure
  hostnames:
    - "demo.athanor.local"
  rules:
    - backendRefs:
        - name: demo
          port: 8080
YAML
  cat >"$dir/tests/gateway-l7/expected-routes.yaml" <<'YAML'
routes:
  - name: demo
    namespace: demo
    kind: HTTPRoute
    parents: internal-gateway/websecure
    hostname: demo.athanor.local
    backend: demo:8080
    file: apps/demo/base/networking/route-http.yaml
YAML
}

run_check() { # root -> stdout+stderr, echoes exit code on last line via global
  "$CHECK" --root "$1" 2>&1
}

# (a) matching fixture -> 0 + counts line
t="$(mktemp -d)"; make_fixture "$t"
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 0 ] && printf '%s' "$out" | grep -q 'new=0 missing=0 changed=0 duplicate=0'; then
  report 0 "(a) match exits 0 with counts line" ""
else
  report 1 "(a) match exits 0 with counts line" "exit=$code out=$out"
fi
rm -rf "$t"

# (b) added route -> 1 + NEW naming it
t="$(mktemp -d)"; make_fixture "$t"
cat >"$t/apps/demo/base/networking/route-extra.yaml" <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: extra
  namespace: demo
spec:
  parentRefs:
    - name: internal-gateway
      namespace: kube-system
      sectionName: websecure
  hostnames:
    - "extra.athanor.local"
  rules:
    - backendRefs:
        - name: extra
          port: 8080
YAML
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 1 ] && printf '%s' "$out" | grep -q '^NEW.*extra'; then
  report 0 "(b) added route exits 1 with NEW" ""
else
  report 1 "(b) added route exits 1 with NEW" "exit=$code out=$out"
fi
rm -rf "$t"

# (c) changed backend port -> 1 + CHANGED
t="$(mktemp -d)"; make_fixture "$t"
sed -i 's/port: 8080/port: 9999/' "$t/apps/demo/base/networking/route-http.yaml"
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 1 ] && printf '%s' "$out" | grep -q '^CHANGED.*demo'; then
  report 0 "(c) changed port exits 1 with CHANGED" ""
else
  report 1 "(c) changed port exits 1 with CHANGED" "exit=$code out=$out"
fi
rm -rf "$t"

# (d) removed route -> 1 + MISSING
t="$(mktemp -d)"; make_fixture "$t"
rm "$t/apps/demo/base/networking/route-http.yaml"
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 1 ] && printf '%s' "$out" | grep -q '^MISSING.*demo'; then
  report 0 "(d) removed route exits 1 with MISSING" ""
else
  report 1 "(d) removed route exits 1 with MISSING" "exit=$code out=$out"
fi
rm -rf "$t"

# (e) second route claiming a claimed hostname -> 1 + DUPLICATE
t="$(mktemp -d)"; make_fixture "$t"
cat >"$t/apps/demo/base/networking/route-clone.yaml" <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: clone
  namespace: demo
spec:
  parentRefs:
    - name: internal-gateway
      namespace: kube-system
      sectionName: websecure
  hostnames:
    - "demo.athanor.local"
  rules:
    - backendRefs:
        - name: demo
          port: 8080
YAML
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 1 ] && printf '%s' "$out" | grep -q '^DUPLICATE.*demo.athanor.local'; then
  report 0 "(e) duplicate hostname exits 1 with DUPLICATE" ""
else
  report 1 "(e) duplicate hostname exits 1 with DUPLICATE" "exit=$code out=$out"
fi
rm -rf "$t"

# (f) same duplicate listed in the allowance -> 0 + ALLOWED
t="$(mktemp -d)"; make_fixture "$t"
cat >"$t/apps/demo/base/networking/route-clone.yaml" <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: clone
  namespace: demo
spec:
  parentRefs:
    - name: internal-gateway
      namespace: kube-system
      sectionName: websecure
  hostnames:
    - "demo.athanor.local"
  rules:
    - backendRefs:
        - name: demo
          port: 8080
YAML
cat >>"$t/tests/gateway-l7/expected-routes.yaml" <<'YAML'
  - name: clone
    namespace: demo
    kind: HTTPRoute
    parents: internal-gateway/websecure
    hostname: demo.athanor.local
    backend: "demo:8080"
    file: apps/demo/base/networking/route-clone.yaml
duplicates_allowed:
  - hostname: demo.athanor.local
    reason: fixture duplicate under test
YAML
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 0 ] && printf '%s' "$out" | grep -q '^ALLOWED.*demo.athanor.local'; then
  report 0 "(f) allowed duplicate exits 0 with ALLOWED" ""
else
  report 1 "(f) allowed duplicate exits 0 with ALLOWED" "exit=$code out=$out"
fi
rm -rf "$t"

# (g) missing expectation file -> 2
t="$(mktemp -d)"; make_fixture "$t"
rm "$t/tests/gateway-l7/expected-routes.yaml"
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 2 ]; then
  report 0 "(g) missing expectation exits 2" ""
else
  report 1 "(g) missing expectation exits 2" "exit=$code out=$out"
fi
rm -rf "$t"

# (h) malformed YAML -> 2
t="$(mktemp -d)"; make_fixture "$t"
printf 'kind: HTTPRoute\n  bad indent: [unclosed\n' >"$t/apps/demo/base/networking/route-http.yaml"
out=""; code=0
out="$(run_check "$t" 2>&1)" || code=$?
if [ "$code" -eq 2 ]; then
  report 0 "(h) malformed YAML exits 2" ""
else
  report 1 "(h) malformed YAML exits 2" "exit=$code out=$out"
fi
rm -rf "$t"

# smoke: real repository must exit 0 (the point of the gate)
out=""; code=0
out="$(run_check "$ROOT" 2>&1)" || code=$?
if [ "$code" -eq 0 ]; then
  report 0 "smoke real repo exits 0" ""
else
  report 1 "smoke real repo exits 0" "exit=$code out=$out"
fi

echo
echo "PASS $pass / FAIL $fail"
[ "$fail" -eq 0 ]
