#!/usr/bin/env bash
# Documentation link contract: relative markdown links and in-repo path
# references must resolve to something that exists.
#
# Why this exists: the docs cross-reference each other heavily (guide ->
# convention -> TIL) and nothing checked it. A dead `docs/conventions/x.md`
# is invisible in review and silently teaches a path that no longer exists.
#
# What it checks (offline, no network by design):
#   1. Relative markdown links [text](./other.md) -> the target exists.
#   Escape hatch: a backticked `upstream:path/to/file.go` states that the path
#   belongs to another project's tree. It is never checked, and it is the
#   honest alternative to writing a bare path that reads as if it were ours.
#
#   2. In-repo paths in backticks, e.g.
#      `apps/media/radarr/base/helm-release.yaml:214-216` -> the file part
#      exists. Resolved against the referring file's own directory FIRST (a
#      skill refers to its own `references/x.md`), then against the repo root.
#      Line numbers are NOT checked on purpose: they drift with every edit and
#      a drifting checker gets switched off.
# Anchors (#section), external URLs and images are out of scope, recorded here
# so nobody assumes they are covered.
#
# Baseline discipline (ci-workflow-standard): a checker may only become a GATE
# over "zero NEW findings vs a recorded baseline". The baseline lives in
# scripts/doc-links.baseline; a STALE baseline entry is itself a failure,
# otherwise the baseline rots into permanent amnesty.
#
# Usage:
#   scripts/check-doc-links.sh                    # compare against the baseline
#   scripts/check-doc-links.sh --list             # every finding, baseline ignored
#   scripts/check-doc-links.sh --update-baseline
#   scripts/check-doc-links.sh --include-history  # also scan docs/adr + docs/til
#   scripts/check-doc-links.sh docs/guides        # scope to a subtree
#
# Exit: 0 = no NEW findings and no stale baseline entries; 1 = otherwise.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
BASELINE="${REPO_ROOT}/scripts/doc-links.baseline"

mode="check"
include_history=0
roots=()
for arg in "$@"; do
  case "${arg}" in
    --list) mode="list" ;;
    --update-baseline) mode="update" ;;
    --include-history) include_history=1 ;;
    -h | --help)
      sed -n '2,32p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    -*)
      echo "check-doc-links: unknown flag ${arg}" >&2
      exit 2
      ;;
    *) roots+=("${arg}") ;;
  esac
done

cd "${REPO_ROOT}" || exit 2

# Default scope: LIVING references. Dated records (ADRs, TILs, postmortems)
# describe the tree as it was on their date, so flagging their paths as dead
# would punish accurate history. They are opt-in.
if [ "${#roots[@]}" -eq 0 ]; then
  roots=("docs/guides" "docs/conventions" "docs/research" ".agents/skills")
  [ -f AGENTS.md ] && roots+=("AGENTS.md")
  [ -f README.md ] && roots+=("README.md")
fi

shopt -s nullglob
mapfile -t docs < <(find "${roots[@]}" -type f -name '*.md' 2>/dev/null | sort)
if [ "${include_history}" -eq 1 ]; then
  mapfile -t hist < <(find docs/adr docs/til -type f -name '*.md' 2>/dev/null | sort)
  docs+=("${hist[@]}")
fi
shopt -u nullglob

if [ "${#docs[@]}" -eq 0 ]; then
  echo "check-doc-links: no markdown found under ${roots[*]}" >&2
  exit 2
fi

findings="$(mktemp)"
trap 'rm -f "${findings}"' EXIT

# path_exists <referring-dir> <reference>: the same text can mean "beside this
# document" (skills) or "from the repo root" (guides). Accept either.
path_exists() {
  [ -e "$1/$2" ] && return 0
  [ -e "${REPO_ROOT}/$2" ] && return 0
  return 1
}

