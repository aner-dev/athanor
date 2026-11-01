#!/usr/bin/env bash
# tests/scripts/test-gates-image-tools-blindspots.sh
#
# Falsification probes for tests/scripts/test-gates-image-tools.sh.
#
# A guard that only ever passes is untested. Each probe below mutates a
# throwaway copy of the tree to re-introduce one class of defect and asserts that
# the guard FAILS. Every probe here came out of an independent verification of
# PR #123, which found the guard passing while the defect was present — that is
# the definition of a blind spot, and these probes are what stop it returning.
#
# The real tree is never mutated: each probe builds a fresh git-initialised
# snapshot under mktemp -d, because the guard's scope assertions need a git repo
# to build their own scratch tree from.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

FAILS=0
PROBES=0
fail() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }

W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT

# One base snapshot, reused by all probes (ci-scrape-gate-perf T2). Building
# it costs one full-tree tar + git init/add/commit; each probe then pays only
# a `cp -r` of the base plus its own mutation and guard run. Behaviour is
# identical to building every snapshot from scratch: the tar reads the working
# tree (so unstaged probe edits are included) and each probe owns its copy,
# including its own .git, so mutations never leak across probes.
BASE=""
base_snapshot() {
  if [[ -z "$BASE" ]]; then
    BASE="$W/__base"
    mkdir -p "$BASE"
    git ls-files -z | tar --null -cf - -T - | tar -xf - -C "$BASE"
    cp tests/scripts/test-gates-image-tools.sh "$BASE/tests/scripts/"
    ( cd "$BASE" && git init -q . && git add -A >/dev/null 2>&1 \
        && git -c user.email=guard@local -c user.name=guard commit -qm snapshot ) >/dev/null 2>&1
  fi
}

snapshot() {
  base_snapshot
  local d="$W/$1"
  rm -rf "$d"
  cp -r "$BASE" "$d"
  printf '%s' "$d"
}

# Fixtures are built serially below (a snapshot costs ~0.5s); the guard then
# runs in every fixture CONCURRENTLY and results print in probe order.
# Same command as the old serial loop, only concurrent: the guard under test
# is unchanged, each fixture is independent, and output buffering keeps the
# `ok` contract ordered. Do not "optimize" this into per-assertion runs: the
# full-suite-per-probe property is what keeps the probes self-maintaining when
# assertions are added.
declare -a PROBE_NAMES=() PROBE_DIRS=() PROBE_PIDS=()
add_probe() { PROBE_NAMES+=("$1"); PROBE_DIRS+=("$2"); }

# edit <file> <python-expression-pair>... — exact string replacement, so a probe
# cannot silently stop applying if the file changes.
edit() {
  python3 - "$@" <<'PY'
import sys, pathlib
p = pathlib.Path(sys.argv[1]); s = p.read_text()
for i in range(2, len(sys.argv), 2):
    a, b = sys.argv[i], sys.argv[i + 1]
    if a not in s:
        sys.exit(f"probe pattern not found in {p}: {a!r}")
    s = s.replace(a, b, 1)
p.write_text(s)
PY
}

append() { printf '\n%s\n' "$2" >> "$1"; }

# Every probe below is only meaningful if the guard is there to run.
if [[ ! -f tests/scripts/test-gates-image-tools.sh ]]; then
  echo "FAIL: tests/scripts/test-gates-image-tools.sh is missing — every probe would pass vacuously"
  exit 1
fi

# --- 1. flag-first rg invocation ---------------------------------------------
d="$(snapshot flag-first)"
append "$d/scripts/check-namespaces.sh" "rg -l x apps/ >/dev/null 2>&1 || true"
add_probe "flag-first rg is detected" "$d"

# --- 2. pattern-first rg invocation ------------------------------------------
# The old assertion required the tool name to be followed by a flag, so
# `rg 'pattern' dir` was invisible to it.
d="$(snapshot pattern-first)"
append "$d/scripts/check-namespaces.sh" "rg 'apiVersion' docs/ >/dev/null 2>&1 || true"
add_probe "pattern-first rg is detected" "$d"

# --- 3 + 4. a charts/ exclusion broken in each of the two ported checkers,
# with the literal left behind in a comment (whole-line and trailing) ---------
for pair in "namespaces:scripts/check-namespaces.sh" "taxonomy:scripts/check-label-taxonomy.sh"; do
  name="${pair%%:*}"; f="${pair#*:}"
  d="$(snapshot "charts-$name")"
  edit "$d/$f" "    -not -path '*/charts/*' \\" \
               "    # historical: -not -path '*/charts/*' (removed)"
  add_probe "charts exclusion broken in check-$name (whole-line comment)" "$d"
done

# The trailing-comment variant is the one that stayed blind longest: stripping
# whole comment lines does not remove it.
d="$(snapshot charts-scrape-labels)"
edit "$d/scripts/check-scrape-labels.sh" \
     "--exclude-dir=charts --exclude-dir=templates)" \
     "--exclude-dir=templates)  # was: --exclude-dir=charts"
add_probe "charts exclusion broken in check-scrape-labels (trailing comment)" "$d"

# --- 5. the secret/credential/key exclusions deleted -------------------------
d="$(snapshot no-secret)"
edit "$d/scripts/check-namespaces.sh" \
     "    -not -path '*secret*' -not -path '*credential*' -not -path '*key*' \\" ""
add_probe "secret/credential/key exclusions deleted" "$d"

# --- 6. a new directory pattern in .ignore ----------------------------------
d="$(snapshot ignore-drift)"
append "$d/.ignore" "**/generated/"
add_probe "a new .ignore pattern is noticed" "$d"

# --- run the guard in all fixtures concurrently, report in order ----------
for i in "${!PROBE_DIRS[@]}"; do
  ( cd "${PROBE_DIRS[$i]}" && bash tests/scripts/test-gates-image-tools.sh ) >"$W/out-$i.log" 2>&1 &
  PROBE_PIDS+=($!)
done
PROBE_STATUS=()
for pid in "${PROBE_PIDS[@]}"; do
  wait "$pid"; PROBE_STATUS+=($?)
done
for i in "${!PROBE_NAMES[@]}"; do
  PROBES=$((PROBES + 1))
  # Same strictness as the old serial expect_guard_fails, applied to the
  # buffered log: the guard must have RUN (rc 127 / missing script is not a
  # pass) and must have NAMED an assertion (^FAIL), not merely exited nonzero.
  if [[ "${PROBE_STATUS[$i]}" -eq 0 ]]; then
    fail "${PROBE_NAMES[$i]}: the guard PASSED with the defect re-introduced"
  elif [[ "${PROBE_STATUS[$i]}" -eq 127 ]] || grep -q 'No such file or directory' "$W/out-$i.log"; then
    fail "${PROBE_NAMES[$i]}: the guard did not run (rc ${PROBE_STATUS[$i]}), so this probe proves nothing"
  elif ! grep -q '^FAIL' "$W/out-$i.log"; then
    fail "${PROBE_NAMES[$i]}: the guard failed without naming an assertion"
  else
    echo "ok ${PROBE_NAMES[$i]}"
  fi
done

if [[ "$FAILS" -eq 0 ]]; then
  echo "test-gates-image-tools-blindspots: PASS ($PROBES probes, guard failed on every one)"
  exit 0
fi
echo "test-gates-image-tools-blindspots: $FAILS of $PROBES probe(s) did not make the guard fail"
exit 1
