#!/usr/bin/env bash
#
# zero-trust-smoke.sh — lightweight zero-trust behavior matrix (post-reconcile).
#
# WHAT: Proves the cluster BEHAVES zero-trust AFTER Flux reconciles, using
#   ephemeral `nicolaka/netshoot` pods plus Hubble drop verdicts.
#
# WHY NOT L1-L4: L1-L4 (yamllint / kustomize build / kubeconform / server
#   dry-run — see docs/guides/testing-and-validation.md) proves manifests are
#   correct BEFORE Flux reconciles. This script proves behavior AFTER. Two
#   different questions, two different runtimes.
#
# WHY NOT cilium connectivity-check: the full `cilium connectivity-check.yaml`
#   suite is documented to break with ClusterwideNetworkPolicy default-deny
#   enabled (it assumes an open cluster). This matrix is the production
#   practice instead: a handful of targeted allow/deny probes.
#
# MATRIX (12 asserts, 9 ephemeral pods):
#   A. Global DNS (ccnp-global-dns-egress): nslookup ALLOWED in every ns.
#   B. Zero-trust default-deny: cross-ns curl to rustfs:9000 DENIED from
#      unlabeled (default) and s3-client-ns-but-unlabeled-pod (victoriametrics).
#   C. S3 contract (ccnp-rustfs-s3-access, dual conjunct ns s3-client AND pod
#      requires-s3, both directions, :9000/TCP): forgejo probe WITH the pod
#      label ALLOWED; same ns WITHOUT the pod label DENIED.
#   D. Observability gate (ccnp-vmagent-egress lane 1c + ns-only
#      ccnp-metrics-target-ingress, pinned ports): vmagent-identity probe
#      (app.kubernetes.io/name=vmagent in victoriametrics — test-only identity
#      borrow, see docs/conventions/netshoot-probe-standard.md) ALLOWED to
#      vmalert :8080, longhorn-backend :9500 (404 counts: L4 open, path is a
#      workload bug), vmsingle :8428; unlabeled default-ns probe DENIED to
#      longhorn :9500 (ingress still excludes non-vmagent sources).
#
# EXPECTED SIGNALS:
#   ALLOWED = command exit 0 (any HTTP response counts — even 4xx proves L4).
#   DENIED  = curl timeout / connection refused / policy drop (curl exit != 0,
#             typically 28 after `-m 5`; document the code you actually see).
#
# RUNBOOK:
#   Pre-reconcile gate (do NOT skip):
#     ./scripts/validate-kustomize.sh        # L2 gate: every Kustomization builds
#     ./scripts/validate-kubeconform.sh      # L3 gate: rendered objects valid
#   Observe only (this script never pushes or reconciles):
#     flux diff kustomization --path clusters/<entrypoint>   # what WOULD change
#   Post-reconcile: run THIS script twice (`--cycle 1`, `--cycle 2`) after
#   Flux reports the touched Kustomizations reconciled; both cycles must be
#   green. Baseline (pre-reconcile) output is informational only — FAILs there
#   record the gap this policy set closes, they do not block the commit of
#   this script itself.
#
# LIVE TOPOLOGY ASSUMPTIONS (re-verify if the matrix goes red):
#   - ns `default` carries NO athanor.io labels (deny-victim).
#   - ns `forgejo` carries athanor.io/s3-client=true AND real writer pods
#     (forgejo-db-*) carry athanor.io/requires-s3=true.
#   - ns `victoriametrics` carries athanor.io/s3-client=true but its pods do
#     NOT carry requires-s3 — so its probe proves the pod-level conjunct.
#   - svc `rustfs` in ns `rustfs` serves S3 on :9000/TCP.
#
set -euo pipefail

IMAGE="${IMAGE:-nicolaka/netshoot}"
KUBECTL_TIMEOUT="${KUBECTL_TIMEOUT:-180}"
CURL_MAX_TIME="${CURL_MAX_TIME:-5}"
S3_URL="${S3_URL:-http://rustfs.rustfs.svc.cluster.local:9000/minio/health/live}"
CYCLE="${1:-baseline}"
PASS=0
FAIL=0
FAILED_NAMES=()

