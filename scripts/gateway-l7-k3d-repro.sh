#!/usr/bin/env bash
# gateway-l7-k3d-repro — reproduce the Gateway 503/5s class in a disposable k3d lane.
#
# WHAT it reproduces: every Gateway route answering 503 after ~5s because
# `net.ipv4.conf.all.src_valid_mark=1` (Tailscale sets it in production) makes
# `fib_validate_source` consult the packet mark that Cilium's transparent-socket
# rule overwrote; the mark resolves the source through the `local` table, the
# kernel calls it a martian, and the Envoy upstream reply dies silently before
# INPUT. Evidence: docs/til/2026-11-06-transparent-socket-mark-clobber.md and
# docs/research/postmortem-2026-11-06-gateway-mark-clobber.md.
#
# WHY k3d: lane A (pre-merge, disposable-full) — the class lives in the kernel
# datapath, below every object L1-L4 validates, so only a live Envoy + a real
# netns can show it. k3d has no Tailscale, so the trigger is injected by hand.
#
# WHAT IT NEVER PROVES: DNS/tunnel reachability, real certificates, prod CNP
# state, or the live node's own sysctl writers. Those are the post-merge moment.
#
# Usage:
#   scripts/gateway-l7-k3d-repro.sh preflight        # tools, runtime, fixtures, schema
#   scripts/gateway-l7-k3d-repro.sh up               # create the disposable cluster
#   scripts/gateway-l7-k3d-repro.sh apply            # CRDs + fixtures, wait Programmed
#   scripts/gateway-l7-k3d-repro.sh mechanism          # the A/B that reproduces the class (works)
#   scripts/gateway-l7-k3d-repro.sh baseline         # Gateway HTTP surface: expect 200 (see LIMITATION)
#   scripts/gateway-l7-k3d-repro.sh inject           # src_valid_mark=1 in the node netns
#   scripts/gateway-l7-k3d-repro.sh repro            # expect 503/~5s + martians > 0
#   scripts/gateway-l7-k3d-repro.sh guard            # narrow guard, expect 200 + 0 martians
#   scripts/gateway-l7-k3d-repro.sh revert           # remove guard, restore sysctl
#   scripts/gateway-l7-k3d-repro.sh all              # baseline -> inject -> repro -> guard -> revert
#
# KNOWN LIMITATION (2026-11-06, measured): the HTTP-level legs need traffic to
# reach cilium-envoy, and in this k3d lane it does not. With host-network Gateway
# mode Cilium creates the gateway Service as type NodePort, which drops the
# `l7-load-balancer` BPF entry (verified in `cilium-dbg bpf lb list`: the entry
# carries no proxy port and no backend), so the ClusterIP becomes non-routable
# and the nodePort answers RST. The mechanic itself is proven by `mechanism`.
#   scripts/gateway-l7-k3d-repro.sh --verdict-from F --stage baseline|repro|guard
#
# Automation: manual pre-merge lane — NOT wired into CI (no cluster in any job),
# and not a watcher. The paging signal for production is
# scripts/check-gateway-martians.sh (node-level, never a blackbox VIP probe).
#
# Exit: 0 = the requested stage produced its expected verdict; 1 = it did not;
#       2 = cannot evaluate (missing input, missing runtime, unusable fixture).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIXTURES="$ROOT/tests/gateway-l7/k3d"
NS="l7-pipeline"
GATEWAY="l7-pipeline"
GW_SVC="cilium-gateway-$GATEWAY"
HOST="l7.pipeline.test"
SLOW_SECONDS="${SLOW_SECONDS:-4.0}"   # the 5s class, with a second of slack

# ---------------------------------------------------------------- verdict table
# One observation -> exactly one class. The refusal to call a 503 "reproduced"
# unless the kernel counter moved with the trigger set is the point of the lane:
# a 503 with zero martians is a different bug.
VERDICT_KEYS="http_code elapsed martian_delta src_valid_mark guard_present"

