#!/usr/bin/env bash
# Offline regression contract for the ddns-gost namespace-local replica.
# Pins odd/tasks/ddns-gost-egress.md S2-S3 against checked-in files only:
# no git history, no cluster, no image pull, no secrets.
set -euo pipefail

# All paths are repository-root relative; run from anywhere in a checkout.
cd "$(dirname "$0")/.."

# shellcheck source=tests/scripts/lib/contract-assert.sh
source tests/scripts/lib/contract-assert.sh
contract_reset

MANIFEST="apps/ddns-updater/base/helm-release-gost.yaml"
CNP="apps/ddns-updater/base/networking/cnp-gost.yaml"
CRONJOB="apps/ddns-updater/base/cronjob.yaml"
NETPOL="apps/ddns-updater/base/networkpolicy.yaml"
KUST="apps/ddns-updater/base/kustomization.yaml"
MOLD="apps/miniflux/base/helm-release-gost.yaml"

printf '== ddns-gost manifest (mold parity) ==\n'
assert_has 'ddns-gost v3 repository' 'repository: docker.io/gogost/gost' "$MANIFEST"
assert_has 'ddns-gost v3 tag' 'tag: "3.3.3"' "$MANIFEST"
assert_has 'ddns-gost v3 digest' 'digest: sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67' "$MANIFEST"
assert_has 'ddns-gost single HTTP listener' '- http://:8888' "$MANIFEST"
assert_absent 'ddns-gost keeps no SOCKS5 listener' '- socks5://:1080' "$MANIFEST"
assert_has 'ddns-gost label' 'app.kubernetes.io/name: ddns-gost' "$MANIFEST"
assert_has 'ddns-gost namespace' 'namespace: ddns-updater' "$MANIFEST"
assert_has 'ddns-gost service port' 'port: 8888' "$MANIFEST"

printf '== ddns-gost CNP ==\n'
assert_has 'CNP namespace ddns-updater' 'namespace: ddns-updater' "$CNP"
assert_has 'CNP endpoint selector' 'app.kubernetes.io/name: "ddns-gost"' "$CNP"
assert_has 'CNP ingress peer namespace' 'k8s:io.kubernetes.pod.namespace: "ddns-updater"' "$CNP"
assert_has 'CNP ingress peer app' 'app.kubernetes.io/name: "ddns-updater"' "$CNP"
assert_has 'CNP port 8888' '- port: "8888"' "$CNP"
assert_has 'CNP world egress' '- world' "$CNP"
assert_has 'CNP egress port 443' '- port: "443"' "$CNP"
assert_absent 'CNP keeps no toFQDNs' 'toFQDNs:' "$CNP"

printf '== consumer (cronjob + netpol) ==\n'
assert_env_value 'cronjob HTTP_PROXY' 'HTTP_PROXY' 'value: "http://ddns-gost:8888"' "$CRONJOB"
assert_env_value 'cronjob HTTPS_PROXY' 'HTTPS_PROXY' 'value: "http://ddns-gost:8888"' "$CRONJOB"
assert_has 'cronjob NO_PROXY covers cluster ranges' '10.42.0.0/16,10.43.0.0/16' "$CRONJOB"
assert_has 'netpol proxy peer lane' 'app.kubernetes.io/name: "ddns-gost"' "$NETPOL"
assert_absent 'netpol drops toFQDNs' 'toFQDNs:' "$NETPOL"
assert_absent 'netpol drops api.ipify.org matchName' 'matchName: "api.ipify.org"' "$NETPOL"
assert_absent 'netpol drops desec.io matchName' 'matchName: "desec.io"' "$NETPOL"

printf '== wiring ==\n'
assert_has 'kustomization wires helm-release-gost' 'helm-release-gost.yaml' "$KUST"
assert_has 'kustomization wires cnp-gost' 'networking/cnp-gost.yaml' "$KUST"
assert_has 'mold digest unchanged' 'sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67' "$MOLD"

assert_summary 'gost-ddns contract'
