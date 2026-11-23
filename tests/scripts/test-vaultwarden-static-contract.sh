#!/bin/bash
# Static contract guard for odd/tasks/vaultwarden-integration.md S6/S7/S9/S11.
# Pure grep over FORMA; no cluster, no OpenBao, no secret values.
set -euo pipefail
cd "$(dirname "$0")/../.."

fail=0
check() {
  local desc="$1" pattern="$2" file="$3"
  if grep -qE "$pattern" "$file"; then
    printf 'PASS %s\n' "$desc"
  else
    printf 'FAIL %s (%s)\n' "$desc" "$file"
    fail=1
  fi
}

check 'contract namespace' 'namespace: vaultwarden' contracts/contract.yaml
check 'ESO secret key' 'key: k8s/vaultwarden/vaultwarden' apps/vaultwarden/base/security/external-secret.yaml
check 'ESO property' 'property: admin_token' apps/vaultwarden/base/security/external-secret.yaml
check 'ESO target key' 'secretKey: ADMIN_TOKEN' apps/vaultwarden/base/security/external-secret.yaml
check 'image digest pin' 'sha256:4fe17f415f90087377d37c755e0ea3cf189dcc6794e49cdd2a9adbb4937d9e1f' apps/vaultwarden/base/helm-release.yaml
check 'real probe path' 'path: /alive' apps/vaultwarden/base/helm-release.yaml
check 'CNP post-DNAT port' 'port: "8080"' apps/vaultwarden/base/networking/cnp.yaml
check 'Service target port' 'targetPort: 8080' apps/vaultwarden/base/helm-release.yaml
check 'ReferenceGrant consumer' 'namespace: vaultwarden' apps/authelia/base/networking/reference-grant.yaml
check 'identity coverage row' 'vaultwarden.athanor.local' docs/conventions/identity-plane-coverage.md
check 'DNS mapping' 'vaultwarden.athanor.local: 192.168.100.241' infrastructure/controllers/extended/networking/blocky/base/config.yaml
check 'ADR accepted' 'Status:\*\* Accepted' docs/adr/134-vaultwarden-exposure-options.md
check 'ADR index row' '134-vaultwarden-exposure-options.md' docs/adr/INDEX.md
check 'mobile pending tests' 'PENDING' docs/guides/vaultwarden-mobile-integration.md
check 'production adopted' '^[[:space:]]*-[[:space:]]+\./vaultwarden/production/' apps/kustomization.yaml
check 'DOMAIN overlay patch' 'name: DOMAIN' apps/vaultwarden/production/kustomization.yaml
check 'DOMAIN matches internal host' 'https://vaultwarden\.athanor\.local' apps/vaultwarden/production/kustomization.yaml
check 'IP_HEADER overlay patch' 'name: IP_HEADER' apps/vaultwarden/production/kustomization.yaml
check 'trusted proxy pinned to /32' 'value: "10\.42\.61\.59/32"' apps/vaultwarden/production/kustomization.yaml

if grep -RqE 'ADMIN_TOKEN[[:space:]]*:[[:space:]]*[^[:space:]]' apps/vaultwarden/base; then
  echo 'FAIL no literal admin token value'
  fail=1
else
  echo 'PASS no literal admin token value'
fi

# ADR-119 §4 / apps/authelia/README.md template: an ExternalAuth filter without
# allowedResponseHeaders makes Cilium copy every Authelia response header into
# the upstream request. On the native login POST that overwrites the form
# framing and Rocket returns 415. Pin the explicit identity-header allowlist.
route='apps/vaultwarden/base/networking/route-http.yaml'
response_headers=$(awk '
  /^[[:space:]]+allowedResponseHeaders:[[:space:]]*$/ { level = match($0, /[^ ]/) - 1; inside = 1; next }
  inside {
    if ($0 ~ /[^ ]/ && match($0, /[^ ]/) - 1 <= level) inside = 0
    else print
  }
' "$route")
if [ -n "$response_headers" ]; then
  echo 'PASS ext-authz response header allowlist'
  for header in Remote-User Remote-Groups Remote-Name Remote-Email; do
    if printf '%s\n' "$response_headers" | grep -qE "^[[:space:]]*-[[:space:]]+[\"]?${header}[\"]?[[:space:]]*$"; then
      echo "PASS ext-authz response header ${header}"
    else
      echo "FAIL ext-authz response header ${header} (${route})"
      fail=1
    fi
  done
else
  echo "FAIL ext-authz response header allowlist (${route})"
  fail=1
fi

exit "$fail"
