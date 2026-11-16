#!/usr/bin/env bash
# Run the alert-rule unit tests in tests/observability/rules/.
#
# The rules live inside VMRule custom resources, and vmalert-tool reads plain
# rule files, so this runner extracts `.spec.groups` from the CR into a scratch
# directory; each committed test file declares `rule_files: [rules.yaml]`.
#
# No binary is installed in the repo: the tool runs from the upstream container
# image, so the test cannot drift from the image tag without someone noticing.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
rules_crd="$repo_root/infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/plane-coverage-rule.yaml"
image="${VMALERT_TOOL_IMAGE:-docker.io/victoriametrics/vmalert-tool:latest}"

if ! command -v podman >/dev/null 2>&1; then
  echo "podman is required to run the rule tests" >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# A CRD with no groups would make every assertion pass vacuously: fail loudly
# instead of reporting a green run against an empty rule set.
yq "{\"groups\": .spec.groups}" "$rules_crd" > "$tmp/rules.yaml"
if ! grep -q 'alert:' "$tmp/rules.yaml"; then
  echo "no rules extracted from $rules_crd - refusing to report a green run" >&2
  exit 1
fi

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
  cp "$test_file" "$tmp/"
  if ! podman run --rm -v "$tmp":/work:ro -w /work "$image" \
      unittest --disableAlertgroupLabel --files="/work/$name"; then
    failed=$((failed + 1))
  fi
done

if [ "$failed" -ne 0 ]; then
  echo "$failed test file(s) failed" >&2
  exit 1
fi
echo "all rule tests passed"
