#!/usr/bin/env bash
# tests/scripts/test-miniflux-domain-profiles.sh — hermetic structural guard for
# ADR-141 domain profiles (ODD C, T1, S1-S2).
#
# Reads only the checked-in feed registry and Miniflux README with yq/jq/grep.
# No curl, no Miniflux API, no OpenBao, no credentials, no network and no live
# mutation. Exit 0 when every structural assertion passes, 1 otherwise.
set -euo pipefail
# jq filters reference $expected as a jq variable, not a shell variable.
# shellcheck disable=SC2016

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
REGISTRY="$ROOT/apps/miniflux/config/feeds.yaml"
README="$ROOT/apps/miniflux/base/README.md"

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }

for tool in yq jq grep; do
  command -v "$tool" >/dev/null 2>&1 || die "required tool not found: $tool"
done
[[ -f "$REGISTRY" ]] || die "missing feed registry: ${REGISTRY#"$ROOT"/}"
[[ -f "$README" ]] || die "missing Miniflux README: ${README#"$ROOT"/}"

json=$(yq -o=json '.' "$REGISTRY") || die "cannot parse ${REGISTRY#"$ROOT"/}"

# Only the leading comment block documents the profile model; later comments
# describe individual feeds and are not part of this assertion.
header=''
while IFS= read -r line; do
  [[ $line == version:* ]] && break
  header+="$line"$'\n'
done <"$REGISTRY"

check_header() {
  if grep -Fq -- "$1" <<<"$header"; then ok "$2"; else bad "$2"; fi
}
check_readme() {
  if grep -Fq -- "$1" "$README"; then ok "$2"; else bad "$2"; fi
}
check_jq() {
  if jq -e --arg expected "$2" "$1" <<<"$json" >/dev/null; then ok "$3"; else bad "$3"; fi
}

# --- registry identity and category model -----------------------------------
check_jq ".version == (\$expected | tonumber)" '1' 'registry version is 1'
check_jq ".base_url == \$expected" 'https://miniflux.athanor.local' 'registry base_url is canonical'

expected_categories='breaking_events,politics_diplomacy,macro_data_cb,markets_fin_stability,policy_regulation_law,crypto_digital_assets,tech_ai_cyber,energy_climate_commodities,society_demographics_health,security_advisories,anime_manga'
check_jq "([.categories[].id] | sort) == (\$expected | split(\",\") | sort)" \
  "$expected_categories" 'all 11 declared categories are present'

check_jq "([.categories[] | select(.hide_globally == true) | .id] | sort | join(\",\")) == \$expected" \
  'anime_manga' 'anime_manga is the only hidden category'
check_jq '([.categories[] | select(.hide_globally == true)] | length) == 1' '1' \
  'exactly one category is hidden globally'

visible=$(jq -r '[.categories[] | select(.hide_globally == false) | .id] | join(",")' <<<"$json")
for id in politics_diplomacy macro_data_cb; do
  if jq -e --arg id "$id" '.categories | any(.id == $id and .hide_globally == false)' <<<"$json" >/dev/null; then
    ok "$id stays visible in the default view"
  else
    bad "$id is not visible in the default view"
  fi
done
if [[ $visible == *politics_diplomacy* && $visible == *macro_data_cb* ]]; then
  ok 'visible defaults include politics_diplomacy and macro_data_cb'
else
  bad 'visible defaults do not include politics_diplomacy and macro_data_cb'
fi

# --- one-user/one-instance shape --------------------------------------------
forbidden=$(jq -r '[paths | .[] | select(type == "string")] | unique | map(select(. == "instances" or . == "users" or . == "base_urls" or . == "profiles")) | join(",")' <<<"$json")
if [[ -z $forbidden ]]; then
  ok 'no instances/users/base_urls/profiles keys exist'
else
  bad "forbidden profile keys found: $forbidden"
fi

orphans=$(jq -r '. as $doc | [$doc.categories[].id] as $declared |
  [$doc.feeds[] | select(.category as $c | ($declared | index($c)) | not) | (.url // "<missing url>")] |
  unique | join(", ")' <<<"$json")
if [[ -z $orphans ]]; then
  ok 'every feed references a declared category'
else
  bad "feeds reference undeclared categories: $orphans"
fi

# --- documented ADR-141 semantics -------------------------------------------
check_header 'ADR-141' 'config comment cites ADR-141'
check_header 'category navigation, not identity switching' \
  'config comment distinguishes category navigation from identity switching'
check_header 'one Miniflux user and one instance' \
  'config comment states one user and one instance'
check_header 'forbids extra users or instances' \
  'config comment states the ADR-141 rejection'
check_header 'hide_globally' 'config comment explains hidden deliberate domains'

check_readme 'ADR-141' 'README cites ADR-141'
check_readme 'category navigation, not identity switching' \
  'README documents category navigation, not identity switching'
check_readme 'default unread view is politics/macro' \
  'README records the politics/macro default view'
check_readme 'hide_globally: true' 'README records the hidden anime/manga category'
check_readme 'No extra Miniflux or Authelia users' 'README forbids extra users'
check_readme 'no extra Miniflux instances' 'README forbids extra instances'
check_readme 'multiple humans' 'README records the multiple-humans trigger'
check_readme 'per-domain retention/auth' 'README records the retention/auth trigger'
check_readme 'upstream host-bound profiles' 'README records the upstream-profile trigger'

printf 'RESULT: %s passed, %s failed\n' "$PASS" "$FAIL"
if ((FAIL > 0)); then exit 1; fi
exit 0
