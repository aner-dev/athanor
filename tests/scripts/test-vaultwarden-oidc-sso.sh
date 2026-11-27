#!/usr/bin/env bash
# Static regression probe for odd/tasks/vaultwarden-authelia-sso.md (T3, S1-S5).
# Pins the native Authelia OIDC shape of the Vaultwarden web vault and compares
# every pre-existing OIDC client / ESO entry against the branch fork point, so
# an unrelated identity or secret projection cannot drift silently.
# No cluster, no OpenBao, no secret values are read or printed.
set -euo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
# The fork point is resolved from the branch itself: no commit hash is baked
# into this test, and a rebase onto a moved forgejo/main keeps the baseline.
BASE=${BASE:-$(git -C "$ROOT" merge-base HEAD forgejo/main)}
cd "$ROOT"

A=apps/authelia/base/helm-release.yaml
AE=apps/authelia/base/security/external-secret.yaml
AC=apps/authelia/base/networking/in-cluster-issuer/cnp.yaml
RG=apps/authelia/base/networking/reference-grant.yaml
V=apps/vaultwarden/base/helm-release.yaml
VC=apps/vaultwarden/base/networking/cnp.yaml
VR=apps/vaultwarden/base/networking/route-http.yaml
VE=apps/vaultwarden/base/security/external-secret.yaml
C=contracts/contract.yaml
O=apps/vaultwarden/production/kustomization.yaml
DOMAIN='https://vaultwarden.athanor.local'
CALLBACK="${DOMAIN}/identity/connect/oidc-signin"

y() { yq eval -r "$1" "$2"; }
ya() { yq eval-all -r "$1" "$2"; }
fail=0
eq() {
  local desc="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    printf 'PASS %s\n' "$desc"
  else
    printf 'FAIL %s (got: %s; want: %s)\n' "$desc" "$got" "$want" >&2
    fail=1
  fi
}
same() {
  local desc="$1" expr="$2" file="$3" before after
  if ! before=$(git show "$BASE:$file" | yq eval -o=json "$expr" -); then
    printf 'FAIL %s (cannot read %s at fork point)\n' "$desc" "$file" >&2
    fail=1
    return
  fi
  if ! after=$(yq eval -o=json "$expr" "$file"); then
    printf 'FAIL %s (cannot read %s in worktree)\n' "$desc" "$file" >&2
    fail=1
    return
  fi
  eq "$desc" "$after" "$before"
}

CL='.spec.values.configMap.identity_providers.oidc.clients'
EV='.spec.values.controllers.vaultwarden.containers.vaultwarden.env'
envv() { y "$EV | map(select(.name == \"$1\")) | .[0].value" "$V"; }
envref() { y "$EV | map(select(.name == \"$1\")) | .[0].valueFrom.secretKeyRef | .name + \"/\" + .key" "$V"; }

# --- S2/S3/S5: the Authelia confidential client --------------------------
base_clients=$(git show "$BASE:$A" | yq eval -r "$CL | map(.client_id) | sort | join(\",\")" -)
# PR #842 already merged the vaultwarden client into main; accept either shape.
if [[ ",${base_clients}," == *",vaultwarden,"* ]]; then
  expected_clients="$base_clients"
else
  expected_clients="${base_clients},vaultwarden"
fi
eq S1_client_set_delta "$(y "$CL | map(.client_id) | sort | join(\",\")" "$A")" \
  "$expected_clients"
eq S2_redirect "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].redirect_uris | join(\",\")" "$A")" \
  https://vaultwarden.athanor.local/identity/connect/oidc-signin
client_scopes=$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].scopes | sort | join(\",\")" "$A")
eq S3_client_scopes "$client_scopes" email,offline_access,openid,profile
eq S3_require_pkce "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].require_pkce" "$A")" true
eq S3_pkce_method "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].pkce_challenge_method" "$A")" S256
eq S3_token_auth "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].token_endpoint_auth_method" "$A")" \
  client_secret_basic
eq S3_public "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].public" "$A")" false
eq S5_client_secret_path "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].client_secret.path" "$A")" \
  /secrets/authelia-cookie/oidc_client_vaultwarden_secret

# --- S3/S6: the browser extension reuses the one pinned DOMAIN/callback -----
# It must never add an Authelia redirect URI: the extension's
# sso-connector.html is a Vaultwarden client callback, not an OIDC client one.
eq S3_domain_pinned "$(y '[.patches[].patch | from_yaml | .[] | select(.value.name == "DOMAIN") | .value.value] | unique | join(",")' "$O")" \
  "$DOMAIN"
