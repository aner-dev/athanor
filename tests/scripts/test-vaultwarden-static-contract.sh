#!/bin/bash
# Static contract guard for odd/tasks/vaultwarden-integration.md S6/S7/S9/S11
# and odd/tasks/vaultwarden-authelia-sso.md T3. Pure FORMA grep; no cluster,
# no OpenBao, no secret values. Native OIDC replaces the former ExternalAuth
# edge filter, so the old ext-authz header allowlist pins are now OIDC pins.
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
reject() {
  local desc="$1" pattern="$2" file="$3"
  if grep -qE "$pattern" "$file"; then
    printf 'FAIL %s (%s)\n' "$desc" "$file"
    fail=1
  else
    printf 'PASS %s\n' "$desc"
  fi
}
# Print the YAML lines of one env entry so a pin cannot match a sibling env.
env_block() {
  awk -v want="$1" '
    $0 ~ "^[[:space:]]*- name:[[:space:]]+" want "[[:space:]]*$" { found=1; print; next }
    found && $0 ~ /^[[:space:]]*- name:/ { exit }
    found { print }
  ' "$2"
}
check_env() {
  local desc="$1" block="$2" pattern="$3"
  if printf '%s\n' "$block" | grep -qE "$pattern"; then
    printf 'PASS %s\n' "$desc"
  else
    printf 'FAIL %s\n' "$desc"
    fail=1
  fi
}
reject_env() {
  local desc="$1" block="$2" pattern="$3"
  if printf '%s\n' "$block" | grep -qE "$pattern"; then
    printf 'FAIL %s\n' "$desc"
    fail=1
  else
    printf 'PASS %s\n' "$desc"
  fi
}
eq_count() {
  local desc="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    printf 'PASS %s\n' "$desc"
  else
    printf 'FAIL %s (got: %s; want: %s)\n' "$desc" "$got" "$want"
    fail=1
  fi
}
# Env entry inside the kustomize JSON-patch block (name/value, not - name).
patch_env_block() {
  awk -v want="$1" '
    $0 ~ "^[[:space:]]+name:[[:space:]]+" want "[[:space:]]*$" { found=1; print; next }
    found && $0 ~ /^[[:space:]]+name:/ { exit }
    found && $0 ~ /^[[:space:]]*- op:/ { exit }
    found { print }
  ' "$2"
}
# Every redirect URI item under any redirect_uris key of the vaultwarden client.
vw_redirect_uris() {
  awk '
    /^[[:space:]]*- client_id:[[:space:]]*"vaultwarden"[[:space:]]*$/ { client=1; next }
    client && /^[[:space:]]*- client_id:/ { exit }
    !client { next }
    /^[[:space:]]+redirect_uris:[[:space:]]*$/ { in_uris=1; next }
    in_uris && /^[[:space:]]+-[[:space:]]+/ { print; next }
    in_uris { in_uris=0 }
  ' "$1"
}

helm=apps/vaultwarden/base/helm-release.yaml
route=apps/vaultwarden/base/networking/route-http.yaml
cnp=apps/vaultwarden/base/networking/cnp.yaml
eso=apps/vaultwarden/base/security/external-secret.yaml
authelia=apps/authelia/base/helm-release.yaml
issuer=apps/authelia/base/networking/in-cluster-issuer/cnp.yaml
grant=apps/authelia/base/networking/reference-grant.yaml
overlay=apps/vaultwarden/production/kustomization.yaml

