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
# Six assertions:
#   1. no gate script invokes a dev-only tool (static; comments stripped, and
#      the tool must be in command position, so `rg 'pat' dir` counts too)
#   2. the checkers' verdict does not depend on those tools (behavioural
#      differential — the assertion that catches the original bug)
#   3. the dev-only list is real: each tool is declared in mise.toml AND absent
#      from the image recipe (so the list cannot go stale silently)
#   4. every directory pattern in `.ignore` is excluded explicitly by each
#      checker that rg's implicit rule used to govern
#   5. and that exclusion actually WORKS, for each of those checkers: a trap
#      manifest under `charts/` must leave the verdict untouched, and the same
#      manifest outside it must change the verdict
#   6. the secret/credential/key exclusions work the same way, for the checkers
#      that carry them
#
# Assertions 5 and 6 are differentials rather than string matches, for two
# reasons. A string match is satisfied by a comment that quotes the exclusion —
# a checker whose exclusion was deleted still passed. And a differential needs
# no knowledge of a checker's message format: it asserts the property that
# matters, that the exclusion changes what the checker sees, in both directions.
# A checker that reports nothing is not clean, it is blind, so the positive
# control (outside the excluded directory) matters as much as the negative one.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

FAILS=0
fail() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }

# Per-assertion reporting. Every assertion prints exactly one line, and `ok` is
# only claimed when that assertion produced no failure. Unconditional `ok` lines
# lied: a failed assertion printed both its FAIL line and its ok line, which is
# how a blind assertion read as a passing one.
A_NAME=""; A_BEFORE=0
begin() { A_NAME="$1"; A_BEFORE="$FAILS"; }
end() { if [[ "$FAILS" -eq "$A_BEFORE" ]]; then echo "ok $A_NAME${1:+ ($1)}"; else echo "FAIL $A_NAME"; fi; }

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
begin "no-dev-tool-invocation"
GATES="$( { grep -ohE '(tests/)?scripts/[a-z0-9-]+\.sh' .forgejo/workflows/*.yaml | sort -u
            ls scripts/check-*.sh
          } | sort -u )"
# A tool counts as invoked when it sits in command position: after the start of
# a line, or after ; | & ( or the $( opener, optionally as an xargs argument.
# Requiring a following flag would miss `rg 'pattern' dir`.
CMD_POS='(^|[;&|]|\$\(|\()'

GATES_SCANNED=0
for f in $GATES; do
  # A workflow naming a script that does not exist is its own defect.
  [[ -f "$f" ]] || { fail "$f is referenced by a workflow but does not exist"; continue; }
  GATES_SCANNED=$((GATES_SCANNED + 1))
  # Comments are documentation: they may name the tool they explain.
  code="$(grep -vE '^[[:space:]]*#' "$f" || true)"
  for bin in $DEV_ONLY; do
    if printf '%s\n' "$code" | grep -qE "${CMD_POS}[[:space:]]*(xargs[[:space:]]+)?${bin}"'([[:space:]]|;|&|\||$)'; then
      fail "$f invokes '$bin', which the CI image does not have"
    fi
  done
done
end "$GATES_SCANNED gate scripts scanned"

# --- 2. behavioural: the checkers' verdict cannot depend on those tools ------
# A differential, not a PASS check: whatever the verdict is, it must be the SAME
# verdict with the dev-only tools absent. Demanding PASS would couple this
# policy guard to the content of two checkers it does not own, so a legitimately
# red checker would fail the guard for the wrong reason and block an unrelated
# PR. The original bug is still caught, because it made the two runs differ:
# with rg the scrape checker passed, without rg it reported
# `FAIL: no VM discovery objects found`.
begin "verdict-independent-of-dev-tools"
STUB="$(mktemp -d)"
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$STUB" "$SCRATCH"' EXIT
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
end "3 checkers, differential"

# --- 3. the dev-only list is real, not stale ---------------------------------
begin "dev-only-list-is-real"
for bin in $DEV_ONLY; do
  mise_declares "$bin" || fail "'$bin' is not declared in mise.toml — the dev-only list is stale"
  if grep -qi -- "$(recipe_name "$bin")" apps/forgejo-runner/Containerfile; then
    fail "'$bin' IS in the image recipe — drop it from the dev-only list"
  fi
done
end "$(printf '%s\n' $DEV_ONLY | grep -c . ) tools"

