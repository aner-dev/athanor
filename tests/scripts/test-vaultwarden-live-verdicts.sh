#!/usr/bin/env bash
# Read-only, deterministic verdicts for the merged Vaultwarden workload.
#
# Contract: odd/tasks/vaultwarden-verify-harness.md T3 (S2, S5, S7). Registered
# in docs/conventions/verifier-registry.md as `behavioral` + lane-local SIGNAL;
# it is never wired into `testing:contract` (that runner fixes seven probes).
#
# Eight probes, one line each:
#   eso-ready          ExternalSecret vaultwarden-admin Ready=True
#   secret-exists      Secret vaultwarden-admin exists (-o name only)
#   pod-ready          labelled pod Running and Ready=True
#   helmrelease-ready  HelmRelease vaultwarden Ready=True
#   httproute-status   hostname present, Accepted=True and ResolvedRefs=True
#   dns-a              A record 192.168.100.241
#   edge-anonymous-302 anonymous GET https://host/ -> 302 (code only)
#   native-api-401     in-pod GET /api/accounts/revision-date -> 401
#
# Exit codes: 0 all PASS | 1 at least one measured FAIL | 2 at least one
# UNAVAILABLE (tool or kubeconfig/current-context missing) and no FAIL.
# A measured FAIL dominates UNAVAILABLE in the exit code, but both are printed.
#
# Read-only by construction: only `kubectl get`, `kubectl config current-context`,
# `kubectl exec <existing-pod> -- curl ... -o /dev/null`, `dig +short`, and an
# anonymous `curl -o /dev/null`. No apply/patch, no port-forward, no pod creation,
# no secret keys or values, no value printing. Every external command is bounded
# by `timeout`. The in-pod probe reuses the Ready pod found by pod-ready; it does
# not start a throwaway pod.

set -uo pipefail

NAMESPACE='vaultwarden'
ESO_NAME='vaultwarden-admin'
SECRET_NAME='vaultwarden-admin'
HELMRELEASE_NAME='vaultwarden'
ROUTE_NAME='vaultwarden'
HOST='vaultwarden.athanor.local'
DNS_A='192.168.100.241'
POD_LABEL='app.kubernetes.io/name=vaultwarden'
TIMEOUT_SECONDS='20'

PASS_COUNT=0
FAIL_COUNT=0
UNAVAILABLE_COUNT=0
PROBE_COUNT=8

report() { # <id> <PASS|FAIL|UNAVAILABLE> <detail>
  local id="$1" status="$2" detail="$3"
  printf '%s %s: %s\n' "$status" "$id" "$detail"
  case "$status" in
    PASS)         PASS_COUNT=$((PASS_COUNT + 1)) ;;
    FAIL)         FAIL_COUNT=$((FAIL_COUNT + 1)) ;;
    UNAVAILABLE)  UNAVAILABLE_COUNT=$((UNAVAILABLE_COUNT + 1)) ;;
  esac
}

bounded() { timeout "$TIMEOUT_SECONDS" "$@"; }

have_timeout=0
have_kubectl=0
have_dig=0
have_curl=0
have_context=0
command -v timeout >/dev/null 2>&1 && have_timeout=1
command -v kubectl >/dev/null 2>&1 && have_kubectl=1
command -v dig >/dev/null 2>&1 && have_dig=1
command -v curl >/dev/null 2>&1 && have_curl=1

if [ "$have_timeout" -eq 1 ] && [ "$have_kubectl" -eq 1 ]; then
  bounded kubectl config current-context >/dev/null 2>&1 && have_context=1
fi

gate_kubectl() { # <id>
  if [ "$have_timeout" -eq 0 ]; then
    report "$1" UNAVAILABLE 'required tool missing: timeout'
    return 1
  fi
  if [ "$have_kubectl" -eq 0 ]; then
    report "$1" UNAVAILABLE 'required tool missing: kubectl'
    return 1
  fi
  if [ "$have_context" -eq 0 ]; then
    report "$1" UNAVAILABLE 'kubectl has no current-context (kubeconfig/context missing)'
    return 1
  fi
  return 0
}

