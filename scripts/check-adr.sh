#!/bin/bash
#
# check-adr.sh — read-only mechanical checks for docs/adr/*.md.
#
# Validates ADR lifecycle consistency (ADR-053) and governance rules (ADR-055):
#   1. Status vocabulary — every ADR declares Proposed, Accepted, Deprecated,
#      or "Superseded by ADR-NNN".
#   2. Exactly-one-status — no file declares two statuses. Only Status
#      lines/blocks count; body-text mentions of other statuses do not.
#   3. Bidirectional links — every "Superseded by ADR-NNN" target exists and
#      declares a "Supersedes" back-reference to the source.
#   4. Filename-wins — a title number (ADR-NNN in the first heading) matches
#      the filename NNN when present.
#   5. NNN uniqueness — no two files share a number. Retired numbers (deleted
#      files, e.g. 013-ip-pools) do not fail.
#   6. INDEX-vs-file consistency — every ADR row in docs/adr/INDEX.md names
#      a status matching the file's Status line.
#   7. Base collision (only with --base <ref>) — an NNN that the base branch
#      already allocated to a DIFFERENT filename is a collision even though
#      the branch tree alone is self-consistent. This is the "the number was
#      free on my branch but taken on main" failure (2026-10-19: 085 twice,
#      then 086), which checks 1-6 cannot see because they never read the base.
#
# Dated audit reports (audit-report-*.md) carry no Status and are excluded.
# Read-only: no network, no cluster access, no writes.
#
# Usage: check-adr.sh [--base <ref>] [--help]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
ADR_DIR="$REPO_ROOT/docs/adr"
INDEX_FILE="$ADR_DIR/INDEX.md"

