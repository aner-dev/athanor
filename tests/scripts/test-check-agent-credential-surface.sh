#!/usr/bin/env bash
# test-check-agent-credential-surface.sh — offline falsable suite for the
# stale-worktree doctor. No network, no secret reads, no worktree mutation.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DOCTOR="$ROOT/scripts/check-agent-credential-surface.sh"

SB="$(mktemp -d)" || { printf 'suite: mktemp failed\n' >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/clean/.agents/skills/demo" "$SB/stale/.agents/skills/demo"

printf '%s\n' '## Gh CLI access' 'mise run gh:agent -- api user' > "$SB/clean/AGENTS.md"
printf '%s\n' 'mise run gh:agent -- issue list' > "$SB/clean/.agents/skills/demo/SKILL.md"
printf '%s\n' '# no agent block here' > "$SB/stale/AGENTS.md"
printf '%s\n' 'gh api user' 'export BAO_TOKEN="FAKE-SECRET-SENTINEL"' > "$SB/stale/.agents/skills/demo/SKILL.md"

fail=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; fail=1; }

if out=$("$DOCTOR" "$SB/clean" 2>&1); then
  ok 'clean root passes'
else
  bad 'clean root rejected'
  printf '%s\n' "$out" | head -5
fi

if out=$("$DOCTOR" "$SB/stale" 2>&1); then
  bad 'stale root passed'
else
  case "$out" in
    *'missing S12'*) ok 'stale root reports missing S12' ;;
    *) bad 'stale root does not name missing S12' ;;
  esac
  case "$out" in
    *'bare gh'*) ok 'stale root reports bare gh examples' ;;
    *) bad 'stale root does not report bare gh' ;;
  esac
  case "$out" in
    *'FAKE-SECRET-SENTINEL'*) bad 'doctor leaked a secret-shaped value' ;;
    *) ok 'doctor prints paths and reasons only' ;;
  esac
fi

if [[ "$fail" -eq 0 ]]; then
  printf '\ncredential-surface-doctor: PASS\n'
else
  printf '\ncredential-surface-doctor: FAIL\n' >&2
fi
exit "$fail"
