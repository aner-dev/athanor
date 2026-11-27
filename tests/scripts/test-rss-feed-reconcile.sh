#!/usr/bin/env bash
# tests/scripts/test-rss-feed-reconcile.sh — fixtures-only suite for
# scripts/rss-feed-reconcile.sh (ODD A, S5-S7).
#
# Hermetic by construction: curl is a stub on a scratch PATH, the Miniflux URL
# is a reserved fixture hostname, and the API key is a throwaway sentinel whose
# only purpose is to be absent from stdout and stderr. No live network, no
# cluster, no real credential. All state lives in a fresh mktemp directory and
# is removed on exit.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SCRIPT="$ROOT/scripts/rss-feed-reconcile.sh"
REGISTRY="$ROOT/apps/miniflux/config/feeds.yaml"
TOKEN='FAKE-rss-token-DO-NOT-PRINT-9f3b2c'
BASE='http://fixture.invalid'

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }

command -v yq >/dev/null 2>&1 || die 'yq is required'
command -v jq >/dev/null 2>&1 || die 'jq is required'
if [[ ! -f "$SCRIPT" ]]; then
  printf 'FAIL: reconcile script missing at %s\n' "$SCRIPT" >&2
  exit 1
fi
if [[ ! -f "$REGISTRY" ]]; then
  printf 'FAIL: registry missing at %s\n' "$REGISTRY" >&2
  exit 1
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/state" "$TMP/out"
export FIXTURE="$TMP"
export BASE
export CURL_LOG="$TMP/curl.log"
export ARGV_LOG="$TMP/curl.argv"
export STATE_CATS="$TMP/state/categories.json"
export STATE_FEEDS="$TMP/state/feeds.json"
export META="$TMP/state/meta.json"
export STATE_NEXT="$TMP/state/next.json"
export EXPECTED_TOKEN="$TOKEN"

# --- fake Miniflux API -------------------------------------------------------
cat >"$TMP/bin/curl" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail

method=''
url=''
data=''
out_file=''
token_ok=0
config_stdin=0
printf '%s\n' "$*" >>"$ARGV_LOG"
while (($#)); do
  case $1 in
    -X) method=$2; shift 2 ;;
    --config)
      shift
      [[ ${1-} == - ]] && config_stdin=1
      shift || true
      ;;
    -H)
      header=$2
      if [[ $header == X-Auth-Token:* ]]; then
        token_ok=1
        [[ ${header#X-Auth-Token: } == "$EXPECTED_TOKEN" ]] || {
          printf 'stub: unexpected token header shape\n' >&2
          exit 49
        }
      fi
      shift 2
      ;;
    --data-binary) data=$2; shift 2 ;;
    -o) out_file=$2; shift 2 ;;
    -w) shift 2 ;;
    -sS|-fsS|-s|-f) shift ;;
    http://*|https://*) url=$1; shift ;;
    *) shift ;;
  esac
done
if ((config_stdin)); then
  while IFS= read -r line; do
    if [[ $line == 'header = "X-Auth-Token: '* && $line == *'"' ]]; then
      got=${line#header = \"X-Auth-Token: }
      got=${got%\"}
      token_ok=1
      [[ $got == "$EXPECTED_TOKEN" ]] || {
        printf 'stub: unexpected config token header\n' >&2
        exit 49
      }
    fi
  done
fi
if ((token_ok == 0)); then
  printf 'stub: missing X-Auth-Token\n' >&2
  exit 49
fi
path=${url#"$BASE"}
[[ -n $path ]] || path=/
printf '%s\t%s\t%s\n' "$method" "$path" "${data:--}" >>"$CURL_LOG"

emit() {
  if [[ -n $out_file ]]; then
    printf '%s\n' "$1" >"$out_file"
    printf '%s\n' 200
  else
    printf '%s\n%s\n' "$1" 200
  fi
}
save() {
  jq -c . "$1" >"$STATE_NEXT"
  mv "$STATE_NEXT" "$1"
}
bump_id() {
  jq '.next_id = (.next_id + 1)' "$META" >"$STATE_NEXT"
  mv "$STATE_NEXT" "$META"
}
field() { jq -r "$1" <<<"$data"; }

case "$method $path" in
  'GET /v1/categories')
    emit "$(cat "$STATE_CATS")"
    exit 0
    ;;
  'POST /v1/categories')
    id=$(jq -r '.next_id' "$META")
    jq --argjson id "$id" --arg title "$(field '.title')" \
       --arg hide "$(field '.hide_globally // false')" \
       '. += [{id: $id, title: $title, hide_globally: ($hide == "true")}]' \
       "$STATE_CATS" >"$STATE_NEXT"
    mv "$STATE_NEXT" "$STATE_CATS"
    bump_id
    emit "{\"id\": $id}"
    exit 0
    ;;
  'GET /v1/feeds')
    emit "$(cat "$STATE_FEEDS")"
    exit 0
    ;;
  'POST /v1/feeds')
    id=$(jq -r '.next_id' "$META")
    jq --argjson id "$id" --arg url "$(field '.feed_url')" \
       --arg title "$(field '.title')" --arg cid "$(field '.category_id')" \
       --arg crawler "$(field '.crawler // false')" \
       --arg disabled "$(field '.disabled // false')" \
       '. += [{id: $id, feed_url: $url, title: $title,
                   category_id: ($cid | tonumber),
                   category: {id: ($cid | tonumber)},
                   crawler: ($crawler == "true"),
                   disabled: ($disabled == "true")}]' \
       "$STATE_FEEDS" >"$STATE_NEXT"
    mv "$STATE_NEXT" "$STATE_FEEDS"
    bump_id
    emit "{\"feed_id\": $id}"
    exit 0
    ;;
  'GET /v1/export')
    body=$(
      {
        printf '%s\n' '<?xml version="1.0"?>' '<opml version="2.0"><head><title>fixture</title></head><body>'
        jq -r '.[] | "  <outline type=\"rss\" text=\"" + (.title | gsub("\""; "&quot;")) + "\" xmlUrl=\"" + (.feed_url | gsub("&"; "&amp;")) + "\" />"' "$STATE_FEEDS"
        printf '%s\n' '</body></opml>'
      }
    )
    emit "$body"
    exit 0
    ;;
