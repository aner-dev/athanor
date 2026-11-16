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
#   1. every internal route hostname has a contract row
#   2. every contract row still corresponds to a route (no stale rows)
#   3. every `edge` row has a complete ExternalAuth filter (except the IdP itself)
#   4. every `two-factor` / `bypass` row has a matching access_control rule
#
# Exit: 0 when all pass, 1 when any fails.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
while [ $# -gt 0 ]; do
  case "$1" in
    --repo-root) REPO_ROOT="$2"; shift 2 ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

CONTRACT="$REPO_ROOT/docs/conventions/identity-plane-coverage.md"
AUTHELIA_VALUES="$REPO_ROOT/apps/authelia/base/helm-release.yaml"
IDP_HOST="auth.athanor.local"

for f in "$CONTRACT" "$AUTHELIA_VALUES"; do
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
awk -F'|' '
  /^\| *hostname *\|/ { intable = 1; next }
  intable && /^\|[- :|]+\|? *$/ { next }
  intable && /^\|/ {
    host = $2; cls = $3; pol = $4;
    gsub(/[`*]/, "", host); gsub(/[`*]/, "", cls); gsub(/[`*]/, "", pol);
    gsub(/[[:space:]]+$/, "", host); gsub(/^[[:space:]]+/, "", host);
    gsub(/[[:space:]]+$/, "", cls); gsub(/^[[:space:]]+/, "", cls);
    gsub(/[[:space:]]+$/, "", pol); gsub(/^[[:space:]]+/, "", pol);
    if (host != "") printf "%s\t%s\t%s\n", host, cls, pol;
    next
  }
  intable && !/^\|/ { intable = 0 }
' "$CONTRACT" > "$work/contract.tsv"

if [ ! -s "$work/contract.tsv" ]; then
  echo "FAIL could not parse the census table from the contract" >&2
  exit 1
fi

# --- routes: hostname, file, and whether the serving rule carries a complete filter ---------------
route_files="$(grep -rl --include='*.yaml' -E '^kind: *HTTPRoute' "$REPO_ROOT/apps" "$REPO_ROOT/infrastructure" 2>/dev/null || true)"
: > "$work/routes.tsv"
for f in $route_files; do
  rel="${f#"$REPO_ROOT"/}"
  hosts="$(yq -r 'select(.kind == "HTTPRoute") | .spec.hostnames[]?' "$f" 2>/dev/null)"
  [ -n "$hosts" ] || continue
  while IFS= read -r doc; do
    [ -n "$doc" ] || continue
    printf '%s' "$doc" | jq -r '
      select(.kind == "HTTPRoute")
      | .spec.hostnames[]? as $h
      | ([.spec.rules[]? | .filters[]? | select(.type == "ExternalAuth")] | length) as $any
      | ([.spec.rules[]? | .filters[]?
          | select(.type == "ExternalAuth"
              and .externalAuth.backendRef.name == "authelia-authelia"
              and ((.externalAuth.backendRef.port | tostring) == "9091")
              and (.externalAuth.backendRef.namespace // "authelia") == "authelia"
              and .externalAuth.http.path == "/api/authz/ext-authz/")] | length) as $ok
      | "\($h)\t\(if $any == 0 then "no-filter" elif $ok > 0 then "auth" else "filter-incomplete" end)"
    ' 2>/dev/null | while IFS=$'\t' read -r h st; do
      [ -n "$h" ] || continue
      printf '%s\t%s\t%s\n' "$h" "$rel" "$st" >> "$work/routes.tsv"
    done
  done <<< "$(yq -o=json -I0 '.' "$f" 2>/dev/null)"
 done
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

# --- check 1: every internal route host has a contract row ----------------------------------------
while IFS= read -r host; do
  [ -n "$host" ] || continue
  case "$host" in
    *.athanor.local) ;;
    *) continue ;;
  esac
  grep -qxF "$host" "$work/contract-hosts.txt" || fail "route host not in the contract: $host" gate "$host"
done < "$work/route-hosts.txt"

# --- check 2: no stale contract rows ---------------------------------------------------------------
# Only classes that claim Authelia enforcement are checked: a route may legitimately be generated by
# a chart from values, so `app-login` / `bypass` / `public` rows are not derived from route files.
while IFS=$'\t' read -r host cls pol; do
  [ -n "$host" ] || continue
  [ "$host" = "$IDP_HOST" ] && continue
  case "$cls" in edge|oidc) ;; *) continue ;; esac
  grep -qxF "$host" "$work/route-hosts.txt" || fail "contract row has no route (stale): $host"
done < "$work/contract.tsv"

# --- check 3: `edge` rows carry a complete filter ---------------------------------------------------
while IFS=$'\t' read -r host cls pol; do
  [ "$cls" = "edge" ] || continue
  [ "$host" = "$IDP_HOST" ] && continue
  line="$(awk -F'\t' -v h="$host" '$1 == h { print; exit }' "$work/routes.tsv")"
  if [ -z "$line" ]; then
    fail "edge row has no route: $host" attach "$host"
    continue
  fi
  state="$(printf '%s' "$line" | cut -f3)"
  case "$state" in
    auth) pass "edge row is gated: $host" ;;
    no-filter) fail "edge row is not gated (no ExternalAuth filter): $host" attach "$host" ;;
    *) fail "edge row filter is incomplete ($state): $host" attach "$host" ;;
  esac
done < "$work/contract.tsv"

# --- check 4: `two-factor` / `bypass` rows have an access_control rule -------------------------------
while IFS=$'\t' read -r host cls pol; do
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

# --- baseline: zero NEW failures, and no stale entries ---------------------------------------------
BASELINE="$REPO_ROOT/tests/scripts/identity-plane-coverage.baseline"
: > "$work/baseline.tsv"
if [ -f "$BASELINE" ]; then
  awk -F'\t' '!/^#/ && NF >= 2 { printf "%s\t%s\n", $1, $2 }' "$BASELINE" > "$work/baseline.tsv"
fi

sort -u "$work/found.tsv" > "$work/found-sorted.tsv"
NEW_COUNT="$(comm -23 "$work/found-sorted.tsv" "$work/baseline.tsv" | wc -l | tr -d ' ')"
STALE_COUNT="$(comm -13 "$work/found-sorted.tsv" "$work/baseline.tsv" | wc -l | tr -d ' ')"
BASELINED="$(comm -12 "$work/found-sorted.tsv" "$work/baseline.tsv" | wc -l | tr -d ' ')"

if [ "$NEW_COUNT" -gt 0 ]; then
  echo
  echo "NEW failures not accepted in the baseline:"
  comm -23 "$work/found-sorted.tsv" "$work/baseline.tsv" | awk -F'\t' '{ printf "  %s  %s\n", $2, $1 }'
fi
if [ "$STALE_COUNT" -gt 0 ]; then
  echo
  echo "STALE baseline entries (no longer failing) — delete them:"
  comm -13 "$work/found-sorted.tsv" "$work/baseline.tsv" | awk -F'\t' '{ printf "  %s  %s\n", $2, $1 }'
fi

echo
echo "identity-plane coverage: PASS $PASS | FAIL $FAIL | baselined $BASELINED | NEW $NEW_COUNT | STALE $STALE_COUNT"
[ "$NEW_COUNT" -eq 0 ] && [ "$STALE_COUNT" -eq 0 ] || exit 1