gate_tool() { # <id> <0|1 flag> <tool>
  if [ "$have_timeout" -eq 0 ]; then
    report "$1" UNAVAILABLE 'required tool missing: timeout'
    return 1
  fi
  if [ "$2" -eq 0 ]; then
    report "$1" UNAVAILABLE "required tool missing: $3"
    return 1
  fi
  return 0
}

all_true() { # every condition token reported by a status projection is True
  local value="$1" token count=0
  [ -n "$value" ] || return 1
  for token in $value; do
    count=$((count + 1))
    [ "$token" = 'True' ] || return 1
  done
  [ "$count" -gt 0 ]
}

# --- 1. ESO Ready condition --------------------------------------------------
if gate_kubectl eso-ready; then
  eso_status="$(bounded kubectl -n "$NAMESPACE" get externalsecret "$ESO_NAME" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)"
  eso_rc=$?
  if [ "$eso_rc" -ne 0 ]; then
    report eso-ready FAIL "kubectl get externalsecret failed (rc=${eso_rc})"
  elif [ "$eso_status" = 'True' ]; then
    report eso-ready PASS 'ExternalSecret vaultwarden-admin Ready=True'
  else
    report eso-ready FAIL "expected Ready=True, observed '${eso_status:-no output}'"
  fi
fi

# --- 2. Secret exists, name only --------------------------------------------
if gate_kubectl secret-exists; then
  secret_name="$(bounded kubectl -n "$NAMESPACE" get secret "$SECRET_NAME" -o name 2>/dev/null)"
  secret_rc=$?
  if [ "$secret_rc" -ne 0 ]; then
    report secret-exists FAIL "kubectl get secret -o name failed (rc=${secret_rc})"
  elif [ "$secret_name" = "secret/${SECRET_NAME}" ]; then
    report secret-exists PASS 'secret/vaultwarden-admin exists (name only; no keys/values read)'
  else
    report secret-exists FAIL "expected -o name 'secret/${SECRET_NAME}'"
  fi
fi

