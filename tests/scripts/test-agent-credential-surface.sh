#!/usr/bin/env bash
# test-agent-credential-surface.sh — offline, falsable suite for the surfaces
# that teach an agent how to invoke `gh`.
#
# Convention: `mise exec -- bash tests/scripts/test-agent-credential-surface.sh`.
#
# This suite does NOT read a token, call OpenBao or touch the keyring. It scans
# the agent-facing documentation roots and refuses examples that bypass
# `scripts/gh-harness.sh`: bare `gh`, `gh auth status|token`, inline
# `secret-tool lookup`, and `--profile human` without a human-only marker.
#
# Falsability: a fixture with a known-bad example must be reported, and a
# fixture with the harness form must pass. If either fixture result is wrong,
# the suite exits 2 — a scanner that cannot fail is not evidence.
#
# Portability: grep/coreutils only, so the same logic works in a CI image
# without developer tools.

set -uo pipefail

REPO_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
EXTRA_ROOTS="${2:-${HOME}/.config/opencode/skills}"

command -v grep >/dev/null || { printf 'suite: grep is required\n' >&2; exit 2; }

SB="$(mktemp -d)" || { printf 'suite: mktemp failed\n' >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/good" "$SB/bad"
printf '%s\n' 'mise run gh:agent -- api user' > "$SB/good/SKILL.md"
printf '%s\n' 'gh api user' > "$SB/bad/SKILL.md"
printf '%s\n' 'BAO_TOKEN="$(secret-tool lookup Title openbao root token)"' > "$SB/bad/BROKER.md"

fail=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; fail=1; }

# violations <regex> <allow-regex|-> <root...>
violations() {
  local pattern="$1" allow="$2"; shift 2
  local root hits
  for root in "$@"; do
    [[ -d "$root" ]] || continue
    hits="$(grep -R -n -i -E --include='*.md' -- "$pattern" "$root" 2>/dev/null || true)"
    [[ -z "$hits" ]] && continue
    if [[ "$allow" != "-" ]]; then
      hits="$(printf '%s\n' "$hits" | grep -Evi -- "$allow" 2>/dev/null || true)"
    fi
    [[ -z "$hits" ]] || printf '%s\n' "$hits"
  done
}

BARE='^[[:space:]]*gh[[:space:]]'
SECRET_TOOL='(^[[:space:]]*secret-tool[[:space:]]+lookup|BAO_TOKEN=.*secret-tool)'
HUMAN_PROFILE='^[[:space:]]*(scripts/gh-harness\.sh|mise run)[^\n]*--profile[[:space:]]+human'
ALLOW_HUMAN='human|never-agent|--version|2\.102\.0'

# Falsability of the scanner itself.
if [[ -z "$(violations "$BARE" "$ALLOW_HUMAN" "$SB/good")" ]]; then
  ok 'fixture: harness form accepted'
else
  bad 'fixture: harness form wrongly rejected'
fi
if [[ -n "$(violations "$BARE" "$ALLOW_HUMAN" "$SB/bad")" ]]; then
  ok 'fixture: bare gh rejected'
else
  printf 'suite: scanner cannot see a bare gh fixture; aborting\n' >&2
  exit 2
fi
if [[ -n "$(violations "$SECRET_TOOL" 'bao:auth|bao-auth' "$SB/bad")" ]]; then
  ok 'fixture: inline secret-tool rejected'
else
  printf 'suite: scanner cannot see inline secret-tool; aborting\n' >&2
  exit 2
fi

# Canonical agent block in AGENTS.md.
if grep -q '^## Gh CLI access' "$REPO_ROOT/AGENTS.md" 2>/dev/null; then
  ok 'AGENTS.md carries the Gh CLI access block'
else
  bad 'AGENTS.md missing the Gh CLI access block (S12)'
fi
if grep -q 'mise run gh:agent' "$REPO_ROOT/AGENTS.md" 2>/dev/null; then
  ok 'AGENTS.md names the canonical agent command'
else
  bad 'AGENTS.md does not name mise run gh:agent'
fi

ROOTS=("$REPO_ROOT/.agents/skills" "$REPO_ROOT/docs/conventions" "$REPO_ROOT/docs/guides")
[[ -d "$EXTRA_ROOTS" ]] && ROOTS+=("$EXTRA_ROOTS")

check_surface() {
  local name="$1" pattern="$2" allow="$3" hits
  hits="$(violations "$pattern" "$allow" "${ROOTS[@]}")"
  if [[ -z "$hits" ]]; then
    ok "$name"
  else
    bad "$name"
    printf '%s\n' "$hits" | head -20 | sed 's/^/      /'
  fi
}

check_surface 'no bare gh in agent-facing docs' "$BARE" "$ALLOW_HUMAN"
check_surface 'no inline secret-tool lookup' "$SECRET_TOOL" "bao:auth|bao-auth|human"
check_surface 'human profile is marked human-only' "$HUMAN_PROFILE" 'human-only|never-agent|human path'

# Falsability of the DEFAULT installed-skills root: point HOME at a scratch
# tree, inject a bypass into a copied skill, and require the suite to go red.
# The marker prevents the child invocation from running this probe again.
if [[ "${AGENT_SURFACE_SUITE_NO_RECURSE:-}" != "1" ]]; then
  SCRATCH_HOME="$SB/home"
  mkdir -p "$SCRATCH_HOME/.config/opencode/skills/demo"
  printf '%s\n' 'mise run gh:agent -- api user' > "$SCRATCH_HOME/.config/opencode/skills/demo/SKILL.md"
  if AGENT_SURFACE_SUITE_NO_RECURSE=1 HOME="$SCRATCH_HOME" bash "${BASH_SOURCE[0]}" "$REPO_ROOT" >/dev/null 2>&1; then
    ok 'installed-skills root: clean fixture accepted'
  else
    bad 'installed-skills root: clean fixture rejected'
  fi
  printf '%s\n' 'gh api user' >> "$SCRATCH_HOME/.config/opencode/skills/demo/SKILL.md"
  if AGENT_SURFACE_SUITE_NO_RECURSE=1 HOME="$SCRATCH_HOME" bash "${BASH_SOURCE[0]}" "$REPO_ROOT" >/dev/null 2>&1; then
    bad 'installed-skills root: injected bypass not detected'
  else
    ok 'installed-skills root: injected bypass rejected'
  fi
fi

if [[ "$fail" -eq 0 ]]; then
  printf '\nagent-credential-surface: PASS\n'
else
  printf '\nagent-credential-surface: FAIL\n' >&2
fi
exit "$fail"
