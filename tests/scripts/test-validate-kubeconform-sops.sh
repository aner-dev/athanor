#!/bin/bash
# SOPS-envelope tests for scripts/validate-kubeconform.sh (L3).
#
# The rendered bundle must be validated as the document Flux applies, i.e.
# with the top-level `sops:` envelope removed -- but the document body must
# still be validated strictly. Four cases:
#   a) SOPS-wrapped Secret                 -> PASS (envelope stripped)
#   b) Secret with another unknown field   -> FAIL (not a blanket pass)
#   c) SOPS-wrapped Secret with a broken   -> FAIL (body validated after strip)
#      body (stringData as a list)
#   d) plain Secret, no SOPS               -> PASS (preserved)
#
# Fixtures live in a fresh mktemp directory outside the repo; the script is
# always invoked with an explicit fixture root (never bare, never repo-wide).
#
# Usage: bash tests/scripts/test-validate-kubeconform-sops.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/validate-kubeconform.sh"
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

TOTAL_FAILURES=0
CASE_NAME=""
CASE_OK=1
OUT=""
RC=0

case_start() {
  CASE_NAME="$1"
  CASE_OK=1
}

case_end() {
  if [ "$CASE_OK" -eq 1 ]; then
    echo "PASS: $CASE_NAME"
  else
    echo "FAIL: $CASE_NAME"
    TOTAL_FAILURES=$((TOTAL_FAILURES + 1))
  fi
}

assert_eq() { # label expected actual
  if [ "$2" = "$3" ]; then
    return 0
  fi
  echo "  expected [$2]"
  echo "  actual   [$3]"
  CASE_OK=0
}

assert_contains() { # label needle haystack
  if printf '%s\n' "$3" | grep -Fq -- "$2"; then
    return 0
  fi
  echo "  expected to contain [$2]"
  CASE_OK=0
}

assert_not_contains() { # label needle haystack
  if printf '%s\n' "$3" | grep -Fq -- "$2"; then
    echo "  expected NOT to contain [$2]"
    CASE_OK=0
  fi
}

run_script() { # fixture-root
  OUT="$(bash "$SCRIPT" "$1" 2>&1)"
  RC=$?
}

PASS_SUMMARY="PASS: 1 overlays | SKIP (build): 0 | SKIP (empty): 0"
FAIL_SUMMARY="FAIL overlays: 1 | PASS overlays: 0 | SKIP (build): 0 | SKIP (empty): 0"

# Shared body for case a/b/c/e fixtures: a valid Secret plus the SOPS envelope.
# Emits to stdout so a case can embed it in a multi-document stream.
sops_secret() { # body
  cat <<YAML
apiVersion: v1
kind: Secret
metadata:
  name: sops-fixture
  namespace: default
type: Opaque
stringData:
$1
sops:
  age:
    - recipient: age1q7jd7racnk2j9jpktgkvlvgyz2mdll424dd0prlzzc65q97lzsvqv9q74l
      enc: |
        -----BEGIN AGE ENCRYPTED FILE-----
        cGxhY2Vob2xkZXItY2lwaGVydGV4dC1uZXZlci1kZWNyeXB0ZWQ=
        -----END AGE ENCRYPTED FILE-----
  encrypted_regex: ^(data|stringData)$
  lastmodified: "2026-10-21T00:00:00Z"
  mac: ENC[AES256_GCM,data:cGxhY2Vob2xkZXI=,iv:cGxhY2Vob2xkZXI=,tag:cGxhY2Vob2xkZXI=,type:str]
  version: 3.8.1
YAML
}

write_sops_secret() { # file, body
  sops_secret "$2" >"$1"
}

# --- (a) SOPS-wrapped Secret -> PASS (envelope stripped, doc validated) ---
case_start "a) SOPS-wrapped Secret passes with its envelope stripped"
root="$TMP_ROOT/a"; dir="$root/ntfy"
mkdir -p "$dir"
{ echo 'apiVersion: kustomize.config.k8s.io/v1beta1'; echo 'kind: Kustomization'; echo 'resources:'; echo '  - secret.yaml'; } >"$dir/kustomization.yaml"
write_sops_secret "$dir/secret.yaml" '  NTFY_AUTH_TOKEN: ENC[AES256_GCM,data:cGxhY2Vob2xkZXI=,type:str]'
run_script "$root"
assert_eq "exit code" 0 "$RC"
assert_contains "bundle line" "Rendered 1 overlays into one bundle." "$OUT"
assert_contains "pass summary" "$PASS_SUMMARY" "$OUT"
assert_not_contains "no sops rejection" "additional properties 'sops' not allowed" "$OUT"
assert_not_contains "not a failure" "FAIL overlays:" "$OUT"
case_end

# --- (b) another unknown top-level field -> still FAIL --------------------
case_start "b) unknown non-sops field still fails"
root="$TMP_ROOT/b"; dir="$root/bogus"
mkdir -p "$dir"
{ echo 'apiVersion: kustomize.config.k8s.io/v1beta1'; echo 'kind: Kustomization'; echo 'resources:'; echo '  - secret.yaml'; } >"$dir/kustomization.yaml"
cat >"$dir/secret.yaml" <<'YAML'
apiVersion: v1
kind: Secret
metadata:
  name: bogus-fixture
  namespace: default
