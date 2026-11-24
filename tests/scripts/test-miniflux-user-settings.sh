#!/usr/bin/env bash
# tests/scripts/test-miniflux-user-settings.sh — fixtures-only suite for
# scripts/miniflux-user-settings-reconcile.sh. No live network or real token.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SCRIPT="$ROOT/scripts/miniflux-user-settings-reconcile.sh"
CSS_FILE="$ROOT/apps/miniflux/assets/sky-blue.css"
JS_FILE="$ROOT/apps/miniflux/assets/lightweight-highlighter.js"
TOKEN='FAKE-user-settings-token-DO-NOT-PRINT-7c2a'
BASE='http://fixture.invalid'

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }

has_all() {
  local file=$1 token
  shift
  for token in "$@"; do
    rg -q -F -- "$token" "$file" || return 1
  done
}

css_hex() {
  rg -m1 -o -- "--sky-$1: #[0-9a-fA-F]{6}" "$CSS_FILE" | awk '{print $2}'
}

contrast_ratio() {
  awk -v fg="$1" -v bg="$2" '
    function byte(hex, at, hi, lo) {
      hi = index("0123456789abcdef", substr(tolower(hex), at, 1)) - 1
      lo = index("0123456789abcdef", substr(tolower(hex), at + 1, 1)) - 1
      return (hi * 16 + lo) / 255
    }
    function lum(hex,   r, g, b) {
      r = byte(hex, 2); g = byte(hex, 4); b = byte(hex, 6)
      r = r <= 0.03928 ? r / 12.92 : ((r + 0.055) / 1.055) ^ 2.4
      g = g <= 0.03928 ? g / 12.92 : ((g + 0.055) / 1.055) ^ 2.4
      b = b <= 0.03928 ? b / 12.92 : ((b + 0.055) / 1.055) ^ 2.4
      return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }
    BEGIN {
      if (fg !~ /^#[0-9a-fA-F]{6}$/ || bg !~ /^#[0-9a-fA-F]{6}$/) exit 1
      a = lum(fg); b = lum(bg)
      ratio = a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05)
      printf "%.2f\n", ratio
    }'
}

for tool in yq jq sha256sum; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is required"
done
[[ -f $SCRIPT && -f $CSS_FILE && -f $JS_FILE ]] || die 'script or visual assets missing'

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
export FIXTURE="$TMP"
export BASE
export EXPECTED_TOKEN="$TOKEN"
export CURL_LOG="$TMP/curl.log"
export ARGV_LOG="$TMP/curl.argv"
export STATE_USERS="$TMP/users.json"
export REGISTRY="$TMP/user-settings.yaml"
export EXPECTED_CSS="$CSS_FILE"
export EXPECTED_JS="$JS_FILE"
: >"$CURL_LOG"
: >"$ARGV_LOG"

CSS=$(<"$CSS_FILE")
JS=$(<"$JS_FILE")

write_state() {
  jq -n --arg css '/* old */' --arg js '/* old */' '[
    {"id":1,"username":"admin","theme":"light_serif","stylesheet":$css,"custom_js":$js},
    {"id":2,"username":"authelia","theme":"dark_serif","stylesheet":$css,"custom_js":$js}
  ]' >"$STATE_USERS"
}
write_registry() {
  cat >"$REGISTRY" <<'YAML'
version: 1
base_url: http://fixture.invalid
canonical_user: authelia
stylesheet_path: apps/miniflux/assets/sky-blue.css
custom_js_path: apps/miniflux/assets/lightweight-highlighter.js
users:
  - username: authelia
    theme: dark_serif
  - username: admin
    theme: dark_serif
YAML
}
write_state
write_registry

cat >"$TMP/bin/curl" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
method=''
url=''
data=''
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
        [[ ${header#X-Auth-Token: } == "$EXPECTED_TOKEN" ]] || exit 49
      fi
      shift 2
      ;;
    --data-binary) data=$2; shift 2 ;;
    -w) shift 2 ;;
    -sS|-s|-f|-fsS) shift ;;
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
      [[ $got == "$EXPECTED_TOKEN" ]] || exit 49
    fi
  done
