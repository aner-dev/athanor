#!/usr/bin/env bash
# scripts/factura-e.sh — offline Factura E draft validation and CAE archive.
# Draft mechanics follow ADR-143 phase 1; ADR-144 makes preparation self-service
# (CANDIDATE_ONLY) and keeps emission human-owned. Deterministic and offline:
# never emits, signs, submits or files anything, and never prints field values,
# CUITs, amounts, clients or CAE material. Exit: 0 ready, 1 invalid, 2 usage/IO.
set -euo pipefail

usage() {
  cat <<'EOF'
usage:
  factura-e.sh draft --draft FILE
  factura-e.sh archive --pdf FILE --cae-file FILE --vault DIR --tipo ROLE --origen ENTITY --fecha YYYYMMDD
  factura-e.sh --help

Drafting and archiving only: the human issues the Factura E and captures the CAE.
Emission, signing and submission are refused (ADR-144).
EOF
}

fail_usage() {
  echo "ERROR: invalid invocation" >&2
  exit 2
}

report() { printf '%s: %s\n' "$1" "$2"; }

# Flat-JSON field reader. Missing key -> status 1; no value is ever echo'd on error.
json_get() { # $1 = key, $2 = file
  local key="$1" file="$2" match value
  match="$(grep -m1 -E "\"${key}\"[[:space:]]*:" "$file" 2>/dev/null || true)"
  [ -n "$match" ] || return 1
  value="${match#*:}"
  value="${value%%,*}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  if [ "${value:0:1}" = '"' ]; then
    value="${value#\"}"
    value="${value%\"}"
  fi
  printf '%s' "$value"
}