esac

if [[ $method == PUT && $path =~ ^/v1/categories/([0-9]+)$ ]]; then
  id=${BASH_REMATCH[1]}
  jq --argjson id "$id" --arg title "$(field '.title // empty')" \
     --arg hide "$(field '.hide_globally // empty')" \
     '(.[] | select(.id == $id)) |=
        (.title = (if $title == "" then .title else $title end) |
         .hide_globally = (if $hide == "" then .hide_globally else ($hide == "true") end))' \
     "$STATE_CATS" >"$STATE_NEXT"
  mv "$STATE_NEXT" "$STATE_CATS"
  emit "{\"id\": $id}"
  exit 0
fi
if [[ $method == PUT && $path =~ ^/v1/feeds/([0-9]+)/refresh$ ]]; then
  emit '{"ok": true}'
  exit 0
fi
if [[ $method == PUT && $path =~ ^/v1/feeds/([0-9]+)$ ]]; then
  id=${BASH_REMATCH[1]}
  jq --argjson id "$id" --arg url "$(field '.feed_url // empty')" \
     --arg title "$(field '.title // empty')" \
     --arg cid "$(field '.category_id // empty')" \
     --arg crawler "$(field '.crawler // empty')" \
     --arg disabled "$(field '.disabled // empty')" \
     '(.[] | select(.id == $id)) |=
        (.feed_url = (if $url == "" then .feed_url else $url end) |
         .title = (if $title == "" then .title else $title end) |
         .category_id = (if $cid == "" then .category_id else ($cid | tonumber) end) |
         .crawler = (if $crawler == "" then .crawler else ($crawler == "true") end) |
         .disabled = (if $disabled == "" then .disabled else ($disabled == "true") end))' \
     "$STATE_FEEDS" >"$STATE_NEXT"
  mv "$STATE_NEXT" "$STATE_FEEDS"
  emit "{\"id\": $id}"
  exit 0
fi

printf 'stub: unexpected %s %s\n' "$method" "$path" >&2
exit 50
STUB
chmod +x "$TMP/bin/curl"
export PATH="$TMP/bin:$PATH"

# --- fixture registry and initial API state ---------------------------------
cat >"$TMP/registry.yaml" <<'YAML'
version: 1
base_url: http://fixture.invalid
categories:
  - id: politics_diplomacy
    title: Politics / Diplomacy
    hide_globally: false
  - id: macro_data_cb
    title: Macro & Central Banks
    hide_globally: false
  - id: anime_manga
    title: Anime / Manga
    hide_globally: true
  - id: security_advisories
    title: Security Advisories
    hide_globally: false