fi
((token_ok == 1)) || exit 49
path=${url#"$BASE"}
printf '%s\t%s\t%s\n' "$method" "$path" "${data:--}" >>"$CURL_LOG"
emit() { printf '%s\n%s\n' "$1" 200; }
case "$method $path" in
  'GET /v1/users') emit "$(cat "$STATE_USERS")" ;;
  PUT\ /v1/users/*)
    id=${path##*/}
    theme=$(jq -r '.theme // empty' <<<"$data")
    css=$(jq -r '.stylesheet // empty' <<<"$data")
    js=$(jq -r '.custom_js // empty' <<<"$data")
    jq --argjson id "$id" --arg theme "$theme" --arg css "$css" --arg js "$js" \
      'map(if .id == $id then .theme = $theme | .stylesheet = $css | .custom_js = $js else . end)' \
      "$STATE_USERS" >"$STATE_USERS.next"
    mv "$STATE_USERS.next" "$STATE_USERS"
    emit '{"id":'"$id"'}'
    ;;
  *) printf 'unexpected %s %s\n' "$method" "$path" >&2; exit 48 ;;
esac
STUB
chmod +x "$TMP/bin/curl"
export PATH="$TMP/bin:$PATH"
export MINIFLUX_USER_SETTINGS="$REGISTRY"
export MINIFLUX_URL="$BASE"
export MINIFLUX_API_KEY="$TOKEN"

run() {
  set +e
  OUT=$(env "$@" bash "$SCRIPT" "${ARGS[@]}" 2>&1)
  RC=$?
  set -e
}

# --- argument and credential guards -----------------------------------------
ARGS=(--check)
run MINIFLUX_API_KEY=
if ((RC != 0)) && [[ $OUT == *'MINIFLUX_API_KEY is required'* ]] && [[ ! -s $CURL_LOG ]]; then
  ok 'missing MINIFLUX_API_KEY fails before any API call'
else
  bad "missing key guard: rc=$RC out=$OUT"
fi
export MINIFLUX_API_KEY="$TOKEN"

ARGS=(--help)
run
if ((RC == 0)) && [[ $OUT == *'--apply'* ]]; then ok '--help exits 0'; else bad "help: rc=$RC"; fi

ARGS=(--check --apply)
run
if ((RC != 0)) && [[ $OUT == *'choose exactly one'* ]]; then ok 'mutually exclusive modes rejected'; else bad "mode guard: rc=$RC"; fi

# --- check drift -------------------------------------------------------------
ARGS=(--check)
run
if ((RC == 1)) && [[ $OUT == *'username=admin fields=theme stylesheet custom_js'* ]] && [[ $OUT == *'username=authelia fields=stylesheet custom_js'* ]]; then
  ok 'check reports theme, stylesheet and custom_js drift by hash'
else
  bad "check drift: rc=$RC out=$OUT"
fi
if ! rg -q $'PUT\t/v1/users' "$CURL_LOG"; then
  ok 'check performs no PUT'
else
  bad 'check performed a PUT'
fi

# --- apply -------------------------------------------------------------------
: >"$CURL_LOG"
ARGS=(--apply)
run
if ((RC == 0)) && [[ $OUT == *'UPDATE user id=1 username=admin fields=theme stylesheet custom_js'* ]] && [[ $OUT == *'APPLIED changes=2'* ]]; then
  ok 'apply updates both declared users'
else
  bad "apply: rc=$RC out=$OUT"
fi
put_count=$(rg -c $'PUT\t/v1/users' "$CURL_LOG" || true)
first_body=$(rg $'PUT\t/v1/users/1\t' "$CURL_LOG" | head -1 | cut -f3)
if [[ $put_count == 2 ]] && jq -e --arg css "$CSS" --arg js "$JS" \
  '.theme == "dark_serif" and .stylesheet == $css and .custom_js == $js' <<<"$first_body" >/dev/null; then
  ok 'apply sends exact theme, stylesheet and custom_js payload'
else
  bad "apply requests: count=$put_count"
fi
if ! rg -Fq "$TOKEN" "$ARGV_LOG" && ! rg -Fq "$TOKEN" "$CURL_LOG"; then
  ok 'API key never appears in curl argv or request log'
else
  bad 'API key leaked into argv/log'
fi

# --- converged check ---------------------------------------------------------
ARGS=(--check)
run
if ((RC == 0)) && [[ $OUT == *'NO DRIFT'* ]]; then ok 'converged check exits 0'; else bad "converged check: rc=$RC out=$OUT"; fi

