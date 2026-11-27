#!/usr/bin/env bash
# Manual verification of the identity plane's OIDC provider, without a cluster.
#
# WHAT IT PROVES
#   The Authelia image pinned by the chart boots and answers correctly with the
#   configuration this repo actually renders: the config is validated, the
#   `{{ secret "..." }}` calls resolve from mounted files, discovery and JWKS
#   answer with the configured issuer, both registered clients enter the code
#   flow, an unregistered redirect and an unknown client are refused without
#   ever touching the client, token and userinfo refuse bad credentials, and the
#   server-to-server legs answer correctly with NO proxy headers (which is how
#   the apps call the in-cluster Service).
#
# WHAT IT DOES NOT PROVE
#   - Anything about real material: the CA, the secrets and the users file are
#     generated here. It never reads OpenBao and never touches a cluster.
#   - Anything about the app side: Forgejo/Grafana could still speak OIDC badly.
#   - The pod-side network path: discovery needs the issuer, so this fixture
#     sends `X-Forwarded-Proto`/`-Host` exactly as the Gateway would (see
#     docs/til/2026-11-13-authelia-discovery-needs-the-issuer.md).
#
# INPUTS
#   Values come from `apps/authelia/base/helm-release.yaml` and the chart is
#   pulled from its published repo at the same version the HelmRelease pins —
#   override with AUTHELIA_CHART_VERSION. Nothing is read from /tmp by default.
#
# USAGE
#   tests/authelia-oidc/run.sh          # PASS/FAIL per check, exit 0 when green
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHART_VERSION="${AUTHELIA_CHART_VERSION:-0.11.22}"
CHART_REPO="${AUTHELIA_CHART_REPO:-https://charts.authelia.com}"
HR="${ROOT}/apps/authelia/base/helm-release.yaml"

IMG="ghcr.io/authelia/authelia:4.39.24"
PORT="${AUTHELIA_TEST_PORT:-19091}"
WORK="$(mktemp -d)"
B="$WORK/fixture"
rc=0
say() { printf '\n=== %s\n' "$*"; }
check() { if [ "$2" = "$3" ]; then printf 'PASS  %s = %s\n' "$1" "$3"; else printf 'FAIL  %s: expected %s, got %s\n' "$1" "$2" "$3"; rc=1; fi; }
cleanup() { podman rm -f au-oidc-fixture >/dev/null 2>&1; rm -rf "$WORK"; }
trap cleanup EXIT

# Every OIDC request carries the proxy headers the Gateway sets in production:
# without them Authelia cannot determine the effective issuer and refuses.
proxycurl() { command curl -H 'X-Forwarded-Proto: https' -H 'X-Forwarded-Host: auth.athanor.local' "$@"; }

say "0. render the chart with the repo's HelmRelease values"
[ -f "$HR" ] || { echo "FAIL  HelmRelease not found: $HR"; exit 1; }
yq '.spec.values' "$HR" -o=json > "$WORK/values.json" || rc=1
helm pull authelia --repo "$CHART_REPO" --version "$CHART_VERSION" -d "$WORK" --untar >/dev/null 2>&1 || rc=1
helm template authelia "$WORK/authelia" --namespace authelia -f "$WORK/values.json" > "$WORK/render.yaml" 2>&1 || rc=1
mkdir -p "$B/config" "$B/secrets/authelia-secrets" "$B/secrets/authelia-cookie"
# The ConfigMap carries configuration.yaml inside a block scalar; strip exactly
# the chart's four-space indent and nothing else.
awk '/kind: ConfigMap/,/^---$/' "$WORK/render.yaml" | sed -n '/configuration.yaml: |/,$p' | sed '1d' | sed 's/^    //' > "$B/config/configuration.yaml"
if [ -s "$B/config/configuration.yaml" ] && grep -q 'identity_providers' "$B/config/configuration.yaml"; then
  printf 'PASS  chart rendered a config with the OIDC block\n'
else
  printf 'FAIL  the chart render produced no configuration.yaml (or no identity_providers block)\n'; rc=1
fi

# --- throwaway material: never real, never from OpenBao ------------------------
openssl genrsa -out "$B/secrets/authelia-secrets/oidc_issuer_private_key" 2048 2>/dev/null || rc=1
for f in session_secret storage_encryption_key jwt_secret oidc_hmac_secret; do openssl rand -hex 32 > "$B/secrets/authelia-secrets/$f"; done
for f in oidc_client_grafana_secret oidc_client_forgejo_secret; do openssl rand -hex 32 > "$B/secrets/authelia-cookie/$f"; done
HASH=$(podman run --rm --entrypoint authelia "$IMG" crypto hash generate argon2 --password 'fixture-only' 2>/dev/null | sed -n 's/^Digest: //p')
printf 'users:\n  authelia:\n    displayname: "fixture"\n    password: "%s"\n    email: "fixture@athanor.local"\n' "$HASH" > "$B/config/users_database.yml"
chmod -R a+rX "$B"; chmod 777 "$B/config"

