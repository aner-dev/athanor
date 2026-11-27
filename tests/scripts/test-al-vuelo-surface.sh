#!/usr/bin/env bash
# Offline surface check: no baked vault root, credential value, real Komga
# host or OCR/vision library may enter the al-vuelo implementation surfaces.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

impl_files=()
while IFS= read -r path; do impl_files+=("$path"); done < <(
  find scripts/al-vuelo mise/tasks/al-vuelo -type f | sort
)
doc_files=(
  docs/conventions/al-vuelo-capture.md
  docs/guides/al-vuelo-capture.md
  odd/al-vuelo-capture-bridge/testing-plan.md
)
all_files=("${impl_files[@]}" "${doc_files[@]}")

# Assembled so this checker does not itself embed the banned vault root.
vault_root="/home/""aner""/pkm"
if rg -n -F -e "$vault_root" -e '~/pkm' -e 'pkm-privado' -e 'komga.athanor.local' "${all_files[@]}"; then
  printf 'surface FAIL: baked vault root or real host literal\n' >&2
  exit 1
fi

if rg -n '(AL_VUELO_KOMGA_API_KEY|api_key|token|password|secret)[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"']{4,}["'"'"']' "${impl_files[@]}"; then
  printf 'surface FAIL: credential-shaped literal in implementation\n' >&2
  exit 1
fi

if rg -n -- '--api-key' "${impl_files[@]}"; then
  printf 'surface FAIL: credential CLI flag in implementation\n' >&2
  exit 1
fi

if rg -n '(pytesseract|easyocr|opencv|import[[:space:]]+cv2|vision_model)' "${impl_files[@]}"; then
  printf 'surface FAIL: OCR/vision library in implementation\n' >&2
  exit 1
fi

printf 'surface ok: %d implementation/document files checked\n' "${#all_files[@]}"
