#!/usr/bin/env bash
# tests/scripts/test-rss-manga-sources.sh — hermetic guard for the verified
# manga sources added by ODD rss-feed-curator T3 (spec S2; S1/S3 context).
#
# Reads only checked-in files with yq/grep. No curl, no Miniflux API, no
# OpenBao, no credentials, no network, no cluster and no scratch state.
# Exit 0 when every structural assertion passes, 1 otherwise.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
REGISTRY="$ROOT/apps/miniflux/config/feeds.yaml"
README="$ROOT/apps/miniflux/base/README.md"

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }

for tool in yq grep; do
  command -v "$tool" >/dev/null 2>&1 || die "required tool not found: $tool"
done
[[ -f "$REGISTRY" ]] || die "missing feed registry: ${REGISTRY#"$ROOT"/}"
[[ -f "$README" ]] || die "missing Miniflux README: ${README#"$ROOT"/}"
yq e '.' "$REGISTRY" >/dev/null || die "cannot parse ${REGISTRY#"$ROOT"/}"

# One TSV line per feed: a tuple match proves all four fields belong to the
# same entry, not merely that the strings appear somewhere in the registry.
tuples=$(yq -r '.feeds[] | [.url, .title, .category, .source_class] | @tsv' "$REGISTRY")
urls=$(yq -r '.feeds[].url' "$REGISTRY")

expect_feed() {
  local label=$1 url=$2 title=$3 category=$4 source_class=$5 expected
  expected=$(printf '%s\t%s\t%s\t%s' "$url" "$title" "$category" "$source_class")
  if grep -Fxq -- "$expected" <<<"$tuples"; then
    ok "$label"
  else
    bad "$label (expected tuple: $expected)"
  fi
}

# --- the five scout-verified sources ---------------------------------------
expect_feed 'Berserk / Dark Horse new releases' \
  'https://www.darkhorse.com/feed/new-releases/rss' \
  'Dark Horse — New Releases' 'anime_manga' 'primary'
expect_feed 'Berserk / Dark Horse news' \
  'https://www.darkhorse.com/newsfeed/feed/rss/' \
  'Dark Horse — News' 'anime_manga' 'primary'
expect_feed 'Berserk / Hakusensha search RSS (JP)' \
  'https://www.hakusensha.co.jp/?s=%E3%83%99%E3%83%AB%E3%82%BB%E3%83%AB%E3%82%AF&feed=rss2' \
  'Hakusensha — Berserk (JP)' 'anime_manga' 'primary'
expect_feed 'One Piece / MangaUpdates community releases' \
  'https://api.mangaupdates.com/v1/series/55099564912/rss' \
  'MangaUpdates — One Piece Releases' 'anime_manga' 'commentary'
expect_feed 'Broad manga / Crunchyroll News' \
  'https://cr-news-api-service.prd.crunchyrollsvc.com/v1/en-US/rss' \
  'Crunchyroll News' 'anime_manga' 'primary'

# --- registry invariants ----------------------------------------------------
total_urls=$(yq -r '[.feeds[].url] | length' "$REGISTRY")
unique_urls=$(yq -r '[.feeds[].url] | unique | length' "$REGISTRY")
if [[ $total_urls == "$unique_urls" ]]; then
  ok 'no duplicate feed URLs in the registry'
else
  bad "duplicate feed URLs: $total_urls entries, $unique_urls unique"
fi

hidden=$(yq -r '[.categories[] | select(.hide_globally == true) | .id] | sort | join(",")' "$REGISTRY")
hidden_count=$(yq -r '[.categories[] | select(.hide_globally == true)] | length' "$REGISTRY")
if [[ $hidden == anime_manga && $hidden_count == 1 ]]; then
  ok 'anime_manga remains the only hidden category'
else
  bad "hidden categories drifted: $hidden (count $hidden_count)"
fi

if grep -Fq 'one-piece.com' <<<"$urls" || grep -Fq 'viz.com' <<<"$urls"; then
  bad 'page-watch-only publisher pages entered the feed registry'
else
  ok 'page-watch-only VIZ/one-piece.com pages are absent from the registry'
fi

# --- documentation of the source classes and research gaps -----------------
check_readme() {
  if grep -Fq -- "$1" "$README"; then ok "$2"; else bad "$2"; fi
}
check_readme 'official publisher feeds' 'README names official publisher feeds'
check_readme 'explicitly labelled community feeds' 'README labels community feeds'
check_readme 'page-watch-only official pages remain research gaps' \
  'README records page-watch official pages as research gaps'

printf 'RESULT: %s passed, %s failed\n' "$PASS" "$FAIL"
if ((FAIL > 0)); then exit 1; fi
exit 0
