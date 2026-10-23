#!/usr/bin/env bash
# tests/scripts/test-gates-image-tools.sh
#
# The policy guard behind the 2026-10-22 CI failure.
#
# A gate may only use tools the CI image guarantees. `check-scrape-labels.sh`
# broke that rule: it shelled out to `rg`, ripgrep is a dev-only tool in
# `mise.toml`, and the image ships neither it nor anything that resolves it
# (`MISE_AUTO_INSTALL=false`, and the jobs install an explicit scoped list).
# The failure surfaced in CI as `FAIL: no VM discovery objects found`, because
# `2>/dev/null` turned "command not found" into an empty file list.
#
# The repo already had this doctrine written down for `awk`: the Containerfile
# installs gawk rather than mawk precisely because "with mawk the ADR gate
# reports false failures that do not reproduce on the workstation". The same
# reasoning applies to the Rust CLI replacements, and the fix is the same:
# align the gate with the image, never grow the image for a gate.
#
# Four assertions:
#   1. no gate script invokes a dev-only tool (static, comments stripped)
#   2. the checkers' verdict does not depend on those tools (behavioural
#      differential — the assertion that catches the original bug)
#   3. the dev-only list is real: each tool is declared in mise.toml AND absent
#      from the image recipe (so the list cannot go stale silently)
#   4. every directory pattern in `.ignore` is excluded explicitly by each
#      checker (rg honoured `.ignore` implicitly; now it is a written decision,
#      and drift is loud instead of silent)
#   5. and that exclusion actually WORKS: a trap manifest under `charts/` must be
#      invisible to the checker, and the same manifest outside it must be caught
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

FAILS=0
fail() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }

# Dev-only CLIs: declared in mise.toml, absent from the CI image. A gate that
# calls one works on the workstation and dies in CI.
DEV_ONLY="rg fd sd ast-grep"

mise_declares() {
  case "$1" in
    rg)       grep -q 'BurntSushi/ripgrep' mise.toml ;;
    fd)       grep -qE '^fd = ' mise.toml ;;
    sd)       grep -qE '^sd = ' mise.toml ;;
    ast-grep) grep -q 'ast-grep/ast-grep' mise.toml ;;
    *) return 1 ;;
  esac
}
recipe_name() { case "$1" in rg) echo ripgrep ;; *) echo "$1" ;; esac; }

# --- 1. no gate script invokes a dev-only tool -------------------------------
# Scope: every script the workflows run, plus every scripts/check-*.sh (the
# verifier family, wired or not — an unwired checker is one wiring commit away
# from the same failure).
GATES="$( { grep -ohE '(tests/)?scripts/[a-z0-9-]+\.sh' .forgejo/workflows/*.yaml | sort -u
            ls scripts/check-*.sh
          } | sort -u )"

GATES_SCANNED=0
for f in $GATES; do
  # A workflow naming a script that does not exist is its own defect.
  [[ -f "$f" ]] || { fail "$f is referenced by a workflow but does not exist"; continue; }
  GATES_SCANNED=$((GATES_SCANNED + 1))
  # Comments are documentation: they may name the tool they explain.
  code="$(grep -vE '^[[:space:]]*#' "$f" || true)"
  for bin in $DEV_ONLY; do
    if printf '%s\n' "$code" | grep -qE "(^|[^[:alnum:]_-])${bin}[[:space:]]+-"; then
      fail "$f invokes '$bin', which the CI image does not have"
    fi
  done
done
echo "ok no-dev-tool-invocation ($GATES_SCANNED gate scripts scanned)"

# --- 2. behavioural: the checkers' verdict cannot depend on those tools ------
# A differential, not a PASS check: whatever the verdict is, it must be the SAME
# verdict with the dev-only tools absent. Demanding PASS would couple this
# policy guard to the content of two checkers it does not own, so a legitimately
# red checker would fail the guard for the wrong reason and block an unrelated
# PR. The original bug is still caught, because it made the two runs differ:
# with rg the scrape checker passed, without rg it reported
# `FAIL: no VM discovery objects found`.
STUB="$(mktemp -d)"
trap 'rm -rf "$STUB"' EXIT
for bin in $DEV_ONLY; do
  printf '#!/bin/sh\nexit 127\n' > "$STUB/$bin"
  chmod +x "$STUB/$bin"
done

