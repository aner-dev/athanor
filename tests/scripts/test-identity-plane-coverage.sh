#!/usr/bin/env bash
# Guards the identity plane coverage contract.
#
# The contract (docs/conventions/identity-plane-coverage.md) lists every internal hostname with the
# enforcement class and the policy Authelia must answer. ADR-119 states the decision; this script is
# what makes the decision un-forgettable.
#
# Static by design, so it runs in CI. Proving the *effect* (an anonymous 302 to the IdP) needs a
# cluster and belongs to the identity-plane-audit skill.
#
# Checks:
#   1. gate:     every host on a route attached to a Gateway has a contract row. Scope is the
#                gateway attachment, never the DNS suffix — atuin.homelab.local is in scope.
#   2. stale:    every `edge` / `oidc` row still corresponds to a route
#   3. enum:     class and policy are closed enums, and the pairing is one the contract allows
#   4. app-login-reason: every `app-login` row names its migration blocker (`blocker: …`)
#   5. attach:   every backend-serving rule of an `edge` route carries a complete ExternalAuth
#                filter — counted per rule, not per host. A redirect-only rule serves no backend
#                and is exempt.
#   6. oidc-client: every `oidc` row has an Authelia OIDC client whose redirect host is that row
#   7. policy:   every `two-factor` / `bypass` row has a matching access_control rule
#   8. grant:    every route namespace that carries an ExternalAuth filter is named by the
#                ReferenceGrant in the `authelia` namespace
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

CONTRACT="$REPO_ROOT/docs/conventions/identity-plane-coverage.md"
AUTHELIA_VALUES="$REPO_ROOT/apps/authelia/base/helm-release.yaml"
REFERENCE_GRANT="$REPO_ROOT/apps/authelia/base/networking/reference-grant.yaml"
IDP_HOST="auth.athanor.local"
AUTHELIA_NS="authelia"
AUTHELIA_BACKEND="authelia-authelia"
AUTHELIA_PORT="9091"
AUTHELIA_AUTHZ_PATH="/api/authz/ext-authz/"

for f in "$CONTRACT" "$AUTHELIA_VALUES" "$REFERENCE_GRANT"; do
  [ -f "$f" ] || { echo "FAIL missing required file: ${f#"$REPO_ROOT"/}" >&2; exit 1; }
done
for tool in yq jq; do
  command -v "$tool" >/dev/null 2>&1 || { echo "FAIL required tool not found: $tool" >&2; exit 1; }
done

FAIL=0
PASS=0
fail() {
  printf 'FAIL   %s\n' "$1"
  FAIL=$((FAIL + 1))
  if [ -n "${2:-}" ] && [ -n "${3:-}" ]; then printf '%s\t%s\n' "$2" "$3" >> "$work/found.tsv"; fi
}
pass() { printf 'PASS   %s\n' "$1"; PASS=$((PASS + 1)); }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
: > "$work/found.tsv"