# --- 4. .ignore drift ---------------------------------------------------------
# rg applied `.ignore` silently, so a pattern added there for a developer's
# convenience would quietly remove a tree from a gate's scope.
#
# Scope: only the checkers whose file set *was* decided by that implicit rule.
# The Python-based checkers never went through rg, so their scope is their own
# deliberate decision and this assertion has no business in it.
begin "ignore-drift"
IGNORE_GOVERNED="scripts/check-namespaces.sh scripts/check-label-taxonomy.sh scripts/check-scrape-labels.sh"
IGNORE_PATTERNS=0
while IFS= read -r pat; do
  [[ -z "$pat" || "$pat" == '#'* ]] && continue
  [[ "$pat" == */ ]] || continue
  dir="${pat%/}"; dir="${dir##*/}"
  IGNORE_PATTERNS=$((IGNORE_PATTERNS + 1))
  for f in $IGNORE_GOVERNED; do
    # The match must occur before any `#` on its line. Stripping whole comment
    # lines is not enough: a TRAILING comment quoting the exclusion satisfies
    # this assertion, which is how removing `--exclude-dir=charts` from
    # check-scrape-labels.sh while leaving `# was: --exclude-dir=charts` behind
    # passed the guard.
    grep -qE -- "^[^#]*(-not -path '\*/${dir}/\*'|--exclude-dir=${dir}([[:space:]]|\)|\$))" "$f" \
      || fail "$f does not exclude '$dir/' explicitly (pattern '$pat' in .ignore)"
  done
done < .ignore
end "${IGNORE_PATTERNS} pattern(s) x $(printf '%s\n' $IGNORE_GOVERNED | grep -c . ) checkers"

# --- 5 + 6. the exclusions actually work -------------------------------------
# trap_for <checker> <path> writes a manifest that THIS checker reports when it
# is in scope. Each one trips that checker's own rules, which is what makes the
# positive control real.
trap_for() {
  case "$1" in
    check-namespaces)
      cat > "$2" <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: zz-trap
  annotations:
    io.kubernetes.pod.namespace: zz-trap
YAML
      ;;
    check-label-taxonomy)
      cat > "$2" <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata:
  name: zz-trap
  annotations:
    athanor.io/zz-trap-probe: v
YAML
      ;;
    check-scrape-labels)
      cat > "$2" <<'YAML'
apiVersion: operator.victoriametrics.com/v1beta1
kind: VMServiceScrape
metadata:
  name: zz-trap
  namespace: zz-trap
  labels:
    athanor.io/environment: production
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: zz-trap
  endpoints:
    - port: metrics
YAML
      ;;
  esac
}

# assert_scope <checker> <dir-component> — the checker must be blind to a trap
# manifest under <dir-component>/, and must catch the same manifest outside it.
assert_scope() {
  local s="$1" dir="$2" base_out base_rc out rc d
  base_out="$(cd "$SCRATCH" && bash "scripts/$s.sh" 2>&1)"; base_rc=$?
  d="$SCRATCH/apps/zz-scope-${s#check-}"
  mkdir -p "$d/$dir"; trap_for "$s" "$d/$dir/trap.yaml"
  out="$(cd "$SCRATCH" && bash "scripts/$s.sh" 2>&1)"; rc=$?
  if [[ "$rc" != "$base_rc" || "$out" != "$base_out" ]]; then
    fail "$s is not blind to a manifest under $dir/ — the exclusion is not working"
  fi
  rm -rf "$d"
  mkdir -p "$d"; trap_for "$s" "$d/trap.yaml"
  out="$(cd "$SCRATCH" && bash "scripts/$s.sh" 2>&1)"; rc=$?
  if [[ "$rc" == "$base_rc" && "$out" == "$base_out" ]]; then
    fail "$s is blind to a manifest OUTSIDE $dir/ — it would miss real findings"
  fi
  rm -rf "$d"
}

if ! git rev-parse --git-dir >/dev/null 2>&1; then
  # Without a git snapshot the scratch tree cannot be built, and an assertion
  # that did not run must not report ok.
  begin "exclusion-works"
  fail "not a git repository: the scratch snapshot cannot be built"
  end
  begin "secret-exclusions-work"
  fail "not a git repository: the scratch snapshot cannot be built"
  end
else
  git ls-files -z | tar --null -cf - -T - | tar -xf - -C "$SCRATCH"

  begin "exclusion-works"
  for s in check-namespaces check-label-taxonomy check-scrape-labels; do
    assert_scope "$s" charts
  done
  # For check-scrape-labels.sh this differential is weaker than it looks, and
  # deliberately so: its exclusion lives in TWO layers, its own GREP_EXCLUDES
  # and scripts/scrape_bindings.py, so removing either one leaves the effective
  # behaviour correct and this assertion passes. Assertion 4 is what pins the
  # shell layer. The differential is still worth running here because it would
  # catch a break in both layers, and because a checker that reports nothing
  # must be caught by the positive control.
  end "3 checkers, both directions"

  begin "secret-exclusions-work"
  # Only the checkers that carry the exclusions: check-scrape-labels.sh never
  # had them (its rg invocation had no `!*secret*` glob either), and asserting
  # it here would be inventing a rule it was never given.
  for s in check-namespaces check-label-taxonomy; do
    assert_scope "$s" secret
  done
  end "2 checkers, both directions"
fi

if [[ "$FAILS" -eq 0 ]]; then
  echo "test-gates-image-tools: PASS (6 assertions)"
  exit 0
fi
echo "test-gates-image-tools: $FAILS problem(s)"
exit 1