for s in check-namespaces check-label-taxonomy check-scrape-labels; do
  with="$(bash "scripts/$s.sh" 2>&1)" && rc_with=0 || rc_with=$?
  without="$(PATH="$STUB:$PATH" bash "scripts/$s.sh" 2>&1)" && rc_without=0 || rc_without=$?
  if [[ "$rc_with" != "$rc_without" || "$with" != "$without" ]]; then
    fail "$s's verdict depends on the dev-only tools (rc $rc_with with, $rc_without without)"
    diff <(printf '%s\n' "$with") <(printf '%s\n' "$without") | head -5
  fi
done
echo "ok verdict-independent-of-dev-tools (3 checkers, differential)"

# --- 3. the dev-only list is real, not stale ---------------------------------
for bin in $DEV_ONLY; do
  mise_declares "$bin" || fail "'$bin' is not declared in mise.toml — the dev-only list is stale"
  if grep -qi -- "$(recipe_name "$bin")" apps/forgejo-runner/Containerfile; then
    fail "'$bin' IS in the image recipe — drop it from the dev-only list"
  fi
done
echo "ok dev-only-list-is-real ($(printf '%s\n' $DEV_ONLY | grep -c . ) tools)"

# --- 4. .ignore drift ---------------------------------------------------------
# rg applied `.ignore` silently, so a pattern added there for a developer's
# convenience would quietly remove a tree from a gate's scope.
#
# Scope: only the checkers whose file set *was* decided by that implicit rule.
# The Python-based checkers never went through rg, so their scope is their own
# deliberate decision and this assertion has no business in it.
IGNORE_GOVERNED="scripts/check-namespaces.sh scripts/check-label-taxonomy.sh scripts/check-scrape-labels.sh"
IGNORE_PATTERNS=0
while IFS= read -r pat; do
  [[ -z "$pat" || "$pat" == '#'* ]] && continue
  [[ "$pat" == */ ]] || continue
  dir="${pat%/}"; dir="${dir##*/}"
  IGNORE_PATTERNS=$((IGNORE_PATTERNS + 1))
  for f in $IGNORE_GOVERNED; do
    grep -qE -- "-not -path '\*/${dir}/\*'|--exclude-dir=${dir}([[:space:]]|\$)" "$f" \
      || fail "$f does not exclude '$dir/' explicitly (pattern '$pat' in .ignore)"
  done
done < .ignore
echo "ok ignore-drift (${IGNORE_PATTERNS} pattern(s) x $(printf '%s\n' $IGNORE_GOVERNED | grep -c . ) checkers)"

# --- 5. the exclusion actually works -----------------------------------------
# Assertion 4 proves the pattern is written down; this proves it does its job.
# The scan set is the risky part of this change: `find` alone saw 126 more files
# than the rg invocation it replaced, so a silently broken exclusion would make
# the checker scan the vendored chart and the guard would not notice.
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$STUB" "$SCRATCH"' EXIT
git ls-files -z | tar --null -cf - -T - | tar -xf - -C "$SCRATCH"

trap_file() {
  mkdir -p "$1"
  cat > "$1/trap.yaml" <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: trap
  annotations:
    io.kubernetes.pod.namespace: trap
YAML
}

# (a) under charts/ — the checker must not see it.
trap_file "$SCRATCH/apps/zz-trap/charts"
out="$(cd "$SCRATCH" && bash scripts/check-namespaces.sh 2>&1 || true)"
if grep -q 'zz-trap' <<<"$out"; then
  fail "a manifest under charts/ is still scanned: the exclusion is not working"
fi
rm -rf "$SCRATCH/apps/zz-trap/charts"

# (b) outside charts/ — it must be caught, or the checker is blind, not clean.
trap_file "$SCRATCH/apps/zz-trap"
out="$(cd "$SCRATCH" && bash scripts/check-namespaces.sh 2>&1 || true)"
if ! grep -q 'zz-trap' <<<"$out"; then
  fail "a manifest outside charts/ is not scanned: the checker would miss real findings"
fi
echo "ok exclusion-works (trap under charts/ invisible, outside it caught)"

if [[ "$FAILS" -eq 0 ]]; then
  echo "test-gates-image-tools: PASS (5 assertions)"
  exit 0
fi
echo "test-gates-image-tools: $FAILS problem(s)"
exit 1
