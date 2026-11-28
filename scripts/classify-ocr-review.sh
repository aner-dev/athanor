#!/usr/bin/env bash
#
# classify-ocr-review.sh — semáforo input for the ocr SIGNAL review.
#
# WHAT: maps a changed-file list to a review class: red (deep, human must
#   read) / yellow (light, one model, --effort low) / green (skip with
#   stated reason, no LLM call). Risk class beats size: a 5-line CNP edit
#   outranks a 400-line docs move.
#
# WHY lane-aware (see docs/conventions/ocr-review-activation.md): red =
#   disposable-full + security-sensitive paths (auth, secrets, SOPS
#   contract, tofu, CNP/network-policy, clusters, Flux structure);
#   yellow = instant-lane app manifests and tooling; green = docs, tests,
#   mirrors, lockfiles, planning docs.
#
# TOOLING: bash + git + grep/sed — never rg (CI image rule).
#
# Usage:
#   classify-ocr-review.sh [--base REF] [--head REF]   # from git diff
#   classify-ocr-review.sh --files -                   # file list on stdin
#   classify-ocr-review.sh --self-test                 # embedded cases
#
# Output (KEY=VALUE, suitable for $FORGEJO_OUTPUT):
#   class=red|yellow|green
#   effort=high|low
#   reason=<short human reason>
#
# Exit codes: 0 classified (any color), 2 usage error.
#
set -euo pipefail

BASE="forgejo/main"
HEAD="HEAD"
FILES_FROM=""
SELF_TEST=0

usage() {
  echo "usage: classify-ocr-review.sh [--base REF] [--head REF] [--files -] [--self-test]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="${2:?}"; shift 2 ;;
    --head) HEAD="${2:?}"; shift 2 ;;
    --files) FILES_FROM="${2:?}"; shift 2 ;;
    --self-test) SELF_TEST=1; shift ;;
    -h|--help) usage ;;
    *) echo "unknown arg: $1" >&2; usage ;;
  esac
done

classify_files() {
  # Reads newline-separated paths on stdin; prints class/effort/reason.
  # Precedence: any red wins; else any yellow; else green.
  local f class="green"
  local red_hint="" yellow_hint=""
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if printf '%s' "$f" | grep -qE '^infrastructure/|^clusters/|^tofu/|^contracts/|\.sops\.ya?ml$|teller\.ya?ml$|(^|/)(cnp|ccnp)[^/]*\.ya?ml$|(^|/)networking/(cnp|ccnp)[^/]*\.ya?ml$'; then
      class="red"; red_hint="$f"; break
    fi
    case "$f" in
      docs/*|tests/*|mirrors/*|odd/*|*.md|*.lock|*.lock.hcl) ;;
      *) if [ "$class" != "yellow" ]; then yellow_hint="$f"; fi
         class="yellow" ;;
    esac
  done
  case "$class" in
    red) printf 'class=red\neffort=high\nreason=risk-path:%s\n' "$red_hint" ;;
    yellow) printf 'class=yellow\neffort=low\nreason=app-or-tooling:%s\n' "$yellow_hint" ;;
    *) printf 'class=green\neffort=low\nreason=docs-tests-locks-only\n' ;;
  esac
}

run_self_test() {
  local fail=0
  check() { # $1=desc $2=expected-class $3...=files
    local desc="$1" want="$2"; shift 2
    local got
    got="$(printf '%s\n' "$@" | bash "$0" --files - | grep '^class=' | cut -d= -f2)"
    if [ "$got" = "$want" ]; then
      echo "PASS: $desc -> $got"
    else
      echo "FAIL: $desc -> got $got, want $want"
      fail=1
    fi
  }
  check "cnp under infrastructure is red" red \
    "infrastructure/controllers/core/networking/cilium/production/ccnp.yaml"
  check "per-app cnp is red" red \
    "apps/ente/base/networking/cnp.yaml"
  check "tofu is red" red \
    "tofu/bootstrap/main.tf"
  check "secret contract is red" red \
    "contracts/contract.yaml"
  check "clusters entrypoint is red" red \
    "clusters/athanor/flux-system/kustomization.yaml"
  check "app manifest is yellow" yellow \
    "apps/ente/base/helm-release.yaml"
  check "script is yellow" yellow \
    "scripts/check-gga.sh"
  check "workflow is yellow" yellow \
    ".forgejo/workflows/pr-gate.yaml"
  check "docs are green" green \
    "docs/conventions/gga-guardian.md"
  check "tests are green" green \
    "tests/smoke/ente-ping.yaml"
  check "lockfiles are green" green \
    "mise.lock"
  check "planning docs are green" green \
    "odd/tasks/ocr-signal-pilot.md"
  check "mixed red+yellow is red" red \
    "apps/ente/base/helm-release.yaml" \
    "infrastructure/controllers/core/networking/cilium/production/ccnp.yaml"
  check "mixed yellow+green is yellow" yellow \
    "docs/conventions/gga-guardian.md" \
    "apps/ente/base/helm-release.yaml"
  if [ "$fail" -eq 0 ]; then echo "SELF-TEST: all pass"; else
    echo "SELF-TEST: failures present"; fi
  return "$fail"
}

if [ "$SELF_TEST" -eq 1 ]; then
  run_self_test
  exit "$?"
fi

FILES=""
if [ -n "$FILES_FROM" ]; then
  if [ "$FILES_FROM" = "-" ]; then FILES="$(cat)"
  else FILES="$(cat "$FILES_FROM")"; fi
else
  FILES="$(git diff --name-only "${BASE}...${HEAD}" --)"
fi

if [ -z "${FILES//[[:space:]]/}" ]; then
  printf 'class=green\neffort=low\nreason=empty-diff\n'
  exit 0
fi

printf '%s\n' "$FILES" | classify_files
