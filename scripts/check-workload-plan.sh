#!/bin/bash
# check-workload-plan.sh — the plan-side (application half) gate of the pre-PR
# testing phase.
#
# Contract: odd/tasks/testing-harness.md S4 (no vendored per-workload asset) and
# S5 ("crear un contrato estandarizado de un 'testing analisis' ... y que esta
# TOTALLY DECOUPLED from the 'testing baseline contract'"). Procedure:
# docs/conventions/workload-conformance-standard.md — §2 (where and when), §3
# (what a full plan contains), §6 (fail-closed when no testable surface exists),
# §9 (§9 lists the plan-side rules that are review-only today and names the two
# that are cheap to automate: file presence, and a filled assertion table; this
# runner is where they land). Template:
# tests/conformance/workload-plan-TEMPLATE.md.
#
# OFFLINE and structural by construction. It reads one Markdown file and nothing
# else:
#   - no cluster access, no kubeconfig, no `kubectl` — not even a version probe;
#   - no secret read: no SOPS manifest, no OpenBao, no secret path resolution.
#     A plan names secret paths and env var names only (standard §5), so the
#     plan file itself is not material to protect;
#   - no network, no `git`, no fetch.
#
# What a PASS proves: the plan exists, it is in its full phase, and its
# assertion table has no empty or placeholder row. What it does NOT prove — so a
# green is never over-read:
#   - that any command in the plan runs, is read-only, or that its `Expected`
#     value is the *right* one: a well-shaped plan can still assert the wrong
#     thing, and only executing it can tell;
#   - the §1 fix-locus test: an assertion that duplicates the envelope half is a
#     reviewer's question, answered by reading the `Cannot prove` column;
#   - that a fetch-log row's source was actually fetched at plan time;
#   - the §8 no-secret-value rule: a command that would print a value is a
#     reviewer's catch, not a grep's.
#
# What it checks, per plan file (per `## Workload: <name>` block when one file
# carries several, which §2 allows and one-file-per-workload does not):
#   1. presence — the file exists and is more than a stub;
#   2. phase    — `post-exec full`, not `T0 skeleton`: the skeleton is
#                 exec-readiness, the full plan is the pre-PR artifact (§2);
#   3. shape    — fetch log, testable-surface census, assertions and verdict
#                 sections exist, with the columns §3/§4.2 fix;
#   4. filled   — no empty, `-`, `n/a` or <template placeholder> cell; `W#`
#                 runs 1..n; the census is answered (no `unknown`); engine is
#                 pinned (not `latest`); lane and evidence class come from their
#                 closed sets (standard §3, §5);
#   5. §6 block — a plan whose census finds no `present` surface carries the
#                 explicit `NO TESTABLE SURFACE` block (absent surfaces, fetch
#                 attempts, what was ruled out) and its verdict is
#                 `unverifiable`, never `accepted`.
#
# Fail-closed: a section, column or cell the contract requires and the file does
# not have is a VIOLATION, never a silent pass. An absent plan is INCOMPLETE —
# "not written yet", not "fine".
#
# Usage:
#   scripts/check-workload-plan.sh [plan.md]
#   scripts/check-workload-plan.sh --help
#
# With no argument, every odd/*/testing-plan.md on the branch is checked.
#
# Exit codes:
#   0  FILLED      every plan is present, in its full phase, and shaped
#   1  VIOLATION   a plan exists but is malformed — missing section or column,
#                  empty or placeholder cell, unanswered census, §6 block
#                  missing or contradicted
#   2  INCOMPLETE  the plan is absent, a stub, or still a `T0 skeleton`: the
#                  pre-PR testing phase has not been produced yet
#   3  usage error (unknown argument, more than one path)
#
# Requires: bash + POSIX text tools only (awk/sed/grep/tr), because the branch's
# pre-PR checks must run on a bare shell. No mise, no python.
#
# INCOMPLETE is not a pass. The pre-PR testing phase is the pair — this plan
# verdict plus `scripts/check-testing-contract.sh`'s envelope verdict — and
# INCOMPLETE on either side is a gap the human resolves (docs/testing/principles.md).

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}" || {
  echo "FAIL: cannot enter repo root ${ROOT}" >&2
  exit 1
}

US=$'\x1f'

