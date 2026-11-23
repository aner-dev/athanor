#!/usr/bin/env bash
# scripts/rss-feed-reconcile.sh — reconcile Miniflux subscriptions from
# apps/miniflux/config/feeds.yaml (ODD A, S5-S7).
#
# The YAML file is the SSOT. Feed identity is the URL: a feed removed from the
# registry is disabled, never deleted, so reading history survives. Nothing is
# written on --check. MINIFLUX_API_KEY is required for every mode and is only
# ever sent as the X-Auth-Token header; it is never printed or stored here.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: rss-feed-reconcile.sh (--check | --apply [--refresh] | --export PATH)

Modes:
  --check            Read-only: print drift; exit 0 if converged, 1 if drift.
  --apply            Create/update categories and feeds; disable removed feeds.
  --refresh          With --apply, refresh every desired feed after reconcile.
  --export PATH      Write the OPML from GET /v1/export to PATH.

Environment:
  MINIFLUX_API_KEY   Required. Sent as X-Auth-Token; never commit or print it.
  MINIFLUX_URL       Optional override of the registry's base_url.
  RSS_FEED_REGISTRY  Optional override of apps/miniflux/config/feeds.yaml.
USAGE
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

MODE=''
REFRESH=0
EXPORT_PATH=''
set_mode() {
  [[ -z $MODE ]] || die 'choose exactly one of --check, --apply, --export PATH'
  MODE=$1
}

