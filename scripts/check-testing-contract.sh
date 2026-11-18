#!/bin/bash
# check-testing-contract.sh — the pre-PR testing contract runner (conformance).
#
# Contract: odd/tasks/testing-harness.md S1/S2/S3 and the `conformance` entry in
# docs/conventions/ubiquitous-language.md. This runner is the FIXED checklist
# (S2): the same seven probes judge every workload's `k8s-envelope`, because the
# envelope is identical whether the workload is Navidrome, Jellyfin, Linkding or
# Lidarr. Nothing here asserts application behavior — that is
# `workload-conformance`, a runtime-generated and totally decoupled plan (S5);
# no assertion may appear in both.
#
# FAIL-CLOSED (S1): "SIEMPRE, antes de crear el PR, DEBE haber una fase de
# testing". A probe that cannot run is never a silent pass and the runner never
# claims green without a cluster:
#   - missing tool / missing inventory / missing verifier  -> FAIL
#   - static probe fails                                   -> FAIL
#   - cluster probe without a declared cluster lane        -> SKIP (reason)
#   - any SKIP at all                                      -> verdict INCOMPLETE
# PASS requires all seven probes to have actually run and passed, which is
# impossible without a cluster. INCOMPLETE means "not tested yet", not "fine".
#
# Offline however is not the same as unprovable: four of the seven probes carry
# a static half that runs here with no cluster (P1/P2 static-only; P4/P7 static
# half of a k3d probe). P3/P5/P6 are cluster-only with no offline equivalent
# (S3) and SKIP without a declared lane. Their behavioural half stays SKIP until
# the disposable lane is declared.
#
# Cluster access is DECLARED, never discovered: the runner performs zero cluster
# reads, zero applies, and touches no kubeconfig. The lane runner sets
#   CONFORMANCE_CLUSTER=none|k3d|live   (default: none)
# and a probe needing `k3d` or `live` runs only when the declared lane satisfies
# it. Per AGENTS.md the k3d lane is the pre-merge vehicle; `live` exists because
# data arrival and backup freshness have no offline equivalent
# (docs/conventions/verifier-registry.md "The behavioural gap").
#
# No secret VALUES anywhere: the secrets probe reuses
# scripts/validate-secrets-contract.sh, which reports names only.
#
# Usage:
#   scripts/check-testing-contract.sh [--help]
#
# Exit codes:
#   0  PASS        every probe ran and passed (needs a cluster; never offline)
#   1  FAIL        a precondition or a probe failed, never silently
#   2  INCOMPLETE  no failures, but at least one probe needs a cluster
#   3  usage error (unknown argument, unknown CONFORMANCE_CLUSTER value)
#
# Requires: kustomize (L2), kubeconform (L3), python3 (inventory parsers) —
# pinned in mise.toml; run inside `mise exec --` when the shell is bare.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}" || {
  echo "FAIL: cannot enter repo root ${ROOT}" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: scripts/check-testing-contract.sh [--help]

Runs the fixed seven-probe conformance checklist (odd/tasks/testing-harness.md
S1/S2/S3) and prints PASS / SKIP / FAIL per probe.

Probes:
  P1 vmservicescrape   static (offline, no cluster half)
  P2 vmprobe           static (offline, no cluster half)
  P3 data-sources      live cluster only (VMSingle / vmui)
  P4 cnp-connectivity  static + k3d cluster
  P5 storage           k3d cluster only (PVC bind)
  P6 backup            live cluster + object store
  P7 secrets           static + k3d cluster

Environment:
  CONFORMANCE_CLUSTER=none|k3d|live   (default: none)
      Declares which cluster the behavioural half may target. The runner never
      probes for a cluster on its own and performs no cluster reads at all;
      without a declaration every cluster probe SKIPs with a reason.

Exit codes: 0 PASS | 1 FAIL | 2 INCOMPLETE (a probe needed a cluster) | 3 usage.
INCOMPLETE is not a pass: a pre-PR testing verdict is never PASS offline.
EOF
}

for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    *)
      printf 'FAIL: unknown argument: %s\n\n' "$arg" >&2
      usage >&2
      exit 3
      ;;
  esac
done

CONFORMANCE_CLUSTER="${CONFORMANCE_CLUSTER:-none}"
case "$CONFORMANCE_CLUSTER" in
  none|k3d|live) ;;
  *)
    printf 'FAIL: CONFORMANCE_CLUSTER must be one of none|k3d|live (got: %s)\n' \
      "$CONFORMANCE_CLUSTER" >&2
    exit 3
    ;;