for doc in "${docs[@]}"; do
  dir="$(dirname "${doc}")"

  # 1. Relative markdown links. Skip anchors, external schemes.
  while IFS= read -r target; do
    [ -n "${target}" ] || continue
    case "${target}" in
      http://* | https://* | mailto:* | tel:* | '#'*) continue ;;
    esac
    clean="${target%%#*}"
    [ -n "${clean}" ] || continue
    if [ "${clean#/}" != "${clean}" ]; then
      candidate="${REPO_ROOT}${clean}"
    else
      candidate="${dir}/${clean}"
    fi
    if [ ! -e "${candidate}" ]; then
      printf '%s\tdead-relative-link\t%s\n' "${doc}" "${target}" >>"${findings}"
    fi
  done < <(grep -oE '\]\([^)]+\)' "${doc}" 2>/dev/null | sed -e 's/^](//' -e 's/)$//' | grep -v '^$')

  # 2. In-repo paths in backticks (only those with a slash and a code/doc
  #    extension, so prose like `docs/` or `/data/media` stays quiet).
  # shellcheck disable=SC2016 # backticks here are literal: inline code spans
  while IFS= read -r ref; do
    [ -n "${ref}" ] || continue
    path="${ref%%:*}"
    [ -n "${path}" ] || continue
    # Absolute paths name the running host or a container filesystem, never
    # this repository (/etc/ntfy/server.yml, /tmp/inbox.json). Out of scope.
    case "${path}" in /*) continue ;; esac
    if ! path_exists "${dir}" "${path}"; then
      printf '%s\tdead-path-reference\t%s\n' "${doc}" "${ref}" >>"${findings}"
    fi
  done < <(grep -oE '`[A-Za-z0-9._/-]+\.(md|ya?ml|sh|json|py|go|ts|js|svg|toml)(:[0-9]+(-[0-9]+)?)?`' "${doc}" 2>/dev/null |
    sed -e 's/^`//' -e 's/`$//' | grep '/' | sort -u)

done

sort -u -o "${findings}" "${findings}"
total="$(wc -l <"${findings}" | tr -d ' ')"

if [ "${mode}" = "list" ]; then
  echo "check-doc-links: ${total} finding(s) across ${#docs[@]} file(s) (baseline ignored)"
  sed 's/\t/  ->  /g' "${findings}"
  exit 0
fi

if [ "${mode}" = "update" ]; then
  cp "${findings}" "${BASELINE}"
  echo "check-doc-links: baseline updated with ${total} finding(s) -> scripts/doc-links.baseline"
  exit 0
fi

if [ ! -f "${BASELINE}" ]; then
  echo "check-doc-links: no baseline at scripts/doc-links.baseline; record one with --update-baseline" >&2
  exit 2
fi

new_file="$(mktemp)"
stale_file="$(mktemp)"
base_file="$(mktemp)"
trap 'rm -f "${findings}" "${new_file}" "${stale_file}" "${base_file}"' EXIT

sort -u "${BASELINE}" >"${base_file}"
comm -23 "${findings}" "${base_file}" >"${new_file}"
comm -13 "${findings}" "${base_file}" >"${stale_file}"

new_count="$(wc -l <"${new_file}" | tr -d ' ')"
stale_count="$(wc -l <"${stale_file}" | tr -d ' ')"
base_count="$(wc -l <"${base_file}" | tr -d ' ')"

echo "check-doc-links: ${#docs[@]} file(s) scanned | findings ${total} | baseline ${base_count} | NEW ${new_count} | stale ${stale_count}"

status=0
if [ "${new_count}" -gt 0 ]; then
  echo
  echo "NEW findings (a link or path that no longer resolves):"
  sed 's/^/  /; s/\t/  ->  /g' "${new_file}"
  status=1
fi
if [ "${stale_count}" -gt 0 ]; then
  echo
  echo "STALE baseline entries (finding gone; shrink the baseline):"
  sed 's/^/  /; s/\t/  ->  /g' "${stale_file}"
  status=1
fi
if [ "${status}" -eq 0 ]; then
  echo "PASS: no new findings and no stale baseline entries"
fi
exit "${status}"
