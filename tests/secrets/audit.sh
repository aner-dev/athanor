#!/usr/bin/env bash
# Audit cases for `mise/tasks/cluster/bao-audit`.
#
# Usage: bash tests/secrets/audit.sh

set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

section "audit"

run_audit() { bash "${AUDIT}" "$@" 2>&1; }

reset_state
out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --manifests "${FIXTURES}/audit-manifests.yaml")"
status=$?
expect_status "good: exit 0" 0 "${status}"
expect_contains "good: reports rotation-none" "rotation-none" "${out}"
expect_contains "good: names the none property" "beta" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --manifests "${FIXTURES}/audit-manifests-bad-key.yaml")"
status=$?
expect_status "key-form: exit 1" 1 "${status}"
expect_contains "key-form: flags secret/data" "key-form" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --manifests "${FIXTURES}/audit-manifests-bad-name.yaml")"
status=$?
expect_status "naming: exit 1" 1 "${status}"
expect_contains "naming: flags the vocabulary" "naming-vocabulary" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --manifests "${FIXTURES}/audit-manifests-bad-property.yaml")"
status=$?
expect_status "property-case: exit 1" 1 "${status}"
expect_contains "property-case: flags the spelling" "property-case" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --manifests "${FIXTURES}/audit-manifests-bad-store.yaml")"
status=$?
expect_status "store: exit 1" 1 "${status}"
expect_contains "store: flags the missing store" "store-exists" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract-no-owner.yaml" --manifests "${FIXTURES}/audit-manifests.yaml")"
status=$?
expect_status "rotation-owner: exit 1" 1 "${status}"
expect_contains "rotation-owner: flags the generated payload" "rotation-owner" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --manifests "${FIXTURES}/audit-manifests-name-mismatch.yaml")"
status=$?
expect_status "target-name: exit 1" 1 "${status}"
expect_contains "target-name: flags the mismatch" "target-name" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --manifests "${FIXTURES}/audit-manifests-missing-key.yaml")"
status=$?
expect_status "target-keys: exit 1" 1 "${status}"
expect_contains "target-keys: flags the missing key" "target-keys" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract-multi.yaml" --manifests "${FIXTURES}/audit-manifests.yaml")"
status=$?
expect_status "missing-manifest: allowlisted stays a warning" 0 "${status}"
expect_contains "missing-manifest: names the warning" "WARN missing-manifest" "${out}"

# The allowlist is the only escape: an id that is not listed is an error.
out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --allowlist "${FIXTURES}/audit-allowlist.yaml" --manifests "${FIXTURES}/audit-manifests.yaml" --manifests "${FIXTURES}/audit-manifests-uncontracted.yaml")"
status=$?
expect_status "allowlist: uncontracted manifest outside the allowlist fails" 1 "${status}"
expect_contains "allowlist: escalates unknown-manifest" "ERROR unknown-manifest" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --allowlist "${FIXTURES}/audit-allowlist.yaml" --manifests "${FIXTURES}/audit-manifests.yaml" --manifests "${FIXTURES}/audit-manifests-allowlisted.yaml")"
status=$?
expect_status "allowlist: allowlisted manifest still passes" 0 "${status}"
expect_contains "allowlist: keeps the warning" "WARN unknown-manifest" "${out}"

out="$(run_audit --contract "${FIXTURES}/audit-contract-multi.yaml" --allowlist "${FIXTURES}/audit-allowlist.yaml" --manifests "${FIXTURES}/audit-manifests.yaml")"
status=$?
expect_status "allowlist: missing manifest outside the allowlist fails" 1 "${status}"
expect_contains "allowlist: escalates missing-manifest" "ERROR missing-manifest" "${out}"

reach="${TMP}/reach"
mkdir -p "${reach}"
cp "${FIXTURES}/audit-manifests.yaml" "${reach}/manifests.yaml"
cat > "${reach}/kustomization.yaml" <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - manifests.yaml
EOF
out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --root "${reach}")"
status=$?
expect_status "reachability: included manifest passes" 0 "${status}"

cat > "${reach}/kustomization.yaml" <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources: []
# - manifests.yaml
EOF
out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --root "${reach}")"
status=$?
expect_status "reachability: commented-out manifest fails" 1 "${status}"
expect_contains "reachability: flags the orphan" "reachability" "${out}"

reset_state
seed_prop secret/k8s/demo/app alpha 'live-alpha'
seed_prop secret/k8s/demo/app beta 'live-beta'
out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --live)"
status=$?
expect_status "live: complete record passes" 0 "${status}"

reset_state
seed_prop secret/k8s/demo/app alpha 'live-alpha'
out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --live)"
status=$?
expect_status "live: missing property fails" 1 "${status}"
expect_contains "live: flags the missing property" "live-missing-property" "${out}"

reset_state
seed_prop secret/k8s/demo/app alpha 'live-alpha'
seed_prop secret/k8s/demo/app beta 'live-beta'
seed_prop secret/k8s/demo/app extra 'live-extra-value'
out="$(run_audit --contract "${FIXTURES}/audit-contract.yaml" --live)"
status=$?
expect_status "live: extra key is informational" 0 "${status}"
expect_contains "live: reports the extra key" "live-extra" "${out}"
expect_not_contains "live: never prints a value" "live-alpha" "${out}"
expect_not_contains "live: never prints the extra value" "live-extra-value" "${out}"

# `bao kv get` exits 2 for an unreachable server too; that is an operational
# failure, never contract drift.
mkdir -p "${TMP}/bin-dead"
cat > "${TMP}/bin-dead/bao" <<'DEAD'
#!/usr/bin/env bash
echo 'Error making API request.' >&2
exit 2
DEAD
chmod +x "${TMP}/bin-dead/bao"
out="$(PATH="${TMP}/bin-dead:${PATH}" run_audit --contract "${FIXTURES}/audit-contract.yaml" --live)"
status=$?
expect_status "live: unreachable store is an error" 1 "${status}"
expect_contains "live: names the operational failure" "live-unavailable" "${out}"
expect_not_contains "live: unreachable is not drift" "live-missing-record" "${out}"

summary "audit"