check 'contract namespace' 'namespace: vaultwarden' contracts/contract.yaml
check 'OIDC contract payload' 'responsibility: config' contracts/contract.yaml
check 'OIDC contract key' 'sso_client_secret: SSO_CLIENT_SECRET' contracts/contract.yaml
check 'OIDC contract generator' 'external:VAULTWARDEN_OIDC_CLIENT_SECRET' contracts/contract.yaml
check 'ESO secret key' 'key: k8s/vaultwarden/vaultwarden' "$eso"
check 'ESO property' 'property: admin_token' "$eso"
check 'ESO target key' 'secretKey: ADMIN_TOKEN' "$eso"
check 'OIDC ESO target' 'name: vaultwarden-config' "$eso"
check 'OIDC ESO secret key' 'secretKey: SSO_CLIENT_SECRET' "$eso"
check 'OIDC ESO property' 'property: sso_client_secret' "$eso"
check 'image digest pin' 'sha256:4fe17f415f90087377d37c755e0ea3cf189dcc6794e49cdd2a9adbb4937d9e1f' "$helm"
check 'real probe path' 'path: /alive' "$helm"
check 'CNP post-DNAT port' 'port: "8080"' "$cnp"
check 'OIDC issuer egress port' 'port: "8443"' "$cnp"
check 'OIDC issuer consumer' 'namespace: "vaultwarden"' "$issuer"
check 'Service target port' 'targetPort: 8080' "$helm"
check 'ADR superseded' 'Status:\*\* Superseded by ADR-140' docs/adr/134-vaultwarden-exposure-options.md
check 'ADR 140 superseded' 'Status:\*\* Superseded by ADR-142' docs/adr/140-vaultwarden-authelia-sso.md
check 'ADR 141 present' 'ADR-142: Bitwarden Browser-Extension SSO with Vaultwarden' docs/adr/142-vaultwarden-browser-extension.md
check 'ADR index row' '134-vaultwarden-exposure-options.md' docs/adr/INDEX.md
check 'ADR 140 index row' '140-vaultwarden-authelia-sso.md' docs/adr/INDEX.md
check 'ADR 141 index row' '142-vaultwarden-browser-extension.md' docs/adr/INDEX.md
check 'mobile pending tests' 'PENDING' docs/guides/vaultwarden-mobile-integration.md
check 'production adopted' '^[[:space:]]*-[[:space:]]+\./vaultwarden/production/' apps/kustomization.yaml
check 'DOMAIN overlay patch' 'name: DOMAIN' apps/vaultwarden/production/kustomization.yaml
check 'DOMAIN matches internal host' 'https://vaultwarden\.athanor\.local' "$overlay"
domain_block=$(patch_env_block DOMAIN "$overlay")
check_env 'DOMAIN pinned to internal URL' "$domain_block" \
  '^[[:space:]]+value:[[:space:]]*"https://vaultwarden\.athanor\.local"[[:space:]]*$'
eq_count 'DOMAIN patch appears once' "$(awk '/^[[:space:]]+name:[[:space:]]+DOMAIN[[:space:]]*$/ { n++ } END { print n+0 }' "$overlay")" 1
check 'IP_HEADER overlay patch' 'name: IP_HEADER' apps/vaultwarden/production/kustomization.yaml
check 'trusted proxy pinned to /32' 'value: "10\.42\.61\.59/32"' apps/vaultwarden/production/kustomization.yaml
check 'DNS mapping' 'vaultwarden.athanor.local: 192.168.100.241' infrastructure/controllers/extended/networking/blocky/base/config.yaml

if grep -RqE 'ADMIN_TOKEN[[:space:]]*:[[:space:]]*[^[:space:]]' apps/vaultwarden/base; then
  echo 'FAIL no literal admin token value'
  fail=1
else
  echo 'PASS no literal admin token value'
fi
if grep -RqE 'SSO_CLIENT_SECRET[[:space:]]*:[[:space:]]*[^[:space:]]' apps/vaultwarden/base; then
  echo 'FAIL no literal OIDC client secret value'
  fail=1
else
  echo 'PASS no literal OIDC client secret value'
fi

# Native OIDC (T3): the route has no identity filter at all. The former
# allowedHeaders/allowedResponseHeaders allowlist was a property of that
# filter and must not survive as a stray key (ADR-119 either/or).
reject 'no ExternalAuth route filter' '^[[:space:]]*type:[[:space:]]*ExternalAuth' "$route"
reject 'no ext-authz header allowlists' '^[[:space:]]+(allowedHeaders|allowedResponseHeaders):' "$route"
check 'route backend vaultwarden:80' 'name: vaultwarden' "$route"
check 'route backend port 80' 'port: 80' "$route"
reject 'no stale ext-authz grant' '^[[:space:]]*namespace:[[:space:]]*vaultwarden[[:space:]]*$' "$grant"

