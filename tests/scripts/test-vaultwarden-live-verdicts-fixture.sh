#!/usr/bin/env bash
# Offline fixture harness for tests/scripts/test-vaultwarden-live-verdicts.sh.
#
# Proves three paths with stubbed kubectl / dig / curl on a temp PATH:
#   1. all-good          -> verifier exit 0, 8 PASS / 0 FAIL / 0 UNAVAILABLE
#   2. one wrong probe   -> verifier exit 1, DNS FAIL, no other probe disturbed
#   3. missing tool      -> verifier exit 2, DNS UNAVAILABLE, no fake green
#
# No real cluster calls: the restricted PATH contains only stubs plus a timeout
# wrapper that delegates to the absolute coreutils binary captured before the
# PATH is narrowed. All scratch files live outside the worktree and are removed
# by the EXIT trap.

set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
VERIFIER="${HERE}/test-vaultwarden-live-verdicts.sh"
# FIXTURE_* names, not REAL_*: the agent bash guard reads REAL_BASH from the
# environment; reusing that name would make the guard exec itself recursively.
FIXTURE_TIMEOUT="$(command -v timeout || true)"
FIXTURE_BASH="$(command -v bash || true)"

fail_hard() {
  printf 'FAIL fixture: %s\n' "$*" >&2
  exit 1
}

[ -n "$FIXTURE_TIMEOUT" ] || fail_hard 'timeout (coreutils) is required to bound the stubs'
[ -n "$FIXTURE_BASH" ] || fail_hard 'bash is required to launch the verifier'
[ -f "$VERIFIER" ] || fail_hard "verifier missing: ${VERIFIER}"
[ -x "$VERIFIER" ] || fail_hard "verifier is not executable: ${VERIFIER}"

TMP="$(mktemp -d /tmp/vw-verdict-fixture.XXXXXX)" || fail_hard 'mktemp -d failed'
cleanup() {
  if [ -n "${TMP:-}" ] && [ -d "$TMP" ]; then
    rm -rf "$TMP"
  fi
}
trap cleanup EXIT

# make_bin <dir> <dns_ip> <edge_code> <include_dig>
# The stubs are deliberately boring: they answer only the exact shapes the
# verifier uses, so an unexpected verifier call fails the fixture instead of
# silently falling through to a real tool.
make_bin() {
  local dir="$1" dns_ip="$2" edge_code="$3" include_dig="$4"

  mkdir -p "$dir" || fail_hard "mkdir failed: ${dir}"

  cat > "${dir}/timeout" <<EOF
#!/bin/bash
# Local delegate: the fixture PATH has no coreutils of its own.
exec "${FIXTURE_TIMEOUT}" "\$@"
EOF
  chmod +x "${dir}/timeout"

  cat > "${dir}/kubectl" <<'EOF'
#!/bin/bash
# Read-only stub: no cluster, no secret keys or values.
case " $* " in
  *" config current-context "*)
    printf 'fixture-context\n'
    exit 0
    ;;
  *" get externalsecret "*)
    printf 'True\n'
    exit 0
    ;;
  *" get secret "*)
    printf 'secret/vaultwarden-admin\n'
    exit 0
    ;;
  *" get pods "*)
    printf 'pod/vaultwarden-fixture\n'
    exit 0
    ;;
  *" get pod/"*)
    printf 'Running|True\n'
    exit 0
    ;;
  *" get helmrelease "*)
    printf 'True\n'
    exit 0
    ;;
  *" get httproute "*)
    case "$*" in
      *hostnames*)    printf 'vaultwarden.athanor.local\n' ;;
      *Accepted*)     printf 'True\n' ;;
      *ResolvedRefs*) printf 'True\n' ;;
      *)              printf 'unexpected httproute jsonpath\n' >&2; exit 1 ;;
    esac
    exit 0
    ;;
  *" exec "*)
    # The remote curl inside the pod is represented by this stub; no port-forward.
    printf '401'
    exit 0
    ;;
  *)
    printf 'stub kubectl: unsupported args: %s\n' "$*" >&2
    exit 1
    ;;
