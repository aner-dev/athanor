#!/usr/bin/env bash
# scripts/miniflux-user-settings-reconcile.sh — reconcile Miniflux per-user
# settings from apps/miniflux/config/user-settings.yaml.
#
# Miniflux has no global default-theme env in 2.3.5. Theme, stylesheet and
# custom_js are user fields changed with PUT /v1/users/{userID}. CSS/JS assets
# live in the repo and are compared by SHA-256, never printed by this tool.
# MINIFLUX_API_KEY is sent through curl's config stream, never argv or xtrace.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: miniflux-user-settings-reconcile.sh (--check | --apply)

Modes:
  --check     Read-only: print settings drift; exit 0 if converged, 1 if drift.
  --apply     Update declared user settings through the Miniflux API.

Environment:
  MINIFLUX_API_KEY          Required. Sent as X-Auth-Token; never print or commit.
  MINIFLUX_URL              Optional override of the registry base_url.
  MINIFLUX_USER_SETTINGS    Optional override of apps/miniflux/config/user-settings.yaml.
USAGE
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

MODE=''
set_mode() {
  [[ -z $MODE ]] || die 'choose exactly one of --check or --apply'
  MODE=$1
}
while (($#)); do
  case $1 in
    --check) set_mode check; shift ;;
    --apply) set_mode apply; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done
[[ -n $MODE ]] || { usage >&2; die 'no mode selected'; }

old_flags="$-"
[[ $old_flags == *x* ]] && set +x
[[ -n ${MINIFLUX_API_KEY:-} ]] || die 'MINIFLUX_API_KEY is required; export it from the environment, never from a file in the repo'
[[ $old_flags == *x* ]] && set -x

for tool in yq jq curl sha256sum base64; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is required"
done

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$SCRIPT_DIR/.." && pwd)
REGISTRY=${MINIFLUX_USER_SETTINGS:-$ROOT/apps/miniflux/config/user-settings.yaml}
[[ -f $REGISTRY ]] || die "user-settings registry not found: $REGISTRY"
[[ $(yq -r '.version // ""' "$REGISTRY") == 1 ]] || die 'user-settings registry version must be 1'
BASE_URL=${MINIFLUX_URL:-$(yq -r '.base_url // ""' "$REGISTRY")}
[[ -n $BASE_URL ]] || die 'user-settings registry base_url is empty'
BASE_URL=${BASE_URL%/}
CANONICAL_USER=$(yq -r '.canonical_user // ""' "$REGISTRY")
[[ -n $CANONICAL_USER ]] || die 'canonical_user is required'

STYLESHEET_PATH=$(yq -r '.stylesheet_path // ""' "$REGISTRY")
CUSTOM_JS_PATH=$(yq -r '.custom_js_path // ""' "$REGISTRY")
[[ -n $STYLESHEET_PATH ]] || die 'stylesheet_path is required'
[[ -n $CUSTOM_JS_PATH ]] || die 'custom_js_path is required'
[[ -f $ROOT/$STYLESHEET_PATH ]] || die "stylesheet asset not found: $STYLESHEET_PATH"
[[ -f $ROOT/$CUSTOM_JS_PATH ]] || die "custom_js asset not found: $CUSTOM_JS_PATH"
STYLESHEET=$(<"$ROOT/$STYLESHEET_PATH")
CUSTOM_JS=$(<"$ROOT/$CUSTOM_JS_PATH")

hash_text() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
decode_text() { printf '%s' "$1" | base64 --decode; }
STYLESHEET_HASH=$(hash_text "$STYLESHEET")
CUSTOM_JS_HASH=$(hash_text "$CUSTOM_JS")

