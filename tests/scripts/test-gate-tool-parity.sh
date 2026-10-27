#!/usr/bin/env bash
# tests/scripts/test-gate-tool-parity.sh
#
# Parity and scope probes for the rg→find|grep migration of the two checkers.
#
# The migration claimed to change nothing. An independent verification showed
# that claim was too broad in three ways, and this file pins what is actually
# true so the next reader does not have to rediscover it:
#
#   1. verdict parity — the checkers reach the same verdict with and without the
#      dev-only tools on PATH (the claim that does hold);
#   2. scan scope — `yaml_files` excludes `charts/` and any path component
#      containing secret/credential/key, and includes everything else;
#   3. two DECLARED differences from ripgrep, asserted rather than assumed:
#      hidden and gitignored paths ARE scanned now (rg skipped both), and the
#      `first hit:` line names the sorted-first path instead of rg's traversal
#      order.
#
# Scope assertions live in tests/scripts/test-gates-image-tools.sh; this file
# pins the expression and the two documented divergences.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

FAILS=0
fail() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }

# Per-section reporting. A section's `ok` line must not print when that section
# failed: the first version of this file printed `ok first-hit-is-sorted-first`
# immediately after its own FAIL, which is the blind-`ok` defect the guard was
# fixed for, reintroduced in the probe that checks the guard.
SEC_NAME=""; SEC_BEFORE=0
begin() { SEC_NAME="$1"; SEC_BEFORE="$FAILS"; }
end() { if [[ "$FAILS" -eq "$SEC_BEFORE" ]]; then echo "ok $SEC_NAME${1:+ ($1)}"; else echo "FAIL $SEC_NAME"; fi; }

STUB="$(mktemp -d)"
SCRATCH="$(mktemp -d)"
PARITY_A="apps/zz-parity-a"
PARITY_B="apps/zz-parity-b"
cleanup() { rm -rf "$STUB" "$SCRATCH" "$PARITY_A" "$PARITY_B"; }
trap cleanup EXIT

for bin in rg fd sd ast-grep; do
  printf '#!/bin/sh\nexit 127\n' > "$STUB/$bin"
  chmod +x "$STUB/$bin"
done

# A manifest that trips check-namespaces' bare-short-form rule, used as a probe
# that a given path IS or IS NOT inside the checker's scan set.
trap_manifest() {
  mkdir -p "$(dirname "$1")"
  cat > "$1" <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: zz-parity-probe
  annotations:
    io.kubernetes.pod.namespace: zz-parity-probe
YAML
}

# --- 1. verdict parity: the tools' absence changes nothing -------------------
begin "verdict-parity"
for s in check-namespaces check-label-taxonomy; do
  with="$(bash "scripts/$s.sh" 2>&1)" && rc_with=0 || rc_with=$?
  without="$(PATH="$STUB:$PATH" bash "scripts/$s.sh" 2>&1)" && rc_without=0 || rc_without=$?
  if [[ "$rc_with" != "$rc_without" || "$with" != "$without" ]]; then
    fail "$s's verdict changes when the dev-only tools are absent (rc $rc_with/$rc_without)"
  fi
done
end "2 checkers"

# --- 2. scan scope: the expression, and what it must return ------------------
# This pins the expression itself. The behavioural counterpart — that the
# exclusion actually changes what the checkers see, in both directions — lives
# in tests/scripts/test-gates-image-tools.sh assertions 5 and 6.
begin "yaml_files-scope"
SCOPE="$(mktemp -d)"
mkdir -p "$SCOPE/apps/a/charts" "$SCOPE/apps/a/secretdir" "$SCOPE/apps/a/ok"
for f in apps/a/charts/c.yaml apps/a/secretdir/s.yaml apps/a/keyring.yaml \
         apps/a/svc-credential.yaml apps/a/ok/good.yaml; do
  mkdir -p "$SCOPE/$(dirname "$f")"; printf 'a: 1\n' > "$SCOPE/$f"
done
got="$(cd "$SCOPE" && find apps -type f -name '*.yaml' -not -path '*/charts/*' \
  -not -path '*secret*' -not -path '*credential*' -not -path '*key*' | sort)"
if [[ "$got" != "apps/a/ok/good.yaml" ]]; then
  fail "yaml_files scope is wrong; expected only apps/a/ok/good.yaml, got: $(printf '%s' "$got" | tr '\n' ' ')"
fi
rm -rf "$SCOPE"
end "charts + secret/credential/key excluded"

# --- 3. declared divergence: hidden and gitignored paths ARE scanned ---------
# ripgrep skipped both; `find` sees both. No tracked hidden or ignored YAML
# exists under the scanned roots today, and CI checks out tracked files only, so
# this is bounded to a developer's working tree — but it is a real difference
# and it is asserted here rather than left to be discovered again.
DIV="$(mktemp -d)"
begin "hidden-and-gitignored-are-scanned"
git ls-files -z | tar --null -cf - -T - | tar -xf - -C "$DIV"
( cd "$DIV" && git init -q . ) >/dev/null 2>&1
base="$(cd "$DIV" && bash scripts/check-namespaces.sh 2>&1 || true)"

# (a) a hidden directory: rg skipped it, the checker must see it now.
trap_manifest "$DIV/apps/zz-parity-hidden/.hidden/probe.yaml"
out="$(cd "$DIV" && bash scripts/check-namespaces.sh 2>&1 || true)"
[[ "$out" != "$base" ]] || fail "a manifest under a hidden directory is NOT scanned (this differs from rg and must be declared, not accidental)"
rm -rf "$DIV/apps/zz-parity-hidden"

# (b) a gitignored directory: the repo ignores `**/reference/`, and the checker
# still reads it, because it walks the working tree rather than the index.
trap_manifest "$DIV/apps/zz-parity-ref/reference/probe.yaml"
if ( cd "$DIV" && git check-ignore -q apps/zz-parity-ref/reference/probe.yaml ); then
  out="$(cd "$DIV" && bash scripts/check-namespaces.sh 2>&1 || true)"
  [[ "$out" != "$base" ]] || fail "a manifest under a gitignored directory is NOT scanned (this differs from rg and must be declared, not accidental)"
else
  fail "the probe path is not gitignored, so this assertion proved nothing"
fi
rm -rf "$DIV"
end "documented divergence from rg"

# --- 4. declared divergence: `first hit` names the sorted-first path ---------
# grep is handed a sorted argv; ripgrep reported its own traversal order. The
# difference only shows on failing input, which is why it needs a probe.
mkdir -p "$PARITY_A" "$PARITY_B"
begin "first-hit-is-sorted-first"
trap_manifest "$PARITY_A/probe.yaml"
cp "$PARITY_A/probe.yaml" "$PARITY_B/probe.yaml"
# A key with no taxonomy row makes check 1 report its first hit.
printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: p\n  annotations:\n    athanor.io/zz-parity-probe: v\n' \
  > "$PARITY_A/probe.yaml"
cp "$PARITY_A/probe.yaml" "$PARITY_B/probe.yaml"
out="$(bash scripts/check-label-taxonomy.sh 2>&1 || true)"
if ! grep -q "first hit: ${PARITY_A}/probe.yaml" <<<"$out"; then
  fail "first-hit ordering is not the sorted-first path (expected ${PARITY_A}/probe.yaml)"
  grep 'zz-parity-probe' <<<"$out" | head -2
fi
cleanup
end

if [[ "$FAILS" -eq 0 ]]; then
  echo "test-gate-tool-parity: PASS (4 probes)"
  exit 0
fi
echo "test-gate-tool-parity: $FAILS problem(s)"
exit 1
