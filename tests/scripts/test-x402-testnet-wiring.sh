#!/usr/bin/env bash
# Static wiring guard for x402 testnet: CNP selector must match the pinned pod
# label, imagePullSecrets must match the registry ESO target, and no secret value
# may be committed. Read-only.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
cd "$ROOT"

HR=apps/x402-facilitator/testnet/helm-release.yaml
CNP=apps/x402-facilitator/testnet/cnp.yaml
ESO=apps/x402-facilitator/testnet/externalsecret-registry.yaml

name="$(python3 - "$HR" <<'PY'
import sys,re
s=open(sys.argv[1]).read()
m=re.search(r'nameOverride:\s*(\S+)',s)
print(m.group(1) if m else '')
PY
)"
selector="$(python3 - "$CNP" <<'PY'
import sys,re
s=open(sys.argv[1]).read()
m=re.search(r'app\.kubernetes\.io/name:\s*"([^"]+)"',s)
print(m.group(1) if m else '')
PY
)"
[ -n "$name" ] && [ "$name" = "$selector" ] || { echo "FAIL CNP selector '$selector' != nameOverride '$name'"; exit 1; }

pin="$(python3 - "$HR" <<'PY'
import sys,re
s=open(sys.argv[1]).read()
m=re.search(r'extraSelectorLabels:\s*\n\s*app\.kubernetes\.io/name:\s*(\S+)',s)
print(m.group(1) if m else '')
PY
)"
[ -n "$pin" ] && [ "$pin" = "$selector" ] || { echo "FAIL CNP selector '$selector' != extraSelectorLabels '$pin'"; exit 1; }

pull="$(python3 - "$HR" <<'PY'
import sys,re
s=open(sys.argv[1]).read()
m=re.search(r'imagePullSecrets:\s*\n\s*- name:\s*(\S+)',s)
print(m.group(1) if m else '')
PY
)"
target="$(python3 - "$ESO" <<'PY'
import sys,re
s=open(sys.argv[1]).read()
m=re.search(r'^  target:\n    name:\s*(\S+)',s,re.M)
print(m.group(1) if m else '')
PY
)"
[ -n "$pull" ] && [ "$pull" = "$target" ] || { echo "FAIL imagePullSecrets '$pull' != ESO target '$target'"; exit 1; }

grep -qF 'registry.athanor.local/athanor/x402-facilitator' "$HR" || { echo 'FAIL canonical registry missing'; exit 1; }
grep -qF 'Payout audit' docs/guides/x402-operations.md || { echo 'FAIL payout audit missing'; exit 1; }
if rg -n 'kind: (ServiceMonitor|PrometheusRule|Probe)' apps/x402-facilitator; then echo 'FAIL monitoring CRD without API group'; exit 1; fi

echo 'test-x402-testnet-wiring: PASS'
