#!/usr/bin/env bash
# Static regression probe for odd/tasks/miniflux-authelia-sso.md (S1-S7).
# Compares the two OIDC payloads/apps against their pre-change base so an
# unrelated client, ESO entry or admin property cannot drift silently.
# No secret material is read or printed.
set -euo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
BASE=${BASE:-forgejo/main}
cd "$ROOT"

A=apps/authelia/base/helm-release.yaml
AC=apps/authelia/base/networking/in-cluster-issuer/cnp.yaml
AE=apps/authelia/base/security/external-secret.yaml
M=apps/miniflux/base/helm-release.yaml
MC=apps/miniflux/base/networking/cnp.yaml
MR=apps/miniflux/base/networking/route-http.yaml
MN=apps/miniflux/base/namespace.yaml
ME=apps/miniflux/base/security/external-secret.yaml
C=contracts/contract.yaml

y() { yq eval -r "$1" "$2"; }
eq() { [ "$2" = "$3" ] || { echo "FAIL $1" >&2; exit 1; }; }
same() {
  cmp -s <(git show "$BASE:$3" | yq eval -o=json "$2" -) <(yq eval -o=json "$2" "$3") \
    || { echo "FAIL $1" >&2; exit 1; }
}

CL='.spec.values.configMap.identity_providers.oidc.clients'
# ADR-140 adds the Vaultwarden OIDC client to the same Authelia stanza; both
# consumers must coexist. Assert the Miniflux client explicitly below.
eq S2_clients "$(y "$CL"' | map(.client_id) | sort | join(",")' "$A")" \
  audiobookshelf,forgejo,grafana,jellyfin,miniflux,vaultwarden
eq S2_redirect "$(y "$CL"' | map(select(.client_id == "miniflux")) | .[0].redirect_uris[0]' "$A")" \
  https://miniflux.athanor.local/oauth2/oidc/callback
eq S2_scopes "$(y "$CL"' | map(select(.client_id == "miniflux")) | .[0].scopes | sort | join(",")' "$A")" \
  email,groups,openid,profile
eq S2_claims "$(y "$CL"' | map(select(.claims_policy != null) | .client_id) | join(",")' "$A")" miniflux
eq S2_secret_property "$(y "$CL"' | map(select(.client_id == "miniflux")) | .[0].client_secret.path | split("/") | .[-1]' "$A")" \
  oidc_client_miniflux_secret
for i in grafana forgejo jellyfin audiobookshelf; do
  same "item3_client_$i" "$CL"' | map(select(.client_id == "'"$i"'"))' "$A"
done

eq item2_authelia_eso "$(y 'select(.metadata.name == "authelia-cookie") | .spec.data | map(select(.secretKey == "oidc_client_miniflux_secret")) | .[0].remoteRef.key + "." + .[0].remoteRef.property' "$AE")" \
  k8s/authelia/authelia.oidc_client_miniflux_secret
eq item2_miniflux_eso "$(y '.spec.data | map(select(.secretKey == "oidc_client_secret")) | .[0].remoteRef.key + "." + .[0].remoteRef.property' "$ME")" \
  k8s/miniflux/miniflux.oidc_client_secret
eq item2_generators "$(y '[.spec.payloads[] | select((.namespace == "authelia" and .responsibility == "cookie") or (.namespace == "miniflux" and .responsibility == "admin")) | .properties[] | select(.name == "oidc_client_secret" or .name == "oidc_client_miniflux_secret") | .generator] | unique | join(",")' "$C")" \
  external:MINIFLUX_OIDC_CLIENT_SECRET
eq item2_shape "$(y '[.spec.payloads[] | .properties[] | select(.name == "oidc_client_secret" or .name == "oidc_client_miniflux_secret") | keys | sort | join(",")] | unique | join(",")' "$C")" \
  generator,name,rotationClass,rotationOwner
same item2_admin_properties '.spec.payloads | map(select(.namespace == "miniflux" and .responsibility == "admin")) | .[0].properties | map(select(.name == "admin_username" or .name == "admin_password"))' "$C"
# ADR-140 projects the Vaultwarden client key into the same Secret; exclude it
# from the Miniflux preservation comparison.
same item3_authelia_eso 'select(.metadata.name == "authelia-cookie") | .spec.data | map(select(.secretKey != "oidc_client_miniflux_secret" and .secretKey != "oidc_client_vaultwarden_secret"))' "$AE"
same item3_miniflux_eso '.spec.data | map(select(.secretKey != "oidc_client_secret"))' "$ME"

