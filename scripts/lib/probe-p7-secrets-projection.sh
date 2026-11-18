#!/usr/bin/env bash
# probe-p7-secrets-projection.sh — the behavioural half of the `P7 secrets`
# probe in scripts/check-testing-contract.sh, run on a DECLARED k3d lane.
#
# WHAT IT PROVES (one PASS/FAIL line per step, one line per object)
#   P7.1 target     the kubeconfig's current context is a disposable lane
#                   (`k3d-*`); anything else is refused before a single read
#   P7.2 operator   the External Secrets CRD is served by the lane
#   P7.3 declared   the ExternalSecret objects the repo declares under its
#                   reconciled roots (the Flux `spec.path` roots in
#                   clusters/*/) — the subject of this probe
#   P7.4 store      each ClusterSecretStore those objects reference is
#                   Ready=True (ESO validated the provider: OpenBao answers)
#   P7.5 projection each declared ExternalSecret exists in the lane AND reaches
#                   Ready=True within the bounded wait — the store served the
#                   payload and ESO projected it into a Secret
#   (INFO)          lane objects that are NOT in the declared set, reported by
#                   name only, never counted as a pass or a failure
#
# WHAT A PASS DOES NOT PROVE — read this before quoting it
#   * That the projected payload is the CORRECT business value. This probe
#     never reads a Secret: `Ready=True` means the remote path resolved, the
#     declared properties were found and the target Secret was written — not
#     that the password inside it opens the service it is for. Business
#     correctness is a human ceremony (docs/conventions/
#     external-secrets-contract.md), and it is the one thing a
#     conformance probe must not claim.
#   * That a green today stays green. ESO refreshes on `refreshInterval`; a
#     payload deleted in OpenBao after this run shows up as the NEXT failed
#     refresh, not as a red from this probe.
#   * That the live cluster projects them. This is the lane's answer; the live
#     cluster has its own OpenBao, its own ESO and its own payloads.
#   * Anything about the two ESOs the repo documents as intentionally un-synced
#     until a human adopts the app-minted key (apps/media/base/security/
#     external-secret.yaml and apps/media/qbittorrent/base/security/
#     external-secret.yaml say so in their own comments). A declared object
#     that is un-synced BY DESIGN still fails this probe, and that is the
#     honest reading: "every declared ExternalSecret is Ready" is the claim.
#
# NO SECRET VALUES, EVER
#   This script reads only names, `status.conditions[].status` and
#   `status.conditions[].reason`. It never asks for a Secret, never asks for
#   `.data`/`.stringData`, and never renders a payload. If a reason is shown,
#   it is ESO's reason string (`SecretSyncedError`, ...), which names the
#   failure class, not the material.
#
# SAFETY
#   Read-only against the cluster: no create, apply, patch or delete, and no
#   teardown — the lane owns its own lifecycle (mise run k3d:down). The target
#   is still DECLARED as a lane and handed to the shared guard
#   scripts/cluster-target-guard.sh, which refuses any context whose name does
#   not start with `k3d-` and never falls back to a default kubeconfig. Reading
#   the live cluster with this probe would answer a different question (live
#   payload state) and would quietly turn a pre-merge signal into a post-merge
#   one.
#
# BUDGET
#   The readiness wait is bounded at PROBE_P7_WAIT=120 s; the whole run stays
#   under ~180 s including the reads before it. A bounded wait is the point:
#   "not Ready yet" and "will never be Ready" are the same FAIL line, and a
#   probe that waits forever is a hang, not evidence.
#
# USAGE
#   K3D_KUBECONFIG=<lane file> scripts/lib/probe-p7-secrets-projection.sh
#
# Requires: kubectl, jq, yq (pinned in mise.toml; the static half of this probe
# already requires all three through scripts/validate-secrets-contract.sh).
#
# EXIT
#   0  every declared ExternalSecret (and every store it references) is Ready
#   1  at least one declared object is missing or not Ready (the FAIL line
#      names it and shows ESO's own reason)
#   3  usage/environment error: no lane, refused context, missing tool, no
#      External Secrets CRD in the lane, or an empty declared set (a probe with
#      nothing to evaluate must not report a vacuous pass)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROOT="$(cd "${SCRIPTS_DIR}/.." && pwd)"
cd "$ROOT" || { printf 'probe-p7-secrets-projection: cannot enter repo root %s\n' "$ROOT" >&2; exit 3; }

