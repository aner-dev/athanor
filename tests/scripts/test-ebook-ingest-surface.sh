#!/usr/bin/env bash
# Offline surface check: no credential values, credential CLI flags or vault
# root literals may enter the ebook-ingest surfaces. The Komga default base
# URL is an explicit, overridable default (KOMGA_URL), same as the ABS lane —
# it is documented, not baked.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

impl_files=(
  scripts/ebook-manual-ingest.py
  scripts/ebook-import.py
)
doc_files=(
  docs/guides/ebook-manual-ingest.md
  mise/tasks/ebook/ingest
  .agents/skills/ebook-ingest/SKILL.md
)

# Assembled so this checker does not itself embed the banned vault root.
vault_root="/home/""aner""/pkm"
if rg -n -F -e "$vault_root" -e '~/pkm' -e 'pkm-privado' "${impl_files[@]}" "${doc_files[@]}"; then
  printf 'surface FAIL: baked vault root literal\n' >&2
  exit 1
fi

if rg -n '(KOMGA_PASSWORD|KOMGA_EMAIL|api_key|token|password|secret)[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"']{4,}["'"'"']' "${impl_files[@]}"; then
  printf 'surface FAIL: credential-shaped literal in implementation\n' >&2
  exit 1
fi

if rg -n -- '--password|--api-key|--token' "${impl_files[@]}" mise/tasks/ebook/ingest; then
  printf 'surface FAIL: credential CLI flag in implementation\n' >&2
  exit 1
fi

printf 'surface ok: %d implementation/document files checked\n' \
  "$((${#impl_files[@]} + ${#doc_files[@]}))"