type: Opaque
stringData:
  token: plaintext-placeholder
bogus: true
YAML
run_script "$root"
assert_eq "exit code" 1 "$RC"
assert_contains "bundle line" "Rendered 1 overlays into one bundle." "$OUT"
assert_contains "bundle failed" "Bundle FAILED — attributing per overlay:" "$OUT"
assert_contains "fail class line" "FAIL: $dir" "$OUT"
assert_contains "unknown field reported" "additional properties 'bogus' not allowed" "$OUT"
assert_contains "fail summary" "$FAIL_SUMMARY" "$OUT"
case_end

# --- (c) SOPS envelope + broken body -> still FAIL -----------------------
case_start "c) broken body under a SOPS envelope still fails"
root="$TMP_ROOT/c"; dir="$root/broken-body"
mkdir -p "$dir"
{ echo 'apiVersion: kustomize.config.k8s.io/v1beta1'; echo 'kind: Kustomization'; echo 'resources:'; echo '  - secret.yaml'; } >"$dir/kustomization.yaml"
write_sops_secret "$dir/secret.yaml" '  - this-is-a-list-not-a-map'
run_script "$root"
assert_eq "exit code" 1 "$RC"
assert_contains "bundle failed" "Bundle FAILED — attributing per overlay:" "$OUT"
assert_contains "fail class line" "FAIL: $dir" "$OUT"
assert_contains "fail summary" "$FAIL_SUMMARY" "$OUT"
assert_not_contains "envelope is gone" "additional properties 'sops' not allowed" "$OUT"
case_end

# --- (d) no SOPS document at all -> unchanged PASS -----------------------
case_start "d) plain overlay without SOPS is unchanged"
root="$TMP_ROOT/d"; dir="$root/plain"
mkdir -p "$dir"
{ echo 'apiVersion: kustomize.config.k8s.io/v1beta1'; echo 'kind: Kustomization'; echo 'resources:'; echo '  - secret.yaml'; } >"$dir/kustomization.yaml"
cat >"$dir/secret.yaml" <<'YAML'
apiVersion: v1
kind: Secret
metadata:
  name: plain-fixture
  namespace: default
type: Opaque
stringData:
  token: plaintext-placeholder
YAML
run_script "$root"
assert_eq "exit code" 0 "$RC"
assert_contains "pass summary" "$PASS_SUMMARY" "$OUT"
assert_not_contains "not a failure" "FAIL overlays:" "$OUT"
case_end

# --- (e) the strip must not swallow the rest of the stream --------------
# An independent verifier asked for this case: a valid SOPS-wrapped Secret
# followed by a genuinely invalid document in the same stream. The removal is
# indentation-bounded and must stop at `---`, so the second document is still
# validated and still fails.
#
# The names matter. kustomize sorts rendered documents, so the SOPS document
# must sort FIRST for the case to mean anything: with `zzz` before `aaa` the
# envelope lands last, a swallow mutation would drop nothing, and the case
# would pass against broken code (observed while writing it).
case_start "e) strip does not swallow the next document in the stream"
root="$TMP_ROOT/e"; dir="$root/multidoc"
mkdir -p "$dir"
{ echo 'apiVersion: kustomize.config.k8s.io/v1beta1'; echo 'kind: Kustomization'; echo 'resources:'; echo '  - bundle.yaml'; } >"$dir/kustomization.yaml"
cat >"$dir/bundle.yaml" <<'YAML'
apiVersion: v1
kind: Secret
metadata:
  name: aaa-sops-first
  namespace: default
type: Opaque
stringData:
  T: ENC[AES256_GCM,data:cGxhY2Vob2xkZXI=,type:str]
sops:
  age:
    - recipient: age1q7jd7racnk2j9jpktgkvlvgyz2mdll424dd0prlzzc65q97lzsvqv9q74l
      enc: |
        -----BEGIN AGE ENCRYPTED FILE-----
        cGxhY2Vob2xkZXItY2lwaGVydGV4dC1uZXZlci1kZWNyeXB0ZWQ=
        -----END AGE ENCRYPTED FILE-----
  encrypted_regex: ^(data|stringData)$
  version: 3.8.1
---
apiVersion: v1
kind: Secret
metadata:
  name: zzz-after-the-envelope
  namespace: default
type: Opaque
stringData:
  token: plaintext-placeholder
bogus: true
YAML
run_script "$root"
assert_eq "exit code" 1 "$RC"
assert_contains "bundle failed" "Bundle FAILED — attributing per overlay:" "$OUT"
assert_contains "second document still validated" "additional properties 'bogus' not allowed" "$OUT"
assert_not_contains "envelope is gone" "additional properties 'sops' not allowed" "$OUT"
assert_contains "fail summary" "$FAIL_SUMMARY" "$OUT"
case_end

echo "---"
if [ "$TOTAL_FAILURES" -gt 0 ]; then
  echo "FAILED CASES: $TOTAL_FAILURES"
  exit 1
fi
echo "ALL CASES PASSED"
