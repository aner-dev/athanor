#!/usr/bin/env bash
#
# check-til-index.sh — FAIL when docs/til/README.md's `## Index` and the notes
# on disk disagree, in either direction.
#
# WHY: a hand-written list of a directory is a cache, and a cache without
# validation derives (the note this implements is
# docs/til/2026-11-13-hand-maintained-index-is-a-cache.md). It derived twice in
# two days: 21 notes unlisted at one point, then 5 more, plus a bullet listed
# twice. The failure is invisible from inside the file — every line that IS
# there looks perfect — so the only place the gap exists is the relation
# between the index and the directory, and nothing computes it unless something
# does. This script is that computation.
#
# It does NOT generate the list. The contract wants a human-readable,
# append-ordered bullet list (`- <filename>.md`), not a generated one, so the
# index gets a diff-check instead (the rule allows either).
#
# CHECKS — one line per problem, in the order they hurt:
#   missing    a note on disk with no index bullet. The real rot, and the one
#              nobody notices: an unlisted note cannot be found by searching
#              the index, so the index lies by omission about the newest notes.
#   dead       an index bullet naming a file that does not exist — a renamed
#              note, or a bullet that landed before its file (both happen when
#              the index line is written in a different commit than the note).
#   duplicate  the same note listed twice. Same rot, different shape: the
#              prose one-liners people verify this with (`grep -oP … | sort`)
#              cannot see it, and a duplicate makes "is it indexed?" a question
#              reading cannot answer. Present in the tree when this was written
#              (2026-11-04-gateway-envoy-bpf-host-routing.md, listed twice).
#
# SCOPE: `README.md` is the index, never a note, so it is never expected as a
# bullet; non-`.md` files are outside the contract's filename rule
# (`YYYY-MM-DD-slug.md`). Only the `## Index` section is read — the `## Contract`
# prose above it carries example filenames that are not entries.
#
# TOOLING: bash + awk + sort + comm + mktemp only. No ripgrep: it is a dev-only
# tool in mise.toml and absent from the CI image
# (docs/conventions/ci-workflow-standard.md), so a gate-family script must not
# depend on it.
#
# `set -uo pipefail` without `-e` on purpose: every drift class is collected
# before the verdict, because reporting one problem per run turns fixing an
# index into a guessing loop.
#
# Usage: check-til-index.sh [--root <dir>] [--quiet]
#   --root <dir>  directory holding README.md and the notes (default: docs/til).
#                 Exists so the check can be pointed at a fixture to prove it
#                 fails.
#   --quiet       exit code only. Nothing is wired to CI today.
#
# Exit codes: 0 index and directory agree, 1 drift (details on stdout),
#             2 usage error or unreadable root (a check that cannot run is not
#             a pass).
#
set -uo pipefail

# Every path below is repo-relative: pin the working directory so the check
# means the same thing however the script is invoked (a relative --root is
# resolved against the repo root, not the caller's directory).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$REPO_ROOT" || { echo "cannot enter repo root: $REPO_ROOT" >&2; exit 2; }

ROOT="docs/til"
QUIET=0

usage() {
  cat <<'EOF'
Usage: check-til-index.sh [--root <dir>] [--quiet]

Compare the `## Index` list in <dir>/README.md against the notes on disk and
report both directions: notes not indexed, index bullets with no file, and
notes listed twice.

  --root <dir>  directory with README.md + notes (default: docs/til;
                relative paths resolve from the repo root)
  --quiet       exit code only

Exits 0 when index and directory agree, 1 on drift (one line per problem),
2 on a usage error or a root without README.md. Read-only; no cluster.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      ROOT="${2%/}"
      shift 2
      ;;
    --quiet)
      QUIET=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

README="$ROOT/README.md"
if [[ -z "$ROOT" || ! -f "$README" ]]; then
  echo "no README.md at: ${README} (is --root right?)" >&2
  exit 2
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Index entries: bullets under `## Index` only, up to the next `## ` heading.
awk '
  /^## Index[[:space:]]*$/ { in_index = 1; next }
  in_index && /^## / { in_index = 0 }
  in_index && /^- / {
    entry = $0
    sub(/^- +/, "", entry)
    sub(/[[:space:]]+$/, "", entry)
    if (entry != "") print entry
  }
' "$README" > "$WORK/index.raw"

# Notes on disk: flat `*.md` in the root, README.md excluded. The glob skips
# non-`.md` files by construction; the -f test skips directories named `*.md`.
: > "$WORK/disk.raw"
for path in "$ROOT"/*.md; do
  [[ -f "$path" ]] || continue
  name="${path##*/}"
  [[ "$name" == "README.md" ]] && continue
  printf '%s\n' "$name" >> "$WORK/disk.raw"
done

sort "$WORK/index.raw" > "$WORK/index.sorted"
sort -u "$WORK/index.raw" > "$WORK/index.unique"
sort "$WORK/disk.raw" > "$WORK/disk.sorted"
uniq -d "$WORK/index.sorted" > "$WORK/duplicate"
comm -13 "$WORK/index.unique" "$WORK/disk.sorted" > "$WORK/missing"
comm -23 "$WORK/index.unique" "$WORK/disk.sorted" > "$WORK/dead"

count() { wc -l < "$1" | tr -d ' '; }

INDEXED="$(count "$WORK/index.raw")"
ON_DISK="$(count "$WORK/disk.raw")"
MISSING="$(count "$WORK/missing")"
DEAD="$(count "$WORK/dead")"
DUPLICATE="$(count "$WORK/duplicate")"
PROBLEMS=$((MISSING + DEAD + DUPLICATE))

if [[ "$QUIET" -eq 1 ]]; then
  [[ "$PROBLEMS" -eq 0 ]] && exit 0
  exit 1
fi

echo "TIL index: indexed $INDEXED | on disk $ON_DISK ($ROOT)"

if [[ "$PROBLEMS" -eq 0 ]]; then
  echo "PASS: every note is indexed and every index entry resolves to a file"
  exit 0
fi

if [[ "$MISSING" -gt 0 ]]; then
  echo "FAIL: $MISSING note(s) on disk with no index bullet (add them, in this order):"
  sed 's/^/  - /' "$WORK/missing"
fi
if [[ "$DEAD" -gt 0 ]]; then
  echo "FAIL: $DEAD index bullet(s) naming a file that does not exist:"
  sed 's/^/  - /' "$WORK/dead"
fi
if [[ "$DUPLICATE" -gt 0 ]]; then
  echo "FAIL: $DUPLICATE note(s) listed more than once (keep one bullet each):"
  sed 's/^/  - /' "$WORK/duplicate"
fi

echo "FAIL: $PROBLEMS problem(s) between $README and the notes on disk"
exit 1