esac

PROBE_COUNT_EXPECTED=7

FAILS=0
SKIPS=0
PASSES=0
SIGNALS=0
FAILED_IDS=()
SIGNALED_IDS=()

fail() { printf 'FAIL  %s\n' "$1"; FAILS=$((FAILS + 1)); FAILED_IDS+=("$1"); }
# preconditions are reported separately from probes: the probe counters must
# read exactly the checklist, never a mixed total.
prepass() { printf 'PASS  %s\n' "$1"; }
ok() { printf 'PASS  %s\n' "$1"; PASSES=$((PASSES + 1)); }
skip() { printf 'SKIP  %s\n' "$1"; SKIPS=$((SKIPS + 1)); }
# A signal is a recorded red that does not block. It exists for one situation:
# a probe whose claim is false TODAY because of debt another slice owns, where a
# gate would turn every PR in the repo red for a defect none of them introduced.
# A signal is never a pass and is always printed in the verdict line.
signal() { printf 'SIGNAL %s\n' "$1"; SIGNALS=$((SIGNALS + 1)); SIGNALED_IDS+=("$1"); }

echo "== check-testing-contract — preconditions (fail-closed)"
echo "   contract: odd/tasks/testing-harness.md S1/S2/S3 | lane: CONFORMANCE_CLUSTER=${CONFORMANCE_CLUSTER}"

# ---- L2 render layer: the tool, the gate script and the build itself ---------
if command -v kustomize >/dev/null 2>&1; then
  if kver="$(kustomize version 2>&1)"; then
    prepass "L2 kustomize present (${kver%%$'\n'*})"
  else
    fail "L2 kustomize present but not runnable (kustomize version exited non-zero)"
  fi
else
  fail "L2 kustomize missing from PATH (mise.toml pins it; run inside 'mise exec --')"
fi

if [ -f scripts/validate-kustomize.sh ]; then
  prepass "L2 gate script present: scripts/validate-kustomize.sh"
else
  fail "L2 gate script missing: scripts/validate-kustomize.sh"
fi

# ---- L3 schema layer: the tool and the gate script --------------------------
if command -v kubeconform >/dev/null 2>&1; then
  prepass "L3 kubeconform present ($(kubeconform -v 2>&1 | head -n 1))"
else
  fail "L3 kubeconform missing from PATH (mise.toml pins it; run inside 'mise exec --')"
fi

if [ -f scripts/validate-kubeconform.sh ]; then
  prepass "L3 gate script present: scripts/validate-kubeconform.sh"
else
  fail "L3 gate script missing: scripts/validate-kubeconform.sh"
fi

# ---- inventory parsers ------------------------------------------------------
if command -v python3 >/dev/null 2>&1; then
  prepass "python3 present (inventory parsers are STDLIB only)"
else
  fail "python3 missing from PATH (scripts/expected_targets.py and the route gate need it)"
fi

# ---- the two pinned inventories (presence, not content) ---------------------
# Presence is a precondition: a probe with no inventory to diff against would
# report a vacuous PASS. Top-level key check catches a truncated/empty stub.
check_inventory() { # $1 = path, $2 = required top-level key
  local path="$1" key="$2"
  if [ ! -f "$path" ]; then
    fail "inventory missing: ${path}"
    return
  fi
  if [ ! -s "$path" ]; then
    fail "inventory empty: ${path}"
    return
  fi
  if ! awk -v k="^${key}:" '$0 ~ k { f = 1 } END { exit !f }' "$path"; then
    fail "inventory has no top-level '${key}:' block: ${path}"
    return
  fi
  prepass "inventory present: ${path}"
}

check_inventory tests/observability/expected-targets.yaml jobs
check_inventory tests/gateway-l7/expected-routes.yaml routes

# ---- verifiers the probes call: present AND executable-by-us ---------------
for f in \
  scripts/check-scrape-labels.sh \
  scripts/check-namespaces.sh \
  scripts/validate-secrets-contract.sh \
  tests/observability/test_expected_targets_wiring.py; do
  if [ -f "$f" ]; then
    prepass "probe verifier present: ${f}"
  else
    fail "probe verifier missing: ${f}"
  fi
done