feeds:
  - url: https://example.test/new.xml
    title: New Security Feed
    category: security_advisories
    source_class: primary
    enabled: true
    crawler: false
  - url: https://example.test/renamed.xml
    title: Renamed Correct
    category: politics_diplomacy
    source_class: primary
    enabled: true
    crawler: false
  - url: https://example.test/moved.xml
    title: Moved Feed
    category: macro_data_cb
    source_class: primary
    enabled: true
    crawler: false
  - url: https://example.test/crawler.xml
    title: Crawler Feed
    category: politics_diplomacy
    source_class: primary
    enabled: false
    crawler: true
  - url: https://example.test/anime.xml
    title: Anime Feed
    category: anime_manga
    source_class: commentary
    enabled: true
    crawler: false
YAML
FIX_REG="$TMP/registry.yaml"
OUT="$TMP/out/stdout"
ERR="$TMP/out/stderr"
COMBINED="$TMP/out/combined"

init_state() {
  cat >"$STATE_CATS" <<'JSON'
[
  {"id": 1, "title": "Politics / Diplomacy", "hide_globally": false},
  {"id": 2, "title": "Macro & Central Banks", "hide_globally": false},
  {"id": 3, "title": "Anime / Manga", "hide_globally": false}
]
JSON
  cat >"$STATE_FEEDS" <<'JSON'
[
  {"id": 10, "feed_url": "https://example.test/renamed.xml", "title": "Old Title", "category_id": 1, "crawler": false, "disabled": false},
  {"id": 11, "feed_url": "https://example.test/moved.xml", "title": "Moved Feed", "category_id": 1, "crawler": false, "disabled": false},
  {"id": 12, "feed_url": "https://example.test/crawler.xml", "title": "Crawler Feed", "category_id": 1, "crawler": false, "disabled": false},
  {"id": 13, "feed_url": "https://example.test/gone.xml", "title": "Gone Feed", "category_id": 1, "crawler": false, "disabled": false},
  {"id": 14, "feed_url": "https://example.test/renamed.xml", "title": "Old Duplicate", "category_id": 1, "crawler": false, "disabled": false},
  {"id": 15, "feed_url": "https://example.test/anime.xml", "title": "Anime Feed", "category_id": 3, "crawler": false, "disabled": false}
]
JSON
  jq -n --argjson next 16 '{next_id: $next}' >"$META"
  : >"$CURL_LOG"
}

count() { grep -c -F -- "$1" "$CURL_LOG" 2>/dev/null || true; }
assert_no_secret() {
  if grep -Fq -- "$TOKEN" "$1"; then
    bad 'throwaway API key leaked into output'
    return 1
  fi
  return 0
}
run_tool() {
  : >"$CURL_LOG"
  : >"$ARGV_LOG"
  set +e
  MINIFLUX_URL="$BASE" MINIFLUX_API_KEY="$TOKEN" RSS_FEED_REGISTRY="$FIX_REG" \
    bash "$SCRIPT" "$@" >"$OUT" 2>"$ERR"
  local rc=$?
  set -e
  cat "$OUT" "$ERR" >"$COMBINED"
  assert_no_secret "$COMBINED" || true
  if grep -Fq -- "$TOKEN" "$ARGV_LOG"; then bad 'API key leaked into curl argv'; fi
  return "$rc"
}