verdict() { # $1=stage $2=observation-file ; prints class, returns 0/1/2
  local stage="$1" file="$2" k v
  local http_code="" elapsed="" martian_delta="" src_valid_mark="" guard_present=""
  [ -r "$file" ] || { printf 'VERDICT: cannot_evaluate (unreadable observation: %s)\n' "$file"; return 2; }
  for k in $VERDICT_KEYS; do
    v="$(sed -n "s/^$k=//p" "$file" 2>/dev/null | head -1)"
    case "$k" in
      http_code) http_code="$v" ;;
      elapsed) elapsed="$v" ;;
      martian_delta) martian_delta="$v" ;;
      src_valid_mark) src_valid_mark="$v" ;;
      guard_present) guard_present="$v" ;;
    esac
  done
  if [ -z "$http_code" ] || [ -z "$elapsed" ] || [ -z "$martian_delta" ] \
     || [ -z "$src_valid_mark" ] || [ -z "$guard_present" ]; then
    printf 'VERDICT: cannot_evaluate (missing observation field)\n'; return 2
  fi
  case "$http_code$elapsed$martian_delta$src_valid_mark$guard_present" in
    *[!0-9.]*) printf 'VERDICT: cannot_evaluate (non-numeric observation)\n'; return 2 ;;
  esac

  local slow=0
  awk -v e="$elapsed" -v s="$SLOW_SECONDS" 'BEGIN{exit !(e>=s)}' && slow=1

  local class
  if [ "$stage" = "guard" ]; then
    if [ "$http_code" = "200" ] && [ "$martian_delta" -eq 0 ] && [ "$guard_present" -eq 1 ]; then
      class="guard_effective"
    else
      class="inconclusive"   # 200 without the guard present proves nothing
    fi
  elif [ "$stage" = "baseline" ] && [ "$http_code" = "200" ] && [ "$martian_delta" -eq 0 ]; then
    class="baseline_green"
  elif { [ "$http_code" = "503" ] || [ "$http_code" = "000" ]; } \
       && [ "$slow" -eq 1 ] && [ "$martian_delta" -gt 0 ] && [ "$src_valid_mark" = "1" ]; then
    class="red_reproduced"
  elif [ "$http_code" = "200" ] && [ "$martian_delta" -eq 0 ] && [ "$guard_present" -eq 1 ]; then
    class="guard_effective"
  elif [ "$http_code" = "200" ] && [ "$martian_delta" -eq 0 ]; then
    class="baseline_green"
  else
    class="inconclusive"
  fi

  printf 'VERDICT: %s (stage=%s http=%s elapsed=%ss martians=%s src_valid_mark=%s guard=%s)\n' \
    "$class" "$stage" "$http_code" "$elapsed" "$martian_delta" "$src_valid_mark" "$guard_present"
  case "$stage:$class" in
    baseline:baseline_green|repro:red_reproduced|guard:guard_effective) return 0 ;;
    *:cannot_evaluate) return 2 ;;
    *) return 1 ;;
  esac
}

# ------------------------------------------------------------------- lane state
slug() {
  local b
  b="$(git -C "$ROOT" branch --show-current 2>/dev/null || echo detached)"
  printf '%s' "$b" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9-]/-/g; s/--*/-/g; s/^-//; s/-$//' | cut -c1-32
}

SLUG="$(slug)"
[ -n "$SLUG" ] || { echo "cannot derive slug from branch" >&2; exit 2; }
KUBECONFIG_FILE="${MISE_CONFIG_ROOT:-$ROOT}/.k3d-${SLUG}.kubeconfig"
NODE="k3d-${SLUG}-server-0"
export KUBECONFIG="$KUBECONFIG_FILE"
CONTAINER_CLI="${CONTAINER_CLI:-podman}"
# podman and docker disagree on how a remote/rootful socket is selected: docker reads
# DOCKER_HOST, podman reads --url/CONTAINER_HOST. The lane runs against a rootful
# podman socket started by the human, so derive the flag instead of assuming.
PODMAN_URL_ARGS=()
case "${DOCKER_HOST:-}" in
  unix://*) PODMAN_URL_ARGS=(--url "$DOCKER_HOST") ;;
esac
pexec() { "$CONTAINER_CLI" "${PODMAN_URL_ARGS[@]}" exec "$NODE" "$@"; }