# --- contract rows: read-only census table, one host per row --------------------------------------
# Columns: hostname | class | policy | attach | reason
awk -F'|' '
  function trim(s) { gsub(/^[[:space:]]+/, "", s); gsub(/[[:space:]]+$/, "", s); return s }
  /^\| *hostname *\|/ { intable = 1; next }
  intable && /^\|[- :|]+\|? *$/ { next }
  intable && /^\|/ {
    host = $2; cls = $3; pol = $4; why = $6;
    gsub(/[`*]/, "", host); gsub(/[`*]/, "", cls); gsub(/[`*]/, "", pol);
    host = trim(host); cls = trim(cls); pol = trim(pol); why = trim(why);
    if (host != "") printf "%s\t%s\t%s\t%s\n", host, cls, pol, why;
    next
  }
  intable && !/^\|/ { intable = 0 }
' "$CONTRACT" > "$work/contract.tsv"

if [ ! -s "$work/contract.tsv" ]; then
  echo "FAIL could not parse the census table from the contract" >&2
  exit 1
fi

# --- routes: one line per (host, rule) so a partially gated route cannot hide ---------------------
# Columns: host | rule | state | namespace | gateways | filter-types | matches | extauth | file
#   state: auth             rule carries the complete Authelia ExternalAuth filter
#          no-filter        rule serves a backend and carries no ExternalAuth filter
#          filter-incomplete rule carries an ExternalAuth filter that is not the contract one
#          no-backend      rule has no backendRefs (redirect only): nothing to leak, exempt
route_files="$(grep -rl --include='*.yaml' -E '^kind: *HTTPRoute' "$REPO_ROOT/apps" "$REPO_ROOT/infrastructure" 2>/dev/null || true)"
: > "$work/routes.tsv"
for f in $route_files; do
  rel="${f#"$REPO_ROOT"/}"
  yq -o=json -I0 '.' "$f" 2>/dev/null | jq -r --arg rel "$rel" --arg backend "$AUTHELIA_BACKEND" \
      --arg port "$AUTHELIA_PORT" --arg authz "$AUTHELIA_AUTHZ_PATH" --arg ans "$AUTHELIA_NS" '
    select(.kind == "HTTPRoute")
    | ([.spec.parentRefs[]?.name] | unique | join(",")) as $gws
    | select($gws != "")
    | (.metadata.namespace // "-") as $ns
    | .spec.hostnames[]? as $h
    | (.spec.rules // []) as $rules
    | range(0; ($rules | length)) as $i
    | $rules[$i] as $r
    | ([$r.filters[]? | select(.type == "ExternalAuth")] | length) as $any
    | ([$r.filters[]? | select(.type == "ExternalAuth"
          and .externalAuth.backendRef.name == $backend
          and ((.externalAuth.backendRef.port | tostring) == $port)
          and (.externalAuth.backendRef.namespace // $ans) == $ans
          and .externalAuth.http.path == $authz)] | length) as $ok
    | ([($r.backendRefs // [])[] | .name] | length) as $be
    | ([$r.filters[]? | .type] | if length > 0 then join(",") else "-" end) as $ftypes
    | ([($r.matches // [])[]
        | ((.path.type // "?") + ":" + (.path.value // "?"))] | if length > 0 then join(",") else "-" end) as $m
    | (if $be == 0 then "no-backend"
       elif $any == 0 then "no-filter"
       elif $ok > 0 then "auth"
       else "filter-incomplete" end) as $state
    | [ $h, ($i + 1), $state, $ns, $gws, $ftypes, $m, (if $any > 0 then "extauth" else "-" end), $rel ]
    | @tsv
  ' 2>/dev/null >> "$work/routes.tsv"
done

if [ ! -s "$work/routes.tsv" ]; then
  echo "FAIL could not parse any attached HTTPRoute from apps/ or infrastructure/" >&2
  exit 1
fi
cut -f1 "$work/routes.tsv" | sort -u > "$work/route-hosts.txt"
cut -f1 "$work/contract.tsv" | sort -u > "$work/contract-hosts.txt"

# --- access_control: domain -> policy, first match wins -------------------------------------------
yq -o=json '.spec.values.configMap.access_control.rules // []' "$AUTHELIA_VALUES" 2>/dev/null \
  | jq -r '.[] | .policy as $p | (.domain // []) | .[] | "\(.)\t\($p)"' > "$work/acl.tsv"

policy_of() {
  local host="$1" exact wild
  exact="$(awk -F'\t' -v h="$host" '$1 == h { print $2; exit }' "$work/acl.tsv")"
  [ -n "$exact" ] && { printf '%s' "$exact"; return; }
  # A wildcard covers the host when the host ends with the pattern minus its leading "*".
  while IFS=$'\t' read -r pat pol; do
    case "$pat" in
      \**) wild="${pat#\*}"; case "$host" in *"$wild") printf '%s' "$pol"; return ;; esac ;;
    esac
  done < "$work/acl.tsv"
}

# --- check 1 (gate): every host of an attached route has a contract row ---------------------------
# Scope is the gateway attachment, not the zone: a route with parentRefs serves a real hostname
# whichever suffix it ends with, so `*.athanor.local` is not a filter here.
while IFS= read -r host; do
  [ -n "$host" ] || continue
  grep -qxF "$host" "$work/contract-hosts.txt" || fail "route host not in the contract: $host" gate "$host"
done < "$work/route-hosts.txt"

# --- check 2 (stale): no stale contract rows -------------------------------------------------------
# Only classes that claim Authelia enforcement are checked: a route may legitimately be generated by
# a chart from values, so `app-login` / `bypass` / `public` rows are not derived from route files.
while IFS=$'\t' read -r host cls pol why; do
  [ -n "$host" ] || continue
  [ "$host" = "$IDP_HOST" ] && continue
  case "$cls" in edge|oidc) ;; *) continue ;; esac
  grep -qxF "$host" "$work/route-hosts.txt" || fail "contract row has no route (stale): $host"
done < "$work/contract.tsv"

# --- check 3 (enum): class and policy are closed enums, with the pairing the contract allows ------
while IFS=$'\t' read -r host cls pol why; do
  [ -n "$host" ] || continue
  case "$cls" in
    edge|oidc|app-login|bypass|public) ;;
    *) fail "class is not in the contract enum (edge|oidc|app-login|bypass|public): $host ($cls)" enum "$host"; continue ;;
  esac
  case "$pol" in
    one-factor|two-factor|n/a|bypass|public) ;;
    *) fail "policy is not in the contract enum (one-factor|two-factor|n/a|bypass|public): $host ($pol)" enum "$host"; continue ;;
  esac
  case "$cls:$pol" in
    edge:one-factor|edge:two-factor|oidc:n/a|app-login:n/a|bypass:bypass|public:public)
      pass "class/policy pairing is valid: $host ($cls/$pol)" ;;
    *)
      fail "class/policy pairing is not allowed by the contract: $host ($cls/$pol)" enum "$host" ;;
  esac
done < "$work/contract.tsv"

# --- check 4 (app-login-reason): the debt names its blocker ----------------------------------------
# `app-login` is migration debt, not a resting state: the reason must carry `blocker: <what>`, so the
# row says what stops the migration instead of only recording that Authelia is not involved.
while IFS=$'\t' read -r host cls pol why; do
  [ "$cls" = "app-login" ] || continue
  blocker="$(printf '%s' "$why" | sed -n 's/.*[Bb]locker:[[:space:]]*\(.*[^[:space:]]\).*$/\1/p')"
  if [ -z "$blocker" ]; then
    fail "app-login row does not name its migration blocker (expected 'blocker: …'): $host" app-login-reason "$host"
  else
    pass "app-login row names its blocker: $host ($blocker)"
  fi
done < "$work/contract.tsv"

# --- check 5 (attach): every backend-serving rule of an `edge` route is gated ----------------------
# Counted per rule, not per host: a route whose first rule is filtered and whose second rule serves a
# backend unfiltered used to read as one gated host. A `no-backend` rule (RequestRedirect only) hands
# nothing to an upstream, so it is exempt — and the redirect target is itself matched by a gated rule.
while IFS=$'\t' read -r host cls pol why; do
  [ "$cls" = "edge" ] || continue
  [ "$host" = "$IDP_HOST" ] && continue
  rules="$(awk -F'\t' -v h="$host" '$1 == h' "$work/routes.tsv")"
  if [ -z "$rules" ]; then
    fail "edge row has no route: $host" attach "$host"
    continue
  fi
  while IFS=$'\t' read -r r_host r_idx state r_ns gws ftypes matches xa rel; do
    [ -n "$r_host" ] || continue
    case "$state" in
      auth) pass "edge rule is gated: $host rule $r_idx ($matches)" ;;
      no-backend) pass "edge rule serves no backend (redirect only), exempt: $host rule $r_idx ($matches)" ;;
      no-filter) fail "edge rule is not gated (no ExternalAuth filter): $host rule $r_idx ($matches) in $rel" attach "$host#rule$r_idx" ;;
      *) fail "edge rule filter is incomplete ($state): $host rule $r_idx ($matches) in $rel" attach "$host#rule$r_idx" ;;
    esac
  done <<< "$rules"
done < "$work/contract.tsv"

# --- check 6 (oidc-client): the OIDC row has a client in Authelia ---------------------------------
# A row claiming `oidc` is only true if Authelia actually has that client, and the client's
# redirect_uris name the host. Read-only cross-check: the client set is the authority, the row is a
# claim about it.
yq -o=json '.spec.values.configMap.identity_providers.oidc.clients // []' "$AUTHELIA_VALUES" 2>/dev/null \
  | jq -r '.[] | .client_id as $c | (.redirect_uris // [])[]
      | (split("/") | .[2] // "") as $h | select($h != "") | "\($h)\t\($c)"' > "$work/oidc-clients.tsv"
while IFS=$'\t' read -r host cls pol why; do
  [ "$cls" = "oidc" ] || continue
  client="$(awk -F'\t' -v h="$host" '$1 == h { print $2; exit }' "$work/oidc-clients.tsv")"
  if [ -z "$client" ]; then
    fail "oidc row has no Authelia OIDC client whose redirect_uris name it: $host" oidc-client "$host"
  else
    pass "oidc row has its client: $host ($client)"
  fi
done < "$work/contract.tsv"

# --- check 7 (policy): `two-factor` / `bypass` rows have an access_control rule ---------------------
while IFS=$'\t' read -r host cls pol why; do
  case "$pol" in
    two-factor) want="two_factor" ;;
    bypass) want="bypass" ;;
    *) continue ;;
  esac
  got="$(policy_of "$host")"
  if [ -z "$got" ]; then
    fail "policy row has no access_control rule: $host wants $want" policy "$host"
  elif [ "$got" != "$want" ]; then
    fail "policy mismatch for $host: contract says $want, access_control answers $got" policy "$host"
  else
    pass "policy rule matches the contract: $host ($want)"
  fi
done < "$work/contract.tsv"

# --- check 8 (grant): a filter's namespace is named by the ReferenceGrant --------------------------
# The ExternalAuth backendRef is cross-namespace, and the CRD requires a ReferenceGrant *in the
# referent namespace* naming each consuming namespace (no wildcards in `from`). Missing that entry is
# RefNotPermitted + a gateway 500 with nothing in Authelia's log.
yq -r 'select(.kind == "ReferenceGrant") | .spec.from[]?
  | select(.kind == "HTTPRoute") | .namespace' "$REFERENCE_GRANT" 2>/dev/null \
  | sort -u > "$work/grant-ns.txt"
awk -F'\t' '$8 == "extauth" { print $4 }' "$work/routes.tsv" | sort -u > "$work/filter-ns.txt"
while IFS= read -r ns; do
  [ -n "$ns" ] || continue
  [ "$ns" = "$AUTHELIA_NS" ] && continue
  if grep -qxF "$ns" "$work/grant-ns.txt"; then
    pass "route namespace carrying a filter is granted: $ns"
  else
    fail "route namespace carries an ExternalAuth filter but ReferenceGrant does not name it: $ns" grant "$ns"
  fi
done < "$work/filter-ns.txt"

# --- baseline: zero NEW failures, and no stale entries ---------------------------------------------
BASELINE="$REPO_ROOT/tests/scripts/identity-plane-coverage.baseline"
: > "$work/baseline.tsv"
if [ -f "$BASELINE" ]; then
  awk -F'\t' '!/^#/ && NF >= 2 { printf "%s\t%s\n", $1, $2 }' "$BASELINE" | sort -u > "$work/baseline.tsv"
fi

sort -u "$work/found.tsv" > "$work/found-sorted.tsv"
NEW_COUNT="$(comm -23 "$work/found-sorted.tsv" "$work/baseline.tsv" | wc -l | tr -d ' ')"
STALE_COUNT="$(comm -13 "$work/found-sorted.tsv" "$work/baseline.tsv" | wc -l | tr -d ' ')"
BASELINED="$(comm -12 "$work/found-sorted.tsv" "$work/baseline.tsv" | wc -l | tr -d ' ')"

if [ "$NEW_COUNT" -gt 0 ]; then
  echo
  echo "NEW failures not accepted in the baseline:"
  comm -23 "$work/found-sorted.tsv" "$work/baseline.tsv" | awk -F'\t' '{ printf "  %s  %s\n", $1, $2 }'
fi
if [ "$STALE_COUNT" -gt 0 ]; then
  echo
  echo "STALE baseline entries (no longer failing) — delete them:"
  comm -13 "$work/found-sorted.tsv" "$work/baseline.tsv" | awk -F'\t' '{ printf "  %s  %s\n", $1, $2 }'
fi

echo
echo "identity-plane coverage: PASS $PASS | FAIL $FAIL | baselined $BASELINED | NEW $NEW_COUNT | STALE $STALE_COUNT"
[ "$NEW_COUNT" -eq 0 ] && [ "$STALE_COUNT" -eq 0 ] || exit 1