eq S3_domain_pin_count "$(y '[.patches[].patch | from_yaml | .[] | select(.value.name == "DOMAIN")] | length' "$O")" 1
eq S3_redirect_count "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].redirect_uris | length" "$A")" 1
eq S3_redirect_value "$(y "$CL | map(select(.client_id == \"vaultwarden\")) | .[0].redirect_uris | .[0]" "$A")" "$CALLBACK"

# Byte-equality for every client that existed at the fork point.
for id in $(git show "$BASE:$A" | yq eval -r "$CL | .[].client_id" -); do
  same "item3_client_$id" "$CL | map(select(.client_id == \"$id\"))" "$A"
done

# --- S6: mirrored contract entries (read-only) and ESO projections --------
eq S5_authelia_eso_ref "$(ya 'select(.kind == "ExternalSecret" and .metadata.name == "authelia-cookie") | .spec.data[] | select(.secretKey == "oidc_client_vaultwarden_secret") | .remoteRef.key + "." + .remoteRef.property' "$AE")" \
  k8s/authelia/authelia.oidc_client_vaultwarden_secret
eq S5_vaultwarden_eso_ref "$(ya 'select(.kind == "ExternalSecret") | .spec.data[] | select(.secretKey == "SSO_CLIENT_SECRET") | .remoteRef.key + "." + .remoteRef.property' "$VE")" \
  k8s/vaultwarden/vaultwarden.sso_client_secret
eq S5_contract_vw_payload "$(y '[.spec.payloads[] | select(.namespace == "vaultwarden" and .responsibility == "config") | .path + "|" + .target.secretName + "|" + .target.keys.sso_client_secret] | join(",")' "$C")" \
  'k8s/vaultwarden/vaultwarden|vaultwarden-config|SSO_CLIENT_SECRET'
eq S5_contract_vw_generator "$(y '[.spec.payloads[] | select(.namespace == "vaultwarden" and .responsibility == "config") | .properties[] | select(.name == "sso_client_secret") | .generator] | .[0]' "$C")" \
  external:VAULTWARDEN_OIDC_CLIENT_SECRET
eq S5_contract_authelia_generator "$(y '[.spec.payloads[] | select(.namespace == "authelia" and .responsibility == "cookie") | .properties[] | select(.name == "oidc_client_vaultwarden_secret") | .generator] | .[0]' "$C")" \
  external:VAULTWARDEN_OIDC_CLIENT_SECRET
eq S5_contract_property_shape "$(y '[.spec.payloads[] | .properties[] | select(.name == "sso_client_secret" or .name == "oidc_client_vaultwarden_secret") | keys | sort | join(",")] | unique | join(",")' "$C")" \
  generator,name,rotationClass,rotationOwner

same item3_authelia_eso 'select(.kind == "ExternalSecret" and .metadata.name == "authelia-cookie") | .spec.data | map(select(.secretKey != "oidc_client_vaultwarden_secret"))' "$AE"
same item3_vaultwarden_admin_eso 'select(.kind == "ExternalSecret" and .metadata.name == "vaultwarden-admin")' "$VE"
same item3_contract_admin_properties '.spec.payloads | map(select(.namespace == "vaultwarden" and .responsibility == "admin")) | .[0].properties' "$C"
same item3_contract_admin_keys '.spec.payloads | map(select(.namespace == "vaultwarden" and .responsibility == "admin")) | .[0].target.keys' "$C"
same item3_contract_authelia_properties '.spec.payloads | map(select(.namespace == "authelia" and .responsibility == "cookie")) | .[0].properties | map(select(.name | test("oidc_client_(grafana|forgejo|jellyfin|audiobookshelf)_secret")))' "$C"

# --- S2/S3/S6: app SSO environment, no inline material --------------------
eq S2_sso_enabled "$(envv SSO_ENABLED)" true
eq S6_sso_only "$(envv SSO_ONLY)" false
eq S2_sso_authority "$(envv SSO_AUTHORITY)" https://auth.athanor.local
eq S2_sso_client_id "$(envv SSO_CLIENT_ID)" vaultwarden
eq S3_sso_pkce "$(envv SSO_PKCE)" true
eq S2_sso_secret_ref "$(envref SSO_CLIENT_SECRET)" vaultwarden-config/SSO_CLIENT_SECRET
eq S3_admin_secret_ref "$(envref ADMIN_TOKEN)" vaultwarden-admin/ADMIN_TOKEN
eq S2_no_inline_client_secret "$(y "$EV | map(select(.name == \"SSO_CLIENT_SECRET\" and has(\"value\"))) | length" "$V")" 0
eq S3_no_inline_admin_token "$(y "$EV | map(select(.name == \"ADMIN_TOKEN\" and has(\"value\"))) | length" "$V")" 0

# Requested scopes must be non-empty, include the identity claims, and stay
# inside the scopes registered on the Authelia client (separator/order agnostic).
app_scopes=$(printf '%s\n' "$(envv SSO_SCOPES)" | tr ' ,' '\n\n' | awk 'NF' | sort -u | paste -sd, -)
eq S3_sso_scopes_identity "$app_scopes" email,profile
for scope in ${app_scopes//,/ }; do
  case ",$client_scopes," in
    *",$scope,"*) printf 'PASS S3_sso_scope_registered_%s\n' "$scope" ;;
    *) printf 'FAIL S3_sso_scope_registered_%s\n' "$scope" >&2; fail=1 ;;
  esac
done

# --- S5: in-cluster issuer transport -------------------------------------
eq S5_host_alias "$(y '.spec.values.defaultPodOptions.hostAliases | map(.ip + "|" + .hostnames[0]) | join(",")' "$V")" \
  '10.43.250.10|auth.athanor.local'
no_proxy='auth.athanor.local,10.43.250.10,localhost,127.0.0.1'
eq S5_no_proxy "$(envv NO_PROXY)" "$no_proxy"
eq S5_no_proxy_lower "$(envv no_proxy)" "$no_proxy"
ca_path=/etc/trust-manager/bundles/athanor-homelab-root-ca
eq S5_ca_mount "$(y '[.spec.values.persistence | to_entries[] | .value.globalMounts[]?.path] | map(select(. == "'"$ca_path"'")) | length' "$V")" 1
eq S5_ssl_cert_file "$(envv SSL_CERT_FILE)" "$ca_path/ca.crt"
eq S5_ns_ca_label "$(y '.metadata.labels."trust.athanor.io/root-ca"' apps/vaultwarden/base/namespace.yaml)" true
eq S5_vw_cnp_8443 "$(y '.spec.egress | [.[] | .toPorts[]?.ports[]?.port] | map(select(. == "8443")) | length' "$VC")" 1
eq S5_vw_cnp_issuer "$(y '.spec.egress | map(select(.toPorts[0].ports[0].port == "8443") | .toEndpoints[0].matchLabels | .["app.kubernetes.io/name"] + "/" + .["k8s:io.kubernetes.pod.namespace"]) | join(",")' "$VC")" \
  authelia-in-cluster-issuer/authelia
eq S5_issuer_consumer "$(y '.spec.ingress | map(select(.toPorts[0].ports[0].port == "8443") | .fromEndpoints[] | .matchLabels | .["app.kubernetes.io/name"] + "/" + .["k8s:io.kubernetes.pod.namespace"]) | map(select(. == "vaultwarden/vaultwarden")) | length' "$AC")" 1
same item3_issuer_other_consumers '.spec.ingress[0].fromEndpoints | map(.matchLabels | .["app.kubernetes.io/name"] + "/" + (.["k8s:io.kubernetes.pod.namespace"] // "-")) | map(select(. != "vaultwarden/vaultwarden"))' "$AC"

# --- S5: one identity decision, at the app -------------------------------
eq S5_no_external_auth_filters "$(y '[.spec.rules[] | (.filters // [])[] | select(.type == "ExternalAuth")] | length' "$VR")" 0
eq S5_no_filters "$(y '[.spec.rules[] | (.filters // [])[]] | length' "$VR")" 0
legacy_headers=$(grep -Ec '^[[:space:]]+(allowedHeaders|allowedResponseHeaders):' "$VR" || true)
eq S5_no_legacy_ext_authz_headers "$legacy_headers" 0
eq S5_route_backend "$(y '.spec.rules[0].backendRefs | map(.name + ":" + (.port | tostring)) | join(",")' "$VR")" vaultwarden:80
eq S5_no_vaultwarden_grant "$(ya '[select(.metadata.name == "allow-externalauth-routes") | .spec.from[] | select(.namespace == "vaultwarden")] | length' "$RG")" 0
eq S5_grant_target "$(y '[select(.metadata.name == "allow-externalauth-routes") | .spec.to[0] | .kind + "/" + .name] | join(",")' "$RG" | tr -d '\n')" Service/authelia-authelia
same item3_grant_other_consumers 'select(.metadata.name == "allow-externalauth-routes") | .spec.from | map(select(.namespace != "vaultwarden"))' "$RG"

if [ "$fail" -eq 0 ]; then
  echo PASS
else
  echo FAIL >&2
  exit 1
fi
