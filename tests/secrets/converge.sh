#!/usr/bin/env bash
# Converge cases for `mise/tasks/cluster/bao-converge`.
#
# Usage: bash tests/secrets/converge.sh

set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

section "converge"

run_converge() {
  local contract="$1"
  shift
  DEMO_TOKEN="${DEMO_TOKEN_VALUE}" bash "${CONVERGE}" --contract "${contract}" "$@" 2>&1
}

reset_state
out="$(run_converge "${FIXTURES}/converge-create.yaml")"
status=$?
expect_status "create: exit 0" 0 "${status}"
expect_contains "create: alpha logged" "alpha" "${out}"
if [[ "$(prop_len secret/k8s/demo/new alpha)" == "64" ]] \
  && [[ "$(prop_value secret/k8s/demo/new alpha)" =~ ^[0-9a-f]{64}$ ]]; then
  ok "create: alpha is 64 lowercase hex characters"
else
  no "create: alpha is 64 lowercase hex characters"
fi
expect_equal "create: beta comes from the environment" "${#DEMO_TOKEN_VALUE}" \
  "$(prop_len secret/k8s/demo/new beta)"
expect_equal "create: beta value matches the environment" "${DEMO_TOKEN_VALUE}" \
  "$(prop_value secret/k8s/demo/new beta)"
expect_puts "create: one put" 1
expect_not_contains "create: no token value in output" "${DEMO_TOKEN_VALUE}" "${out}"
expect_contains "create: logs a length" "len=" "${out}"

reset_state
seed_prop secret/k8s/demo/app alpha 'existing-alpha'
seed_prop secret/k8s/demo/app gamma 'existing-gamma'
seed_prop secret/k8s/demo/other delta 'existing-delta'
out="$(run_converge "${FIXTURES}/contract.yaml")"
status=$?
expect_status "additive: exit 0" 0 "${status}"
expect_equal "additive: alpha preserved" 'existing-alpha' "$(prop_value secret/k8s/demo/app alpha)"
expect_equal "additive: gamma preserved" 'existing-gamma' "$(prop_value secret/k8s/demo/app gamma)"
expect_equal "additive: beta added" "${#DEMO_TOKEN_VALUE}" "$(prop_len secret/k8s/demo/app beta)"
expect_puts "additive: one put" 1
expect_equal "additive: put carries the full set" "alpha,beta,gamma" \
  "$(sed -n 's/^put secret\/k8s\/demo\/app keys=//p' "${FAKE_BAO_LOG}")"

reset_state
seed_prop secret/k8s/demo/app alpha 'existing-alpha'
seed_prop secret/k8s/demo/app beta 'existing-beta'
out="$(run_converge "${FIXTURES}/contract.yaml")"
status=$?
expect_status "preserve: refuses a missing preserved property" 1 "${status}"
expect_contains "preserve: names the property" "gamma" "${out}"
expect_contains "preserve: names the generator" "preserve" "${out}"
expect_puts "preserve: no put" 0

reset_state
out="$(env -u DEMO_TOKEN bash "${CONVERGE}" --contract "${FIXTURES}/converge-create.yaml" 2>&1)"
status=$?
expect_status "external: refuses an unset env var" 1 "${status}"
expect_contains "external: names the env var" "DEMO_TOKEN" "${out}"
expect_puts "external: no put" 0

reset_state
out="$(run_converge "${FIXTURES}/contract-missing-rotation.yaml")"
status=$?
expect_status "rotation: refuses a property with no rotationClass" 1 "${status}"
expect_contains "rotation: names the property" "alpha" "${out}"
expect_contains "rotation: names the path" "k8s/demo/app" "${out}"
expect_puts "rotation: no put" 0

reset_state
seed_prop secret/k8s/demo/app alpha 'existing-alpha'
seed_prop secret/k8s/demo/app beta 'existing-beta'
seed_prop secret/k8s/demo/app gamma 'existing-gamma'
seed_prop secret/k8s/demo/other delta 'existing-delta'
out="$(run_converge "${FIXTURES}/contract.yaml" --rotate k8s/demo/app.alpha)"
status=$?
expect_status "rotate: exit 0" 0 "${status}"
expect_equal "rotate: beta preserved" 'existing-beta' "$(prop_value secret/k8s/demo/app beta)"
expect_equal "rotate: gamma preserved" 'existing-gamma' "$(prop_value secret/k8s/demo/app gamma)"
if [[ "$(prop_len secret/k8s/demo/app alpha)" == "64" ]] \
  && [[ "$(prop_value secret/k8s/demo/app alpha)" != 'existing-alpha' ]]; then
  ok "rotate: alpha replaced with fresh material"
else
  no "rotate: alpha replaced with fresh material"
fi
expect_puts "rotate: one put" 1

reset_state
seed_prop secret/k8s/demo/app alpha 'existing-alpha'
out="$(run_converge "${FIXTURES}/contract.yaml" --rotate k8s/demo/app.nope)"
status=$?
expect_status "rotate: rejects an undeclared property" 1 "${status}"
expect_puts "rotate: rejects an undeclared property without writing" 0