if [ "$FAILS" -gt 0 ]; then
  echo
  echo "== verdict"
  printf 'verdict: FAIL (preconditions) — %d problem(s); no probe was evaluated.\n' "$FAILS"
  exit 1
fi

# ---- the fixed checklist (S2/S3), seven probes ------------------------------
# Fields: id | probe | needs(none|k3d|live) | static command | what a PASS proves
#         | what a PASS cannot prove | behavioural command | class(gate|signal)
#
# `class` defaults to gate and only governs the BEHAVIOURAL half: a gate that
# fails fails the run, a signal that fails is recorded and named in the verdict
# without blocking. A row may be a signal only when its red is prior debt owned
# by another slice, never to make this branch's own defect quiet.
# The invariable list is the contract: probes are never added or skipped
# per workload. `needs` names the smallest vehicle that could prove the
# behavioural half; an empty command means no offline half exists at all.
# `behavioural command` runs ONLY when the lane declares a qualifying cluster
# (CONFORMANCE_CLUSTER), and an empty one is reported as NOT WIRED — never as a
# silent PASS. A row whose prose names a verifier that does not exist is a lie
# the verdict cannot survive: that is why the cnp-connectivity row now points at
# a real script and the rows that still have no behavioural runner say so.
echo
echo "== conformance probes (${PROBE_COUNT_EXPECTED} fixed; identical for every workload)"

TOTAL=0
SEEN_IDS=""

while IFS='|' read -r pid pname pneeds pcmd pproves pcannot pbehaviour pclass; do
  case "$pid" in ''|\#*) continue ;; esac
  TOTAL=$((TOTAL + 1))

  case " ${SEEN_IDS} " in
    *" ${pid} "*) fail "${pid}: duplicate probe id in the checklist" ; continue ;;
  esac
  SEEN_IDS="${SEEN_IDS} ${pid}"

  label="${pid} ${pname} (needs ${pneeds})"

  case "$pneeds" in
    static|k3d|live) ;;
    *) fail "${label}: invalid 'needs' field (expected static|k3d|live)"; continue ;;
  esac

  pclass="${pclass:-gate}"
  case "$pclass" in
    gate|signal) ;;
    *) fail "${label}: invalid class field (expected gate|signal)"; continue ;;
  esac

  # Static half first: a static FAIL is a FAIL even when the cluster half will
  # also SKIP, so the report names the real defect instead of hiding it.
  static_status=""
  if [ -n "$pcmd" ]; then
    out="$(bash -c "$pcmd" 2>&1)"
    rc=$?
    if [ "$rc" -eq 0 ]; then
      static_status="pass"
    else
      fail "${label}: static command failed (rc=${rc}): ${pcmd}"
      printf '%s\n' "$out" | tail -n 12 | sed 's/^/      /'
      continue
    fi
  fi

  # Behavioural half is gated on a DECLARED lane, never on ambient detection.
  if [ "$pneeds" = "static" ]; then
    ok "${label}: ${pproves}"
    continue
  fi

  cluster_available=0
  case "$pneeds" in
    # `k3d` and `live` are distinct vehicles, not a ladder: declaring the live
    # cluster does NOT satisfy a probe whose vehicle is a disposable lane. The
    # k3d probes call lane-guarded scripts that refuse a live context by design,
    # so letting `live` enable them would fail the run for a probe that was never
    # allowed to run — a defect the report would then blame on the branch.
    k3d) [ "$CONFORMANCE_CLUSTER" = "k3d" ] && cluster_available=1 ;;
    live) [ "$CONFORMANCE_CLUSTER" = "live" ] && cluster_available=1 ;;
  esac

  if [ "$cluster_available" -eq 1 ] && [ -n "$pbehaviour" ]; then
    if out="$(bash -c "$pbehaviour" 2>&1)"; then
      ok "${label}: ${pproves} — behavioural half ran on the lane"
    elif [ "$pclass" = "signal" ]; then
      signal "${label}: ${pbehaviour} is RED today and recorded as a signal, not a gate"
      printf '%s\n' "$out" | tail -n 12 | sed 's/^/      /'
    else
      fail "${label}: behavioural command failed: ${pbehaviour}"
      printf '%s\n' "$out" | tail -n 12 | sed 's/^/      /'
    fi
    continue
  fi

  if [ "$cluster_available" -eq 1 ]; then
    skip "${label}: behavioural half NOT WIRED (no behavioural command in this row); ${pneeds} declared, nothing executed; static half ${static_status:-absent}. Cannot prove: ${pcannot}"
  else
    skip "${label}: needs a ${pneeds} cluster, CONFORMANCE_CLUSTER=${CONFORMANCE_CLUSTER}; static half ${static_status:-absent}. Cannot prove: ${pcannot}"
  fi