auth_config() {
  local old_flags="$-" escaped
  [[ $old_flags == *x* ]] && set +x
  escaped=${MINIFLUX_API_KEY//\\/\\\\}
  escaped=${escaped//\"/\\\"}
  printf 'header = "X-Auth-Token: %s"\n' "$escaped"
  [[ $old_flags == *x* ]] && set -x
  return 0
}

api() {
  local method=$1 path=$2 body=${3-}
  local response code payload
  local -a args=(-sS --config - -X "$method" -w $'\n%{http_code}')
  if [[ -n $body ]]; then
    args+=(-H 'Content-Type: application/json' --data-binary "$body")
  fi
  response=$(auth_config | curl "${args[@]}" "$BASE_URL$path") || die "API request failed: $method $path"
  code=${response##*$'\n'}
  payload=${response%$'\n'*}
  [[ $code =~ ^2[0-9][0-9]$ ]] || {
    printf 'API error: %s %s -> HTTP %s\n' "$method" "$path" "$code" >&2
    exit 1
  }
  printf '%s' "$payload"
}

declare -A DESIRED_THEME=()
declare -a USERNAMES=()
while IFS=$'\t' read -r username theme; do
  [[ -n $username && -n $theme ]] || die 'registry user is missing username or theme'
  case $theme in
    light_serif|light_sans_serif|dark_serif|dark_sans_serif|system_serif|system_sans_serif) ;;
    *) die "unsupported theme for user $username: $theme" ;;
  esac
  [[ -z ${DESIRED_THEME["$username"]+x} ]] || die "duplicate registry user=$username"
  DESIRED_THEME["$username"]=$theme
  USERNAMES+=("$username")
done < <(yq -r '.users[] | [(.username // ""), (.theme // "")] | @tsv' "$REGISTRY")
((${#USERNAMES[@]} > 0)) || die 'registry declares no users'
[[ -n ${DESIRED_THEME["$CANONICAL_USER"]+x} ]] || die "canonical_user is not declared: $CANONICAL_USER"

users_json=$(api GET /v1/users)
declare -A USER_ID_BY_NAME=() USER_THEME_BY_NAME=() USER_CSS_HASH_BY_NAME=() USER_JS_HASH_BY_NAME=()
while IFS=$'\t' read -r id username theme stylesheet_b64 custom_js_b64; do
  [[ -n $id && -n $username ]] || continue
  USER_ID_BY_NAME["$username"]=$id
  USER_THEME_BY_NAME["$username"]=$theme
  USER_CSS_HASH_BY_NAME["$username"]=$(hash_text "$(decode_text "$stylesheet_b64")")
  USER_JS_HASH_BY_NAME["$username"]=$(hash_text "$(decode_text "$custom_js_b64")")
done < <(jq -r '.[] | [(.id | tostring), (.username // ""), (.theme // ""), ((.stylesheet // "") | @base64), ((.custom_js // "") | @base64)] | @tsv' <<<"$users_json")

DRIFT=0
CHANGES=0
for username in "${USERNAMES[@]}"; do
  desired=${DESIRED_THEME["$username"]}
  if [[ -z ${USER_ID_BY_NAME["$username"]+x} ]]; then
    printf 'DRIFT user missing username=%s\n' "$username"
    DRIFT=1
    continue
  fi
  id=${USER_ID_BY_NAME["$username"]}
  live_theme=${USER_THEME_BY_NAME["$username"]-}
  live_css=${USER_CSS_HASH_BY_NAME["$username"]-}
  live_js=${USER_JS_HASH_BY_NAME["$username"]-}
  fields=''
  [[ $live_theme == "$desired" ]] || fields+=' theme'
  [[ $live_css == "$STYLESHEET_HASH" ]] || fields+=' stylesheet'
  [[ $live_js == "$CUSTOM_JS_HASH" ]] || fields+=' custom_js'
  [[ -n $fields ]] || continue
  fields=${fields# }

  if [[ $MODE == apply ]]; then
    body=$(jq -nc --arg theme "$desired" --arg stylesheet "$STYLESHEET" --arg custom_js "$CUSTOM_JS" \
      '{theme: $theme, stylesheet: $stylesheet, custom_js: $custom_js}')
    api PUT "/v1/users/$id" "$body" >/dev/null
    printf 'UPDATE user id=%s username=%s fields=%s\n' "$id" "$username" "$fields"
    CHANGES=$((CHANGES + 1))
  else
    printf 'DRIFT user id=%s username=%s fields=%s theme=%s stylesheet_sha256=%s custom_js_sha256=%s\n' \
      "$id" "$username" "$fields" "$live_theme" "$live_css" "$live_js"
    DRIFT=1
  fi
done

if [[ $MODE == check ]]; then
  ((DRIFT == 0)) || { printf 'CHECK drift detected\n'; exit 1; }
  printf 'NO DRIFT\n'
else
  printf 'APPLIED changes=%s\n' "$CHANGES"
fi
