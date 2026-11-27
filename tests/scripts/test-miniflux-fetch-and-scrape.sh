#!/usr/bin/env bash
# Static guard for the Miniflux review-fix round.
#
# The first review of PR #792 found that only HTTP_PROXY was set, so Go sent
# HTTPS feed requests outside the gost CONNECT proxy and the app CNP denied
# them, and that the namespace had opted out of the metrics-scrape gate that
# still exists on forgejo/main. This script pins both fixes without needing a
# cluster; live CONNECT and /metrics proof stay a separate validation gate.
#
# Checks:
#   1. proxy:    HTTP_PROXY and HTTPS_PROXY both target the in-namespace gost listener
#   2. app-cnp:  app egress has exactly the DB and proxy peers, no world/FQDN lane
#   3. gost-cnp: proxy egress keeps world TCP 80 and 443 for CONNECT
#   4. scrape:   namespace opts into the baseline metrics-scrape gate
#   5. cnpg:     CNPG instances carry the ADR-051 pod scrape-target label
#   6. image:    Miniflux image is miniflux/miniflux:2.3.5 with the verified digest,
#                and the old miniflux/v2 repository is gone
#
# Exit: 0 when all pass, 1 when any fails.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
while [ $# -gt 0 ]; do
  case "$1" in
    --repo-root) REPO_ROOT="$2"; shift 2 ;;
    -h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

HELM="$REPO_ROOT/apps/miniflux/base/helm-release.yaml"
APP_CNP="$REPO_ROOT/apps/miniflux/base/networking/cnp.yaml"
GOST_CNP="$REPO_ROOT/apps/miniflux/base/networking/cnp-gost.yaml"
NS="$REPO_ROOT/apps/miniflux/base/namespace.yaml"
CNPG="$REPO_ROOT/apps/miniflux/base/storage/cluster-postgresql.yaml"
PROXY_URL="http://miniflux-gost:8888"

for f in "$HELM" "$APP_CNP" "$GOST_CNP" "$NS" "$CNPG"; do
  [ -f "$f" ] || { echo "FAIL missing required file: ${f#"$REPO_ROOT"/}" >&2; exit 1; }
done
command -v yq >/dev/null 2>&1 || { echo "FAIL required tool not found: yq" >&2; exit 1; }

FAIL=0
PASS=0
fail() { printf 'FAIL   %s\n' "$1"; FAIL=$((FAIL + 1)); }
pass() { printf 'PASS   %s\n' "$1"; PASS=$((PASS + 1)); }

ENV_PATH='.spec.values.controllers.miniflux.containers.miniflux.env'
for var in HTTP_PROXY HTTPS_PROXY; do
  value="$(yq -r "$ENV_PATH[] | select(.name == \"$var\") | .value" "$HELM")"
  if [ "$value" = "$PROXY_URL" ]; then
    pass "$var targets the gost CONNECT listener"
  else
    fail "$var must be $PROXY_URL (got ${value:-<missing>})"
  fi
done

world="$(yq -r '[.spec.egress[] | .toEntities[]? | select(. == "world")] | length' "$APP_CNP")"
fqdn="$(yq -r '[.spec.egress[] | select(has("toFQDNs"))] | length' "$APP_CNP")"
peers="$(yq -r '[.spec.egress[] | .toEndpoints[]?.matchLabels["app.kubernetes.io/name"]] | sort | join(",")' "$APP_CNP")"
if [ "$world" = "0" ] && [ "$fqdn" = "0" ] && [ "$peers" = "miniflux-db,miniflux-gost" ]; then
  pass "app CNP keeps DB + gost peers and no direct world/FQDN egress"
else
  fail "app CNP egress shape changed (world=$world fqdn=$fqdn peers=${peers:-<none>})"
fi

gost_ports="$(yq -r '[.spec.egress[] | select(.toEntities[0] == "world") | .toPorts[].ports[].port] | sort | join(",")' "$GOST_CNP")"
if [ "$gost_ports" = "443,80" ]; then
  pass "gost CNP keeps world TCP 80/443 for CONNECT"
else
  fail "gost CNP world ports must be 80 and 443 (got ${gost_ports:-<none>})"
fi

scrape="$(yq -r '.metadata.labels["athanor.io/metrics-scrape"]' "$NS")"
if [ "$scrape" = "true" ]; then
  pass "namespace opts into the baseline metrics-scrape ingress gate"
else
  fail "namespace must set athanor.io/metrics-scrape=true (got ${scrape:-<missing>})"
fi

cnpg_label="$(yq -r '.spec.inheritedMetadata.labels["athanor.io/scrape-target"]' "$CNPG")"
if [ "$cnpg_label" = "pod" ]; then
  pass "CNPG instances carry the ADR-051 pod scrape-target label"
else
  fail "CNPG inheritedMetadata must set athanor.io/scrape-target=pod (got ${cnpg_label:-<missing>})"
fi

IMG_PATH='.spec.values.controllers.miniflux.containers.miniflux.image'
EXPECTED_DIGEST='sha256:8fd6c3c434ecc3d4083306f83e03c0bb74c632e0f8378da5ead7e1773b0b89c9'
image_repo="$(yq -r "$IMG_PATH.repository" "$HELM")"
image_tag="$(yq -r "$IMG_PATH.tag" "$HELM")"
image_digest="$(yq -r "$IMG_PATH.digest" "$HELM")"
if [ "$image_repo" = "miniflux/miniflux" ] && [ "$image_tag" = "2.3.5" ] &&
   [ "$image_digest" = "$EXPECTED_DIGEST" ] && ! grep -Fq 'miniflux/v2' "$HELM"; then
  pass "image pinned to miniflux/miniflux:2.3.5 with the verified digest"
else
  fail "image must be miniflux/miniflux:2.3.5@$EXPECTED_DIGEST with no miniflux/v2 reference (got ${image_repo:-<missing>}:${image_tag:-<missing>}@${image_digest:-<missing>})"
fi

printf '\nPASS %s | FAIL %s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