usage() {
  cat <<'EOF'
Usage: scripts/check-workload-plan.sh [plan.md] [--help]

Plan-side (application half) gate of the pre-PR testing phase: checks that
odd/<feat>/testing-plan.md exists, is in its `post-exec full` phase, and is
shaped the way docs/conventions/workload-conformance-standard.md §3 requires.

With no argument every odd/*/testing-plan.md on the branch is checked. Nothing
is read except that file: no cluster access, no secret read, no network.

Checks, per plan file (per `## Workload:` block when one file carries several):
  presence  the file exists and is more than a stub
  phase     `post-exec full`, not `T0 skeleton`
  shape     fetch log, testable-surface census, assertions and verdict sections
            exist, with the columns §3 and §4.2 fix
  filled    no empty / `-` / `n/a` / <template placeholder> cell, `W#` runs
            1..n, the census is answered (no `unknown`), the engine is pinned
            (not `latest`), lane and evidence class come from their closed sets
  §6        a plan whose census finds no `present` surface carries an explicit
            `NO TESTABLE SURFACE` block (absent surfaces, fetch attempts, what
            was ruled out) and its verdict is `unverifiable`

Exit codes:
  0  FILLED      every plan present, full-phase and shaped
  1  VIOLATION   a plan exists but is malformed — never silently tolerated
  2  INCOMPLETE  the plan is absent, a stub, or still a `T0 skeleton`: the
                 pre-PR testing phase has not been produced yet
  3  usage error (unknown argument, more than one path)

INCOMPLETE is not a pass. The phase verdict is the pair — this plan verdict plus
`scripts/check-testing-contract.sh`'s envelope verdict — and INCOMPLETE on
either side stays a gap for the human.

A PASS is shape only: it never claims a command runs, that an `Expected` value
is the right one, or that the plan's assertions are decoupled from the envelope
half (the §1 fix-locus test is a reviewer's question).
EOF
}

# ---- arguments --------------------------------------------------------------

PLAN=""
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    -)
      printf 'FAIL: "-" is not a plan path; pass the file or run with no argument\n\n' >&2
      usage >&2
      exit 3
      ;;
    -*)
      printf 'FAIL: unknown argument: %s\n\n' "$arg" >&2
      usage >&2
      exit 3
      ;;
    *)
      if [ -n "$PLAN" ]; then
        printf 'FAIL: at most one plan path (got: %s and %s)\n\n' "$PLAN" "$arg" >&2
        usage >&2
        exit 3
      fi
      PLAN="$arg"
      ;;
  esac
done

FILES=()
if [ -z "$PLAN" ]; then
  shopt -s nullglob
  FILES=(odd/*/testing-plan.md)
  shopt -u nullglob
  if [ "${#FILES[@]}" -eq 0 ]; then
    echo "check-workload-plan: no odd/*/testing-plan.md on this branch."
    echo "verdict: INCOMPLETE (absent) — the plan-side half of the pre-PR testing"
    echo "phase has not been written. Start from the T0 skeleton"
    echo "(tests/conformance/workload-plan-TEMPLATE.md), standard §2."
    exit 2
  fi
else
  FILES=("$PLAN")
fi

# ---- helpers ----------------------------------------------------------------