reset_state
out="$(run_converge "${FIXTURES}/converge-dedupe.yaml")"
status=$?
expect_status "dedupe: exit 0" 0 "${status}"
expect_puts "dedupe: one put for the shared path" 1
expect_equal "dedupe: one alpha key" "1" "$(grep -c $'\t' "$(state_file secret/k8s/demo/dup)")"
expect_equal "dedupe: logs the shared path once" "1" \
  "$(grep -c '^put secret/k8s/demo/dup ' "${FAKE_BAO_LOG}")"

reset_state
out="$(run_converge "${FIXTURES}/converge-create.yaml")"
expect_not_contains "leak: no generated value in output" "$(prop_value secret/k8s/demo/new alpha)" "${out}"
expect_not_contains "leak: no external value in output" "${DEMO_TOKEN_VALUE}" "${out}"

reset_state
adopt_old_value='legacy-token-value-abcdefghij'
seed_prop secret/k8s/demo/app api-token "${adopt_old_value}"
out="$(run_converge "${FIXTURES}/contract-adopt-alias.yaml" --adopt-alias api-token=api_token)"
status=$?
expect_status "adopt: exit 0" 0 "${status}"
expect_equal "adopt: copies the live value" "${adopt_old_value}" \
  "$(prop_value secret/k8s/demo/app api_token)"
expect_equal "adopt: keeps OLD live" "${adopt_old_value}" \
  "$(prop_value secret/k8s/demo/app api-token)"
expect_puts "adopt: one put" 1
expect_not_contains "adopt: no value in output" "${adopt_old_value}" "${out}"
expect_contains "adopt: logs the length" "len=${#adopt_old_value}" "${out}"

reset_state
seed_prop secret/k8s/demo/app api-token 'legacy-token-value-abcdefghij'
out="$(run_converge "${FIXTURES}/contract-adopt-alias.yaml")"
status=$?
expect_status "adopt: pending without the flag fails" 1 "${status}"
expect_contains "adopt: pending names the flag and pair" \
  "--adopt-alias api-token=api_token" "${out}"
expect_puts "adopt: pending writes nothing" 0

reset_state
seed_prop secret/k8s/demo/app api-token 'legacy-token-value-abcdefghij'
out="$(run_converge "${FIXTURES}/contract-adopt-alias.yaml" --adopt-alias other=zzz)"
status=$?
expect_status "adopt: mismatched flag fails" 1 "${status}"
expect_contains "adopt: mismatched flag names the pair" "other=zzz" "${out}"
expect_puts "adopt: mismatched flag writes nothing" 0

reset_state
seed_prop secret/k8s/demo/app api-token 'legacy-token-value-abcdefghij'
seed_prop secret/k8s/demo/app api_token 'existing-new-value'
out="$(run_converge "${FIXTURES}/contract-adopt-alias.yaml" --adopt-alias api-token=api_token)"
status=$?
expect_status "adopt: NEW already present exits 0" 0 "${status}"
expect_equal "adopt: NEW keeps its own value" 'existing-new-value' \
  "$(prop_value secret/k8s/demo/app api_token)"
expect_equal "adopt: OLD still live when NEW exists" 'legacy-token-value-abcdefghij' \
  "$(prop_value secret/k8s/demo/app api-token)"
expect_puts "adopt: NEW already present writes nothing" 0

reset_state
out="$(run_converge "${FIXTURES}/contract-adopt-alias.yaml" --adopt-alias api-token=api_token)"
status=$?
expect_status "adopt: missing OLD fails" 1 "${status}"
expect_contains "adopt: missing OLD says nothing to adopt" "nothing to adopt" "${out}"
expect_puts "adopt: missing OLD writes nothing" 0

reset_state
seed_prop secret/k8s/demo/app api-token 'legacy-token-value-abcdefghij'
out="$(run_converge "${FIXTURES}/contract-adopt-alias-pending.yaml" --adopt-alias api-token=api_token)"
status=$?
expect_status "adopt: unactivated pending pair aborts" 1 "${status}"
expect_contains "adopt: pending pair names the property" "second_token" "${out}"
expect_contains "adopt: pending pair names its flag" "second-old=second_token" "${out}"
expect_puts "adopt: pending pair writes nothing" 0

reset_state
seed_prop secret/k8s/demo/app api-token 'legacy-token-value-abcdefghij'
out="$(run_converge "${FIXTURES}/contract-adopt-alias.yaml" --adopt-alias api-token=api_token --adopt-alias api-token=other)"
status=$?
expect_status "adopt: duplicated source fails" 1 "${status}"
expect_contains "adopt: duplicated source is named" "api-token" "${out}"
expect_puts "adopt: duplicated source writes nothing" 0

reset_state
seed_prop secret/k8s/demo/app api-token 'legacy-token-value-abcdefghij'
out="$(run_converge "${FIXTURES}/contract-adopt-alias.yaml" --rotate k8s/demo/app.api_token)"
status=$?
expect_status "adopt: rotate is refused" 1 "${status}"
expect_contains "adopt: rotate refusal names the property" "k8s/demo/app.api_token" "${out}"
expect_puts "adopt: rotate refusal writes nothing" 0

summary "converge"
