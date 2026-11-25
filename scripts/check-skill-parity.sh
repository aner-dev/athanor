#!/bin/bash
#
# check-skill-parity.sh — one physical copy per shared agent-skill name.
#
# The repo keeps two skill trees: `.agents/skills/` (canonical — every
# docs/conventions/*.md links into it, it holds the newer doctrine, and the
# harness registry resolves the shared names from it) and `.opencode/skills/`
# (12 entries, 5 of them unique to that tree). Six names historically existed in
# both, and four of them had silently drifted apart: `.opencode`'s
# `helmrelease-baseline` lacked the upgrade-remediation budget doctrine,
# `app-template-workload` lacked the ADR-113 HARD DEFAULT, and
# `workload-decision-review` was the older variant. A skill shadowed by a newer
# copy is not harmless — it is a second source of truth that reads as
# authoritative (odd/tasks/skill-tree-consolidation.md, L2).
#
# So the physical copy for a shared name lives in `.agents/skills/<name>`, and
# `.opencode/skills/<name>` is a DIRECTORY SYMLINK to it (spec S5). This checker
# makes drift loud (spec S6): a reintroduced duplicate — even a byte-identical
# one — is a red check, not a silent fork.
#
# Rule, applied to every entry of `.opencode/skills/` whose name is also a
# directory in `.agents/skills/` (a "shared name"):
#
#   1. a real directory  -> FAIL (reintroduced duplicate, whatever the bytes)
#   2. a symlink whose target is not exactly `../../.agents/skills/<name>`
#      -> FAIL (relative canonical form is the only sanctioned spelling; an
#      absolute or `../../../`-style link is a different spelling of the same
#      coupling and breaks on a tree move)
#   3. a symlink whose target does not exist, resolves outside
#      `.agents/skills/`, or resolves to a different skill -> FAIL
#   4. anything else (a plain file) -> FAIL
#   5. a canonical symlink that resolves to `.agents/skills/<name>` -> PASS
#
# `.opencode`-only names (`adr-author`, `net-probe`, `repository-lookup`,
# `values-review`, `victoriametrics-ops`) and `.opencode/skills/_shared/` have no
# counterpart and are reported as SKIP, never as failures: they are not shared
# names, so parity has nothing to say about them.
#
# Read-only: no network, no cluster access, no writes. A missing tree is a FAIL,
# not a vacuous green.
#
# Usage: check-skill-parity.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

OPENCODE_DIR="$REPO_ROOT/.opencode/skills"
AGENTS_DIR="$REPO_ROOT/.agents/skills"

usage() {
  cat <<'EOF'
Usage: check-skill-parity.sh [--help]

Proves that every shared agent-skill name has ONE physical copy.

  [1] every `.opencode/skills/<name>` whose name also exists in
      `.agents/skills/` is a directory symlink, never a real directory
      (a reintroduced duplicate fails even when its bytes are identical)
  [2] that symlink's target is exactly `../../.agents/skills/<name>`
  [3] that target exists and resolves inside `.agents/skills/`
  [4] `.opencode`-only names and `_shared/` are reported SKIP, not failures

Exits 0 with `PASS: N shared skills point at .agents/skills` when every shared
name holds, non-zero with `FAIL: ...` details otherwise. Read-only: no network,
no cluster, no writes.

Rollback: this rule is enforced by replacing per-tree copies with symlinks. If a
runtime cannot follow symlinked skill directories, restore the duplicate copies
with `git revert <commit>` — the commit that introduced the symlinks carries the
old `.opencode/skills/<name>/` files, so the revert puts them back byte for byte.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi
if [[ $# -gt 0 ]]; then
  echo "Unknown argument: $1" >&2
  usage >&2
  exit 2
fi

FAILURES=()
fail() { FAILURES+=("$1"); }
SHARED=0
SKIPPED=0

# A verifier whose input tree is missing must not report a vacuous green: a
# renamed or deleted tree would then silence the rule it was written to enforce.
if [[ ! -d "$AGENTS_DIR" ]]; then
  echo "FAIL: canonical tree missing: $AGENTS_DIR" >&2
  echo "FAIL: 1 problem(s)" >&2
  exit 1
fi
if [[ ! -d "$OPENCODE_DIR" ]]; then
  echo "FAIL: mirrored tree missing: $OPENCODE_DIR" >&2
  echo "FAIL: 1 problem(s)" >&2
  exit 1
fi

# Resolve the canonical tree once so the containment test compares real paths.
AGENTS_REAL="$(cd -P "$AGENTS_DIR" && pwd -P)"

# Every entry, not just `*/`: a broken symlink is not matched by a `*/` glob, and
# a broken symlink is exactly the regression this check exists to catch.
shopt -s nullglob
for entry in "$OPENCODE_DIR"/*; do
  name="$(basename "$entry")"
  agents_target="$AGENTS_DIR/$name"

  # Not shared: nothing to reconcile, so nothing to prove.
  if [[ ! -d "$agents_target" ]]; then
    echo "SKIP: $name (no .agents/skills/$name counterpart)"
    SKIPPED=$((SKIPPED + 1))
    continue
  fi

  SHARED=$((SHARED + 1))
  expected="../../.agents/skills/$name"

  if [[ -L "$entry" ]]; then
    target="$(readlink "$entry")"

    # Canonical spelling: exact relative form, so the coupling survives a move
    # of the checkout (an absolute link does not).
    if [[ "$target" != "$expected" ]]; then
      fail "$name: symlink target '$target' is not the canonical '$expected'"
    fi

    # Resolution: `cd -P` follows the link and reports the real path; it fails
    # for a dangling target, which is how a deleted `.agents` skill surfaces.
    if resolved="$(cd -P "$entry" 2>/dev/null && pwd -P)"; then
      if [[ "$resolved" != "$AGENTS_REAL/$name" ]]; then
        case "$resolved" in
          "$AGENTS_REAL"/*)
            fail "$name: resolves to '$resolved', not '$AGENTS_REAL/$name'" ;;
          *)
            fail "$name: resolves outside .agents/skills/ ('$resolved')" ;;
        esac
      fi
    else
      fail "$name: target does not exist (broken symlink -> '$target')"
    fi
    continue
  fi

  if [[ -d "$entry" ]]; then
    fail "$name: real directory in .opencode/skills/ (reintroduced duplicate; must be a symlink to '$expected')"
    continue
  fi

  fail "$name: unexpected non-directory entry (must be a symlink to '$expected')"
done

if [[ ${#FAILURES[@]} -eq 0 ]]; then
  echo "PASS: $SHARED shared skills point at .agents/skills ($SKIPPED .opencode-only entries skipped)"
  exit 0
fi

echo "FAIL: ${#FAILURES[@]} problem(s):"
for m in "${FAILURES[@]}"; do
  echo "  $m"
done
echo "  fix: replace the copy with 'ln -s ../../.agents/skills/<name> .opencode/skills/<name>'"
echo "  rollback: 'git revert <commit>' restores the per-tree copies"
exit 1