run_au() {
  podman run --rm -v "$B/secrets:/secrets:ro" -v "$B/config:/config" \
    -e X_AUTHELIA_CONFIG_FILTERS=template \
    -e X_AUTHELIA_CONFIG=/config/configuration.yaml \
    -e AUTHELIA_IDENTITY_VALIDATION_RESET_PASSWORD_JWT_SECRET_FILE=/secrets/authelia-secrets/jwt_secret \
    -e AUTHELIA_SESSION_SECRET_FILE=/secrets/authelia-secrets/session_secret \
    -e AUTHELIA_STORAGE_ENCRYPTION_KEY_FILE=/secrets/authelia-secrets/storage_encryption_key \
    -e AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET_FILE=/secrets/authelia-secrets/oidc_hmac_secret \
    -e AUTHELIA_NTP_DISABLE_STARTUP_CHECK=true \
    --entrypoint authelia "$IMG" "$@"
}

say "1. authelia config validate (config as rendered by the chart, filters=template)"
run_au config validate 2>&1 | tail -8
check config-validate 0 "$(run_au config validate >/dev/null 2>&1; echo $?)"

say "2. config template — {{ secret }} resolves from the mounted files"
TM=$(run_au config template 2>/dev/null)
check "no unresolved secret call" 0 "$(printf '%s' "$TM" | grep -c '{{ secret')"
check "jwks key is a PEM" 1 "$(printf '%s' "$TM" | grep -c 'BEGIN RSA PRIVATE KEY\|BEGIN PRIVATE KEY')"

say "3. boot the provider and probe the OIDC surface"
podman run -d --name au-oidc-fixture -p "127.0.0.1:${PORT}:9091" \
  -v "$B/secrets:/secrets:ro" -v "$B/config:/config" \
  -e X_AUTHELIA_CONFIG_FILTERS=template -e X_AUTHELIA_CONFIG=/config/configuration.yaml \
  -e AUTHELIA_IDENTITY_VALIDATION_RESET_PASSWORD_JWT_SECRET_FILE=/secrets/authelia-secrets/jwt_secret \
  -e AUTHELIA_SESSION_SECRET_FILE=/secrets/authelia-secrets/session_secret \
  -e AUTHELIA_STORAGE_ENCRYPTION_KEY_FILE=/secrets/authelia-secrets/storage_encryption_key \
  -e AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET_FILE=/secrets/authelia-secrets/oidc_hmac_secret \
  -e AUTHELIA_NTP_DISABLE_STARTUP_CHECK=true "$IMG" >/dev/null || rc=1
for _ in $(seq 1 40); do proxycurl -fsS "http://127.0.0.1:${PORT}/api/health" >/dev/null 2>&1 && break; sleep 1; done
check health 200 "$(proxycurl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${PORT}/api/health")"

DISC=$(proxycurl -sS "http://127.0.0.1:${PORT}/.well-known/openid-configuration")
check "discovery issuer" "https://auth.athanor.local" "$(printf '%s' "$DISC" | jq -r .issuer)"
check "discovery authorization_endpoint" "https://auth.athanor.local/api/oidc/authorization" "$(printf '%s' "$DISC" | jq -r .authorization_endpoint)"
check "discovery token_endpoint" "https://auth.athanor.local/api/oidc/token" "$(printf '%s' "$DISC" | jq -r .token_endpoint)"
check "discovery userinfo_endpoint" "https://auth.athanor.local/api/oidc/userinfo" "$(printf '%s' "$DISC" | jq -r .userinfo_endpoint)"
check "discovery jwks_uri" "https://auth.athanor.local/jwks.json" "$(printf '%s' "$DISC" | jq -r .jwks_uri)"
check "discovery offers groups scope" true "$(printf '%s' "$DISC" | jq -r '[.scopes_supported[]|select(.=="groups")]|length==1')"

JWKS=$(proxycurl -sS "http://127.0.0.1:${PORT}/jwks.json")
check "jwks kid" "authelia-oidc-rs256" "$(printf '%s' "$JWKS" | jq -r '.keys[0].kid')"
check "jwks alg" "RS256" "$(printf '%s' "$JWKS" | jq -r '.keys[0].alg')"

AUTH_OK=$(proxycurl -s -o /dev/null -w '%{http_code} %{redirect_url}' -G "http://127.0.0.1:${PORT}/api/oidc/authorization" \
  --data-urlencode 'client_id=grafana' --data-urlencode 'redirect_uri=https://grafana.athanor.local/login/generic_oauth' \
  --data-urlencode 'response_type=code' --data-urlencode 'scope=openid profile email groups' \
  --data-urlencode 'state=fixture-state-01' --data-urlencode 'nonce=fixture-nonce-01')