while (($#)); do
  case $1 in
    --check) set_mode check; shift ;;
    --apply) set_mode apply; shift ;;
    --export)
      shift
      (($#)) || die '--export requires a destination path'
      EXPORT_PATH=$1
      set_mode export
      shift
      ;;
    --refresh) REFRESH=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done

[[ -n $MODE ]] || { usage >&2; die 'no mode selected'; }
if ((REFRESH)) && [[ $MODE != apply ]]; then
  die '--refresh is only valid with --apply'
fi
old_flags="$-"
[[ $old_flags == *x* ]] && set +x
[[ -n ${MINIFLUX_API_KEY:-} ]] || die 'MINIFLUX_API_KEY is required; export it from the environment, never from a file in the repo'
[[ $old_flags == *x* ]] && set -x

for tool in yq jq curl; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is required"
done

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REGISTRY=${RSS_FEED_REGISTRY:-$SCRIPT_DIR/../apps/miniflux/config/feeds.yaml}
[[ -f $REGISTRY ]] || die "feed registry not found: $REGISTRY"
[[ $(yq -r '.version // ""' "$REGISTRY") == 1 ]] || die 'feed registry version must be 1'
BASE_URL=${MINIFLUX_URL:-$(yq -r '.base_url // ""' "$REGISTRY")}
[[ -n $BASE_URL ]] || die 'feed registry base_url is empty'
BASE_URL=${BASE_URL%/}

# Deliver the credential through curl's config stream, never argv. xtrace is
# disabled around construction so the token cannot reach stderr under -x.
auth_config() {
  local old_flags="$-" escaped
  [[ $old_flags == *x* ]] && set +x
  escaped=${MINIFLUX_API_KEY//\\/\\\\}
  escaped=${escaped//\"/\\\"}
  printf 'header = "X-Auth-Token: %s"\n' "$escaped"
  [[ $old_flags == *x* ]] && set -x
  return 0
}

# Any 2xx is success. The response body is only ever printed by the caller's
# explicit command substitution, and HTTP errors are reported by status only.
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

created_id() {
  local id
  id=$(jq -r '.id // .feed_id // empty') || die 'API response was not JSON with an id'
  [[ $id =~ ^[0-9]+$ ]] || die 'API response did not contain a numeric id/feed_id'
  printf '%s' "$id"
}

if [[ $MODE == export ]]; then
  [[ -n $EXPORT_PATH ]] || die '--export requires a destination path'
  export_tmp=$(mktemp)
  status=$(auth_config | curl -sS --config - -X GET -o "$export_tmp" \
    -w '%{http_code}' "$BASE_URL/v1/export") || {
    rm -f "$export_tmp"
    die 'export request failed'
  }
  [[ $status =~ ^2[0-9][0-9]$ ]] || {
    rm -f "$export_tmp"
    printf 'API error: GET /v1/export -> HTTP %s\n' "$status" >&2
    exit 1
  }
  mv "$export_tmp" "$EXPORT_PATH"
  printf 'EXPORT OPML path=%s\n' "$EXPORT_PATH"
  exit 0
fi

categories_json=$(api GET /v1/categories)
feeds_json=$(api GET /v1/feeds)

declare -A CAT_ID_BY_TITLE=() CAT_HIDE_BY_TITLE=() CAT_TITLE_BY_NUM=()
while IFS=$'\t' read -r c_id c_title c_hide; do
  [[ -n $c_id && -n $c_title ]] || continue
  if [[ -n ${CAT_ID_BY_TITLE["$c_title"]+x} ]]; then
    printf 'NOTE duplicate category title=%s ids=%s,%s\n' "$c_title" "${CAT_ID_BY_TITLE["$c_title"]-}" "$c_id"
    continue
  fi
  CAT_ID_BY_TITLE["$c_title"]=$c_id
  CAT_HIDE_BY_TITLE["$c_title"]=$c_hide
  CAT_TITLE_BY_NUM["$c_id"]=$c_title
done < <(jq -r '.[] | [(.id | tostring), (.title // ""), ((.hide_globally // false) | tostring)] | @tsv' <<<"$categories_json")

declare -A DESIRED_TITLE_BY_ID=() DESIRED_HIDE_BY_ID=() DESIRED_CAT_ID=()
declare -a CAT_KEYS=()
while IFS=$'\t' read -r key title hide; do
  [[ -n $key && -n $title ]] || die 'registry category is missing id or title'
  [[ $hide == true || $hide == false ]] || die "registry category $key has invalid hide_globally"
  [[ -z ${DESIRED_TITLE_BY_ID["$key"]+x} ]] || die "duplicate registry category id=$key"
  DESIRED_TITLE_BY_ID["$key"]=$title
  DESIRED_HIDE_BY_ID["$key"]=$hide
  CAT_KEYS+=("$key")
done < <(yq -r '.categories[] | [(.id // ""), (.title // ""), ((.hide_globally // false) | tostring)] | @tsv' "$REGISTRY")
((${#CAT_KEYS[@]} > 0)) || die 'registry declares no categories'

DRIFT=0
CHANGES=0
for key in "${CAT_KEYS[@]}"; do
  title=${DESIRED_TITLE_BY_ID["$key"]}
  hide=${DESIRED_HIDE_BY_ID["$key"]}
  if [[ -z ${CAT_ID_BY_TITLE["$title"]+x} ]]; then
    if [[ $MODE == apply ]]; then
      body=$(jq -nc --arg title "$title" --argjson hide "$hide" '{title: $title, hide_globally: $hide}')
      id=$(api POST /v1/categories "$body" | created_id)
      CAT_ID_BY_TITLE["$title"]=$id
      CAT_HIDE_BY_TITLE["$title"]=$hide
      CAT_TITLE_BY_NUM["$id"]=$title
      printf 'CREATE category id=%s title=%s\n' "$id" "$title"
      CHANGES=$((CHANGES + 1))
    else
      printf 'DRIFT category missing title=%s\n' "$title"
      DRIFT=1
    fi
  elif [[ ${CAT_HIDE_BY_TITLE["$title"]-} != "$hide" ]]; then
    id=${CAT_ID_BY_TITLE["$title"]}
    if [[ $MODE == apply ]]; then
      body=$(jq -nc --arg title "$title" --argjson hide "$hide" '{title: $title, hide_globally: $hide}')
      api PUT "/v1/categories/$id" "$body" >/dev/null
      CAT_HIDE_BY_TITLE["$title"]=$hide
      printf 'UPDATE category id=%s title=%s fields=hide_globally\n' "$id" "$title"
      CHANGES=$((CHANGES + 1))
    else
      printf 'DRIFT category id=%s title=%s fields=hide_globally\n' "$id" "$title"
      DRIFT=1
    fi
  fi
  DESIRED_CAT_ID["$key"]=${CAT_ID_BY_TITLE["$title"]-}
done

declare -A FEED_ID_BY_URL=() FEED_TITLE_BY_URL=() FEED_CATNUM_BY_URL=()
declare -A FEED_CRAWLER_BY_URL=() FEED_DISABLED_BY_URL=() LIVE_URL_CLAIMED=()
declare -a FEED_URL_ORDER=()
while IFS=$'\t' read -r id url title cid crawler disabled; do
  [[ -n $id && -n $url ]] || continue
  if [[ -n ${FEED_ID_BY_URL["$url"]+x} ]]; then
    printf 'NOTE duplicate feed_url=%s ids=%s,%s\n' "$url" "${FEED_ID_BY_URL["$url"]-}" "$id"
    continue
  fi
  FEED_ID_BY_URL["$url"]=$id
  FEED_TITLE_BY_URL["$url"]=$title
  FEED_CATNUM_BY_URL["$url"]=$cid
  FEED_CRAWLER_BY_URL["$url"]=$crawler
  FEED_DISABLED_BY_URL["$url"]=$disabled
  FEED_URL_ORDER+=("$url")
done < <(jq -r '.[] | [(.id | tostring), (.feed_url // ""), (.title // ""), (((.category | if type == "object" then .id else . end) // .category_id // "") | tostring), ((.crawler // false) | tostring), ((.disabled // false) | tostring)] | @tsv' <<<"$feeds_json")

declare -A DESIRED_TITLE_BY_URL=() DESIRED_CATKEY_BY_URL=()
declare -A DESIRED_CRAWLER_BY_URL=() DESIRED_DISABLED_BY_URL=()
declare -a FEED_KEYS=()
while IFS=$'\t' read -r url title catkey class enabled crawler; do
  [[ -n $url && -n $title && -n $catkey ]] || die 'registry feed is missing url, title or category'
  [[ $class == primary || $class == commentary ]] || die "registry feed $url has invalid source_class"
  [[ $enabled == true || $enabled == false ]] || die "registry feed $url has invalid enabled"
  [[ $crawler == true || $crawler == false ]] || die "registry feed $url has invalid crawler"
  [[ -z ${DESIRED_TITLE_BY_URL["$url"]+x} ]] || die "duplicate registry feed_url=$url"
  if [[ $enabled == true ]]; then disabled=false; else disabled=true; fi
  DESIRED_TITLE_BY_URL["$url"]=$title
  DESIRED_CATKEY_BY_URL["$url"]=$catkey
  DESIRED_CRAWLER_BY_URL["$url"]=$crawler
  DESIRED_DISABLED_BY_URL["$url"]=$disabled
  FEED_KEYS+=("$url")
done < <(yq -r '.feeds[] | [(.url // ""), (.title // ""), (.category // ""), (.source_class // ""), ((.enabled // false) | tostring), ((.crawler // false) | tostring)] | @tsv' "$REGISTRY")
((${#FEED_KEYS[@]} > 0)) || die 'registry declares no feeds'

# Miniflux canonicalizes some feed URLs on create (redirects, query params).
# Match an unmatched desired entry by exact title to avoid duplicate creates
# and avoid disabling the canonicalized live feed as if it were undesired.
for url in "${FEED_KEYS[@]}"; do
  if [[ -n ${FEED_ID_BY_URL["$url"]+x} ]]; then
    LIVE_URL_CLAIMED["$url"]=1
    continue
  fi
  title=${DESIRED_TITLE_BY_URL["$url"]}
  for live_url in "${FEED_URL_ORDER[@]}"; do
    [[ -z ${LIVE_URL_CLAIMED["$live_url"]+x} ]] || continue
    [[ ${FEED_TITLE_BY_URL["$live_url"]-} == "$title" ]] || continue
    FEED_ID_BY_URL["$url"]=${FEED_ID_BY_URL["$live_url"]}
    FEED_TITLE_BY_URL["$url"]=${FEED_TITLE_BY_URL["$live_url"]}
    FEED_CATNUM_BY_URL["$url"]=${FEED_CATNUM_BY_URL["$live_url"]}
    FEED_CRAWLER_BY_URL["$url"]=${FEED_CRAWLER_BY_URL["$live_url"]}
    FEED_DISABLED_BY_URL["$url"]=${FEED_DISABLED_BY_URL["$live_url"]}
    LIVE_URL_CLAIMED["$live_url"]=1
    printf 'ALIAS feed desired=%s live=%s id=%s\n' "$url" "$live_url" "${FEED_ID_BY_URL["$url"]}"
    break
  done
done

for url in "${FEED_KEYS[@]}"; do
  catkey=${DESIRED_CATKEY_BY_URL["$url"]}
  [[ -n ${DESIRED_TITLE_BY_ID["$catkey"]+x} ]] || die "feed $url references unknown category $catkey"
  title=${DESIRED_TITLE_BY_URL["$url"]}
  crawler=${DESIRED_CRAWLER_BY_URL["$url"]}
  disabled=${DESIRED_DISABLED_BY_URL["$url"]}
  create_body=''
  update_body=''
  if [[ $MODE == apply ]]; then
    cid=${DESIRED_CAT_ID["$catkey"]-}
    [[ -n $cid ]] || die "category $catkey was not resolved for feed $url"
    # Miniflux create accepts feed_url/category_id; send metadata via PUT.
    create_body=$(jq -nc --arg url "$url" --argjson cid "$cid" \
      '{feed_url: $url, category_id: $cid}')
    update_body=$(jq -nc --argjson cid "$cid" --arg title "$title" \
      --argjson crawler "$crawler" --argjson disabled "$disabled" \
      '{title: $title, category_id: $cid, crawler: $crawler, disabled: $disabled}')
  fi

  if [[ -z ${FEED_ID_BY_URL["$url"]+x} ]]; then
    if [[ $MODE == apply ]]; then
      id=$(api POST /v1/feeds "$create_body" | created_id)
      FEED_ID_BY_URL["$url"]=$id
      api PUT "/v1/feeds/$id" "$update_body" >/dev/null
      printf 'CREATE feed id=%s url=%s\n' "$id" "$url"
      CHANGES=$((CHANGES + 1))
    else
      printf 'DRIFT feed missing url=%s\n' "$url"
      DRIFT=1
    fi
  else
    id=${FEED_ID_BY_URL["$url"]}
    changed=()
    [[ ${FEED_TITLE_BY_URL["$url"]-} == "$title" ]] || changed+=(title)
    [[ ${CAT_TITLE_BY_NUM[${FEED_CATNUM_BY_URL["$url"]-}]-} == "${DESIRED_TITLE_BY_ID["$catkey"]}" ]] || changed+=(category)
    [[ ${FEED_CRAWLER_BY_URL["$url"]-} == "$crawler" ]] || changed+=(crawler)
    [[ ${FEED_DISABLED_BY_URL["$url"]-} == "$disabled" ]] || changed+=(enabled)
    if ((${#changed[@]} > 0)); then
      fields=$(IFS=,; printf '%s' "${changed[*]}")
      if [[ $MODE == apply ]]; then
        api PUT "/v1/feeds/$id" "$update_body" >/dev/null
        FEED_TITLE_BY_URL["$url"]=$title
        FEED_CATNUM_BY_URL["$url"]=${DESIRED_CAT_ID["$catkey"]}
        FEED_CRAWLER_BY_URL["$url"]=$crawler
        FEED_DISABLED_BY_URL["$url"]=$disabled
        printf 'UPDATE feed id=%s url=%s fields=%s\n' "$id" "$url" "$fields"
        CHANGES=$((CHANGES + 1))
      else
        printf 'DRIFT feed id=%s url=%s fields=%s\n' "$id" "$url" "$fields"
        DRIFT=1
      fi
    fi
  fi

  if [[ $MODE == apply ]] && ((REFRESH)); then
    api PUT "/v1/feeds/$id/refresh" >/dev/null
    printf 'REFRESH feed id=%s url=%s\n' "$id" "$url"
  fi
done

for url in "${FEED_URL_ORDER[@]}"; do
  if [[ -n ${LIVE_URL_CLAIMED["$url"]+x} ]]; then
    continue
  fi
  if [[ -z ${DESIRED_TITLE_BY_URL["$url"]+x} && ${FEED_DISABLED_BY_URL["$url"]-} != true ]]; then
    id=${FEED_ID_BY_URL["$url"]}
    if [[ $MODE == apply ]]; then
      body=$(jq -nc --arg url "$url" --arg title "${FEED_TITLE_BY_URL["$url"]-}" \
        --argjson cid "${FEED_CATNUM_BY_URL["$url"]}" --argjson crawler "${FEED_CRAWLER_BY_URL["$url"]}" \
        '{feed_url: $url, category_id: $cid, title: $title, crawler: $crawler, disabled: true}')
      api PUT "/v1/feeds/$id" "$body" >/dev/null
      FEED_DISABLED_BY_URL["$url"]=true
      printf 'DISABLE feed id=%s url=%s\n' "$id" "$url"
      CHANGES=$((CHANGES + 1))
    else
      printf 'DRIFT feed id=%s url=%s fields=enabled\n' "$id" "$url"
      DRIFT=1
    fi
  fi
done

if [[ $MODE == check ]]; then
  if ((DRIFT)); then
    printf 'CHECK drift detected\n'
    exit 1
  fi
  printf 'NO DRIFT\n'
  exit 0
fi
printf 'APPLIED changes=%s\n' "$CHANGES"