PROBE_P7_WAIT=120
POLL_INTERVAL=5

KUBECTL="${PROBE_KUBECTL:-kubectl}"
ES_CRD="externalsecrets.external-secrets.io"
CSS_CRD="clustersecretstores.external-secrets.io"

err() { printf 'probe-p7-secrets-projection: %s\n' "$*" >&2; }
step_pass() { printf 'PASS %s\n' "$1"; }
step_fail() { printf 'FAIL %s\n' "$1"; }

# ------------------------------------------------------------------ preconditions
for tool in "$KUBECTL" jq yq; do
  command -v "$tool" >/dev/null 2>&1 || { err "missing required tool: ${tool}"; exit 3; }
done

# ---- P7.1 target guard: read-only or not, the target is declared ------------
KCFG="$("${SCRIPTS_DIR}/cluster-target-guard.sh" --expect lane --print-kubeconfig)" || exit 3
export KUBECONFIG="$KCFG"
CTX="$("${KUBECTL}" config current-context 2>/dev/null || true)"
[ -n "$CTX" ] || { err "could not re-read the current context from ${KCFG}"; exit 3; }
step_pass "P7 secrets 1/5 target — lane context '${CTX}' accepted by scripts/cluster-target-guard.sh (kubeconfig ${KCFG})"

# ---- P7.2 the operator the assertion depends on -----------------------------
if ! CRD_SPEC="$("${KUBECTL}" get crd "$ES_CRD" -o jsonpath='{.spec.group}{"/"}{.spec.names.kind}' 2>&1)"; then
  step_fail "P7 secrets 2/5 operator — the lane does not serve ${ES_CRD} — no External Secrets Operator is installed, so there is nothing to evaluate and this is NOT a pass (${CRD_SPEC})"
  exit 3
fi
step_pass "P7 secrets 2/5 operator — the lane serves ${ES_CRD} (${CRD_SPEC})"

# ---- P7.3 the declared set: what the repo reconciles -------------------------
# The roots are the Flux Kustomization `spec.path` values of this repo's cluster
# entrypoints — the same objects the lane reconciles. Enumerating the repo (not
# the cluster) is deliberate: a declared object that never reached the lane is
# exactly the failure this probe must catch, and an empty live list must not
# look like a green.
ROOTS=()
while IFS= read -r path; do
  [ -n "$path" ] || continue
  path="${path#./}"
  [ -d "$path" ] || continue
  case " ${ROOTS[*]-} " in
    *" ${path} "*) ;;
    *) ROOTS+=("$path") ;;
  esac
done < <(
  find clusters -maxdepth 2 -type f -name '*.yaml' -print0 \
    | xargs -0 -r -n1 yq -r 'select(.kind == "Kustomization") | .spec.path // ""' 2>/dev/null \
    | sort -u
)

if [ "${#ROOTS[@]}" -eq 0 ]; then
  err "no reconciled root found: no 'Kustomization' with spec.path under clusters/ — cannot enumerate the declared ExternalSecrets"
  exit 3
fi

DECL_NAME=()
DECL_STORE=()
DECL_KEY=()
while IFS=$'\t' read -r name ns store_kind store_name; do
  [ -n "$name" ] || continue
  # Only ClusterSecretStore is used by this repo, but a SecretStore reference
  # must not be silently re-labelled as one: it is a different, namespaced
  # object. Report what the reference says and let P7.4 fail it honestly.
  if [ "$store_kind" != "ClusterSecretStore" ]; then
    store_name="${store_kind}/${store_name}"
  fi
  DECL_NAME+=("$name")
  DECL_STORE+=("$store_name")
  DECL_KEY+=("${ns}/${name}")
