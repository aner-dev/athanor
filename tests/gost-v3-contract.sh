#!/usr/bin/env bash
# Offline regression contract for the branch-only gost v2 -> v3 image pin.
# Pins S2-S4 of odd/tasks/gost-v3-migration.md against checked-in files only:
# no git history, no cluster, no image pull, no consumer edit, no secrets.
set -euo pipefail

# All paths are repository-root relative; run from anywhere in a checkout.
cd "$(dirname "$0")/.."

MANIFEST="apps/media/gost/base/helm-release.yaml"
FIXTURE="tests/fixtures/gost-v3/helm-release.expected.yaml"
CNP="apps/media/gost/base/networking/cnp.yaml"

CONSUMERS=(
  "apps/media/chaptarr/base/helm-release.yaml"
  "apps/media/radarr/base/helm-release.yaml"
  "apps/media/lidarr/base/helm-release.yaml"
  "apps/media/beets/base/cronjob.yaml"
  "apps/media/transcribe/base/cronjob.yaml"
)

# The docs corrected under S3. The task/log/plan documents are deliberately
# excluded: they quote the old premise while explaining that it was wrong.
CORRECTED_DOCS=(
  "docs/research/gost-v3-migration.md"
  "docs/research/gost-egress-scope-decision.md"
  "docs/research/proxy-engine-map.md"
  "odd/tasks/gost-egress-proxy.md"
)

# Narrow, verbatim remnants of the retracted "v3 must use YAML for -L" claim.
# Broad patterns such as "YAML" or "config-format break" would false-positive
# on the corrected prose, which says YAML is optional and quotes the old claim.
STALE_CLAIMS=(
  'v3 no es drop-in'
  'config YAML/service'
  'YAML config rewrite'
  'por el cambio de formato de configuración'
  'v3 requires YAML'
  'v3 requiere YAML'
)

TOTAL=0
FAILURES=0

pass() {
  TOTAL=$((TOTAL + 1))
  printf 'PASS %s\n' "$1"
}

fail() {
  TOTAL=$((TOTAL + 1))
  FAILURES=$((FAILURES + 1))
  printf 'FAIL %s\n' "$1"
}

assert_has() { # label, fixed string, file
  if grep -Fq -- "$2" "$3"; then
    pass "$1"
  else
    fail "$1"
  fi
}

assert_absent() { # label, fixed string, file
  if grep -Fq -- "$2" "$3"; then
    fail "$1"
  else
    pass "$1"
  fi
}

printf '== gost v3 manifest fixture ==\n'
if diff -u -- "$FIXTURE" "$MANIFEST"; then
  pass "live manifest is byte-identical to $FIXTURE"
else
  fail "live manifest is byte-identical to $FIXTURE"
fi
assert_has 'v3 image repository' 'repository: docker.io/gogost/gost' "$MANIFEST"
assert_has 'v3 image tag' 'tag: 3.3.3' "$MANIFEST"
assert_has 'v3 image digest' 'digest: sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67' "$MANIFEST"
assert_has 'HTTP listener unchanged' '- http://:8888' "$MANIFEST"
assert_has 'SOCKS5 listener unchanged' '- socks5://:1080' "$MANIFEST"

printf '== CNP (S2) ==\n'
assert_has 'CNP namespace media' 'namespace: media' "$CNP"
assert_has 'CNP endpoint selector app.kubernetes.io/name=gost' 'app.kubernetes.io/name: "gost"' "$CNP"
assert_has 'CNP media family ingress' 'k8s:io.kubernetes.pod.namespace: "media"' "$CNP"
assert_has 'CNP port 8888' '- port: "8888"' "$CNP"
assert_has 'CNP port 1080' '- port: "1080"' "$CNP"
assert_has 'CNP world egress' '- world' "$CNP"
assert_has 'CNP egress port 80' '- port: "80"' "$CNP"
assert_has 'CNP egress port 443' '- port: "443"' "$CNP"

printf '== consumers (S4) ==\n'
for consumer in "${CONSUMERS[@]}"; do
  assert_has "$consumer keeps gost proxy URL" \
    'http://gost.media.svc.cluster.local:8888' "$consumer"
done

printf '== corrected docs (S3) ==\n'
for doc in "${CORRECTED_DOCS[@]}"; do
  for stale in "${STALE_CLAIMS[@]}"; do
    assert_absent "$doc has no stale claim: $stale" "$stale" "$doc"
  done
done

assert_has 'handoff records runtime evidence in L9' 'runtime evidence in L9' odd/gost-v3-migration/handoff/plan.md
assert_absent 'handoff does not claim T5 remains open' 'T5 independent verification remains OPEN' odd/gost-v3-migration/handoff/plan.md

printf 'gost-v3 contract: %d assertions, %d FAIL\n' "$TOTAL" "$FAILURES"
if [ "$FAILURES" -ne 0 ]; then
  exit 1
fi
exit 0
