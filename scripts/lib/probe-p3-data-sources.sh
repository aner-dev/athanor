#!/usr/bin/env bash
#
# probe-p3-data-sources.sh — the behavioural half of the `P3 data-sources`
# probe in scripts/check-testing-contract.sh. Lane: `live`.
#
# WHAT IT PROVES
#   VMSingle actually holds series for the scrape lanes this repo declares, and
#   a read of them succeeds — proven by effect, through the data API:
#     (a) the VMSingle query API answers (the read path works at all);
#     (b) a selector over the declared lanes returns a non-empty result:
#         `count by (job) (up)` yields >=1 of the jobs listed in
#         tests/observability/expected-targets.yaml (the SSOT for what must be
#         scraped);
#     (c) the answer is internally consistent: the per-job counts sum to the
#         total `count(up)`. A store that answers with a short or padded series
#         list fails this even while each individual query "succeeds".
#   The measured number it prints is lane coverage: how many declared REQUIRED
#   jobs hold at least one `up` series, out of how many the inventory declares.
#
# WHAT IT DOES NOT PROVE
#   * That the scrape plane is complete. Coverage below 100% is REPORTED with the
#     missing job names, never folded into the number. One declared required job
#     has no series today; that is prior debt named on the output, not a claim
#     this probe makes or hides.
#   * That any target is UP (`up == 1`). Data arrival is the claim; a scrape that
#     arrives with `up=0` still arrived.
#   * That vmui / Grafana render the series. This reads the backend API directly,
#     never the UI.
#   * Anything about branch content: Flux reconciles `main`, so a live read
#     proves the reconciled plane, not an unmerged worktree.
#
# HOW IT READS (CNP-safe, read-only)
#   The house path for an out-of-cluster read is the Kubernetes API server's
#   service proxy — the same shape scripts/check-vm-heartbeat.sh uses for
#   vmalert and Alertmanager:
#     kubectl -n <ns> get --raw \
#       "/api/v1/namespaces/<ns>/services/<svc>:<port>/proxy/api/v1/query?..."
#   That read carries the API server's identity, so it needs no CNP egress lane,
#   no curl loop and no port-forward, and it prints no token (`VMUser/
#   grafana-reader` scopes Grafana paths; in-cluster reads need no auth). See
#   .agents/skills/observability-query/references/endpoints.md.
#
# NO CLUSTER, NO VERDICT
#   This script never decides to skip. Without a reachable context it exits
#   non-zero naming the missing precondition; the runner decides SKIP by lane
#   (CONFORMANCE_CLUSTER=live), never this script.
#
# USAGE
#   scripts/lib/probe-p3-data-sources.sh
#
# ENVIRONMENT
#   PROBE_VM_NAMESPACE   namespace of the VMSingle service (default victoriametrics)
#   PROBE_VM_SERVICE     VMSingle Service name (default vmsingle-athanor-metrics-db)
#   PROBE_VM_PORT        Service port carrying the query API (default 8428)
#   PROBE_KUBECTL        kubectl binary (default kubectl)
#   PROBE_REQUEST_TIMEOUT  per-request kubectl timeout (default 30s)
#
# EXIT
#   0  PASS   the API answers, declared lanes hold series, the answer is consistent
#   1  FAIL   the claim did not hold (unreachable API, zero declared lanes with
#             series, or an inconsistent answer)
#   3  usage/environment error (missing tool, missing inventory, no kube context)
#
# Read-only: no apply, no create, no delete/tag, no write beyond a temp dir that
# is removed on exit. No secret value is read or printed.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

NS="${PROBE_VM_NAMESPACE:-victoriametrics}"
SVC="${PROBE_VM_SERVICE:-vmsingle-athanor-metrics-db}"
PORT="${PROBE_VM_PORT:-8428}"
KUBECTL="${PROBE_KUBECTL:-kubectl}"
INVENTORY="$REPO_ROOT/tests/observability/expected-targets.yaml"
REQUEST_TIMEOUT="${PROBE_REQUEST_TIMEOUT:-30s}"