trim() { printf '%s' "$1" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'; }

# Body of the section whose heading matches ERE $1 (case-insensitive), from that
# heading down to the next heading of the same or a higher level. Markdown only:
# a keyword inside a `>` note or a table cell never opens a section.
section_body() { # reads the document on stdin
  awk -v kw="$1" '
    function hlevel(s) { return match(s, /^#+/) ? RLENGTH : 0 }
    {
      lvl = hlevel($0)
      if (open && lvl > 0 && lvl <= startlvl) open = 0
      if (!open && lvl > 0 && tolower($0) ~ tolower(kw)) { open = 1; startlvl = lvl; next }
      if (open) print
    }
  '
}

# Every table row in stdin, one per line, cells joined by US. First field is H
# for the header row and R for a data row; `|---|` separator rows and all
# non-table lines are dropped.
table_lines() {
  US="$US" awk '
    function t(s) { gsub(/^[ \t]+/, "", s); gsub(/[ \t]+$/, "", s); return s }
    BEGIN { hdr = 0; us = ENVIRON["US"] }
    {
      if ($0 !~ /^[ \t]*\|/) next
      # A command cell legitimately contains a shell pipe; markdown requires it
      # escaped as backslash-pipe. Protect that pair before splitting and restore
      # it inside the cell, so a plan with `curl ... | grep` does not shift every
      # column after it.
      gsub(/\\\|/, "\036")
      n = split($0, raw, "|")
      if (n < 3) next
      joined = ""
      for (i = 2; i < n; i++) { raw[i] = t(raw[i]); joined = joined raw[i] }
      if (joined ~ /^[-: ]*$/) next
      tag = hdr ? "R" : "H"; hdr = 1
      out = tag
      for (i = 2; i < n; i++) { gsub(/\036/, "|", raw[i]); out = out us raw[i] }
      print out
    }
  '
}

# Why cell $1 does not count as filled (nothing when it does). The placeholders
# are the template's: an unedited copy of it must never read as a plan (§2).
unfilled_reason() {
  local t
  t="$(trim "$1")"
  if [ -z "$t" ]; then printf 'empty'; return 0; fi
  case "$t" in
    -|--|---|—|–) printf 'a dash'; return 0 ;;
  esac
  case "$(printf '%s' "$t" | tr '[:upper:]' '[:lower:]')" in
    n/a|tbd) printf "'%s'" "$t"; return 0 ;;
  esac
  if printf '%s' "$t" | grep -Eq '<[A-Za-z][^>]*>'; then
    printf 'an unfilled placeholder (%s)' "$t"
  fi
}

# Index of the first cell of header line $1 whose text matches ERE $2
# (case-insensitive). Index 0 holds the H/R tag, so returned indexes are 1-based
# against cell order. Nothing and rc=1 when no cell matches.
col_index() {
  local i c
  local -a cells=()
  IFS="$US" read -r -a cells <<< "$1"
  for ((i = 1; i < ${#cells[@]}; i++)); do
    c="$(printf '%s' "${cells[$i]}" | tr '[:upper:]' '[:lower:]')"
    if printf '%s' "$c" | grep -Eq "$2"; then printf '%s' "$i"; return 0; fi
  done
  return 1
}

# Value of the bullet whose bold label matches ERE $2 inside text $1 ('' when
# absent). Used for the §6 block, whose fields are bullets, not table cells.
bullet_field() {
  printf '%s\n' "$1" | sed -nE "s/^[[:space:]]*[-*][[:space:]]*\\*\\*($2):?\\*\\*[[:space:]]*(.*)$/\\2/p" | head -n 1
}

# Split a table section into its header line (HDR_LINE) and data rows (ROWS),
# appending a message tagged $2 when the section has no parseable table.
# Args: $1 = section text, $2 = message prefix.
parse_table() {
  HDR_LINE=""
  ROWS=()
  local l
  while IFS= read -r l; do
    case "$l" in
      H"$US"*) [ -z "$HDR_LINE" ] && HDR_LINE="$l" ;;
      R"$US"*) ROWS+=("$l") ;;
    esac
  done < <(printf '%s\n' "$1" | table_lines)
  if [ -z "$HDR_LINE" ]; then
    ERRS+=("$2: no table header row")
    return 1
  fi
  return 0
}

# Append a message for every cell of data row $1 that is not filled, naming the
# column from header line $2. $3 = message prefix.
check_row_filled() { # $1 = data row, $2 = header line, $3 = prefix
  local i reason
  local -a rcells=() hcells=()
  IFS="$US" read -r -a rcells <<< "$1"
  IFS="$US" read -r -a hcells <<< "$2"
  for ((i = 1; i < ${#rcells[@]}; i++)); do
    reason="$(unfilled_reason "${rcells[$i]}")"
    if [ -n "$reason" ]; then
      ERRS+=("${3}: column '$(trim "${hcells[$i]#\`}")' is ${reason}")
    fi
  done
}

# Effective value of a closed-set cell: trim, drop backticks and bold markers.
cell_value() { trim "$(printf '%s' "$1" | sed -E 's/`//g; s/\*//g')"; }

# ---- per-segment checks -----------------------------------------------------

ERRS=()
T0_TAGS=()
SEG_STATUS=""

# Check one plan body (whole file, or one `## Workload:` block of it). $1 is the
# message prefix ('' for a single-block file), $2 the text. Sets SEG_STATUS to
# `full`, `t0` or `bad`, and appends violations to ERRS.
check_segment() {
  local tag="$1" seg="$2"
  SEG_STATUS="bad"
  FETCH_IDS=""

  # --- 2. phase (§2): one phase, and it is the pre-PR one --------------------
  local phase_raw has_t0=0 has_full=0
  phase_raw="$(printf '%s\n' "$seg" \
    | sed -nE 's/^[[:space:]]*[-*][[:space:]]*\**Phase:\**[[:space:]]*(.*)$/\1/p' \
    | head -n 1)"
  printf '%s' "$phase_raw" | grep -qi 'T0 skeleton' && has_t0=1
  printf '%s' "$phase_raw" | grep -qi 'post-exec full' && has_full=1
  if [ -z "$(trim "$phase_raw")" ]; then
    ERRS+=("${tag}phase: no '- **Phase:**' line (expected 'T0 skeleton' or 'post-exec full')")
    return 0
  elif [ "$has_t0" = 1 ] && [ "$has_full" = 1 ]; then
    ERRS+=("${tag}phase: names both phases ('$(trim "$phase_raw")'); a plan is one or the other, delete the other value")
    return 0
  elif [ "$has_t0" = 1 ]; then
    SEG_STATUS="t0"
    T0_TAGS+=("${tag:-whole plan}")
    return 0
  elif [ "$has_full" != 1 ]; then
    ERRS+=("${tag}phase: '$(trim "$phase_raw")' is neither 'T0 skeleton' nor 'post-exec full'")
    return 0
  fi

  # --- 3a. header fields (§3 field rules) ----------------------------------
  local f_engine f_lane
  f_engine="$(printf '%s\n' "$seg" \
    | sed -nE 's/^[[:space:]]*[-*][[:space:]]*\**[Ee]ngine[^:]*:[[:space:]]*(.*)$/\1/p' \
    | head -n 1)"
  local reason
  reason="$(unfilled_reason "$f_engine")"
  if [ -n "$reason" ]; then
    ERRS+=("${tag}engine: the pinned engine/version field is ${reason} (standard §3)")
  elif printf '%s' "$(cell_value "$f_engine")" | grep -qiE '(^|[^a-z])latest([^a-z]|$)'; then
    ERRS+=("${tag}engine: 'latest' is not a pin — name the version the image pin or chartRef declares (standard §3)")
  fi

  f_lane="$(printf '%s\n' "$seg" \
    | sed -nE 's/^[[:space:]]*[-*][[:space:]]*\**[Ll]ane[^:]*:[[:space:]]*(.*)$/\1/p' \
    | head -n 1)"
  reason="$(unfilled_reason "$f_lane")"
  if [ -n "$reason" ]; then
    ERRS+=("${tag}lane: the lane field is ${reason} (docs/conventions/implementation-lanes.md)")
  elif ! printf '%s' "$(printf '%s' "$(cell_value "$f_lane")" | tr '[:upper:]' '[:lower:]')" \
    | grep -qE '(l2-l3 local|instant|disposable-full|live)([^a-z]|$)'; then
    ERRS+=("${tag}lane: '$(cell_value "$f_lane")' is not one of L2-L3 local | instant | disposable-full | live")
  fi

  local f_feature f_intake
  f_feature="$(printf '%s\n' "$seg" \
    | sed -nE 's/^[[:space:]]*[-*][[:space:]]*\**[Ff]eature[^:]*:[[:space:]]*(.*)$/\1/p' \
    | head -n 1)"
  reason="$(unfilled_reason "$f_feature")"
  [ -n "$reason" ] && ERRS+=("${tag}feature: the feature-doc field is ${reason} (expected odd/tasks/<feat>.md, standard §2)")
  f_intake="$(printf '%s\n' "$seg" \
    | sed -nE 's/^[[:space:]]*[-*][[:space:]]*\**[Ii]ntake[^:]*:[[:space:]]*(.*)$/\1/p' \
    | head -n 1)"
  reason="$(unfilled_reason "$f_intake")"
  [ -n "$reason" ] && ERRS+=("${tag}intake: the deployment-intent intake field is ${reason} (docs/conventions/deployment-intent.md)")

  # --- 3b/4. fetch log (§3, §4.3: no fetch row, no assertion) --------------
  local fl
  fl="$(printf '%s\n' "$seg" | section_body 'fetch[ _-]*log')"
  if [ -z "$fl" ]; then
    ERRS+=("${tag}fetch log: no 'Fetch log' section (standard §3)")
  else
    parse_table "$fl" "${tag}fetch log"
    if [ -n "$HDR_LINE" ]; then
      local layer_col src_col fetched_col decided_col i lreason
      layer_col="$(col_index "$HDR_LINE" '^layer')" || layer_col=""
      src_col="$(col_index "$HDR_LINE" '^source')" || src_col=""
      fetched_col="$(col_index "$HDR_LINE" '^fetched')" || fetched_col=""
      decided_col="$(col_index "$HDR_LINE" 'what it decided')" || decided_col=""
      if [ -z "$layer_col" ]; then
        ERRS+=("${tag}fetch log: table header has no 'Layer' column (standard §3)")
      fi
      if [ -z "$src_col" ]; then
        ERRS+=("${tag}fetch log: table header has no 'Source' column (standard §3)")
      fi
      if [ -z "$fetched_col" ]; then
        ERRS+=("${tag}fetch log: table header has no 'Fetched' column (standard §3)")
      fi
      if [ -z "$decided_col" ]; then
        ERRS+=("${tag}fetch log: table header has no 'What it decided' column (standard §3)")
      fi
      if [ "${#ROWS[@]}" -eq 0 ]; then
        ERRS+=("${tag}fetch log: no row — every assertion must cite a source (§4.3)")
      fi
      for ((i = 0; i < ${#ROWS[@]}; i++)); do
        check_row_filled "${ROWS[$i]}" "$HDR_LINE" "${tag}fetch log row $((i + 1))"
        fid="$(printf '%s\n' "${ROWS[$i]}" | awk -F"$US" '{print $2}' | sed -E 's/[*` ]//g')"
        if printf '%s' "$fid" | grep -qE '^F[0-9]+$'; then
          FETCH_IDS="${FETCH_IDS} ${fid}"
        fi
        if [ -n "$layer_col" ]; then
          local -a rcells=()
          IFS="$US" read -r -a rcells <<< "${ROWS[$i]}"
          lreason="$(unfilled_reason "${rcells[$layer_col]:-}")"
          if [ -z "$lreason" ] && ! printf '%s' "$(cell_value "${rcells[$layer_col]:-}")" | grep -qE '^L[0-3]$'; then
            ERRS+=("${tag}fetch log row $((i + 1)): layer '$(cell_value "${rcells[$layer_col]:-}")' is not L0-L3 (§4)")
          fi
        fi
      done
    fi
  fi

  # --- 3c/4/5. testable-surface census (§4.2, §6) --------------------------
  local ce
  ce="$(printf '%s\n' "$seg" | section_body 'census')"
  local present_count=0
  if [ -z "$ce" ]; then
    ERRS+=("${tag}census: no 'Testable surface census' section (standard §3, §4.2)")
  else
    parse_table "$ce" "${tag}census"
    if [ -n "$HDR_LINE" ]; then
      local s_col p_col e_col i cval sreason
      s_col="$(col_index "$HDR_LINE" '^surface')" || s_col=""
      p_col="$(col_index "$HDR_LINE" '^present')" || p_col=""
      e_col="$(col_index "$HDR_LINE" '^evidence')" || e_col=""
      if [ -z "$s_col" ] || [ -z "$p_col" ]; then
        ERRS+=("${tag}census: table header needs 'Surface' and 'Present' columns (§4.2)")
      fi
      if [ -z "$e_col" ]; then
        ERRS+=("${tag}census: table header needs 'Evidence' column (§4.2 — cite the source that decided it)")
      fi
      if [ "${#ROWS[@]}" -eq 0 ]; then
        ERRS+=("${tag}census: no row — §6 is only auditable against a full census (§4.2)")
      fi
      for ((i = 0; i < ${#ROWS[@]}; i++)); do
        local -a rcells=()
        IFS="$US" read -r -a rcells <<< "${ROWS[$i]}"
        local rid="row $((i + 1))"
        if [ -n "$s_col" ]; then
          sreason="$(unfilled_reason "${rcells[$s_col]:-}")"
          if [ -n "$sreason" ]; then
            ERRS+=("${tag}census: ${rid} surface name is ${sreason}")
            rid="row $((i + 1))"
          else
            rid="'$(cell_value "${rcells[$s_col]}")'"
          fi
        fi
        if [ -n "$p_col" ]; then
          cval="$(printf '%s' "$(cell_value "${rcells[$p_col]:-}")" | tr '[:upper:]' '[:lower:]')"
          case "$cval" in
            present) present_count=$((present_count + 1)) ;;
            absent) ;;
            unknown)
              ERRS+=("${tag}census: ${rid} is still 'unknown' — a full plan answers the census (§3)")
              continue
              ;;
            *)
              ERRS+=("${tag}census: ${rid} present column is '${cval}', expected present | absent | unknown (§4.2)")
              continue
              ;;
          esac
          if [ -n "$e_col" ]; then
            sreason="$(unfilled_reason "${rcells[$e_col]:-}")"
            if [ -n "$sreason" ]; then
              ERRS+=("${tag}census: ${rid} evidence is ${sreason} — cite the source that decided it (§4.2)")
            fi
          fi
        fi
      done
    fi
  fi

  # --- 3d/4. assertions (§3: the table is the plan) ------------------------
  # The §6 marker is read before the assertion table because the block REPLACES
  # it: a workload with no testable surface carries §6 instead of §4, not both.
  local nt="" nots_marker=0
  if printf '%s\n' "$seg" | grep -q 'NO TESTABLE SURFACE'; then
    nots_marker=1
    nt="$(printf '%s\n' "$seg" | section_body 'no testable surface')"
    # The marker can survive without its heading: fall back to the whole body so
    # deleting the heading cannot hide an empty field inside the block.
    [ -n "$nt" ] || nt="$seg"
  fi

  local as
  as="$(printf '%s\n' "$seg" | section_body 'assertions')"
  if [ -z "$as" ] && [ "$nots_marker" -eq 0 ]; then
    ERRS+=("${tag}assertions: no 'Assertions' section (standard §3)")
  elif [ -n "$as" ]; then
    parse_table "$as" "${tag}assertions"
    if [ -n "$HDR_LINE" ]; then
      local q_col c_col e_col k_col l_col f_col p_col need
      q_col="$(col_index "$HDR_LINE" 'business question')" || q_col=""
      c_col="$(col_index "$HDR_LINE" 'command')" || c_col=""
      e_col="$(col_index "$HDR_LINE" 'expected')" || e_col=""
      k_col="$(col_index "$HDR_LINE" 'class')" || k_col=""
      l_col="$(col_index "$HDR_LINE" 'lane')" || l_col=""
      f_col="$(col_index "$HDR_LINE" '^fetch')" || f_col=""
      p_col="$(col_index "$HDR_LINE" 'cannot prove')" || p_col=""
      for need in "business question:$q_col" "command:$c_col" "expected:$e_col" \
        "class:$k_col" "lane:$l_col" "fetch:$f_col" "cannot prove:$p_col"; do
        if [ -z "${need#*:}" ]; then
          ERRS+=("${tag}assertions: table header has no '${need%%:*}' column (standard §3)")
        fi
      done
      if [ "${#ROWS[@]}" -eq 0 ]; then
        ERRS+=("${tag}assertions: no W# row — a full plan carries at least one assertion, or a §6 block instead")
      fi
      local i expect_w=1
      for ((i = 0; i < ${#ROWS[@]}; i++)); do
        local -a rcells=()
        IFS="$US" read -r -a rcells <<< "${ROWS[$i]}"
        local wid
        wid="$(cell_value "${rcells[1]:-}")"
        check_row_filled "${ROWS[$i]}" "$HDR_LINE" "${tag}assertions${wid:+ ${wid}}"
        if ! printf '%s' "$wid" | grep -qE '^W[0-9]+$'; then
          ERRS+=("${tag}assertions: row $((i + 1)) does not start with a W# id (got '${wid}')")
          continue
        fi
        if [ "$wid" != "W${expect_w}" ]; then
          ERRS+=("${tag}assertions: ${wid} is out of sequence — expected W${expect_w} (§3: W# consecutive)")
        fi
        expect_w=$((expect_w + 1))
        if [ -n "$k_col" ]; then
          local kval
          kval="$(printf '%s' "$(cell_value "${rcells[$k_col]:-}")" | tr '[:upper:]' '[:lower:]')"
          case "$kval" in
            api-read|log-assert|lane-mutation|human-attest) ;;
            *) ERRS+=("${tag}assertions ${wid}: class '${kval}' is not api-read | log-assert | lane-mutation | human-attest (§5)") ;;
          esac
        fi
        if [ -n "$l_col" ]; then
          local lval
          lval="$(printf '%s' "$(cell_value "${rcells[$l_col]:-}")" | tr '[:upper:]' '[:lower:]')"
          if ! printf '%s' "$lval" | grep -qE '(l2-l3 local|instant|disposable-full|live)([^a-z]|$)'; then
            ERRS+=("${tag}assertions ${wid}: lane '${lval}' is not L2-L3 local | instant | disposable-full | live")
          fi
        fi
        if [ -n "$f_col" ]; then
          local fval fref
          fval="$(cell_value "${rcells[$f_col]:-}")"
          if [ -z "$(printf '%s' "$fval" | grep -oE 'F[0-9]+')" ]; then
            ERRS+=("${tag}assertions ${wid}: fetch cites no F# row — every assertion points back to a fetch-log row (§4.3)")
          else
            for fref in $(printf '%s' "$fval" | grep -oE 'F[0-9]+'); do
              case " ${FETCH_IDS} " in
                *" ${fref} "*) ;;
                *) ERRS+=("${tag}assertions ${wid}: fetch cites '${fref}' with no such row in the fetch log (§4.3)") ;;
              esac
            done
          fi
        fi
      done
    fi
  fi

  # --- 5. the §6 fail-closed block ----------------------------------------
  if [ "$nots_marker" -eq 1 ]; then
    local nf nreason
    for nf in "Absent surfaces" "Fetch attempts" "Ruled out explicitly"; do
      nreason="$(unfilled_reason "$(bullet_field "$nt" "$nf")")"
      if [ -n "$nreason" ]; then
        ERRS+=("${tag}§6 block: '${nf}' is ${nreason} — the block is what makes 'no surface' auditable (§6)")
      fi
    done
  elif [ "$present_count" -eq 0 ]; then
    ERRS+=("${tag}§6 block: the census finds no 'present' surface, so the plan must carry an explicit 'NO TESTABLE SURFACE' block (§6) — not an envelope assert under a plan heading")
  fi

  # --- 3e/5. verdict (§3, §6) ---------------------------------------------
  local ve
  ve="$(printf '%s\n' "$seg" | section_body 'verdict')"
  if [ -z "$ve" ]; then
    ERRS+=("${tag}verdict: no 'Verdict' section (standard §3)")
  else
    local vline vcell tok verdicts="" nverdicts=0
    vline="$(printf '%s\n' "$ve" \
      | grep -iE '^[[:space:]]*\|[[:space:]]*`?\**[Ww]orkload verdict' | head -n 1)"
    if [ -z "$vline" ]; then
      ERRS+=("${tag}verdict: no 'Workload verdict' row (expected accepted | rejected | unverifiable, §3)")
    else
      vcell="$(printf '%s' "$vline" | sed -E 's/^[[:space:]]*\|[^|]*\|//; s/[[:space:]]*\|[[:space:]]*$//')"
      while IFS= read -r tok; do
        tok="$(printf '%s' "$(cell_value "$tok")" | tr '[:upper:]' '[:lower:]')"
        case "$tok" in
          accepted|rejected|unverifiable) verdicts="${verdicts} ${tok}" ;;
        esac
      # `printf '%s\n'`: bash `read` drops a final line with no trailing
      # newline, which silently emptied this loop before.
      done < <(printf '%s\n' "$vcell" | tr '|' '\n')
      verdicts="$(trim "$verdicts")"
      if [ -z "$verdicts" ]; then
        ERRS+=("${tag}verdict: workload verdict is not one of accepted | rejected | unverifiable (got '$(cell_value "$vcell")')")
      else
        nverdicts="$(printf '%s\n' $verdicts | sort -u | wc -l | tr -d ' ')"
        if [ "$nverdicts" != "1" ]; then
          ERRS+=("${tag}verdict: workload verdict lists $(printf '%s' $verdicts | tr ' ' '|') — a verdict is one value, delete the closed set")
        elif [ "$nots_marker" -eq 1 ] && [ "$verdicts" != "unverifiable" ]; then
          ERRS+=("${tag}verdict: a NO TESTABLE SURFACE plan is 'unverifiable', never '${verdicts}' (§6)")
        fi
      fi
    fi
    if ! printf '%s\n' "$ve" | grep -qiE '^[[:space:]]*\|[[:space:]]*`?\**[Pp]re-PR phase'; then
      ERRS+=("${tag}verdict: no 'Pre-PR phase' row — the phase verdict is the pair, plan + envelope (§3)")
    fi
    if ! printf '%s\n' "$ve" | grep -qiE '^[[:space:]]*\|[[:space:]]*`?\**Assertions'; then
      ERRS+=("${tag}verdict: no 'Assertions' row (expected '<n passed / n failed / n not-run>', §3)")
    fi
    if ! printf '%s\n' "$ve" | grep -qiE '^[[:space:]]*\|[[:space:]]*`?\**Unverifiable surfaces'; then
      ERRS+=("${tag}verdict: no 'Unverifiable surfaces' row (§3)")
    fi
    if ! printf '%s\n' "$ve" | grep -qiE '^[[:space:]]*\|[[:space:]]*`?\**Blocked assertions'; then
      ERRS+=("${tag}verdict: no 'Blocked assertions' row (§3)")
    fi
    if ! printf '%s\n' "$ve" | grep -qiE '^[[:space:]]*\|[[:space:]]*`?\**Envelope verdict'; then
      ERRS+=("${tag}verdict: no 'Envelope verdict' row (this plan's envelope half, §3)")
    fi
  fi

  SEG_STATUS="full"
}

# ---- main loop --------------------------------------------------------------

PASSES=0
FAILS=0
PENDING=0
FAILED_FILES=()
PENDING_FILES=()

for f in "${FILES[@]}"; do
  ERRS=()
  T0_TAGS=()

  if [ ! -e "$f" ]; then
    printf 'INCOMPLETE  %s\n  - file does not exist (the plan is the pre-PR artifact, standard §2)\n' "$f"
    PENDING=$((PENDING + 1)); PENDING_FILES+=("$f")
    continue
  fi
  if [ ! -f "$f" ]; then
    printf 'FAIL  %s\n  - not a regular file\n' "$f"
    FAILS=$((FAILS + 1)); FAILED_FILES+=("$f")
    continue
  fi

  # A stub is not a plan: §2's T0 minimum is already larger than five lines.
  NONBLANK="$(grep -c '[^[:space:]]' "$f" 2>/dev/null | tr -d ' ')"
  if [ -z "$NONBLANK" ] || [ "$NONBLANK" -lt 5 ]; then
    printf 'INCOMPLETE  %s\n  - %s non-blank line(s): a stub, not a plan (fill the T0 skeleton first, standard §2)\n' \
      "$f" "${NONBLANK:-0}"
    PENDING=$((PENDING + 1)); PENDING_FILES+=("$f")
    continue
  fi

  # One plan body per `## Workload: <name>` block (§2), else the whole file.
  STARTS=()
  while IFS= read -r n; do
    [ -n "$n" ] && STARTS+=("$n")
  done < <(grep -niE '^##[[:space:]]+workload:' "$f" | cut -d: -f1)

  if [ "${#STARTS[@]}" -eq 0 ]; then
    check_segment "" "$(cat "$f")"
  else
    # Worst segment wins: one malformed block fails the file, and a skeleton
    # block keeps the file INCOMPLETE even beside a filled one.
    SEG_STATUS_AGG="full"
    TOTAL_LINES="$(wc -l < "$f")"
    for ((k = 0; k < ${#STARTS[@]}; k++)); do
      s="${STARTS[$k]}"
      if [ $((k + 1)) -lt "${#STARTS[@]}" ]; then e=$(( STARTS[k + 1] - 1 )); else e="$TOTAL_LINES"; fi
      wname="$(sed -n "${s}p" "$f" | sed -E 's/^##[[:space:]]+[Ww]orkload:[[:space:]]*//')"
      wname="$(trim "$wname")"
      check_segment "[Workload: ${wname:-block $((k + 1))}] " "$(sed -n "${s},${e}p" "$f")"
      case "$SEG_STATUS" in
        bad) SEG_STATUS_AGG="bad" ;;
        t0) [ "$SEG_STATUS_AGG" = "bad" ] || SEG_STATUS_AGG="t0" ;;
      esac
    done
    SEG_STATUS="$SEG_STATUS_AGG"
  fi

  if [ "${#ERRS[@]}" -gt 0 ] || [ "$SEG_STATUS" = "bad" ]; then
    printf 'FAIL  %s\n' "$f"
    for e in "${ERRS[@]}"; do printf '  - %s\n' "$e"; done
    [ "${#ERRS[@]}" -eq 0 ] && printf '  - phase: unusable (no full-plan phase detected)\n'
    FAILS=$((FAILS + 1)); FAILED_FILES+=("$f")
  elif [ "$SEG_STATUS" = "t0" ]; then
    printf 'INCOMPLETE  %s\n' "$f"
    printf '  - phase is T0 skeleton: %s — exec-ready, but the pre-PR phase needs post-exec full (standard §2)\n' \
      "$(trim "${T0_TAGS[*]}")"
    PENDING=$((PENDING + 1)); PENDING_FILES+=("$f")
  else
    printf 'PASS  %s\n' "$f"
    PASSES=$((PASSES + 1))
  fi
done

# ---- verdict ----------------------------------------------------------------

echo
printf 'check-workload-plan: PASS %d | FAIL %d | INCOMPLETE %d\n' \
  "$PASSES" "$FAILS" "$PENDING"

if [ "$FAILS" -gt 0 ]; then
  printf 'verdict: VIOLATION — %d malformed plan(s)\n' "$FAILS"
  printf 'failing plan(s): %s\n' "${FAILED_FILES[*]}" >&2
  echo "A plan that exists is held to the contract: fix the named cell or section (§3, §6)."
  exit 1
fi

if [ "$PENDING" -gt 0 ]; then
  printf 'verdict: INCOMPLETE — %d plan(s) absent, stub or still T0 skeleton\n' "$PENDING"
  echo "INCOMPLETE is not a pass: the pre-PR testing phase has not been produced yet."
  echo "Write the T0 skeleton, then the post-exec full plan before 'pr create' (standard §2)."
  exit 2
fi

echo "verdict: FILLED — every plan is present, full-phase and shaped."
echo "Shape only: this runner never proves a command runs, that an Expected value is"
echo "right, or that the plan's assertions are decoupled from the envelope half (§1)."
exit 0