printf 'INFO  authorize, registered redirect -> %s\n' "$AUTH_OK"
check "registered+valid enters the flow" false "$(printf '%s' "$AUTH_OK" | grep -q 'error=' && echo true || echo false)"
check "no code leaked to the client URI" false "$(printf '%s' "$AUTH_OK" | grep -q 'generic_oauth?code=' && echo true || echo false)"

AUTH_BAD=$(proxycurl -s -o /dev/null -w '%{http_code} %{redirect_url}' -G "http://127.0.0.1:${PORT}/api/oidc/authorization" \
  --data-urlencode 'client_id=grafana' --data-urlencode 'redirect_uri=https://evil.athanor.local/login/generic_oauth' \
  --data-urlencode 'response_type=code' --data-urlencode 'scope=openid' --data-urlencode 'state=fixture-state-02')
check "unregistered redirect never reaches the client" false "$(printf '%s' "$AUTH_BAD" | grep -q 'evil.athanor.local' && echo true || echo false)"

AUTH_CL=$(proxycurl -s -o /dev/null -w '%{http_code} %{redirect_url}' -G "http://127.0.0.1:${PORT}/api/oidc/authorization" \
  --data-urlencode 'client_id=not-a-client' --data-urlencode 'redirect_uri=https://grafana.athanor.local/login/generic_oauth' \
  --data-urlencode 'response_type=code' --data-urlencode 'scope=openid' --data-urlencode 'state=fixture-state-03')
check "unknown client gets no code" false "$(printf '%s' "$AUTH_CL" | grep -q 'generic_oauth?code=' && echo true || echo false)"

FORG=$(proxycurl -s -o /dev/null -w '%{http_code} %{redirect_url}' -G "http://127.0.0.1:${PORT}/api/oidc/authorization" \
  --data-urlencode 'client_id=forgejo' --data-urlencode 'redirect_uri=https://forgejo.athanor.local/user/oauth2/Authelia/callback' \
  --data-urlencode 'response_type=code' --data-urlencode 'scope=openid profile email groups' \
  --data-urlencode 'state=fixture-state-04' --data-urlencode 'nonce=fixture-nonce-04')
check "forgejo registered+valid enters the flow" false "$(printf '%s' "$FORG" | grep -q 'error=' && echo true || echo false)"

TOK=$(proxycurl -s -o /dev/null -w '%{http_code}' -X POST "http://127.0.0.1:${PORT}/api/oidc/token" \
  --data-urlencode 'grant_type=authorization_code' --data-urlencode 'code=dummy' \
  --data-urlencode 'redirect_uri=https://grafana.athanor.local/login/generic_oauth')
check "token without client auth refused" true "$([ "${TOK:0:1}" = 4 ] && echo true || echo false)"

TOK2=$(proxycurl -s -o /dev/null -w '%{http_code}' -u 'grafana:wrong-secret' -X POST "http://127.0.0.1:${PORT}/api/oidc/token" \
  --data-urlencode 'grant_type=authorization_code' --data-urlencode 'code=dummy' \
  --data-urlencode 'redirect_uri=https://grafana.athanor.local/login/generic_oauth')
check "wrong client secret refused" true "$([ "${TOK2:0:1}" = 4 ] && echo true || echo false)"

# The apps call these two legs directly at the in-cluster Service, with no proxy
# headers: they must answer properly without an issuer lookup.
UI=$(command curl -s -o "$WORK/ui.txt" -w '%{http_code}' -H 'Authorization: Bearer bogus' "http://127.0.0.1:${PORT}/api/oidc/userinfo")
check "userinfo without proxy headers answers" true "$(grep -qi 'effective issuer' "$WORK/ui.txt" && echo false || echo true)"
check "userinfo rejects a bogus bearer" true "$([ "${UI:0:1}" = 4 ] && echo true || echo false)"

TI=$(command curl -s -o "$WORK/ti.txt" -w '%{http_code}' -X POST "http://127.0.0.1:${PORT}/api/oidc/token" \
  -u 'grafana:wrong-secret' --data-urlencode 'grant_type=authorization_code' --data-urlencode 'code=dummy' \
  --data-urlencode 'redirect_uri=https://grafana.athanor.local/login/generic_oauth')
check "token without proxy headers answers" true "$(grep -qi 'effective issuer' "$WORK/ti.txt" && echo false || echo true)"

say "4. findings from the boot log"
printf 'INFO  plaintext client_secret deprecation warnings: %s\n' "$(podman logs au-oidc-fixture 2>&1 | grep -c "client_secret' is plaintext but")"
podman logs au-oidc-fixture 2>&1 | grep -iE 'level=error|level=fatal' | head -5

say RESULT
[ "$rc" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "SOME CHECKS FAILED (see FAIL lines)"
exit "$rc"