err() { printf 'probe-p3-data-sources: %s\n' "$*" >&2; }
fail() { printf 'FAIL P3 data-sources — %s\n' "$*"; exit 1; }

command -v "$KUBECTL" >/dev/null 2>&1 || { err "missing required tool: $KUBECTL"; exit 3; }
command -v python3 >/dev/null 2>&1 || { err "missing required tool: python3"; exit 3; }
[ -f "$INVENTORY" ] || { err "missing inventory: $INVENTORY"; exit 3; }

# A context is a LOCAL read (no API call). Its absence is exactly the
# precondition this script refuses to invent a result for.
CTX="$("$KUBECTL" config current-context 2>/dev/null)" || {
  err "no kube context: 'kubectl config current-context' failed; live lane not reachable"
  exit 3
}
[ -n "$CTX" ] || { err "no kube context: current-context is empty"; exit 3; }

PROXY="/api/v1/namespaces/${NS}/services/${SVC}:${PORT}/proxy"
echo "==> probe P3 data-sources (lane live) — context '${CTX}', ${NS}/${SVC}:${PORT}"

# ---- (a) does the query API answer at all? ----------------------------------
if ! ANSWER="$("$KUBECTL" -n "$NS" get --raw "${PROXY}/api/v1/query?query=1" \
      --request-timeout="$REQUEST_TIMEOUT" 2>/dev/null)"; then
  fail "VMSingle query API unreachable via the service proxy (${NS}/${SVC}:${PORT})"
fi
if ! printf '%s' "$ANSWER" | python3 -c 'import json,sys
sys.exit(0 if json.load(sys.stdin).get("status") == "success" else 1)' 2>/dev/null; then
  fail "VMSingle answered without status=success (answer starts: $(printf '%s' "$ANSWER" | head -c 120))"
fi
echo "    (a) query API answers: GET ${PROXY}/api/v1/query?query=1 -> status=success"

# ---- (b) declared lanes hold series, (c) the answer is consistent -----------
SCRATCH="$(mktemp -d)" || { err "cannot create a temp dir"; exit 3; }
trap 'rm -rf "$SCRATCH"' EXIT

if ! "$KUBECTL" -n "$NS" get --raw \
    "${PROXY}/api/v1/query?query=count%20by%20%28job%29%20%28up%29" \
    --request-timeout="$REQUEST_TIMEOUT" >"$SCRATCH/up-by-job.json" 2>/dev/null; then
  fail "the per-lane selector query returned no HTTP answer (count by (job) (up))"
fi
if ! "$KUBECTL" -n "$NS" get --raw \
    "${PROXY}/api/v1/query?query=count%28up%29" \
    --request-timeout="$REQUEST_TIMEOUT" >"$SCRATCH/up-total.json" 2>/dev/null; then
  fail "the total-count query returned no HTTP answer (count(up))"
fi

# The inventory is parsed by a STDLIB line scan — the same strict subset the
# repo's other inventory readers use (scripts/check-scrape-labels.sh): no pyyaml,
# no `yq eval-all`.
MEASURED="$(python3 - "$INVENTORY" "$SCRATCH/up-by-job.json" "$SCRATCH/up-total.json" <<'PY'
import json
import re
import sys

inventory_path, by_job_path, total_path = sys.argv[1], sys.argv[2], sys.argv[3]

# --- declared lanes: the inventory's `jobs:` entries and their `required:` flag
declared = {}
required = []
current = None
with open(inventory_path, encoding="utf-8") as fh:
    for line in fh:
        m = re.match(r"^  - job:\s*(\S+)\s*$", line)
        if m:
            current = m.group(1)
            declared[current] = True
            continue
        if current is None:
            continue
        m = re.match(r"^    required:\s*(\S+)\s*$", line)
        if m:
            declared[current] = m.group(1) == "true"
            if declared[current]:
                required.append(current)

