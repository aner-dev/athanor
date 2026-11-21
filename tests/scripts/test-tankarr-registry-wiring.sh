#!/usr/bin/env bash
# Verify the registry credential wiring. RED until the human applies the
# contract proposal from /tmp/tankarr-registry-secrets.proposal.yaml.
set -euo pipefail
cd "$(dirname "$0")/../.."

es=apps/media/tankarr/base/externalsecret-registry.yaml
oci=apps/media/tankarr/base/repository-oci.yaml

yq -e '.metadata.name=="tankarr-registry-secrets" and .metadata.namespace=="flux-system" and .spec.target.name=="tankarr-registry-secrets"' "$es" >/dev/null
[ "$(yq -r '.spec.data[].remoteRef.key' "$es" | sort -u)" = "k8s/flux-system/tankarr-registry" ]
[ "$(yq -r '.spec.data[].remoteRef.property' "$es" | sort | paste -sd, -)" = "password,username" ]
[ "$(yq -r '.spec.data[].secretKey' "$es" | sort | paste -sd, -)" = "password,username" ]
yq -e '.spec.target.template.type=="kubernetes.io/dockerconfigjson"' "$es" >/dev/null

url="$(yq -r '.spec.url' "$oci")"
host="${url#oci://}"
host="${host%%/*}"
grep -q "\"auths\":{\"$host\"" "$es"

yq -e '.metadata.namespace=="flux-system" and .spec.secretRef.name=="tankarr-registry-secrets"' "$oci" >/dev/null

# Contract gate: the shape must be applied before this test can go green.
grep -q 'path: k8s/flux-system/tankarr-registry' contracts/contract.yaml
bash scripts/validate-secrets-contract.sh >/dev/null

echo "tankarr registry wiring tests PASS"