# need_kubeconfig — the declared target, checked by the shared guard (S3).
# This script's target is exactly one context: the lane named after the branch
# slug, in the kubeconfig it exported above. That file is passed explicitly
# because this script never falls back to an ambient one. `cannot evaluate` and
# `refusing` are exit 2 here (this script's convention), so the helper's 3 is
# mapped; its message names the context it found and the one declared here.
need_kubeconfig() {
  if [ ! -r "$KUBECONFIG_FILE" ]; then
    printf 'cannot evaluate: %s missing — run `mise run k3d:up` first (dedicated kubeconfig, never the default context)\n' \
      "$KUBECONFIG_FILE" >&2
    exit 2
  fi
  "$ROOT/scripts/cluster-target-guard.sh" \
      --expect "k3d-$SLUG" --kubeconfig "$KUBECONFIG_FILE" || exit 2
}

# in_martian_src is a real counter only for this class (docs/til mark-clobber):
# column index from the header, values are hex, per-CPU rows summed.
MARTIAN_AWK='NR==1{for(i=1;i<=NF;i++) if($i=="in_martian_src") c=i; next}
c{print "0x" $c}'
read_martians() {
  pexec sh -c "awk '$MARTIAN_AWK' /proc/net/stat/rt_cache" |
    while read -r v; do printf '%d\n' "$v"; done |
    awk '{s+=$1} END{print s+0}'
}

probe() { # prints "<http_code> <time_total>"
  kubectl exec -n "$NS" deploy/l7-client -- \
    curl -sS --max-time 10 -o /dev/null -w '%{http_code} %{time_total}' \
      -H "Host: $HOST" "http://$GW_SVC/" 2>/dev/null || printf '000 0.00\n'
}

observe() { # $1=stage ; writes observation to $2
  local stage="$1" out="$2" before after code elapsed guard svm
  before="$(read_martians || echo 0)"
  read -r code elapsed <<<"$(probe)"
  after="$(read_martians || echo 0)"
  guard=0
  pexec iptables -t mangle -S CILIUM_PRE_mangle 2>/dev/null |
    grep -q '0x0f00/0x0f00' && guard=1
  svm="$(pexec cat /proc/sys/net/ipv4/conf/all/src_valid_mark 2>/dev/null | tr -d '[:space:]')"
  {
    printf 'stage=%s\n' "$stage"
    printf 'http_code=%s\n' "$code"
    printf 'elapsed=%s\n' "$elapsed"
    printf 'martian_delta=%s\n' "$((after - before))"
    printf 'src_valid_mark=%s\n' "${svm:-unknown}"
    printf 'guard_present=%s\n' "$guard"
  } > "$out"
  cat "$out"
}

# -------------------------------------------------------------------- the verbs
cmd_preflight() {
  local rc=0 t
  for t in k3d kubectl cilium kubeconform; do
    if command -v "$t" >/dev/null 2>&1; then echo "ok   tool $t"; else echo "MISSING tool $t"; rc=1; fi
  done
  if [ -n "${DOCKER_HOST:-}" ] && [ -S "${DOCKER_HOST#unix://}" ]; then
    echo "ok   runtime socket ${DOCKER_HOST}"
  else
    echo "MISSING runtime: export DOCKER_HOST=unix://\$XDG_RUNTIME_DIR/podman/podman.sock"
    rc=1
  fi
  case "${DOCKER_HOST:-}" in
    *"/run/user/"*)
      if mkdir "/sys/fs/cgroup/k3d-probe-$$" 2>/dev/null; then
        rmdir "/sys/fs/cgroup/k3d-probe-$$"; echo "ok   cgroupfs writable (delegation present)"
      else
        echo "BLOCKED cgroupfs not writable: k3d nodes cannot start (T3.4)."
        echo "        unblock (host root, one time): delegate a cgroup leaf to this user,"
        echo "        or start an ephemeral rootful podman socket and point DOCKER_HOST at it."
        rc=1
      fi
      ;;
    *) echo "ok   non-rootless runtime: cgroup probe not applicable" ;;
  esac
  echo "-- fixture schema (offline, vendored Gateway API schemas) --"
  if ( cd "$ROOT" && kubeconform -strict -summary -ignore-missing-schemas \
        -schema-location=default \
        -schema-location='schemas/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
        "$FIXTURES" ); then
    echo "ok   fixtures conform"
  else
    echo "FAIL fixtures do not conform"; rc=1
  fi
  return "$rc"
}

cmd_up() { ( cd "$ROOT" && mise run k3d:up ); }