# --- what the store answered
def result_vector(path):
    with open(path, encoding="utf-8") as fh:
        doc = json.load(fh)
    if doc.get("status") != "success":
        raise SystemExit("query status was not success")
    return doc["data"]["result"]

by_job = {}
for series in result_vector(by_job_path):
    job = series.get("metric", {}).get("job", "")
    by_job[job] = float(series["value"][1])

total_vector = result_vector(total_path)
if not total_vector:
    raise SystemExit("count(up) returned an empty vector")
total = float(total_vector[0]["value"][1])

covered = [j for j in required if by_job.get(j, 0) > 0]
missing = [j for j in required if by_job.get(j, 0) <= 0]
optional_absent = [j for j, req in declared.items() if not req and by_job.get(j, 0) <= 0]
unregistered = sorted(j for j in by_job if j not in declared)
per_job_sum = sum(by_job.values())

print(f"{len(covered)} {len(required)} {len(declared) - len(required)} {len(by_job)} {per_job_sum:g} {total:g}")
print(",".join(missing) if missing else "-")
print(",".join(optional_absent) if optional_absent else "-")
print(",".join(unregistered) if unregistered else "-")
PY
)" || fail "could not read the VMSingle answer or the inventory (unparsable JSON/YAML subset)"

COVERED="$(printf '%s\n' "$MEASURED" | sed -n 1p | cut -d' ' -f1)"
REQUIRED_COUNT="$(printf '%s\n' "$MEASURED" | sed -n 1p | cut -d' ' -f2)"
OPTIONAL_COUNT="$(printf '%s\n' "$MEASURED" | sed -n 1p | cut -d' ' -f3)"
LIVE_JOBS="$(printf '%s\n' "$MEASURED" | sed -n 1p | cut -d' ' -f4)"
PER_JOB_SUM="$(printf '%s\n' "$MEASURED" | sed -n 1p | cut -d' ' -f5)"
TOTAL_COUNT="$(printf '%s\n' "$MEASURED" | sed -n 1p | cut -d' ' -f6)"
MISSING="$(printf '%s\n' "$MEASURED" | sed -n 2p)"
ABSENT_OPTIONAL="$(printf '%s\n' "$MEASURED" | sed -n 3p)"
UNREGISTERED="$(printf '%s\n' "$MEASURED" | sed -n 4p)"

echo "    (b) declared lanes with series: ${COVERED}/${REQUIRED_COUNT} required (${OPTIONAL_COUNT} optional declared); ${LIVE_JOBS} live job labels hold 'up'"
[ "$MISSING" = "-" ] || echo "        declared required lane(s) WITHOUT series (prior debt, reported not hidden): ${MISSING}"
[ "$ABSENT_OPTIONAL" = "-" ] || echo "        declared optional lane(s) absent: ${ABSENT_OPTIONAL}"
[ "$UNREGISTERED" = "-" ] || echo "        live job label(s) not in the inventory: ${UNREGISTERED}"
echo "    (c) internal consistency: per-job counts sum to ${PER_JOB_SUM}, total count(up) = ${TOTAL_COUNT}"

# ---- verdict ----------------------------------------------------------------
[ "$COVERED" -gt 0 ] || fail "no declared lane holds a series although the API answers (declared required: ${REQUIRED_COUNT})"

if [ "$PER_JOB_SUM" != "$TOTAL_COUNT" ]; then
  fail "inconsistent answer: per-job counts sum to ${PER_JOB_SUM} but count(up) = ${TOTAL_COUNT}"
fi

echo "PASS P3 data-sources — VMSingle answers and holds series for ${COVERED}/${REQUIRED_COUNT} declared required lanes (${LIVE_JOBS} job labels; ${PER_JOB_SUM} 'up' series = count(up))."
[ "$MISSING" = "-" ] || echo "    NOT MEASURED: ${MISSING} has no series (declared required lane, ${LIVE_JOBS} job labels live) — a coverage gap, not a data-arrival failure."
exit 0
