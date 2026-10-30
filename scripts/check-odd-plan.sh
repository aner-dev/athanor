#!/bin/bash
set -euo pipefail

# Validate the shape of an ODD feature document against the harness contract.
#
# The shape is defined by the harness, not by this repo:
#   <gentle-pi>/assets/orchestrator-memory.md § Organic feature continuity
# This script asserts the harness's four parts (header, Specs, Tasks, Log) plus
# THREE repo rules: S6 (a task marked done must cite its handoff envelope in the
# Log), the header-metadata rule (Status lifecycle), and the lane rule (Active
# plans carry a valid Lane: verdict). Those rules are what
# make the close-out obligation and the plan lifecycle unforgettable WITHOUT
# repeating a paragraph inside every plan. See
# docs/conventions/odd-plan-standard.md.
#
# Usage:
#   scripts/check-odd-plan.sh [file...]
#   No args = every odd/tasks/*.md.
#
# POSIX-ish bash + grep/awk only: no mise, node or python, because the repo's
# git hooks must not depend on the toolchain.

FILES=("$@")
if [ "${#FILES[@]}" -eq 0 ]; then
  shopt -s nullglob
  FILES=(odd/tasks/*.md)
  shopt -u nullglob
fi

if [ "${#FILES[@]}" -eq 0 ]; then
  echo "check-odd-plan: no plan files found (looked for odd/tasks/*.md)."
  exit 1
fi

# Body of a '## <name>' section; the heading is matched as a prefix so that
# '## Specs (verbatim, user)' still counts.
section() { # $1 = section name, $2 = file
  awk -v h="^## $1" 'BEGIN{s=0} $0 ~ h {s=1; next} /^## /{s=0} s' "$2"
}

PASS=0
FAIL=0
FAILED=()

for f in "${FILES[@]}"; do
  if [ ! -f "$f" ]; then
    printf 'FAIL %s\n  - file does not exist\n' "$f"
    FAIL=$((FAIL + 1)); FAILED+=("$f"); continue
  fi

  ERRS=()

  # 1. Header: at least three lines before the first '## ', naming a branch.
  HL=$(awk '/^## /{exit} {n++} END{print n+0}' "$f")
  if [ "$HL" -lt 3 ]; then
    ERRS+=("header: ${HL} line(s) before the first '## ' heading (need at least 3)")
  fi
  # SIGPIPE-safe: test with awk instead of `head | grep -q`; under pipefail an
  # early-exiting grep can SIGPIPE its producer (rc=141) and `!` inverts that
  # into a FALSE shape failure once the piped data is large enough.
  if ! awk -v n="$HL" 'NR<=n && /Branch `/ { found = 1 } END { exit !found }' "$f"; then
    ERRS+=("header: no branch line (expected 'Branch \`<type>/<slug>\`')")
  fi

  # 2. Specs: section present, with at least one numbered requirement.
  SPECS="$(section Specs "$f")"
  if [ -z "$SPECS" ]; then
    ERRS+=("missing '## Specs' section")
  elif ! grep -qE '^- \*\*S#?[0-9]+' <<< "$SPECS"; then
    ERRS+=("'## Specs' has no numbered requirement (expected '- **S1** ...' or '- **S#1** ...')")
  fi

  # 3. Tasks: section present; every task line carries an ID, an S# link and a route.
  TASKS="$(section Tasks "$f")"
  if [ -z "$TASKS" ]; then
    ERRS+=("missing '## Tasks' section")
  else
    while IFS= read -r line; do
      case "$line" in
        "- T"*) ;;
        *) continue ;;
      esac
      id="$(printf '%s' "$line" | sed -nE 's/^- (T[0-9]+).*/\1/p')"
      grep -qE 'S#?[0-9]+' <<< "$line" || ERRS+=("task ${id:-?}: no linked S# (expected 'S1' or 'S#1')")
      grep -q 'Route:' <<< "$line" || ERRS+=("task ${id:-?}: no 'Route:' marker")
    done <<< "$TASKS"
  fi

  # 4. Log: section present, with an L1 entry holding the verbatim request.
  LOG="$(section Log "$f")"
  if [ -z "$LOG" ]; then
    ERRS+=("missing '## Log' section")
  elif ! grep -qE '^- L1([^0-9]|$)' <<< "$LOG"; then
    ERRS+=("'## Log' has no L1 entry (the user's original request, verbatim)")
  fi

  # 5. S6: every task marked [x] cites its handoff envelope in a Log entry.
  # The task ID is matched with a word boundary so T1 does not match T11.
  if [ -n "$TASKS" ] && [ -n "$LOG" ]; then
    while IFS= read -r line; do
      case "$line" in
        "- T"*"[x]"*) ;;
        *) continue ;;
      esac
      id="$(printf '%s' "$line" | sed -nE 's/^- (T[0-9]+).*/\1/p')"
      [ -n "$id" ] || continue
      if ! printf '%s\n' "$LOG" | awk -v id="$id" '
            /^- L/ && index($0, "handoff/") > 0 && $0 ~ ("(^|[^A-Za-z0-9])" id "([^0-9]|$)") { found = 1 }
            END { exit !found }
          '; then
        ERRS+=("task ${id} is marked [x] but no '## Log' entry cites its handoff envelope (odd/<feature>/handoff/<phase>) together with ${id}")
      fi
    done <<< "$TASKS"
  fi

  # 6. Header metadata: Status lifecycle (docs/conventions/odd-plan-standard.md).
  # Header lines only, never a new ## section. Status + Date required; links
  # optional but validated (path must exist, backlink must match).
  HDR="$(awk '/^## /{exit} {print}' "$f")"
  STATUS="$(awk '/^Status:/{print; exit}' <<< "$HDR")"
  if [ -z "$STATUS" ]; then
    ERRS+=("header: no 'Status:' line (expected 'Status: Draft|Active|Closed')")
  else
    grep -qE '^Status: (Draft|Active|Closed)([^A-Za-z]|$)' <<< "$STATUS" \
      || ERRS+=("header: invalid Status (expected 'Status: Draft|Active|Closed', got '${STATUS}')")
    grep -qE 'Date: [0-9]{4}-[0-9]{2}-[0-9]{2}' <<< "$STATUS" \
      || ERRS+=("header: no 'Date: YYYY-MM-DD' on the Status line (last Status change)")
  fi
  BF="$(basename "$f")"
  for LABEL in Supersedes Superseded-by; do
    LINE="$(awk -v l="^${LABEL}:" '$0 ~ l {print; exit}' <<< "$HDR")"
    [ -n "$LINE" ] || continue
    TGT="$(sed -nE 's/^[^`]*`([^`]*\.md)`.*/\1/p' <<< "$LINE")"
    [ -n "$TGT" ] || TGT="$(sed -nE 's/^[^:]*:[[:space:]]*([^[:space:]]+\.md).*/\1/p' <<< "$LINE")"
    if [ -z "$TGT" ]; then
      ERRS+=("header: '${LABEL}:' carries no .md path")
      continue
    fi
    if [ ! -f "$TGT" ]; then
      ERRS+=("header: '${LABEL}: ${TGT}' points at a missing file")
      continue
    fi
    BACK="Supersedes"
    if [ "$LABEL" = "Supersedes" ]; then BACK="Superseded-by"; fi
    if grep -qE '^Status:' "$TGT"; then
      BL="$(awk -v l="^${BACK}:" '$0 ~ l {print; exit}' "$TGT")"
      case "$BL" in
        *"$BF"*) ;;
        *) ERRS+=("header: target '${TGT}' has Status but no backlink '${BACK}: ...${BF}...' (fix belongs to the target's owning feature)") ;;
      esac
    fi
  done

  # 7. Lane: Active plans carry a routing verdict (docs/conventions/odd-plan-standard.md).
  # Draft/Closed plans may carry it; Active plans must. Vocabulary is closed:
  # L2-L3 local | instant | disposable-full | live | none.
  LANELINE="$(awk -v l="^Lane:" '$0 ~ l {print; exit}' <<< "$HDR")"
  ISACTIVE="$(grep -qE '^Status: Active([^A-Za-z]|$)' <<< "$STATUS" && echo yes || echo no)"
  if [ -z "$LANELINE" ]; then
    if [ "$ISACTIVE" = "yes" ]; then
      ERRS+=("header: Active plan has no 'Lane:' line (expected 'Lane: L2-L3 local|instant|disposable-full|live|none')")
    fi
  else
    grep -qE '^Lane: (L2-L3 local|instant|disposable-full|live|none)([^A-Za-z]|$)' <<< "$LANELINE" \
      || ERRS+=("header: invalid Lane (expected 'Lane: L2-L3 local|instant|disposable-full|live|none', got '${LANELINE}')")
  fi

  if [ "${#ERRS[@]}" -eq 0 ]; then
    printf 'PASS %s\n' "$f"
    PASS=$((PASS + 1))
  else
    printf 'FAIL %s\n' "$f"
    for e in "${ERRS[@]}"; do printf '  - %s\n' "$e"; done
    FAIL=$((FAIL + 1)); FAILED+=("$f")
  fi
done

echo "check-odd-plan: PASS ${PASS} | FAIL ${FAIL}"
if [ "$FAIL" -gt 0 ]; then
  printf 'failing plan(s): %s\n' "${FAILED[*]}" >&2
  exit 1
fi
exit 0