cmd_apply() {
  need_kubeconfig
  # Server-side apply: the vendored Gateway API CRDs carry annotations larger than
  # the 262144-byte client-side limit (`metadata.annotations: Too long`), which is
  # how Flux applies them too. Found by running the lane, not by reading it.
  kubectl apply --server-side --force-conflicts -f "$ROOT/infrastructure/crds/gateway-api/crds.yaml" >/dev/null
  # 05-gatewayclass.yaml carries CiliumGatewayClassConfig, whose CRD only exists
  # with gatewayAPI.enabled=true. The lane does not enable it (T9: the HTTP
  # surface is out of scope; the mechanism is the owned proof), so that one
  # decorative resource is tolerated here - any other apply error still fails.
  local apply_out other_errors
  apply_out="$(mktemp)"
  if kubectl apply -f "$FIXTURES" >"$apply_out" 2>&1; then
    cat "$apply_out"
  else
    cat "$apply_out"
    other_errors="$(grep '^error:' "$apply_out" | grep -v 'CiliumGatewayClassConfig' || true)"
    if [ -n "$other_errors" ]; then
      rm -f "$apply_out"; return 1
    fi
    echo "note: CiliumGatewayClassConfig skipped (no gatewayAPI controller; T9)"
  fi
  rm -f "$apply_out"
  kubectl -n "$NS" wait --for=condition=Available deploy --all --timeout=180s
  if kubectl get crd ciliumgatewayclassconfigs.cilium.io >/dev/null 2>&1; then
    kubectl -n "$NS" wait --for=condition=Programmed "gateway/$GATEWAY" --timeout=180s
  else
    echo "note: gateway Programmed wait skipped (no gatewayAPI controller; T9)"
  fi
  kubectl -n "$NS" get gateway,httproute -o wide
}

cmd_baseline() { need_kubeconfig; observe baseline "${TMP_OBS:-/tmp/l7-baseline.obs}" >/dev/null; verdict baseline "${TMP_OBS:-/tmp/l7-baseline.obs}"; }

cmd_inject() {
  need_kubeconfig
  pexec sh -c 'echo 1 > /proc/sys/net/ipv4/conf/all/src_valid_mark'
  printf 'src_valid_mark=%s (Tailscale does this in production)\n' \
    "$(pexec cat /proc/sys/net/ipv4/conf/all/src_valid_mark)"
}

cmd_repro() { need_kubeconfig; observe repro "${TMP_OBS:-/tmp/l7-repro.obs}" >/dev/null; verdict repro "${TMP_OBS:-/tmp/l7-repro.obs}"; }

cmd_guard() {
  need_kubeconfig
  pexec iptables -t mangle -I CILIUM_PRE_mangle 1 \
    -m mark --mark 0x0f00/0x0f00 -j RETURN
  observe guard "${TMP_OBS:-/tmp/l7-guard.obs}" >/dev/null
  verdict guard "${TMP_OBS:-/tmp/l7-guard.obs}"
}

cmd_revert() {
  need_kubeconfig
  pexec iptables -t mangle -D CILIUM_PRE_mangle \
    -m mark --mark 0x0f00/0x0f00 -j RETURN 2>/dev/null || true
  pexec sh -c 'echo 0 > /proc/sys/net/ipv4/conf/all/src_valid_mark' || true
  printf 'reverted: guard removed, src_valid_mark=%s\n' \
    "$(pexec cat /proc/sys/net/ipv4/conf/all/src_valid_mark)"
}

# ------------------------------------------------------------ mechanism probe
probe_socket() { # $1=mode(transparent|plain) -> one probe run in the node netns
  local mode="$1" sport podip
  sport=$(( 45000 + RANDOM % 2000 ))
  podip="$(kubectl -n "$NS" get pod -l app=l7-echo -o jsonpath='{.items[0].status.podIP}' 2>/dev/null)"
  if [ -z "$podip" ]; then printf 'RESULT=no_backend DELTA=-1 transparent=%s\n' "$mode"; return 0; fi
  "$CONTAINER_CLI" "${PODMAN_URL_ARGS[@]}" run --rm \
    --network "container:$NODE" --cap-add NET_ADMIN \
    -v "$ROOT/tests/gateway-l7/datapath-probe.py:/dp.py:ro" \
    "${PROBE_IMAGE:-docker.io/python:3.13-alpine}" \
    python /dp.py "$podip" 80 "$sport" "$mode" 2>&1 | tail -1
}

set_svm() { pexec sh -c "echo $1 > /proc/sys/net/ipv4/conf/all/src_valid_mark"; }