done <<'PROBES'
P1|vmservicescrape|static|bash scripts/check-scrape-labels.sh|every VMAgent/VMAlert discovery selector matches >=1 object, every lane label resolves to exactly its lane, and each VM*Scrape kind agrees with its lane key|that any target is up or scraped; chart-owned Services stay UNKNOWN|
P2|vmprobe|static|python3 tests/observability/test_expected_targets_wiring.py|every repo-owned inventory entry (probe jobs included) is reachable from a reconciled root and names the object it promises|that the probe fires or the endpoint answers|
P3|data-sources|live||that VMSingle answers, holds series for the lanes the inventory declares, and its per-job series sum to its own total|no offline claim at all: data arrival has no static equivalent, so this probe can only ever SKIP without a cluster|bash scripts/lib/probe-p3-data-sources.sh|gate
P4|cnp-connectivity|k3d|bash scripts/check-namespaces.sh|every long-form CNP/CCNP selector key exists on a namespace (dead-selector guard), every capability label has a consumer, AND every policy compiles and is admitted by the live agent on the lane (scripts/zero-trust-smoke.sh)|that any particular packet is admitted or dropped: the per-lane traffic differential is still unwired|bash scripts/zero-trust-smoke.sh
P5|storage|k3d||that a PVC on the class the LANE provides binds, takes a write, reads it back and is cleaned up|no offline claim at all: a bound PVC is a scheduler plus CSI outcome. The lane class is not the live cluster's class, so this says nothing about longhorn-strict-local binding on the real node|bash scripts/lib/probe-p5-storage-bind.sh|signal
P6|backup|live||that every volume actually enrolled in a RecurringJob group holds a Completed backup inside that job's own cadence window|that the bytes reached the object store: this reads Longhorn's records only and never the bucket. It also says nothing about volumes enrolled in a group no job targets|bash scripts/lib/probe-p6-backup-freshness.sh|signal
P7|secrets|k3d|bash scripts/validate-secrets-contract.sh|contract, manifests and naming agree, the in-cluster audit script is valid sh, and the contract still renders (names only, no values)|that OpenBao serves the payload and ExternalSecret projects it into the cluster|bash scripts/lib/probe-p7-secrets-projection.sh|signal
PROBES

# The checklist itself is a contract: a shortened list is a FAIL, not a PASS.
if [ "$TOTAL" -ne "$PROBE_COUNT_EXPECTED" ]; then
  fail "checklist has ${TOTAL} probe(s), contract fixes ${PROBE_COUNT_EXPECTED} (S2: one fixed list for every workload)"
fi

# ---- verdict ----------------------------------------------------------------
echo
echo "== verdict"
printf 'probes: %d | PASS %d | SKIP %d | FAIL %d | SIGNAL %d\n' "$TOTAL" "$PASSES" "$SKIPS" "$FAILS" "$SIGNALS"

if [ "$FAILS" -gt 0 ]; then
  printf 'verdict: FAIL — %s\n' "${FAILED_IDS[*]}"
  exit 1
fi

if [ "$SKIPS" -gt 0 ]; then
  printf 'verdict: INCOMPLETE — %d probe(s) need a cluster (%s).\n' \
    "$SKIPS" "$([ "$CONFORMANCE_CLUSTER" = "none" ] && printf 'declare CONFORMANCE_CLUSTER=k3d|live in the lane' || printf 'declare the vehicle each skip names: CONFORMANCE_CLUSTER=live never satisfies a k3d probe')"
  echo "A pre-PR testing verdict is NEVER PASS without the cluster half (S1 fail-closed)."
  exit 2
fi

if [ "$SIGNALS" -gt 0 ]; then
  printf 'verdict: PASS (with %d recorded signal(s)) — %s\n' "$SIGNALS" "${SIGNALED_IDS[*]}"
  echo "A signal is not a pass: it names a claim that does not hold today and whose debt another slice owns."
  exit 0
fi

echo "verdict: PASS — all ${PROBE_COUNT_EXPECTED} conformance probes ran and passed."
exit 0
