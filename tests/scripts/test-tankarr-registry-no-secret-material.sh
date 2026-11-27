#!/usr/bin/env bash
# Risk item 2: the registry credential lives only as FORMA + remoteRefs.
set -euo pipefail
cd "$(dirname "$0")/../.."

contract=contracts/contract.yaml
eso=apps/media/tankarr/base/externalsecret-registry.yaml
doc=odd/tasks/tankarr-registry-auth.md

fail() { echo "FAIL: $*" >&2; exit 1; }

e="$(yq -r '.spec.payloads[] | select(.path == "k8s/flux-system/tankarr-registry")' "$contract")"
[ -n "$e" ] || fail "contract entry missing"
[ "$(printf '%s' "$e" | yq -r 'keys | .[]' | sort -u | paste -sd, -)" = "consumers,namespace,notes,path,properties,responsibility,target" ] || fail "contract entry has non-FORMA keys"
if printf '%s' "$e" | grep -Eq '(^|[[:space:]])(value|material|secret|token)[[:space:]]*:'; then fail "contract entry contains a value field"; fi
expected="$(printf 'password\thuman-ceremony\texternal\toperator\nusername\thuman-ceremony\texternal\toperator')"
[ "$(printf '%s' "$e" | yq -r '.properties[] | [.name,.generator,.rotationClass,.rotationOwner] | @tsv' | sort)" = "$expected" ] || fail "property shape changed"

[ "$(yq -r '.spec.data[] | keys | .[]' "$eso" | sort -u | paste -sd, -)" = "remoteRef,secretKey" ] || fail "ESO data has an inline credential field"
[ "$(yq -r '.spec.data[].remoteRef.property' "$eso" | sort | paste -sd, -)" = "password,username" ] || fail "remoteRef properties changed"
if grep -Eiq 'gh[pousr]_[A-Za-z0-9]{20,}|eyJ[A-Za-z0-9_-]{20,}|-----BEGIN|[A-Za-z0-9+/]{60,}={0,2}' "$eso"; then fail "literal credential in ESO"; fi

grep -q 'reuse-admin-pat' "$doc" || fail "PAT reuse decision not recorded"
if grep -Eiq 'gh[pousr]_[A-Za-z0-9]{20,}|eyJ[A-Za-z0-9_-]{20,}|-----BEGIN|[A-Za-z0-9+/]{40,}={0,2}' "$doc"; then fail "literal credential in tracker"; fi

echo "tankarr registry no-secret-material tests PASS"
