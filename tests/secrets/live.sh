#!/usr/bin/env bash
# Live payload audit cases for the in-cluster CronJob script.
#
# The script under test is
# infrastructure/controllers/core/security/external-secrets/base/audit/payload-audit.sh
# (POSIX sh, runs in the OpenBao image). This harness feeds it the same fake
# `bao` used by the other suites: names and lengths only, never real material.
#
# Usage: bash tests/secrets/live.sh

set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

LIVE_AUDIT="${ROOT}/infrastructure/controllers/core/security/external-secrets/base/audit/payload-audit.sh"
WGET_LOG="${TMP}/wget.log"

cat > "${TMP}/bin/wget" <<'FAKEWGET'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "${FAKE_WGET_LOG:?}"
exit 0
FAKEWGET
chmod +x "${TMP}/bin/wget"
export FAKE_WGET_LOG="${WGET_LOG}"

section "live audit"

run_live() { sh "${LIVE_AUDIT}" 2>&1; }

seed_clean() {
  reset_state
  seed_prop "secret/k8s/demo/app" alpha "${DEMO_TOKEN_VALUE}"
  seed_prop "secret/k8s/demo/app" beta "${DEMO_TOKEN_VALUE}"
}

# 1. Clean live state.
seed_clean
out="$(CONTRACT="${FIXTURES}/audit-contract.yaml" BAO_TOKEN=fake NTFY_URL= run_live)"
status=$?
expect_status "clean: exit 0" 0 "${status}"
expect_contains "clean: reports OK" "OK payload contract holds" "${out}"
expect_contains "clean: reports the record" "record secret/k8s/demo/app" "${out}"

# 2. Missing property is drift.
seed_clean
awk -F'\t' '$1 != "beta"' "$(state_file "secret/k8s/demo/app")" > "${TMP}/trimmed"
mv "${TMP}/trimmed" "$(state_file "secret/k8s/demo/app")"
out="$(CONTRACT="${FIXTURES}/audit-contract.yaml" BAO_TOKEN=fake NTFY_URL= run_live)"
status=$?
expect_status "missing-property: exit 1" 1 "${status}"
expect_contains "missing-property: names the property" "missing-property secret/k8s/demo/app.beta" "${out}"

# 3. Extra property is informational, not drift (KV may carry operators' keys).
seed_clean
seed_prop "secret/k8s/demo/app" gamma "${DEMO_TOKEN_VALUE}"
out="$(CONTRACT="${FIXTURES}/audit-contract.yaml" BAO_TOKEN=fake NTFY_URL= run_live)"
status=$?
expect_status "extra-property: exit 0" 0 "${status}"
expect_contains "extra-property: reported as info" "INFO extra-property secret/k8s/demo/app.gamma" "${out}"

# 4. Missing record is drift.
reset_state
out="$(CONTRACT="${FIXTURES}/audit-contract.yaml" BAO_TOKEN=fake NTFY_URL= run_live)"
status=$?
expect_status "missing-record: exit 1" 1 "${status}"
expect_contains "missing-record: names the path" "missing-record secret/k8s/demo/app" "${out}"

# 5. Rotation coverage: generated without an owner is drift.
seed_clean
out="$(CONTRACT="${FIXTURES}/contract-missing-rotation.yaml" BAO_TOKEN=fake NTFY_URL= run_live)"
status=$?
expect_status "rotation: exit 1" 1 "${status}"
expect_contains "rotation: names path.property" "rotation-owner k8s/demo/app.alpha" "${out}"

# 6. Alert delivery carries names only.
seed_clean
awk -F'\t' '$1 != "beta"' "$(state_file "secret/k8s/demo/app")" > "${TMP}/trimmed"
mv "${TMP}/trimmed" "$(state_file "secret/k8s/demo/app")"
: > "${WGET_LOG}"
out="$(CONTRACT="${FIXTURES}/audit-contract.yaml" BAO_TOKEN=fake NTFY_URL=http://ntfy.test/flux-alerts run_live)"
status=$?
expect_status "alert: drift still exits 1" 1 "${status}"
if grep -q -- '--post-data' "${WGET_LOG}" && grep -q 'missing-property' "${WGET_LOG}"; then
  ok "alert: posts the drift names"
else
  no "alert: posts the drift names" "wget was not called with drift names"
fi
expect_not_contains "alert: never includes a value" "${DEMO_TOKEN_VALUE}" "$(cat "${WGET_LOG}")"

# 7. No secret value ever reaches stdout.
seed_clean
out="$(CONTRACT="${FIXTURES}/audit-contract.yaml" BAO_TOKEN=fake NTFY_URL= run_live)"
expect_not_contains "names only: stdout has no value" "${DEMO_TOKEN_VALUE}" "${out}"

# 8. An unreachable OpenBao is an operational failure, never drift.
mkdir -p "${TMP}/bin-dead"
cat > "${TMP}/bin-dead/bao" <<'DEAD'
#!/usr/bin/env bash
echo 'Error making API request.' >&2
exit 2
DEAD
chmod +x "${TMP}/bin-dead/bao"
out="$(PATH="${TMP}/bin-dead:${PATH}" CONTRACT="${FIXTURES}/audit-contract.yaml" BAO_TOKEN=fake NTFY_URL= run_live)"
status=$?
expect_status "unreachable: exit 2" 2 "${status}"
expect_contains "unreachable: reports the operational failure" "ERROR audit" "${out}"
expect_not_contains "unreachable: not reported as drift" "DRIFT" "${out}"

summary "live audit"
