#!/usr/bin/env bash
# XREF contract: every XREF-NNN referenced in Markdown must be registered once
# in docs/research/external-research-index.md, and its upstream path must exist
# when the private sysadmin mirror tree is present.
#
# Why: check-doc-links.sh treats backticked `upstream:` paths as a non-validated
# escape hatch (they belong to another tree). That makes it unsuitable as the
# only guard for cross-repo pointers; this validator closes that gap.
#
# CI safety: when SYSADMIN_RESEARCH_ROOT (default
# ~/workspaces/sysadmin.docs-homelab-research-migration) does not contain the
# mirror tree, the target check is SKIPped with a printed reason. Id checks
# always run. Override the root with SYSADMIN_RESEARCH_ROOT=<path>.
#
# Usage: bash scripts/check-external-index.sh
# Exit: 0 = PASS, 1 = broken id/upstream target, 2 = missing local index.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
INDEX="${REPO_ROOT}/docs/research/external-research-index.md"
SYSADMIN_ROOT="${SYSADMIN_RESEARCH_ROOT:-${HOME}/workspaces/sysadmin.docs-homelab-research-migration}"
MIRROR="${SYSADMIN_ROOT}/docs/research/homelab-acquisition-sources"

if [ ! -f "${INDEX}" ]; then
  echo "check-external-index: missing index at ${INDEX}" >&2
  exit 2
fi

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

# Indexed ids and their upstream paths. One row per id, one id per row.
awk -F'|' '/^\| XREF-[0-9]+ \|/ {
  id=$2; gsub(/^[ \t]+|[ \t]+$/, "", id);
  path=$4; gsub(/^[ \t]+|[ \t]+$/, "", path);
  if (path !~ /^upstream:sysadmin\//) { print id "\tMISSING"; next }
  sub(/^upstream:sysadmin\//, "", path);
  print id "\t" path;
}' "${INDEX}" | sort >"${WORK}/index.tsv"

cut -f1 "${WORK}/index.tsv" | sort >"${WORK}/defined"

# Referenced ids: every Markdown file in this repo, including ODD plans,
# handoffs and agent skills. The index's own table rows are part of that set;
# that is harmless, because a repeated *use* is not a duplicate definition.
: >"${WORK}/refs"
while IFS= read -r doc; do
  grep -oE 'XREF-[0-9]+' "${doc}" 2>/dev/null >>"${WORK}/refs" || true
done < <(find "${REPO_ROOT}" -type f -name '*.md' -not -path '*/.git/*' | sort)
sort -u -o "${WORK}/refs" "${WORK}/refs"

fail=0

duplicates="$(uniq -d "${WORK}/defined")"
if [ -n "${duplicates}" ]; then
  echo "check-external-index: FAIL — duplicated indexed id(s):"
  printf '  %s\n' ${duplicates}
  fail=1
fi

missing="$(comm -23 "${WORK}/refs" "${WORK}/defined")"
if [ -n "${missing}" ]; then
  echo "check-external-index: FAIL — referenced id(s) missing from the index:"
  printf '  %s\n' ${missing}
  fail=1
fi

checked=0
if [ ! -d "${MIRROR}" ]; then
  echo "check-external-index: SKIP upstream path check (mirror tree absent: ${MIRROR})"
else
  while IFS=$'\t' read -r id rel; do
    if [ "${rel}" = "MISSING" ]; then
      echo "check-external-index: FAIL — ${id} has no upstream:sysadmin/ path"
      fail=1
      continue
    fi
    checked=$((checked + 1))
    if [ ! -f "${SYSADMIN_ROOT}/${rel}" ]; then
      echo "check-external-index: FAIL — ${id} upstream target missing: ${rel}"
      fail=1
    fi
  done <"${WORK}/index.tsv"
fi

ref_count="$(wc -l <"${WORK}/refs" | tr -d ' ')"
def_count="$(wc -l <"${WORK}/defined" | tr -d ' ')"
echo "check-external-index: ${ref_count} referenced id(s) | ${def_count} indexed id(s) | ${checked} upstream path(s) checked"
if [ "${fail}" -eq 0 ]; then
  echo "PASS: all XREF ids registered once; upstream targets verified or skipped as documented"
fi
exit "${fail}"