# --- 3. Labelled pod Running and Ready --------------------------------------
ready_pod=''
if gate_kubectl pod-ready; then
  pods="$(bounded kubectl -n "$NAMESPACE" get pods -l "$POD_LABEL" -o name 2>/dev/null)"
  pods_rc=$?
  if [ "$pods_rc" -ne 0 ]; then
    report pod-ready FAIL "kubectl get pods -l ${POD_LABEL} failed (rc=${pods_rc})"
  else
    # Pod names are single tokens; word splitting here is intentional.
    for pod in $pods; do
      case "$pod" in pod/*) ;; *) continue ;; esac
      state="$(bounded kubectl -n "$NAMESPACE" get "$pod" \
        -o jsonpath='{.status.phase}|{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" || continue
      if [ "$state" = 'Running|True' ]; then
        ready_pod="$pod"
        break
      fi
    done
    if [ -n "$ready_pod" ]; then
      report pod-ready PASS "${ready_pod} is Running and Ready=True"
    else
      report pod-ready FAIL "no pod labelled ${POD_LABEL} was Running and Ready=True"
    fi
  fi
fi

# --- 4. HelmRelease Ready ---------------------------------------------------
if gate_kubectl helmrelease-ready; then
  hr_status="$(bounded kubectl -n "$NAMESPACE" get helmrelease "$HELMRELEASE_NAME" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)"
  hr_rc=$?
  if [ "$hr_rc" -ne 0 ]; then
    report helmrelease-ready FAIL "kubectl get helmrelease failed (rc=${hr_rc})"
  elif [ "$hr_status" = 'True' ]; then
    report helmrelease-ready PASS 'HelmRelease vaultwarden Ready=True'
  else
    report helmrelease-ready FAIL "expected Ready=True, observed '${hr_status:-no output}'"
  fi
fi

# --- 5. HTTPRoute host + Accepted + ResolvedRefs ----------------------------
if gate_kubectl httproute-status; then
  route_hosts="$(bounded kubectl -n "$NAMESPACE" get httproute "$ROUTE_NAME" \
    -o jsonpath='{.spec.hostnames[*]}' 2>/dev/null)"
  hosts_rc=$?
  accepted="$(bounded kubectl -n "$NAMESPACE" get httproute "$ROUTE_NAME" \
    -o jsonpath='{.status.parents[*].conditions[?(@.type=="Accepted")].status}' 2>/dev/null)"
  accepted_rc=$?
  resolved="$(bounded kubectl -n "$NAMESPACE" get httproute "$ROUTE_NAME" \
    -o jsonpath='{.status.parents[*].conditions[?(@.type=="ResolvedRefs")].status}' 2>/dev/null)"
  resolved_rc=$?

  if [ "$hosts_rc" -ne 0 ] || [ "$accepted_rc" -ne 0 ] || [ "$resolved_rc" -ne 0 ]; then
    report httproute-status FAIL "kubectl get httproute failed (hosts=${hosts_rc} accepted=${accepted_rc} resolved=${resolved_rc})"
  else
    host_found=0
    for host in $route_hosts; do
      [ "$host" = "$HOST" ] && host_found=1
    done
    if [ "$host_found" -eq 1 ] && all_true "$accepted" && all_true "$resolved"; then
      report httproute-status PASS "${HOST} present; Accepted=True and ResolvedRefs=True"
    else
      report httproute-status FAIL "expected ${HOST} with Accepted=True/ResolvedRefs=True; observed hosts='${route_hosts:-none}' accepted='${accepted:-none}' resolved='${resolved:-none}'"
    fi
  fi
fi

# --- 6. DNS A record --------------------------------------------------------
if gate_tool dns-a "$have_dig" dig; then
  answers="$(bounded dig +short +tries=1 +time=5 "$HOST" A 2>/dev/null)"
  dig_rc=$?
  if [ "$dig_rc" -ne 0 ]; then
    report dns-a FAIL "dig failed (rc=${dig_rc})"
  else
    dns_found=0
    while IFS= read -r answer; do
      [ "$answer" = "$DNS_A" ] && dns_found=1
    done <<< "$answers"
    if [ "$dns_found" -eq 1 ]; then
      report dns-a PASS "A record ${DNS_A} present for ${HOST}"
    else
      report dns-a FAIL "expected A ${DNS_A}, observed '${answers:-no output}'"
    fi
  fi
fi

# --- 7. Anonymous edge GET --------------------------------------------------
if gate_tool edge-anonymous-302 "$have_curl" curl; then
  edge_code="$(bounded curl -sk --max-time 20 -o /dev/null -w '%{http_code}' "https://${HOST}/" 2>/dev/null)"
  edge_rc=$?
  if [ "$edge_rc" -ne 0 ]; then
    report edge-anonymous-302 FAIL "anonymous curl failed (rc=${edge_rc})"
  elif [ "${edge_code:0:3}" = '302' ]; then
    report edge-anonymous-302 PASS 'anonymous edge GET returned 302 (code only; Location not captured)'
  else
    report edge-anonymous-302 FAIL "expected 302, observed '${edge_code:0:3}'"
  fi
fi

# --- 8. In-pod native API GET (replaces the planned port-forward) -----------
if gate_kubectl native-api-401; then
  if [ -z "$ready_pod" ]; then
    report native-api-401 FAIL 'no Running/Ready pod from pod-ready to exec in'
  else
    api_code="$(bounded kubectl -n "$NAMESPACE" exec "$ready_pod" -- \
      curl -sS -o /dev/null -w '%{http_code}' --max-time 10 \
      'http://127.0.0.1:8080/api/accounts/revision-date' 2>/dev/null)"
    api_rc=$?
    if [ "$api_rc" -ne 0 ]; then
      report native-api-401 FAIL "kubectl exec native API probe failed (rc=${api_rc})"
    elif [ "${api_code:0:3}" = '401' ]; then
      report native-api-401 PASS "in-pod GET /api/accounts/revision-date returned 401 on ${ready_pod}"
    else
      report native-api-401 FAIL "expected 401, observed '${api_code:0:3}'"
    fi
  fi
fi

printf 'summary: PASS=%d FAIL=%d UNAVAILABLE=%d (%d probes)\n' \
  "$PASS_COUNT" "$FAIL_COUNT" "$UNAVAILABLE_COUNT" "$PROBE_COUNT"

if [ "$FAIL_COUNT" -gt 0 ]; then
  exit 1
fi
if [ "$UNAVAILABLE_COUNT" -gt 0 ]; then
  exit 2
fi
exit 0