check 'Authelia client id' 'client_id: "vaultwarden"' "$authelia"
check 'Authelia redirect URI' 'https://vaultwarden\.athanor\.local/identity/connect/oidc-signin' "$authelia"
# Browser-extension SSO reuses the pinned callback; sso-connector.html is a
# Vaultwarden client URI and must not become a second Authelia redirect.
eq_count 'one vaultwarden Authelia client' "$(awk '/^[[:space:]]*- client_id:[[:space:]]*"vaultwarden"[[:space:]]*$/ { n++ } END { print n+0 }' "$authelia")" 1
vw_redirects=$(vw_redirect_uris "$authelia")
eq_count 'one Authelia redirect URI' "$(printf '%s\n' "$vw_redirects" | awk 'NF { n++ } END { print n+0 }')" 1
if printf '%s\n' "$vw_redirects" | grep -qE '^[[:space:]]+-[[:space:]]+"https://vaultwarden\.athanor\.local/identity/connect/oidc-signin"[[:space:]]*$'; then
  printf 'PASS Authelia redirect URI is the pinned DOMAIN callback\n'
else
  printf 'FAIL Authelia redirect URI is the pinned DOMAIN callback\n'
  fail=1
fi
check 'Authelia PKCE required' 'require_pkce: true' "$authelia"
check 'Authelia PKCE S256' 'pkce_challenge_method: "S256"' "$authelia"
check 'Authelia token auth basic' 'token_endpoint_auth_method: "client_secret_basic"' "$authelia"
check 'Authelia client secret path' '/secrets/authelia-cookie/oidc_client_vaultwarden_secret' "$authelia"

sso_enabled=$(env_block SSO_ENABLED "$helm")
check_env 'SSO enabled' "$sso_enabled" 'value:[[:space:]]*"true"'
sso_only=$(env_block SSO_ONLY "$helm")
check_env 'native login break-glass retained' "$sso_only" 'value:[[:space:]]*"false"'
sso_authority=$(env_block SSO_AUTHORITY "$helm")
check_env 'SSO authority' "$sso_authority" 'value:[[:space:]]*"https://auth\.athanor\.local"'
sso_client_id=$(env_block SSO_CLIENT_ID "$helm")
check_env 'SSO client id' "$sso_client_id" 'value:[[:space:]]*"vaultwarden"'
sso_pkce=$(env_block SSO_PKCE "$helm")
check_env 'SSO PKCE enabled' "$sso_pkce" 'value:[[:space:]]*"true"'
sso_scopes=$(env_block SSO_SCOPES "$helm")
check_env 'SSO scopes email' "$sso_scopes" 'value:.*email'
check_env 'SSO scopes profile' "$sso_scopes" 'value:.*profile'
sso_secret=$(env_block SSO_CLIENT_SECRET "$helm")
check_env 'SSO secret target' "$sso_secret" 'name: vaultwarden-config'
check_env 'SSO secret key' "$sso_secret" 'key: SSO_CLIENT_SECRET'
reject_env 'no inline SSO client secret' "$sso_secret" '^[[:space:]]*value:'

check 'hostAlias issuer IP' 'ip: "10\.43\.250\.10"' "$helm"
check 'hostAlias issuer name' 'auth\.athanor\.local' "$helm"
check 'NO_PROXY issuer bypass' 'value: "auth\.athanor\.local,10\.43\.250\.10,localhost,127\.0\.0\.1"' "$helm"
check 'OIDC CA bundle mount' '/etc/trust-manager/bundles/athanor-homelab-root-ca' "$helm"
check 'OIDC CA bundle namespace label' 'trust\.athanor\.io/root-ca: "true"' apps/vaultwarden/base/namespace.yaml
ssl_cert=$(env_block SSL_CERT_FILE "$helm")
check_env 'SSL_CERT_FILE CA path' "$ssl_cert" 'value:.*athanor-homelab-root-ca/ca\.crt'

# Preserve the load-bearing identity-plane row: ADR-140 changed its mechanism
# from edge to oidc, and removing the row entirely must not pass silently.
check 'identity coverage row oidc' '\| vaultwarden\.athanor\.local \| oidc \| n/a \| n/a \(oidc\) \|' docs/conventions/identity-plane-coverage.md

if [ "$fail" -eq 0 ]; then
  echo PASS
else
  echo FAIL >&2
  exit 1
fi
