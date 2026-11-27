#!/usr/bin/env bash
#
# render-feishin-theme.sh — install the repository's file-backed Feishin theme
# pack into the desktop theme directory.
#
# The boundary this script keeps, and the reason it exists at all: only the
# theme FILES are config as code. Feishin keeps theme selection, the server URL
# and the username in its own renderer store, and the password in Electron's
# safeStorage. None of that is rendered here, and none of it belongs in Git.
#
# Usage: render-feishin-theme.sh [--dry-run] [--force] [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PACK="$SCRIPT_DIR/../templates/feishin/themes"

dry_run=0
force=0

usage() {
  printf '%s\n' \
    'Usage: render-feishin-theme.sh [--dry-run] [--force]' \
    '' \
    'Install templates/feishin/themes/* into:' \
    '  ${XDG_CONFIG_HOME:-$HOME/.config}/feishin/Themes' \
    '' \
    'Only theme files are written. Theme selection, server URL and username' \
    'stay in Feishin'"'"'s own store, and the password stays in the OS keyring:' \
    'this repository never holds any of them.' \
    '' \
    '  --dry-run  print the target and the files that would be written; write nothing' \
    '  --force    replace existing theme files, keeping each old file as <name>.bak' \
    '  --help     show this message'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) dry_run=1 ;;
    --force) force=1 ;;
    --help|-h) usage; exit 0 ;;
    *)
      printf 'error: unknown argument (expected --dry-run, --force or --help)\n' >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [[ ! -d "$PACK" ]]; then
  printf 'error: theme pack not found: %s\n' "$PACK" >&2
  exit 2
fi

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
target="$config_home/feishin/Themes"

shopt -s nullglob
files=("$PACK"/*.json "$PACK"/*.css)
shopt -u nullglob

if [[ ${#files[@]} -eq 0 ]]; then
  printf 'error: theme pack is empty: %s\n' "$PACK" >&2
  exit 2
fi

# A pack that mentions a credential is a pack that has drifted from its purpose.
if grep -qiE 'password|passwd|token|secret|api[_-]?key' "${files[@]}"; then
  printf 'error: theme pack mentions a credential-shaped key; refusing to render\n' >&2
  exit 2
fi

if [[ "$dry_run" -eq 1 ]]; then
  printf 'target: %s\n' "$target"
  printf 'would write:\n'
  for f in "${files[@]}"; do printf '  %s\n' "$(basename "$f")"; done
  printf 'not writing (--dry-run)\n'
  exit 0
fi

clashes=()
for f in "${files[@]}"; do
  [[ -e "$target/$(basename "$f")" ]] && clashes+=("$(basename "$f")")
done

# Refuse rather than clobber: a hand-edited theme is not recoverable from Git,
# because the theme directory is host state and is never committed.
if [[ ${#clashes[@]} -gt 0 && "$force" -eq 0 ]]; then
  printf 'error: refusing to overwrite existing theme files in %s:\n' "$target" >&2
  for c in "${clashes[@]}"; do printf '  %s\n' "$c" >&2; done
  printf 'Re-run with --force to replace them (each old file is kept as <name>.bak).\n' >&2
  exit 1
fi

mkdir -p "$target"
for f in "${files[@]}"; do
  name="$(basename "$f")"
  if [[ -e "$target/$name" ]]; then
    cp -p "$target/$name" "$target/$name.bak"
  fi
  cp "$f" "$target/$name"
done

printf 'installed %d theme file(s) into %s\n' "${#files[@]}" "$target"
printf 'Select the theme once in Feishin: that choice lives in its own store and is not rendered here.\n'