EV='.spec.values.controllers.miniflux.containers.miniflux.env'
v() { y "$EV"' | map(select(.name == "'"$1"'")) | .[0].value' "$M"; }
eq S2_provider "$(v OAUTH2_PROVIDER)" oidc
eq S2_discovery "$(v OAUTH2_OIDC_DISCOVERY_ENDPOINT)" https://auth.athanor.local
eq S2_no_proxy "$(v NO_PROXY)" auth.athanor.local,10.43.250.10,localhost,127.0.0.1
eq S2_no_proxy_lower "$(v no_proxy)" auth.athanor.local,10.43.250.10,localhost,127.0.0.1
eq S2_client_id "$(v OAUTH2_CLIENT_ID)" miniflux
eq S2_callback "$(v OAUTH2_REDIRECT_URL)" https://miniflux.athanor.local/oauth2/oidc/callback
eq S2_admin_group "$(v OAUTH2_ADMIN_GROUP)" admins
eq S2_group_claim "$(v OAUTH2_GROUP_CLAIM)" groups
eq S2_extra_scope "$(v OAUTH2_ADDITIONAL_SCOPES)" groups
eq S2_secret_ref "$(y "$EV"' | map(select(.name == "OAUTH2_CLIENT_SECRET")) | .[0].valueFrom.secretKeyRef | .name + "/" + .key' "$M")" \
  miniflux-admin/oidc_client_secret
eq S2_no_secret_value "$(y "$EV"' | map(select(.name == "OAUTH2_CLIENT_SECRET" and has("value"))) | length' "$M")" 0
eq S3_admin_ref "$(y "$EV"' | map(select(.name == "ADMIN_PASSWORD")) | .[0].valueFrom.secretKeyRef | .name + "/" + .key' "$M")" \
  miniflux-admin/ADMIN_PASSWORD
eq S3_no_password_value "$(y "$EV"' | map(select(.name == "ADMIN_PASSWORD" and has("value"))) | length' "$M")" 0
eq S5_local_auth "$(y "$EV"' | map(select(.name == "DISABLE_LOCAL_AUTH")) | length' "$M")" 0

eq S4_base_url "$(v BASE_URL)" https://miniflux.athanor.local
eq S4_https "$(v HTTPS)" 1
eq S4_alias "$(y '.spec.values.defaultPodOptions.hostAliases | map(.ip + "|" + .hostnames[0]) | join(",")' "$M")" \
  '10.43.250.10|auth.athanor.local'
eq S4_ca "$(y '.spec.values.persistence."trust-manager-root-ca".globalMounts[0].path' "$M")" \
  /etc/trust-manager/bundles/athanor-homelab-root-ca
eq S4_ssl "$(v SSL_CERT_FILE)" \
  "$(y '.spec.values.persistence."trust-manager-root-ca".globalMounts[0].path' "$M")/ca.crt"
eq S4_ca_label "$(y '.metadata.labels."trust.athanor.io/root-ca"' "$MN")" true
eq S4_cnp_egress "$(y '.spec.egress | map(select(.toPorts[0].ports[0].port == "8443")) | .[0].toPorts[0].ports[0].port' "$MC")" 8443
# ADR-140 adds the Vaultwarden consumer to the shared issuer CNP.
eq S4_cnp_consumers "$(y '.spec.ingress[0].fromEndpoints | map(.matchLabels | .["app.kubernetes.io/name"] + "/" + (.["k8s:io.kubernetes.pod.namespace"] // "-")) | join(",")' "$AC")" \
  forgejo/forgejo,grafana/grafana,jellyfin/-,audiobookshelf/media,vaultwarden/vaultwarden,miniflux/miniflux

eq S2_route_filters "$(y '.spec.rules[0].filters // [] | length' "$MR")" 0
eq S2_route_backend "$(y '.spec.rules[0].backendRefs | map(.name + ":" + (.port | tostring)) | join(",")' "$MR")" miniflux:8080

CENSUS=docs/conventions/identity-plane-coverage.md
eq S2_census_class "$(awk -F'|' '$2 ~ /miniflux\.athanor\.local/ {gsub(/ /,"",$3); print $3}' "$CENSUS")" oidc
bash "$ROOT/tests/scripts/test-identity-plane-coverage.sh" >/dev/null \
  || { echo 'FAIL S2_identity_coverage_gate' >&2; exit 1; }

echo PASS
