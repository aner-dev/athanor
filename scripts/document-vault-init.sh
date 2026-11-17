#!/usr/bin/env bash
#
# document-vault-init.sh — scaffold a private document vault (ADR-128 layout).
#
# Creates <vault-root>/facturas/ + index.csv with the canonical header and
# verifies the toolkit-CLI binaries. Operates ONLY on the path given as $1,
# which must live OUTSIDE any git checkout (private vault, never committed).
# No PII is read or written by this script; it creates empty structure.
#
# Usage: document-vault-init.sh <vault-root>
# Example: document-vault-init.sh "$HOME/vault"

set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: $(basename "$0") <vault-root>" >&2
  exit 2
fi

VAULT="$1"

case "$VAULT" in
  */.git|*/.git/*) echo "refusing: inside a git directory" >&2; exit 2;;
esac
# Git worktrees are allowed ONLY when the facturas/ path itself is ignored:
# real invoices carry PII and must never be committed anywhere (ADR-128).
# The guard has to fire even when $VAULT does not exist yet — otherwise a
# brand-new vault under a checkout gets created inside the repo with the check
# skipped — so: normalize the path without touching the filesystem, locate the
# repo from the nearest EXISTING ancestor (git -C on a missing directory exits
# 128, which silently disabled this check), and probe the ignore rule on the
# normalized target before any mkdir runs.
vault_target="$(realpath -m "$VAULT")"
vault_probe="$vault_target"
while [[ ! -e "$vault_probe" ]]; do
  probe_parent="$(dirname "$vault_probe")"
  if [[ "$probe_parent" == "$vault_probe" ]]; then
    break
  fi
  vault_probe="$probe_parent"
done
if [[ -e "$vault_probe" ]] && git -C "$vault_probe" rev-parse --show-toplevel >/dev/null 2>&1; then
  # the trailing slash keeps directory-only rules ('facturas/') matching a
  # directory that does not exist yet.
  if git -C "$vault_probe" check-ignore -q "$vault_target/facturas/" 2>/dev/null; then
    echo "ok: $VAULT/facturas is git-ignored (safe)"
  else
    echo "refusing: $VAULT is a git worktree and facturas/ is NOT ignored." >&2
    echo "add 'facturas/' to its .gitignore first, then re-run." >&2
    exit 2
  fi
fi

# 1. Toolkit binaries (warn-only: report, don't install).
missing=0
for bin in pdftotext pdfinfo qpdf pandoc typst mlr tesseract; do
  if command -v "$bin" >/dev/null 2>&1; then
    echo "ok: $bin ($("$bin" --version 2>/dev/null | head -n1 || echo present))"
  else
    echo "missing: $bin"
    missing=1
  fi
done
if ! command -v ocrmypdf >/dev/null 2>&1; then
  echo "note: ocrmypdf not installed (only needed for scanned PDFs without a text layer; tesseract covers the rest)"
fi

# 2. Layout: facturas/ + current month + index.csv.
mkdir -p "$VAULT/facturas"
MONTH="$(date +%Y-%m)"
mkdir -p "$VAULT/facturas/$MONTH"
INDEX="$VAULT/facturas/index.csv"
if [[ ! -f "$INDEX" ]]; then
  printf 'fecha,tipo,origen,archivo,sha256,notas\n' > "$INDEX"
  echo "created: $INDEX"
else
  echo "exists: $INDEX (untouched)"
fi
echo "created: $VAULT/facturas/$MONTH"

# 3. Next step (not executed here): backup to RustFS.
cat <<EOF
next: back up the vault folder to s3://athanor-backups/documents/ (ADR-047),
e.g. rclone sync "$VAULT/facturas" <remote>:athanor-backups/documents/
convention: YYYY-MM-DD-<tipo>-<origen>-<n>.pdf + one index.csv row per file.
EOF

exit "$missing"