valid_date() { # $1 = YYYYMMDD
  local value="$1" year month day max
  [[ "$value" =~ ^[0-9]{8}$ ]] || return 1
  year=$((10#${value:0:4}))
  month=$((10#${value:4:2}))
  day=$((10#${value:6:2}))
  [ "$month" -ge 1 ] && [ "$month" -le 12 ] || return 1
  case "$month" in
    1|3|5|7|8|10|12) max=31 ;;
    4|6|9|11) max=30 ;;
    2)
      if [ $((year % 4)) -eq 0 ] && { [ $((year % 100)) -ne 0 ] || [ $((year % 400)) -eq 0 ]; }; then
        max=29
      else
        max=28
      fi
      ;;
  esac
  [ "$day" -ge 1 ] && [ "$day" -le "$max" ]
}

is_positive() { # $1 = unsigned integer or decimal
  local value="$1"
  [[ "$value" =~ ^[0-9]+([.][0-9]+)?$ ]] || return 1
  [[ "$value" =~ [1-9] ]] || return 1
}

check_equal() { # $1 = file, $2 = field, $3 = expected value (never printed)
  local file="$1" key="$2" expected="$3" value
  if ! value="$(json_get "$key" "$file")"; then
    report "$key" MISSING
    DRAFT_READY=0
    return
  fi
  if [ "$value" = "$expected" ]; then
    report "$key" OK
  else
    report "$key" INVALID
    DRAFT_READY=0
  fi
}

check_present() { # $1 = file, $2 = field
  local file="$1" key="$2" value
  if ! value="$(json_get "$key" "$file")"; then
    report "$key" MISSING
    DRAFT_READY=0
    return
  fi
  if [ -n "$value" ]; then
    report "$key" OK
  else
    report "$key" MISSING
    DRAFT_READY=0
  fi
}

check_date() { # $1 = file, $2 = field
  local file="$1" key="$2" value
  if ! value="$(json_get "$key" "$file")"; then
    report "$key" MISSING
    DRAFT_READY=0
    return
  fi
  if valid_date "$value"; then
    report "$key" OK
  else
    report "$key" INVALID
    DRAFT_READY=0
  fi
}

check_positive() { # $1 = file, $2 = field
  local file="$1" key="$2" value
  if ! value="$(json_get "$key" "$file")"; then
    report "$key" MISSING
    DRAFT_READY=0
    return
  fi
  if is_positive "$value"; then
    report "$key" OK
  else
    report "$key" INVALID
    DRAFT_READY=0
  fi
}

check_punto_vta() { # $1 = file
  local file="$1" value
  if ! value="$(json_get punto_vta "$file")"; then
    report punto_vta MISSING
    DRAFT_READY=0
  elif [[ "$value" =~ ^[0-9]+$ ]]; then
    report punto_vta OK
  else
    report punto_vta INVALID
    DRAFT_READY=0
  fi
}

cmd_draft() {
  local draft="" dir repo_root=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --draft) [ $# -ge 2 ] || fail_usage; draft="$2"; shift 2 ;;
      -h|--help) usage; return 0 ;;
      *) fail_usage ;;
    esac
  done
  [ -n "$draft" ] || fail_usage

  repo_root="$(git -C "$(dirname -- "${BASH_SOURCE[0]}")" rev-parse --show-toplevel 2>/dev/null || true)"
  dir="$(cd -- "$(dirname -- "$draft")" 2>/dev/null && pwd -P)" || fail_usage
  if [ -n "$repo_root" ] && { [ "$dir" = "$repo_root" ] || [[ "$dir" == "$repo_root"/* ]]; }; then
    echo "ERROR: draft must be outside the repository" >&2
    exit 2
  fi
  if [ ! -f "$draft" ] || [ ! -r "$draft" ]; then
    echo "ERROR: draft unreadable" >&2
    exit 2
  fi

  DRAFT_READY=1
  check_equal "$draft" cbte_tipo 19
  check_equal "$draft" tipo_expo 2
  check_date "$draft" fecha_pago
  check_date "$draft" fecha_cbte
  check_punto_vta "$draft"
  check_equal "$draft" punto_vta_fee_ws true
  check_present "$draft" moneda_id
  check_positive "$draft" moneda_ctz
  check_positive "$draft" importe_total
  check_present "$draft" cliente_id_impositivo

  if [ "$DRAFT_READY" -eq 0 ]; then
    echo "NOT READY"
    return 1
  fi
  echo "READY"
}

cmd_archive() {
  local pdf="" cae="" vault="" tipo="" origen="" fecha=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --pdf) [ $# -ge 2 ] || fail_usage; pdf="$2"; shift 2 ;;
      --cae-file) [ $# -ge 2 ] || fail_usage; cae="$2"; shift 2 ;;
      --vault) [ $# -ge 2 ] || fail_usage; vault="$2"; shift 2 ;;
      --tipo) [ $# -ge 2 ] || fail_usage; tipo="$2"; shift 2 ;;
      --origen) [ $# -ge 2 ] || fail_usage; origen="$2"; shift 2 ;;
      --fecha) [ $# -ge 2 ] || fail_usage; fecha="$2"; shift 2 ;;
      -h|--help) usage; return 0 ;;
      *) fail_usage ;;
    esac
  done
  [ -n "$pdf" ] && [ -n "$cae" ] && [ -n "$vault" ] && [ -n "$tipo" ] &&
    [ -n "$origen" ] && [ -n "$fecha" ] || fail_usage
  valid_date "$fecha" || fail_usage
  [[ "$tipo" =~ ^[A-Za-z0-9._-]+$ ]] || fail_usage
  [[ "$origen" =~ ^[A-Za-z0-9._-]+$ ]] || fail_usage
  [ -f "$pdf" ] && [ -r "$pdf" ] || fail_usage
  [ -f "$cae" ] && [ -r "$cae" ] || fail_usage
  command -v sha256sum >/dev/null 2>&1 || fail_usage

  # Refuse a git worktree vault unless facturas/ is ignored. No writes before this gate.
  local vault_abs current rest="" parent ancestor top sub rel
  case "$vault" in
    /*) vault_abs="$vault" ;;
    *) vault_abs="$PWD/$vault" ;;
  esac
  current="$vault_abs"
  while [ ! -d "$current" ]; do
    rest="/$(basename -- "$current")$rest"
    parent="$(dirname -- "$current")"
    [ "$parent" != "$current" ] || break
    current="$parent"
  done
  if [ -d "$current" ]; then
    ancestor="$(cd -- "$current" && pwd -P)"
    top="$(git -C "$ancestor" rev-parse --show-toplevel 2>/dev/null || true)"
    if [ -n "$top" ]; then
      if [ "$ancestor" = "$top" ]; then
        sub=""
      elif [[ "$ancestor" == "$top"/* ]]; then
        sub="${ancestor#"$top"/}"
      else
        sub=""
      fi
      rel="${sub}${rest}/facturas"
      rel="${rel#/}/"
      if ! git -C "$top" check-ignore -q -- "$rel" 2>/dev/null; then
        echo "ERROR: vault facturas directory is not git-ignored" >&2
        exit 2
      fi
    fi
  fi

  local yyyy_mm yyyy_mm_dd month_dir vault_final index rel_archivo dest n
  local sum_line pdf_hash candidate candidate_side csum_line archived=0
  yyyy_mm="${fecha:0:4}-${fecha:4:2}"
  yyyy_mm_dd="$yyyy_mm-${fecha:6:2}"
  mkdir -p -- "$vault_abs/facturas/$yyyy_mm"
  vault_final="$(cd -- "$vault_abs" && pwd -P)"
  month_dir="$vault_final/facturas/$yyyy_mm"
  index="$vault_final/facturas/index.csv"

  sum_line="$(sha256sum "$pdf")"
  pdf_hash="${sum_line%% *}"

  # Same PDF + same CAE already archived: reuse it, never append a second row.
  for candidate in "$vault_final"/facturas/*/*.pdf; do
    [ -f "$candidate" ] || continue
    csum_line="$(sha256sum "$candidate")"
    if [ "${csum_line%% *}" != "$pdf_hash" ]; then
      continue
    fi
    candidate_side="$candidate.cae"
    if [ -f "$candidate_side" ] && cmp -s -- "$cae" "$candidate_side"; then
      dest="$candidate"
      archived=1
      break
    fi
  done

  if [ "$archived" -eq 0 ]; then
    n=1
    while [ -e "$month_dir/$yyyy_mm_dd-$tipo-$origen-$n.pdf" ]; do
      n=$((n + 1))
    done
    dest="$month_dir/$yyyy_mm_dd-$tipo-$origen-$n.pdf"
    cp -- "$pdf" "$dest"
    (umask 077; : > "$dest.cae"; cat -- "$cae" > "$dest.cae")
    chmod 600 "$dest.cae"
    rel_archivo="facturas/$yyyy_mm/$yyyy_mm_dd-$tipo-$origen-$n.pdf"
  fi

  if [ ! -e "$index" ]; then
    printf '%s\n' 'fecha,tipo,origen,archivo,sha256,notas' > "$index"
  fi
  if [ "$archived" -eq 0 ]; then
    if ! grep -qF -- ",$rel_archivo,$pdf_hash," "$index"; then
      printf '%s,%s,%s,%s,%s,\n' "$fecha" "$tipo" "$origen" "$rel_archivo" "$pdf_hash" >> "$index"
    fi
  fi

  printf 'ARCHIVED: %s\n' "$dest"
  if [ "$archived" -eq 0 ]; then
    printf 'SIDECAR: %s (0600)\n' "$dest.cae"
  fi
  printf 'INDEX: %s\n' "$index"
}

fail_emission() {
  echo "ERROR: fiscal emission is human-owned (ADR-144); agent paths are draft and archive only" >&2
  exit 2
}

subcommand="${1:-}"
case "${subcommand,,}" in
  emit|submit|authorize|fexauthorize|wsfex|wsaa|sign|homologation|homologate) fail_emission ;;
esac

case "${1:-}" in
  --help|-h|help) usage; exit 0 ;;
  draft) shift; cmd_draft "$@" ;;
  archive) shift; cmd_archive "$@" ;;
  *) fail_usage ;;
esac