esac
EOF
  chmod +x "${dir}/kubectl"

  if [ "$include_dig" = yes ]; then
    cat > "${dir}/dig" <<EOF
#!/bin/bash
printf '%s\\n' '${dns_ip}'
EOF
    chmod +x "${dir}/dig"
  fi

  cat > "${dir}/curl" <<EOF
#!/bin/bash
printf '%s' '${edge_code}'
EOF
  chmod +x "${dir}/curl"
}

GOOD_BIN="${TMP}/good"
BAD_BIN="${TMP}/bad"
MISSING_BIN="${TMP}/missing"
make_bin "$GOOD_BIN" '192.168.100.241' '302' yes
make_bin "$BAD_BIN" '192.168.100.242' '302' yes
make_bin "$MISSING_BIN" '192.168.100.241' '302' no

FAILED=0

run_case() { # <name> <bin> <rc> <pass> <fail> <unavailable> <line-regex>
  local name="$1" bin="$2" expected_rc="$3"
  local expected_pass="$4" expected_fail="$5" expected_unavailable="$6" expected_line="$7"
  local expected_summary="PASS=${expected_pass} FAIL=${expected_fail} UNAVAILABLE=${expected_unavailable} (8 probes)"
  local out="${TMP}/${name}.out" rc pass_n fail_n unavailable_n

  PATH="$bin" "$FIXTURE_BASH" "$VERIFIER" >"$out" 2>&1
  rc=$?

  printf -- '--- fixture %s: exit %s ---\n' "$name" "$rc"
  while IFS= read -r line; do printf '  %s\n' "$line"; done <"$out"

  pass_n="$(grep -c '^PASS ' "$out" || true)"
  fail_n="$(grep -c '^FAIL ' "$out" || true)"
  unavailable_n="$(grep -c '^UNAVAILABLE ' "$out" || true)"

  if [ "$rc" -ne "$expected_rc" ]; then
    printf 'FAIL fixture %s: expected exit %s, got %s\n' "$name" "$expected_rc" "$rc"
    FAILED=1
  fi
  if [ "$pass_n" != "$expected_pass" ] || [ "$fail_n" != "$expected_fail" ] || [ "$unavailable_n" != "$expected_unavailable" ]; then
    printf 'FAIL fixture %s: expected %s/%s/%s PASS/FAIL/UNAVAILABLE lines, got %s/%s/%s\n' \
      "$name" "$expected_pass" "$expected_fail" "$expected_unavailable" "$pass_n" "$fail_n" "$unavailable_n"
    FAILED=1
  fi
  if ! grep -q "^summary: ${expected_summary}$" "$out"; then
    printf 'FAIL fixture %s: missing summary %s\n' "$name" "$expected_summary"
    FAILED=1
  fi
  if ! grep -q "$expected_line" "$out"; then
    printf 'FAIL fixture %s: missing line matching %s\n' "$name" "$expected_line"
    FAILED=1
  fi
  if grep -Eq 'ADMIN_TOKEN[[:space:]]*[:=]|BEGIN [A-Z ]*PRIVATE KEY' "$out"; then
    printf 'FAIL fixture %s: verifier printed secret-shaped material\n' "$name"
    FAILED=1
  fi
}

run_case good "$GOOD_BIN" 0 8 0 0 '^PASS dns-a:'
run_case bad "$BAD_BIN" 1 7 1 0 '^FAIL dns-a:'
run_case missing "$MISSING_BIN" 2 7 0 1 '^UNAVAILABLE dns-a:'

if [ "$FAILED" -eq 0 ]; then
  printf 'fixture: 3/3 paths PASS (all-good exit 0 | wrong-probe exit 1 | missing-tool exit 2)\n'
  exit 0
fi

printf 'fixture: FAILED — see the failures above\n'
exit 1