# The mechanism A/B. This is the part of the lane that reproduced on 2026-11-06
# in k3d with Cilium 1.20.4: the trigger is src_valid_mark, the required socket
# property is transparency, the effect is martian drops, and the guard clears it.
# It runs the probe in the k3d node's network namespace, which is where Cilium's
# mark rules and ip rules live, so it measures the real datapath without needing
# the Gateway ingress hop.
cmd_mechanism() {
  need_kubeconfig
  local rc=0 r delta
  guard_cleanup() {
    pexec iptables -t mangle -D CILIUM_PRE_mangle -m mark --mark 0x0f00/0x0f00 -j RETURN 2>/dev/null || true
    set_svm 0
  }
  trap guard_cleanup EXIT

  check() { # $1=label $2=observation $3=want_result $4=want_delta_gt0|eq0
    local label="$1" obs="$2" want="$3" dmax="$4" got delta
    got="$(printf '%s' "$obs" | sed -n 's/.*RESULT=\([a-zA-Z_]*\).*/\1/p')"
    delta="$(printf '%s' "$obs" | sed -n 's/.*DELTA=\(-\{0,1\}[0-9]*\).*/\1/p')"
    local ok=1
    [ "$got" = "$want" ] || ok=0
    if [ "$dmax" = "gt0" ]; then [ "${delta:-0}" -gt 0 ] 2>/dev/null || ok=0
    else [ "${delta:-1}" -eq 0 ] 2>/dev/null || ok=0; fi
    if [ "$ok" -eq 1 ]; then printf 'PASS %-42s %s\n' "$label" "$obs"
    else printf 'FAIL %-42s %s (want result=%s delta_%s)\n' "$label" "$obs" "$want" "$dmax"; rc=1; fi
  }

  echo '-- leg 1: trigger absent, transparent socket (control) --'
  set_svm 0; r="$(probe_socket transparent)"; check 'svm=0 transparent' "$r" connected eq0

  echo '-- leg 2: trigger present (Tailscale condition), transparent socket --'
  set_svm 1; r="$(probe_socket transparent)"; check 'svm=1 transparent (the class)' "$r" timeout gt0

  echo '-- leg 3: trigger present + narrow guard --'
  pexec iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN
  r="$(probe_socket transparent)"; check 'svm=1 transparent + guard' "$r" connected eq0
  pexec iptables -t mangle -D CILIUM_PRE_mangle -m mark --mark 0x0f00/0x0f00 -j RETURN || rc=1

  echo '-- leg 4: trigger present, plain socket (transparency is required) --'
  r="$(probe_socket plain)"; check 'svm=1 plain (control)' "$r" connected eq0

  printf '\nmechanism verdict: %s\n' "$([ "$rc" -eq 0 ] && echo 'class reproduced and cleared in this cluster' || echo 'NOT reproduced as expected — see legs above')"
  return "$rc"
}

cmd_all() {
  local rc=0
  cmd_baseline || rc=$?
  [ "$rc" -eq 0 ] || { echo "lane unhealthy before injection — stopping (a repro on a red baseline proves nothing)"; return "$rc"; }
  cmd_inject
  cmd_repro || rc=$?
  cmd_guard || rc=$?
  cmd_revert
  printf '\n-- lane verdict: %s --\n' "$([ "$rc" -eq 0 ] && echo "class reproduced and cleared" || echo "see per-stage verdicts above")"
  return "$rc"
}

# ---------------------------------------------------------------------- dispatch
if [ "${1:-}" = "--verdict-from" ]; then
  [ -n "${3:-}" ] && [ "$3" = "--stage" ] && [ -n "${4:-}" ] || {
    echo "usage: --verdict-from FILE --stage baseline|repro|guard" >&2; exit 2; }
  verdict "$4" "$2"
  exit $?
fi

case "${1:-}" in
  preflight) cmd_preflight ;;
  mechanism) cmd_mechanism ;;
  up) cmd_up ;;
  apply) cmd_apply ;;
  baseline) cmd_baseline ;;
  inject) cmd_inject ;;
  repro) cmd_repro ;;
  guard) cmd_guard ;;
  revert) cmd_revert ;;
  all) cmd_all ;;
  ""|-h|--help) sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) echo "unknown verb: $1 (see --help)" >&2; exit 2 ;;
esac
