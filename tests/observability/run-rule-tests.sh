#!/usr/bin/env bash
# Run the alert-rule unit tests in tests/observability/rules/.
#
# The rules live inside VMRule custom resources, and vmalert-tool reads plain
# rule files, so this runner extracts `.spec.groups` from the CR into a scratch
# directory; each committed test file declares `rule_files: [rules.yaml]`.
#
# WHICH CRD A TEST READS
#   A test file selects its rule source with a header comment:
#
#       # rule_crd: infrastructure/.../rules/<file>.yaml
#
#   The path is repo-relative and resolved against the repository root. Without
#   the header the test reads `rules/plane-coverage-rule.yaml`, which is what
#   every pre-existing test did, so the header is opt-in and backward
#   compatible. Before this hook existed exactly one CRD was hardcoded, so a
#   rule that lived anywhere else could not be unit-tested at all: its test
#   either failed as "rule not found" or could not be written (ODD
#   datapath-alerting T4 found this when the datapath rule needed its own file).
#
# No binary is installed in the repo: the tool runs from the upstream container
# image, so the test cannot drift from the image tag without someone noticing.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
default_rules_crd="infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/plane-coverage-rule.yaml"
image="${VMALERT_TOOL_IMAGE:-docker.io/victoriametrics/vmalert-tool:latest}"

if ! command -v podman >/dev/null 2>&1; then
  echo "podman is required to run the rule tests" >&2
  exit 1
fi

tmp_root="$(mktemp -d)"
trap 'rm -rf "$tmp_root"' EXIT

# Resolve the rule CRD a test file declares, defaulting to the plane-coverage
# CRD when it declares none. Absolute paths and paths that escape the
# repository are refused: a test file is code, and it must not be able to hand
# the tool a rule file from outside the repo.
rule_crd_for() {
  local test_file="$1" declared
  declared="$(sed -n 's/^#[[:space:]]*rule_crd:[[:space:]]*//p' "$test_file" | head -1 | tr -d '\r' | sed 's/[[:space:]]*$//')"
  if [ -z "$declared" ]; then
    printf '%s\n' "$default_rules_crd"
    return 0
  fi
  case "$declared" in
    /*)
      echo "rule_crd in $(basename "$test_file") must be repo-relative, got '$declared'" >&2
      return 1
      ;;
    ../* | */../*)
      echo "rule_crd in $(basename "$test_file") must stay inside the repo, got '$declared'" >&2
      return 1
      ;;
  esac
  if [ ! -f "$repo_root/$declared" ]; then
    echo "rule_crd in $(basename "$test_file") does not exist: $declared" >&2
    return 1
  fi
  printf '%s\n' "$declared"
}

shopt -s nullglob
tests=("$repo_root"/tests/observability/rules/*.test.yaml)
if [ ${#tests[@]} -eq 0 ]; then
  echo "no test files found in tests/observability/rules/" >&2
  exit 1
fi

failed=0
for test_file in "${tests[@]}"; do
  name="$(basename "$test_file")"
  echo "== $name"

  if ! rules_crd_rel="$(rule_crd_for "$test_file")"; then
    failed=$((failed + 1))
    continue
  fi
  rules_crd="$repo_root/$rules_crd_rel"
  echo "   rule_crd: $rules_crd_rel"

  # One scratch directory per test file: two tests that read different CRDs
  # both mount their own `rules.yaml` at /work/rules.yaml.
  work="$tmp_root/${name%.test.yaml}"
  mkdir -p "$work"

  # A CRD with no groups would make every assertion pass vacuously: fail loudly
  # instead of reporting a green run against an empty rule set.
  if ! yq "{\"groups\": .spec.groups}" "$rules_crd" > "$work/rules.yaml"; then
    echo "failed to extract .spec.groups from $rules_crd_rel" >&2
    failed=$((failed + 1))
    continue
  fi
  if ! grep -q 'alert:' "$work/rules.yaml"; then
    echo "no rules extracted from $rules_crd_rel - refusing to report a green run" >&2
    failed=$((failed + 1))
    continue
  fi

  cp "$test_file" "$work/"
  if ! podman run --rm -v "$work":/work:ro -w /work "$image" \
      unittest --disableAlertgroupLabel --files="/work/$name"; then
    failed=$((failed + 1))
  fi
done

if [ "$failed" -ne 0 ]; then
  echo "$failed test file(s) failed" >&2
  exit 1
fi
echo "all rule tests passed"