# --- S5: registry shape and seeded sources ----------------------------------
cat "$REGISTRY" >"$COMBINED"
if grep -Fq -- "$TOKEN" "$COMBINED"; then bad 'registry contains a token sentinel'; else ok 'registry has no credential sentinel'; fi
if [[ $(yq -r '.version' "$REGISTRY") == 1 ]]; then ok 'registry version is 1'; else bad 'registry version is not 1'; fi
if [[ $(yq -r '.base_url' "$REGISTRY") == https://miniflux.athanor.local ]]; then ok 'registry base_url is canonical'; else bad 'registry base_url mismatch'; fi
if [[ $(yq -r '[.categories[].id] | join(",")' "$REGISTRY") == \
  'breaking_events,politics_diplomacy,macro_data_cb,markets_fin_stability,policy_regulation_law,crypto_digital_assets,tech_ai_cyber,energy_climate_commodities,society_demographics_health,security_advisories,anime_manga' ]]; then
  ok 'all 11 annex categories are declared'
else
  bad 'category set drifted from annex A2'
fi
if [[ $(yq -r '[.categories[] | select(.hide_globally == true) | .id] | join(",")' "$REGISTRY") == anime_manga ]]; then
  ok 'only anime_manga is hidden globally'
else
  bad 'hide_globally is not limited to anime_manga'
fi
if [[ $(yq -r '[.feeds[] | select(.url, .title, .category, .source_class, (.enabled != null), (.crawler != null)) | .url] | length' "$REGISTRY") -eq \
  $(yq -r '.feeds | length' "$REGISTRY") ]]; then
  ok 'every feed declares url/title/category/source_class/enabled/crawler'
else
  bad 'a feed is missing a required property'
fi
seed_urls=(
  https://www.federalreserve.gov/feeds/press_monetary.xml
  https://www.federalreserve.gov/feeds/speeches.xml
  https://www.federalreserve.gov/feeds/sloos.xml
  https://apps.bea.gov/rss/rss.xml
  https://www.bis.org/doclist/all_pressrels.rss
  https://www.ecb.europa.eu/rss/press.html
  https://ec.europa.eu/eurostat/api/dissemination/catalogue/rss/en/statistics-update.rss
  http://en.kremlin.ru/events/all/feed
  https://www.cfr.org/feed
  https://www.piie.com/rss/update.xml
  https://www.sec.gov/news/pressreleases.rss
  https://bitcoincore.org/en/rss.xml
  https://blog.ethereum.org/feed.xml
  https://www.animenewsnetwork.com/news/rss.xml
  https://myanimelist.net/rss/news.xml
  https://security.archlinux.org/advisory/feed.atom
  'https://www.youtube.com/feeds/videos.xml?channel_id=UCmHv37aBniCJK0ihYmHDqAg'
  'https://www.youtube.com/feeds/videos.xml?channel_id=UC7ah60G8vVmj4S1bF3D5JlA'
  'https://www.youtube.com/feeds/videos.xml?channel_id=UCkHR9m-tscD3ojD7_viIfTA'
)
yq -r '.feeds[].url' "$REGISTRY" >"$TMP/urls"
missing=0
for url in "${seed_urls[@]}"; do
  if ! grep -Fxq -- "$url" "$TMP/urls"; then
    bad "missing annex seed: $url"
    missing=1
  fi
done
if ((missing == 0)); then ok 'all annex seed sources are present'; fi
if [[ $(yq -r '[.feeds[] | select(.source_class == "commentary")] | length' "$REGISTRY") -eq 7 ]]; then
  ok 'CFR/PIIE, three YouTube feeds and two MangaUpdates feeds are commentary'
else
  bad 'commentary classification drifted'
fi

# --- S6/S7: apply creates, updates, disables, dedupes and refreshes ----------
init_state
feed_count_before=$(jq 'length' "$STATE_FEEDS")
if run_tool --apply --refresh; then ok 'apply --refresh exits 0'; else bad 'apply --refresh exited nonzero'; fi
new_cat_id=$(jq -r '.[] | select(.title == "Security Advisories") | .id' "$STATE_CATS")
if [[ -n $new_cat_id && $(jq 'map(select(.title == "Security Advisories")) | length' "$STATE_CATS") == 1 ]]; then
  ok 'missing category created through POST /v1/categories'
else
  bad 'missing category was not created'
fi
if [[ $(jq -r '.[] | select(.id == 3) | .hide_globally' "$STATE_CATS") == true ]]; then
  ok 'anime_manga hide_globally applied to existing category'
else
  bad 'hide_globally drift not applied'
fi
new_feed=$(jq -r '.[] | select(.feed_url == "https://example.test/new.xml") | [.id, .category_id] | @tsv' "$STATE_FEEDS")
IFS=$'\t' read -r new_feed_id new_feed_cid <<<"$new_feed"
if [[ -n $new_feed_id && $new_feed_id -ge 16 && $new_feed_cid == "$new_cat_id" ]]; then
  ok 'new feed created in the new category'
else
  bad "new feed wrong: $new_feed"
fi
if [[ $(jq -r '.[] | select(.id == 10) | .title' "$STATE_FEEDS") == 'Renamed Correct' ]]; then
  ok 'renamed feed updated by URL identity'
else
  bad 'rename update missing'
fi
if [[ $(jq -r '.[] | select(.id == 11) | .category_id' "$STATE_FEEDS") == 2 ]]; then
  ok 'moved feed updated to the new category'
else
  bad 'category move not applied'
fi
if [[ $(jq -r '[.[] | select(.id == 12) | (.crawler|tostring), (.disabled|tostring)] | join(",")' "$STATE_FEEDS") == 'true,true' ]]; then
  ok 'crawler and enabled drift applied'
else
  bad 'crawler/enabled drift not applied'
fi
if [[ $(jq -r '.[] | select(.id == 13) | .disabled' "$STATE_FEEDS") == true ]] &&
   [[ $(jq 'map(select(.id == 13)) | length' "$STATE_FEEDS") == 1 ]]; then
  ok 'removed feed disabled, not deleted'
else
  bad 'removed feed was deleted or left enabled'
fi
if [[ $(jq 'length' "$STATE_FEEDS") -eq $((feed_count_before + 1)) ]]; then
  ok 'feed count grew only by the one new desired feed'
else
  bad 'unexpected feed count after apply'
fi
if [[ $(jq 'map(select(.feed_url == "https://example.test/renamed.xml")) | length' "$STATE_FEEDS") == 2 ]]; then
  ok 'duplicate URL was neither duplicated nor deleted'
else
  bad 'duplicate URL handling changed feed history'
fi
if (( $(count $'DELETE\t') == 0 )); then ok 'no DELETE call was issued'; else bad 'DELETE call issued'; fi
if (( $(count $'POST\t/v1/feeds\t') == 1 )); then ok 'exactly one feed POST'; else bad 'feed POST count drifted'; fi
if (( $(count $'PUT\t/v1/feeds/10/refresh') == 1 )); then ok 'optional refresh PUT issued'; else bad 'refresh PUT missing'; fi

cp "$STATE_FEEDS" "$TMP/feeds.after-first"
if run_tool --apply; then ok 'second apply is idempotent (exit 0)'; else bad 'second apply exited nonzero'; fi
if cmp -s "$TMP/feeds.after-first" "$STATE_FEEDS"; then ok 'second apply leaves feed state unchanged'; else bad 'second apply mutated state'; fi
if (( $(count $'POST\t/v1/feeds\t') == 0 )); then ok 'second apply creates no duplicate feed'; else bad 'second apply created a feed'; fi

# --- S6: --check is read-only -----------------------------------------------
init_state
cp "$STATE_CATS" "$TMP/cats.before"
cp "$STATE_FEEDS" "$TMP/feeds.before"
if run_tool --check; then
  bad '--check exited 0 on a drifting fixture'
else
  ok '--check exits nonzero when drift exists'
fi
if grep -q '^DRIFT' "$OUT"; then ok '--check prints drift'; else bad '--check printed no drift'; fi
if (( $(count $'POST\t') == 0 && $(count $'PUT\t') == 0 )); then
  ok '--check issued no mutations'
else
  bad '--check issued POST/PUT'
fi
if cmp -s "$TMP/cats.before" "$STATE_CATS" && cmp -s "$TMP/feeds.before" "$STATE_FEEDS"; then
  ok '--check left API fixture state untouched'
else
  bad '--check mutated API fixture state'
fi
if run_tool --apply >/dev/null && run_tool --check; then
  ok '--check exits 0 when desired state matches'
else
  bad '--check did not converge after apply'
fi

# --- S6: OPML export and auth guard -----------------------------------------
init_state
if run_tool --export "$TMP/out/opml.xml"; then ok '--export exits 0'; else bad '--export exited nonzero'; fi
if [[ -s "$TMP/out/opml.xml" ]] && grep -q '<opml' "$TMP/out/opml.xml" &&
   grep -Fq 'https://example.test/renamed.xml' "$TMP/out/opml.xml"; then
  ok '--export wrote OPML from GET /v1/export'
else
  bad '--export did not write expected OPML'
fi
if (( $(count $'GET\t/v1/export') == 1 && $(count $'POST\t') == 0 && $(count $'PUT\t') == 0 )); then
  ok '--export performs only the export GET'
else
  bad '--export issued unexpected API calls'
fi
: >"$CURL_LOG"
set +e
env -u MINIFLUX_API_KEY MINIFLUX_URL="$BASE" RSS_FEED_REGISTRY="$FIX_REG" \
  bash "$SCRIPT" --check >"$OUT" 2>"$ERR"
rc=$?
set -e
cat "$OUT" "$ERR" >"$COMBINED"
assert_no_secret "$COMBINED" || true
if ((rc != 0)) && (( $(count $'GET\t') == 0 )); then
  ok 'missing MINIFLUX_API_KEY fails before any API call'
else
  bad 'missing API key was not fail-closed'
fi

# --- item 2 regression: token must not leak via argv or xtrace -------------
: >"$ARGV_LOG"
: >"$OUT"
: >"$ERR"
set +e
MINIFLUX_URL="$BASE" MINIFLUX_API_KEY="$TOKEN" RSS_FEED_REGISTRY="$FIX_REG" \
  bash -x "$SCRIPT" --check >"$OUT" 2>"$ERR"
rc=$?
set -e
cat "$OUT" "$ERR" >"$COMBINED"
assert_no_secret "$COMBINED" || true
if grep -Fq -- "$TOKEN" "$ARGV_LOG" "$COMBINED"; then
  bad 'API key leaked into curl argv or xtrace'
else
  ok 'API key never appears in curl argv or xtrace'
fi

printf 'RESULT: %s passed, %s failed\n' "$PASS" "$FAIL"
if ((FAIL > 0)); then exit 1; fi
exit 0