# Cleanup trap: --rm normally deletes the probe pod, but a killed kubectl
# can leave it behind. Track the last pod and delete it on exit.
LAST_POD=""
LAST_NS=""
cleanup() {
  if [[ -n "${LAST_POD}" && -n "${LAST_NS}" ]]; then
    kubectl delete pod "${LAST_POD}" -n "${LAST_NS}" --ignore-not-found=true --wait=false >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

log()  { printf '[smoke] %s\n' "$*"; }
pass() { PASS=$((PASS + 1)); printf '[PASS] %s\n' "$*"; }
fail() {
  FAIL=$((FAIL + 1)); FAILED_NAMES+=("$1")
  printf '[FAIL] %s\n' "$*"
}

# JSON-encode argv for embedding in the --overrides patch (escapes \ and ").
json_arr() {
  local out='[' first=1 a
  for a in "$@"; do
    a="${a//\\/\\\\}"; a="${a//\"/\\\"}"
    if [[ ${first} -eq 1 ]]; then first=0; else out+=','; fi
    out+="\"${a}\""
  done
  out+=']'
  printf '%s' "${out}"
}

# run_probe <namespace> <pod-labels-or-empty> <overrides-or-empty> <command...>
# Runs one ephemeral netshoot pod, prints its stdout, returns its exit code.
# NOTE: <command> must be REAL container argv (nslookup, curl, ...). Shell
# functions from THIS script do not exist inside the probe container.
run_probe() {
  local ns="$1" labels="$2" overrides="$3"; shift 3
  local pod="zt-smoke-${ns}-$$"
  LAST_POD="${pod}"; LAST_NS="${ns}"
  local args=(run "${pod}" --rm -i --restart=Never "--image=${IMAGE}"
    -n "${ns}")
  if [[ -n "${labels}" ]]; then
    args+=(--labels="${labels}")
  fi
  if [[ -n "${overrides}" ]]; then
    # --overrides is a JSON MERGE patch: lists are REPLACED wholesale, so the
    # patch must restate the full container (name+image+command), not just
    # the securityContext delta. Container name of a
    # `kubectl run --restart=Never` pod IS the pod name.
    local patch="${overrides//__POD__/${pod}}"
    patch="${patch//__IMAGE__/${IMAGE}}"
    patch="${patch//__CMD__/$(json_arr "$@")}"
    args+=(--overrides="${patch}")
  fi
  # --command -- <argv> must come last: everything after `--` is the probe.
  args+=(--command -- "$@")
  # `timeout` bounds image-pull hangs; inner tools carry their own timeouts.
  # shellcheck disable=SC2086
  timeout "${KUBECTL_TIMEOUT}" kubectl "${args[@]}"
  local rc=$?
  LAST_POD=""; LAST_NS=""
  return "${rc}"
}

# assert_allow <name> <namespace> <labels> <overrides> <command...>
assert_allow() {
  local name="$1" ns="$2" labels="$3" overrides="$4"; shift 4
  local out rc
  if out="$(run_probe "${ns}" "${labels}" "${overrides}" "$@" 2>&1)"; then rc=0; else rc=$?; fi
  log "--- ${name} output ---"; printf '%s\n' "${out}" | tail -5; log "--- rc=${rc} ---"
  if [[ "${rc}" -eq 0 ]]; then
    pass "${name} (allowed as expected)"
  else
    fail "${name}" "(expected ALLOW, got DENIED rc=${rc})"
  fi
}

# assert_deny <name> <namespace> <labels> <overrides> <command...>
assert_deny() {
  local name="$1" ns="$2" labels="$3" overrides="$4"; shift 4
  local out rc
  if out="$(run_probe "${ns}" "${labels}" "${overrides}" "$@" 2>&1)"; then rc=0; else rc=$?; fi
  log "--- ${name} output ---"; printf '%s\n' "${out}" | tail -5; log "--- rc=${rc} ---"
  if [[ "${rc}" -ne 0 ]]; then
    pass "${name} (denied as expected, rc=${rc})"
  else
    fail "${name}" "(expected DENY, got ALLOWED)"
  fi
}

# Probe command shapes (kept as reference; main() builds real argv arrays
# from these tools because shell functions do not cross into the container).
#   DNS: nslookup kubernetes.default  (expect exit 0 everywhere)
#   S3:  curl -s -m "$CURL_MAX_TIME" -o /dev/null -w 'http=%{http_code}\n' "$S3_URL"

# Namespaces enforcing PodSecurity `restricted` (forgejo) reject the netshoot
# default (root, no seccomp). This strategic-merge patch makes the probe pod
# compliant; netshoot tools (nslookup, curl) run fine as UID 1000.
# __POD__ → probe pod name, __IMAGE__ → probe image, __CMD__ → probe argv.
# The containers[] entry restates name+image+command because --overrides
# replaces lists instead of merging them (a securityContext-only delta
# wipes the image and the pod is rejected as invalid).
PSS_RESTRICTED_OVERRIDES='{"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":1000,"seccompProfile":{"type":"RuntimeDefault"}},"containers":[{"name":"__POD__","image":"__IMAGE__","command":__CMD__,"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]},"runAsNonRoot":true,"runAsUser":1000,"seccompProfile":{"type":"RuntimeDefault"}}}]}}'

attach_hubble() {
  log "FAILURES detected — attaching Hubble DROPPED sample (last 5m):"
  kubectl -n kube-system exec ds/cilium -- \
    hubble observe --verdict DROPPED --since 5m 2>&1 | tail -30 || {
    log "WARNING: in-cluster hubble exec failed; fallback needs port-forward:"
    log "  kubectl -n kube-system port-forward ds/cilium 4245:4245 &"
    log "  hubble observe --verdict DROPPED --since 5m"
  }
}

main() {
  log "zero-trust smoke matrix — cycle: ${CYCLE} (image=${IMAGE})"

  # Real container argv (NOT shell functions — those do not exist in netshoot).
  local dns_cmd=(nslookup kubernetes.default)
  local s3_cmd=(curl -s -m "${CURL_MAX_TIME}" -o /dev/null
    -w 'http=%{http_code}\n' "${S3_URL}")

  # A. Global DNS allowed everywhere (proves ccnp-global-dns-egress).
  assert_allow "dns/default"         "default"         "" "" "${dns_cmd[@]}"
  assert_allow "dns/forgejo"         "forgejo"         "" "${PSS_RESTRICTED_OVERRIDES}" "${dns_cmd[@]}"
  assert_allow "dns/victoriametrics" "victoriametrics" "" "" "${dns_cmd[@]}"

  # B. Cross-ns denied by default (proves zero-trust baseline).
  assert_deny "xns-deny/default->rustfs"         "default"         "" "" "${s3_cmd[@]}"
  assert_deny "xns-deny/victoriametrics->rustfs" "victoriametrics" "" "" "${s3_cmd[@]}"

  # C. S3 contract: ns s3-client AND pod requires-s3, both needed.
  assert_allow "s3-allow/forgejo-labeled-pod" \
    "forgejo" "athanor.io/requires-s3=true" "${PSS_RESTRICTED_OVERRIDES}" "${s3_cmd[@]}"
  assert_deny "s3-deny/forgejo-unlabeled-pod" \
    "forgejo" "" "${PSS_RESTRICTED_OVERRIDES}" "${s3_cmd[@]}"
  # victoriametrics ns IS s3-client=true live, but the probe pod carries no
  # requires-s3 — DENIED here proves the pod-level conjunct (row B already
  # covers it; kept as the named contract assert).
  assert_deny "s3-deny/victoriametrics-ns-only" \
    "victoriametrics" "" "" "${s3_cmd[@]}"

  # D. Observability gate: vmagent-identity probe borrows the exact
  # endpointSelector of ccnp-vmagent-egress (app.kubernetes.io/name=vmagent
  # in victoriametrics). Test-only: carries no scrape-target label so VMAgent
  # never selects it; --rm removes it. Ports are the pinned lane-1c set;
  # any HTTP code counts (even 404 proves L4 — see standard).
  local vmagent_labels="app.kubernetes.io/name=vmagent"
  local vmalert_cmd=(curl -s -m "${CURL_MAX_TIME}" -o /dev/null
    -w 'http=%{http_code}\n' "http://vmalert-central-vmalert.victoriametrics.svc.cluster.local:8080/metrics")
  local longhorn_cmd=(curl -s -m "${CURL_MAX_TIME}" -o /dev/null
    -w 'http=%{http_code}\n' "http://longhorn-backend.longhorn-system.svc.cluster.local:9500/v1/metrics")
  local vmsingle_cmd=(curl -s -m "${CURL_MAX_TIME}" -o /dev/null
    -w 'http=%{http_code}\n' "http://vmsingle-athanor-metrics-db.victoriametrics.svc.cluster.local:8428/metrics")
  assert_allow "obs-allow/vmagent->vmalert-8080" \
    "victoriametrics" "${vmagent_labels}" "" "${vmalert_cmd[@]}"
  assert_allow "obs-allow/vmagent->longhorn-9500" \
    "victoriametrics" "${vmagent_labels}" "" "${longhorn_cmd[@]}"
  assert_allow "obs-allow/vmagent->vmsingle-8428" \
    "victoriametrics" "${vmagent_labels}" "" "${vmsingle_cmd[@]}"
  # Unlabeled outsider stays denied: proves the ingress gate still excludes
  # non-vmagent sources (denied at egress baseline too — defense in depth,
  # named for what it guards, not for what it isolates).
  assert_deny "obs-deny/default->longhorn-9500" \
    "default" "" "" "${longhorn_cmd[@]}"

  log "==== result: PASS=${PASS} FAIL=${FAIL} ===="
  if [[ "${FAIL}" -gt 0 ]]; then
    log "failed asserts: ${FAILED_NAMES[*]}"
    attach_hubble
    exit 1
  fi
  log "matrix green"
}

main