usage() {
  cat <<'EOF'
Usage: check-adr.sh [--base <ref>] [--help]

Run read-only mechanical checks over docs/adr/*.md (excluding dated
audit-report-*.md files, which carry no Status):

  1. Status vocabulary (Proposed | Accepted | Deprecated | Superseded by ADR-NNN)
  2. Exactly-one-status per file (Status lines/blocks only; body text ignored)
  3. Bidirectional supersession links (target exists + Supersedes back-reference)
  4. Filename-wins title numbers (title ADR-NNN matches filename NNN)
  5. NNN uniqueness (retired numbers are not failures)
  6. INDEX-vs-file status consistency
  7. Base collision — with --base <ref>, fail when the base allocates an NNN
     to a different filename than the branch does (base-relative)

--base <ref>   Also run check 7 against this ref (e.g. forgejo/main). Without
               it the script stays branch-local, exactly as before. A ref that
               does not resolve is a usage error (exit 2), never a silent skip.

Exits 0 with a PASS summary when all checks hold, non-zero with FAIL
details (file:line) otherwise. No network, no cluster, read-only.
EOF
}

BASE_REF=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)
      if [[ $# -lt 2 ]]; then
        echo "check-adr.sh: --base needs a ref" >&2
        usage >&2
        exit 2
      fi
      BASE_REF="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

FAILURES=()
fail() { FAILURES+=("$1"); }

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# First line number matching a Status section heading:
# "## Status" (any level), "# Status", or a bare "Status" line.
# Only headings in the metadata zone count: a Status heading must appear
# before the first non-Status section heading (template examples deeper in
# the document, e.g. ADR-053's own format illustration, are not statuses).
status_heading_line() {
  local f="$1" h s
  h="$(grep -n -E '^(#{1,6}[[:space:]]+Status|Status)[[:space:]]*$' "$f" 2>/dev/null \
    | head -n 1 | cut -d: -f1 || true)"
  [[ -z "$h" ]] && return 0
  s="$(grep -n -E '^#{1,6}[[:space:]]' "$f" 2>/dev/null \
    | awk -F: -v h="$h" '$1 != 1 && $1 != h' | head -n 1 | cut -d: -f1 || true)"
  if [[ -z "$s" ]] || [[ "$h" -lt "$s" ]]; then
    printf '%s' "$h"
  fi
  return 0
}

# First line number of any "#" heading, or "" if none.
first_hash_heading_line() {
  grep -m1 -n '^#' "$1" 2>/dev/null | cut -d: -f1 || true
}

# Line numbers to ignore when counting status declarations:
# fenced code blocks (``` ... ```) and "Related ADRs" sections, whose
# Superseded-by echoes and format examples are cross-references, not
# status declarations.
excluded_ranges() {
  awk '
    /^```/ { in_fence = !in_fence; next }
    in_fence { print NR; next }
    /^#{1,6}[[:space:]]/ {
      if ($0 ~ /^#{1,6}[[:space:]]+Related/) { in_related = 1 } else { in_related = 0 }
      next
    }
    in_related { print NR }
  ' "$1"
}

# Declaration line inside a Status section: first content line after the
# heading (skips blanks, "---" rules, and further headings).
section_decl_line() {
  awk -v start="$2" 'NR > start && $0 !~ /^[[:space:]]*$/ && $0 !~ /^[[:space:]]*---+[[:space:]]*$/ && $0 !~ /^#{1,6}[[:space:]]/ { print NR; exit }' "$1"
}

# Normalize a raw status declaration to "class:target".
# Classes: proposed | accepted | deprecated | superseded:<int> | INVALID:<text>
normalize_status() {
  local raw="$1" t n
  t="$(printf '%s' "$raw" | sed -e 's/\*//g' -e 's/`//g')"
  t="$(printf '%s' "$t" | sed -E -e 's/\[([^][]*)\]\([^)]*\)/\1/g')"
  t="$(printf '%s' "$t" | sed -E -e 's/^[[:space:]]*-[[:space:]]+//')"
  if printf '%s' "$t" | grep -q -E '^[[:space:]]*Status[[:space:]]*:'; then
    t="$(printf '%s' "$t" | sed -E -e 's/^[[:space:]]*Status[[:space:]]*:[[:space:]]*//')"
  fi
  t="$(printf '%s' "$t" | sed -E -e 's/[[:space:]]*\(.*\)[[:space:]]*$//')"
  t="$(printf '%s' "$t" | sed -E -e 's/^[[:space:]]+//;s/[[:space:]]+$//')"
  if printf '%s' "$t" | grep -q -E -i '^Superseded[[:space:]]+by'; then
    n="$(printf '%s' "$t" | sed -n -E -e 's/.*ADR[- ]?([0-9]+).*/\1/p')"
    if [[ -z "$n" ]]; then
      printf 'INVALID:%s' "$t"
    else
      printf 'superseded:%d' "$((10#$n))"
    fi
  elif printf '%s' "$t" | grep -q -E -i '^Proposed'; then
    printf 'proposed:'
  elif printf '%s' "$t" | grep -q -E -i '^Accepted'; then
    printf 'accepted:'
  elif printf '%s' "$t" | grep -q -E -i '^Deprecated'; then
    printf 'deprecated:'
  else
    printf 'INVALID:%s' "$t"
  fi
}

# Normalize an INDEX.md status cell to "class:target" (same shape as above).
normalize_index_cell() {
  local cell="$1" n
  if printf '%s' "$cell" | grep -q -E -i 'Superseded[[:space:]]+by[[:space:]]+ADR[- ]?[0-9]+'; then
    n="$(printf '%s' "$cell" | sed -n -E -e 's/.*ADR[- ]?([0-9]+).*/\1/p')"
    printf 'superseded:%d' "$((10#$n))"
  elif printf '%s' "$cell" | grep -q -E -i '\bProposed\b'; then
    printf 'proposed:'
  elif printf '%s' "$cell" | grep -q -E -i '\bAccepted\b'; then
    printf 'accepted:'
  elif printf '%s' "$cell" | grep -q -E -i '\bDeprecated\b'; then
    printf 'deprecated:'
  else
    printf 'INVALID:%s' "$cell"
  fi
}

# Human-readable form of a normalized "class:target" value.
display_status() {
  case "$1" in
    superseded:*) printf 'Superseded by ADR-%03d' "${1#superseded:}" ;;
    proposed:*) printf 'Proposed' ;;
    accepted:*) printf 'Accepted' ;;
    deprecated:*) printf 'Deprecated' ;;
    MISSING:*) printf '(no status)' ;;
    *) printf '%s' "$1" ;;
  esac
}

# ---------------------------------------------------------------------------
# Collect ADR files
# ---------------------------------------------------------------------------
shopt -s nullglob
ADR_FILES=("$ADR_DIR"/[0-9][0-9][0-9]-*.md)
shopt -u nullglob

if [[ ${#ADR_FILES[@]} -eq 0 ]]; then
  echo "FAIL: no ADR files found in $ADR_DIR" >&2
  exit 1
fi
if [[ ! -f "$INDEX_FILE" ]]; then
  echo "FAIL: missing $INDEX_FILE" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Optional base view (check 7): NNN -> filename as the base ref sees it
# ---------------------------------------------------------------------------
declare -A BASE_NNN_FILE
BASE_ACTIVE=0
if [[ -n "$BASE_REF" ]]; then
  if ! git -C "$REPO_ROOT" rev-parse --verify --quiet "${BASE_REF}^{commit}" >/dev/null; then
    echo "check-adr.sh: base ref '$BASE_REF' does not resolve in $REPO_ROOT; fetch it first (e.g. git fetch forgejo)" >&2
    exit 2
  fi
  while IFS= read -r bfile; do
    [[ -z "$bfile" ]] && continue
    bnnn="$(printf '%s' "$bfile" | sed -n -E -e 's/^([0-9]{3})-.*\.md$/\1/p')"
    [[ -z "$bnnn" ]] && continue
    BASE_NNN_FILE["$bnnn"]="$bfile"
  done < <(git -C "$REPO_ROOT" ls-tree --name-only "$BASE_REF:docs/adr/" 2>/dev/null || true)
  if [[ ${#BASE_NNN_FILE[@]} -eq 0 ]]; then
    echo "check-adr.sh: no ADR files visible at $BASE_REF:docs/adr/ — wrong ref or missing directory" >&2
    exit 2
  fi
  BASE_ACTIVE=1
fi

declare -A STATUS_OF TARGET_OF STATUS_LINE_OF NNN_OF
declare -A NNN_COUNT NNN_FILES
TOTAL=${#ADR_FILES[@]}

# ---------------------------------------------------------------------------
# Per-file scan (feeds checks 1-5)
# ---------------------------------------------------------------------------
for f in "${ADR_FILES[@]}"; do
  base="$(basename "$f")"
  fname_nnn="$(printf '%s' "$base" | sed -n -E -e 's/^([0-9]{3})-.*/\1/p')"
  NNN_OF["$f"]="$fname_nnn"
  NNN_COUNT["$fname_nnn"]=$(( ${NNN_COUNT["$fname_nnn"]:-0} + 1 ))
  NNN_FILES["$fname_nnn"]="${NNN_FILES["$fname_nnn"]:-}${NNN_FILES["$fname_nnn"]:+ }$f"

  # --- Check 4 (data): filename-wins title number ---
  first_h="$(first_hash_heading_line "$f")"
  if [[ -n "$first_h" ]]; then
    htext="$(sed -n "${first_h}p" "$f")"
    hnum="$(printf '%s' "$htext" | grep -o -E -i 'ADR[- ]?[0-9]+' | head -n 1 | grep -o -E '[0-9]+' || true)"
    if [[ -n "$hnum" ]]; then
      if [[ "$((10#$hnum))" -ne "$((10#$fname_nnn))" ]]; then
        fail "[4] filename-wins: $f:$first_h: title number ADR-$hnum != filename NNN $fname_nnn"
      fi
    fi
  fi

  # --- Status declarations (checks 1 + 2 data) ---
  # A declaration is a Status section block in the metadata zone, or an
  # inline "Status:" / bare "Superseded by" metadata line. Body-text prose
  # never matches those anchored patterns; fenced code blocks and
  # "Related ADRs" echoes are explicitly excluded. A stray second Status
  # line anywhere else in the file counts (006-style dual).
  declare -A decl_text=()
  hline="$(status_heading_line "$f")"
  if [[ -n "$hline" ]]; then
    dline="$(section_decl_line "$f" "$hline" || true)"
    if [[ -n "$dline" ]]; then
      decl_text["$dline"]="$(sed -n "${dline}p" "$f")"
    fi
  fi
  # shellcheck disable=SC2207
  excl=( $(excluded_ranges "$f") )
  while IFS= read -r match; do
    [[ -z "$match" ]] && continue
    mline="${match%%:*}"
    skip=0
    for e in ${excl[@]+"${excl[@]}"}; do
      [[ "$mline" == "$e" ]] && { skip=1; break; }
    done
    [[ "$skip" -eq 1 ]] && continue
    if [[ -z "${decl_text[$mline]:-}" ]]; then
      decl_text["$mline"]="${match#*:}"
    fi
  done < <(grep -n -E \
    -e '^[[:space:]]*[-*]?[[:space:]]*\*{0,2}Status(:\*{1,2}|\*{0,2}:)[[:space:]]*[^[:space:]]' \
    -e '^[[:space:]]*[-*]?[[:space:]]*\*{0,2}Superseded[[:space:]]+by(:\*{1,2}|\*{0,2}:?)[[:space:]]*(\[|ADR)' \
    "$f" || true)

  # shellcheck disable=SC2207
  sorted_lines=( $(printf '%s\n' "${!decl_text[@]}" | sort -n) )
  count=${#sorted_lines[@]}
  if [[ "$count" -eq 0 ]]; then
    fail "[1] vocabulary: $f: no Status declaration found"
    STATUS_OF["$f"]="MISSING:"
    STATUS_LINE_OF["$f"]="1"
    continue
  fi
  if [[ "$count" -gt 1 ]]; then
    detail=""
    for dl in "${sorted_lines[@]}"; do
      detail+="$f:$dl: ${decl_text[$dl]}; "
    done
    fail "[2] exactly-one-status: $f:${sorted_lines[0]}: $count status declarations (${detail%; })"
  fi
  # Record the first declaration as the file's status (check 1 judges it).
  dline="${sorted_lines[0]}"
  dtext="${decl_text[$dline]}"
  STATUS_LINE_OF["$f"]="$dline"
  norm="$(normalize_status "$dtext")"
  STATUS_OF["$f"]="$norm"
  if [[ "$norm" == INVALID:* ]]; then
    fail "[1] vocabulary: $f:$dline: invalid status '${norm#INVALID:}' (raw: $dtext)"
  elif [[ "$norm" == superseded:* ]]; then
    TARGET_OF["$f"]="${norm#superseded:}"
  fi
done

# --- Check 5: NNN uniqueness ---
for nnn in $(printf '%s\n' "${!NNN_COUNT[@]}" | sort); do
  if [[ "${NNN_COUNT[$nnn]}" -gt 1 ]]; then
    fail "[5] uniqueness: NNN $nnn shared by: ${NNN_FILES[$nnn]}"
  fi
done

# --- Check 7: NNN collision against the base (only with --base) ---
if [[ "$BASE_ACTIVE" -eq 1 ]]; then
  for f in "${ADR_FILES[@]}"; do
    nnn="${NNN_OF[$f]}"
    bfile="${BASE_NNN_FILE[$nnn]:-}"
    if [[ -n "$bfile" ]] && [[ "$bfile" != "$(basename "$f")" ]]; then
      fail "[7] base-collision: docs/adr/$(basename "$f") reuses NNN $nnn, which $BASE_REF already allocates to $bfile — take the next free number and update the INDEX row"
    fi
  done
fi

# --- Check 3: bidirectional supersession links ---
for f in "${ADR_FILES[@]}"; do
  norm="${STATUS_OF[$f]:-}"
  [[ "$norm" == superseded:* ]] || continue
  src_nnn="${NNN_OF[$f]}"
  tgt_int="${TARGET_OF[$f]}"
  tgt_padded="$(printf '%03d' "$tgt_int")"
  shopt -s nullglob
  candidates=("$ADR_DIR"/"$tgt_padded"-*.md)
  shopt -u nullglob
  if [[ ${#candidates[@]} -eq 0 ]]; then
    fail "[3] bidirectional: $f:${STATUS_LINE_OF[$f]}: supersession target ADR-$tgt_padded does not exist"
    continue
  fi
  tgt="${candidates[0]}"
  backref=0
  while IFS= read -r sline; do
    nums="$(printf '%s' "$sline" | grep -o -E -i 'ADR[- ]?[0-9]+' || true)"
    [[ -z "$nums" ]] && continue
    while IFS= read -r m; do
      [[ -z "$m" ]] && continue
      n="$(printf '%s' "$m" | grep -o -E '[0-9]+')"
      if [[ "$((10#$n))" -eq "$((10#$src_nnn))" ]]; then
        backref=1
        break 2
      fi
    done <<< "$nums"
  done < <(grep -i -E 'Supersede?s?' "$tgt" || true)
  if [[ "$backref" -eq 0 ]]; then
    fail "[3] bidirectional: $f:${STATUS_LINE_OF[$f]}: $(basename "$tgt") has no Supersedes back-reference to ADR-$src_nnn"
  fi
done

# --- Check 6: INDEX-vs-file consistency ---
index_rows=0
while IFS= read -r row; do
  lineno="${row%%:*}"
  line="${row#*:}"
  file="$(printf '%s' "$line" | sed -n -E -e 's/^[|][[:space:]]*\[[^]]*\]\(([^)]+)\).*/\1/p')"
  [[ -z "$file" ]] || [[ "$file" != *.md ]] && continue
  cell="$(printf '%s' "$line" | awk -F'[|]' '{print $4}')"
  [[ -z "$cell" ]] && continue
  index_rows=$((index_rows + 1))
  fpath="$ADR_DIR/$file"
  if [[ ! -f "$fpath" ]]; then
    fail "[6] index: $INDEX_FILE:$lineno: row references missing file $file"
    continue
  fi
  want="$(normalize_index_cell "$cell")"
  got="${STATUS_OF[$fpath]:-MISSING:}"
  if [[ "$want" == INVALID:* ]]; then
    fail "[6] index: $INDEX_FILE:$lineno: unparseable status cell '$cell' for $file"
  elif [[ "$want" != "$got" ]]; then
    fail "[6] index: $INDEX_FILE:$lineno: INDEX status '$(display_status "$want")' != file status '$(display_status "$got")' ($file:${STATUS_LINE_OF[$fpath]:-?})"
  fi
done < <(grep -n -E '^[|][[:space:]]*\[' "$INDEX_FILE" || true)

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
if [[ "$BASE_ACTIVE" -eq 1 ]]; then
  echo "ADR check: $TOTAL files, $index_rows INDEX rows, base=$BASE_REF ($(git -C "$REPO_ROOT" rev-parse --short "$BASE_REF"))"
else
  echo "ADR check: $TOTAL files, $index_rows INDEX rows"
fi
ACTIVE_CHECKS="1 2 3 4 5 6"
if [[ "$BASE_ACTIVE" -eq 1 ]]; then
  ACTIVE_CHECKS="$ACTIVE_CHECKS 7"
fi
for c in $ACTIVE_CHECKS; do
  n=0
  for m in "${FAILURES[@]}"; do
    [[ "$m" == "[$c]"* ]] && n=$((n + 1))
  done
  case $c in
    1) label="status vocabulary" ;;
    2) label="exactly-one-status" ;;
    3) label="bidirectional links" ;;
    4) label="filename-wins" ;;
    5) label="NNN uniqueness" ;;
    6) label="INDEX-vs-file consistency" ;;
    7) label="base collision" ;;
  esac
  if [[ "$n" -eq 0 ]]; then
    echo "[$c] $label: OK"
  else
    echo "[$c] $label: $n problem(s)"
  fi
done

if [[ ${#FAILURES[@]} -eq 0 ]]; then
  if [[ "$BASE_ACTIVE" -eq 1 ]]; then
    echo "PASS: all 7 checks hold over $TOTAL ADR files ($index_rows INDEX rows verified; NNN collisions checked against $BASE_REF)"
  else
    echo "PASS: all 6 checks hold over $TOTAL ADR files ($index_rows INDEX rows verified)"
  fi
  exit 0
else
  echo "FAIL: ${#FAILURES[@]} problem(s):"
  for m in "${FAILURES[@]}"; do
    echo "  $m"
  done
  exit 1
fi