done < <(
  while IFS= read -r root; do
    find "$root" -type f -name '*.yaml' -print0
  done < <(printf '%s\n' "${ROOTS[@]}") \
    | xargs -0 -r grep -l -E '^kind: ExternalSecret$' 2>/dev/null \
    | sort -u \
    | xargs -r -d '\n' -n1 yq -r 'select(.kind == "ExternalSecret")
        | [.metadata.name, (.metadata.namespace // ""),
           (.spec.secretStoreRef.kind // "SecretStore"),
           (.spec.secretStoreRef.name // "")] | @tsv' 2>/dev/null
)

if [ "${#DECL_NAME[@]}" -eq 0 ]; then
  err "the reconciled roots declare no ExternalSecret at all (${ROOTS[*]}) — an empty declared set is a broken enumeration, not a pass"
  exit 3
fi

printf 'PASS P7 secrets 3/5 declared — %d ExternalSecret object(s) under %d reconciled root(s) (%s)\n' \
  "${#DECL_NAME[@]}" "${#ROOTS[@]}" "$(printf './%s, ' "${ROOTS[@]}" | sed 's/, $//')"

# Store names, one line each, in declaration order (deduplicated).
STORE_NAMES=()
for store in "${DECL_STORE[@]}"; do
  [ -n "$store" ] || continue
  case " ${STORE_NAMES[*]} " in
    *" ${store} "*) ;;
    *) STORE_NAMES+=("$store") ;;
  esac
done

# ---- live state, per object, by NAME and READY CONDITION only ---------------
declare -A ES_STATE=()
declare -A ES_REASON=()
declare -A STORE_STATE=()
declare -A STORE_REASON=()
LIVE_KEYS=""

snapshot_live() {
  local es_json css_json key state reason
  ES_STATE=()
  ES_REASON=()
  STORE_STATE=()
  STORE_REASON=()
  LIVE_KEYS=""

  if ! es_json="$("${KUBECTL}" get "$ES_CRD" --all-namespaces -o json 2>/dev/null)"; then
    return 1
  fi
  LIVE_KEYS="$(jq -r '.items[] | .metadata.namespace + "/" + .metadata.name' <<<"$es_json" | sort)"
  while IFS=$'\t' read -r key state reason; do
    [ -n "$key" ] || continue
    ES_STATE["$key"]="$state"
    ES_REASON["$key"]="$reason"
  done < <(
    jq -r '.items[]
      | [ (.metadata.namespace + "/" + .metadata.name),
          (([.status.conditions // [] | .[] | select(.type == "Ready") | .status] | .[0]) // "Unknown"),
          (([.status.conditions // [] | .[] | select(.type == "Ready") | .reason] | .[0]) // "-")
        ] | @tsv' <<<"$es_json"
  )

  if ! css_json="$("${KUBECTL}" get "$CSS_CRD" -o json 2>/dev/null)"; then
    return 1
  fi
  while IFS=$'\t' read -r key state reason; do
    [ -n "$key" ] || continue
    STORE_STATE["$key"]="$state"
    STORE_REASON["$key"]="$reason"
  done < <(
    jq -r '.items[]
      | [ .metadata.name,
          (([.status.conditions // [] | .[] | select(.type == "Ready") | .status] | .[0]) // "Unknown"),
          (([.status.conditions // [] | .[] | select(.type == "Ready") | .reason] | .[0]) // "-")
        ] | @tsv' <<<"$css_json"
  )
  return 0
}

all_ready() {
  local key store
  for key in "${DECL_KEY[@]}"; do
    [ "${ES_STATE[$key]:-Missing}" = "True" ] || return 1
  done
  for store in "${STORE_NAMES[@]}"; do
    [ "${STORE_STATE[$store]:-Missing}" = "True" ] || return 1
  done
  return 0
}

WAIT_START="$(date +%s)"
if ! snapshot_live; then
  step_fail "P7 secrets 3/5 declared — ${ES_CRD} is served but its objects cannot be listed in the lane — the read failed, nothing is proven"
  exit 1
fi

while :; do
  if all_ready; then
    break
  fi
  NOW="$(date +%s)"
  if [ $(( NOW - WAIT_START )) -ge "$PROBE_P7_WAIT" ]; then
    break
  fi
  sleep "$POLL_INTERVAL"
  if ! snapshot_live; then
    step_fail "P7 secrets 5/5 projection — listing ${ES_CRD} failed after $(( $(date +%s) - WAIT_START ))s in the lane — the wait ended without evidence"
    exit 1
  fi
done
ELAPSED=$(( $(date +%s) - WAIT_START ))

# ---- P7.4 the stores the declared objects depend on ------------------------
STORE_FAILS=0
for store in "${STORE_NAMES[@]}"; do
  state="${STORE_STATE[$store]:-Missing}"
  reason="${STORE_REASON[$store]:--}"
  if [ "$state" = "True" ]; then
    step_pass "P7 secrets 4/5 store — ClusterSecretStore/${store} Ready=True"
  elif [ "$state" = "Missing" ]; then
    step_fail "P7 secrets 4/5 store — ClusterSecretStore/${store} is not in the lane — the objects that reference it cannot project anything (waited ${ELAPSED}s)"
    STORE_FAILS=$(( STORE_FAILS + 1 ))
  else
    step_fail "P7 secrets 4/5 store — ClusterSecretStore/${store} not Ready: status=${state} reason=${reason} (waited ${ELAPSED}s) — OpenBao was not validated, so no projection below can succeed"
    STORE_FAILS=$(( STORE_FAILS + 1 ))
  fi
done

# ---- P7.5 per-object projection -------------------------------------------
READY=0
ES_FAILS=0
for key in "${DECL_KEY[@]}"; do
  state="${ES_STATE[$key]:-Missing}"
  reason="${ES_REASON[$key]:--}"
  if [ "$state" = "True" ]; then
    step_pass "P7 secrets 5/5 projection — ${key} Ready=True"
    READY=$(( READY + 1 ))
  elif [ "${key#/}" != "$key" ]; then
    step_fail "P7 secrets 5/5 projection — ${key#/} declares no metadata.namespace (it inherits one from a kustomize pin) and this script will not guess one — cannot be checked, which is not a pass"
    ES_FAILS=$(( ES_FAILS + 1 ))
  elif [ "$state" = "Missing" ]; then
    step_fail "P7 secrets 5/5 projection — ${key} is declared under a reconciled root but is not in the lane — it was never applied (waited ${ELAPSED}s)"
    ES_FAILS=$(( ES_FAILS + 1 ))
  else
    step_fail "P7 secrets 5/5 projection — ${key} not Ready: status=${state} reason=${reason} (waited ${ELAPSED}s)"
    ES_FAILS=$(( ES_FAILS + 1 ))
  fi
done

# ---- (INFO) lane objects outside the declared set --------------------------
UNDECLARED=()
for key in $LIVE_KEYS; do
  found=0
  for decl in "${DECL_KEY[@]}"; do
    if [ "$key" = "$decl" ]; then found=1; break; fi
  done
  [ "$found" -eq 1 ] || UNDECLARED+=("$key")
done
if [ "${#UNDECLARED[@]}" -gt 0 ]; then
  printf 'INFO P7 secrets — undeclared: %d ExternalSecret object(s) in the lane are not declared under a reconciled root: %s\n' \
    "${#UNDECLARED[@]}" "$(printf '%s, ' "${UNDECLARED[@]}" | sed 's/, $//')"
fi

# ---- verdict ---------------------------------------------------------------
TOTAL_FAILS=$(( STORE_FAILS + ES_FAILS ))
printf '\n'
if [ "$TOTAL_FAILS" -gt 0 ]; then
  printf 'FAIL P7 secrets — %d of %d declared ExternalSecret(s) Ready; %d object(s) not Ready or absent after %ss. No Secret value was read.\n' \
    "$READY" "${#DECL_NAME[@]}" "$TOTAL_FAILS" "$ELAPSED"
  exit 1
fi
printf 'PASS P7 secrets — %d/%d declared ExternalSecret(s) Ready=True in the lane, every referenced store Ready; no Secret value was read.\n' \
  "$READY" "${#DECL_NAME[@]}"
echo "    NOT MEASURED: whether the projected payload is the correct business value (a human adoption ceremony), and whether a green today survives ESO's next refresh."
exit 0