# --- registry validation -----------------------------------------------------
cp "$REGISTRY" "$REGISTRY.bak"
sed -i 's/dark_serif/neon_serif/' "$REGISTRY"
ARGS=(--check)
run
if ((RC != 0)) && [[ $OUT == *'unsupported theme'* ]]; then ok 'unsupported theme rejected'; else bad "theme validation: rc=$RC out=$OUT"; fi
cp "$REGISTRY.bak" "$REGISTRY"

cat >>"$REGISTRY" <<'YAML'
  - username: admin
    theme: dark_serif
YAML
ARGS=(--check)
run
if ((RC != 0)) && [[ $OUT == *'duplicate registry user=admin'* ]]; then ok 'duplicate user rejected'; else bad "duplicate guard: rc=$RC out=$OUT"; fi
cp "$REGISTRY.bak" "$REGISTRY"

sed -i 's/canonical_user: authelia/canonical_user: nobody/' "$REGISTRY"
ARGS=(--check)
run
if ((RC != 0)) && [[ $OUT == *'canonical_user is not declared'* ]]; then ok 'undeclared canonical user rejected'; else bad "canonical guard: rc=$RC out=$OUT"; fi
cp "$REGISTRY.bak" "$REGISTRY"

sed -i 's|apps/miniflux/assets/sky-blue.css|apps/miniflux/assets/missing.css|' "$REGISTRY"
ARGS=(--check)
run
if ((RC != 0)) && [[ $OUT == *'stylesheet asset not found'* ]]; then ok 'missing stylesheet asset rejected'; else bad "asset guard: rc=$RC out=$OUT"; fi
cp "$REGISTRY.bak" "$REGISTRY"

# --- visual language contract ----------------------------------------------
if has_all "$CSS_FILE" \
  '--sky-cat-security:' '--sky-cat-politics:' '--sky-cat-macro:' \
  '--sky-cat-tech:' '--sky-cat-anime:' \
  '[data-sky-category="security"]' '[data-sky-category="politics"]' \
  '[data-sky-category="macro"]' '[data-sky-category="tech"]' \
  '[data-sky-category="anime"]' \
  'html[data-sky-palette="vintage"]' 'html[data-sky-palette="neon"]' \
  '.entry-item[data-sky-category]' '.category-item[data-sky-category]' \
  '.tok-field' 'pre > code' 'prefers-reduced-motion'; then
  ok 'CSS declares five category colors, title selectors, palettes and reduced motion'
else
  bad 'CSS visual language contract missing'
fi

if has_all "$JS_FILE" \
  anime politics macro security tech \
  '🌸' '🏛' '📈' '🛡' '💻' \
  'createElement' 'textContent' 'aria-hidden' 'minifluxSky' 'tok-field' \
  'URLSearchParams' 'skyPalette' "closest('.entry-item')" 'decorateCategoryItem'; then
  ok 'JS maps emojis, palette query and title scopes with DOM-safe text nodes'
else
  bad 'JS category/emoji/field contract missing'
fi

if rg -q -i -e 'https?://' -e '@import' -e 'innerHTML' -e 'eval\(' \
  -e 'fetch\(' -e 'XMLHttpRequest' "$CSS_FILE" "$JS_FILE"; then
  bad 'visual assets contain external requests or unsafe DOM/eval calls'
else
  ok 'visual assets have no external requests, innerHTML or eval'
fi

contrast_fail=0
for fg in cat-security cat-politics cat-macro cat-tech cat-anime; do
  for bg in surface surface-2; do
    ratio=$(contrast_ratio "$(css_hex "$fg")" "$(css_hex "$bg")" || true)
    if [[ -z $ratio ]] || ! awk -v r="$ratio" 'BEGIN { exit !(r >= 4.5) }'; then
      contrast_fail=1
    fi
  done
done
if ((contrast_fail == 0)); then
  ok 'all five category colors reach 4.5:1 on both reader surfaces'
else
  bad 'category color contrast below 4.5:1 or color missing'
fi

asset_bytes=$(( $(wc -c <"$CSS_FILE") + $(wc -c <"$JS_FILE") ))
if ((asset_bytes <= 12000)); then
  ok "visual assets stay under 12 KB ($asset_bytes bytes)"
else
  bad "visual assets exceed 12 KB ($asset_bytes bytes)"
fi

printf 'RESULT: %s passed, %s failed\n' "$PASS" "$FAIL"
if ((FAIL > 0)); then exit 1; fi
