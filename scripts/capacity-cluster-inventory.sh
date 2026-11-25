#!/usr/bin/env bash
# capacity-cluster-inventory.sh — cluster-wide capacity inventory + gate.
#
# Extends the VM-plane pilot (scripts/capacity-vm-inventory.sh) to every plane:
# apps + infrastructure + system + flux-system + geocode + media. Method is the
# same: the inventory is GENERATED from the checked-in manifests, never
# hand-edited. The snapshot doc (docs/guides/capacity-cluster-plane.md) carries
# a "GENERATED — do not hand-edit" header naming this script; drift is fixed by
# editing the manifests and re-running, never by editing the doc.
#
# What the scheduler sees is live `kubectl describe node` Allocated; this script
# checks what git declares. Lesson 2026-11-25: an apps-only census gave 6130m
# against 11950m live — flux-system core, kube-system, Longhorn instance-manager
# (1440m), nominatim and new media apps were missing. Scan everything.
#
# Exclusions: artx3/ (duplicate tree, would double-count), tests/, docs/,
# src/portfolio vendoring. CronJobs/Jobs are scheduled, NOT steady-state: they
# are reported but excluded from totals. DaemonSets are node-agents with their
# own section in hardware-limits.md: reported in a separate bucket, excluded
# from the app-tier totals, but missing requests still FAIL (Tetragon lesson:
# declaring them is mandatory, a tight limit restarts the agent mid-incident).
#
# Gate (S7 of odd/tasks/resource-management.md) FAILS on:
#   1. steady-state requests > 7000m CPU or > 24Gi memory (absolute caps);
#   2. a workload manifest with containers but no resources.requests;
#   3. a manifest declaring requests without citing hardware-limits.md
#      (tier injustificado — the contract comment).
#
# Usage:
#   ./scripts/capacity-cluster-inventory.sh                 regenerate snapshot
#   ./scripts/capacity-cluster-inventory.sh --check         regenerate to temp
#     and diff; exits non-zero on drift (CI snapshot freshness).
#   ./scripts/capacity-cluster-inventory.sh --gate          run the three gate
#     checks; exits non-zero with ::error:: lines on violation.
#
# Requires: yq, jq on PATH. Read-only apart from the snapshot write. No cluster
# access, no secrets.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
OUT_FILE="$REPO_ROOT/docs/guides/capacity-cluster-plane.md"

MODE="write"
if [[ "${1:-}" == "--check" ]]; then MODE="check"
elif [[ "${1:-}" == "--gate" ]]; then MODE="gate"
elif [[ $# -gt 0 ]]; then echo "Usage: $0 [--check|--gate]" >&2; exit 2; fi

cpu_to_m() {
  local v="$1"
  if [[ "$v" == *m ]]; then echo "${v%m}"
  elif [[ "$v" == "MISSING" || -z "$v" || "$v" == "null" ]]; then echo 0
  else awk -v c="$v" 'BEGIN { printf "%d", c * 1000 }'; fi
}
mem_to_mi() {
  local v="$1"
  case "$v" in
    *Ki) awk -v c="${v%Ki}" 'BEGIN { printf "%d", c / 1024 }' ;;
    *Mi) echo "${v%Mi}" ;;
    *Gi) awk -v c="${v%Gi}" 'BEGIN { printf "%d", c * 1024 }' ;;
    *M) awk -v c="${v%M}" 'BEGIN { printf "%d", c * 1000 / 1024 }' ;;
    *G) awk -v c="${v%G}" 'BEGIN { printf "%d", c * 1000 * 1000 / 1024 }' ;;
    ""|MISSING|null) echo 0 ;;
    *) if [[ "$v" =~ ^[0-9]+$ ]]; then echo "$v"; else echo "UNPARSEABLE:$v (counted as 0)" >&2; echo 0; fi ;;
  esac
}

REQ_CPU_M=0; REQ_MEM_MI=0; LIM_CPU_M=0; LIM_MEM_MI=0
DS_REQ_CPU_M=0; DS_REQ_MEM_MI=0
SCHED_CPU_M=0; SCHED_MEM_MI=0
MISSING=()
UNJUSTIFIED=()
ROWS=""

# Every manifest that can carry containers, minus the duplicates and fixtures.
while IFS= read -r -d '' f; do
  rel="${f#$REPO_ROOT/}"
  ndocs="$(yq eval-all 'documentIndex' "$f" 2>/dev/null | tail -n 1 2>/dev/null || true)"
  [[ "$ndocs" =~ ^[0-9]+$ ]] || continue
  for ((di=0; di<=ndocs; di++)); do
    kind="$(yq eval-all "select(documentIndex == $di) | select(tag == \"!!map\") | .kind // \"\"" "$f" 2>/dev/null || true)"
    [[ -n "$kind" ]] || continue
    # --- app-template HelmRelease nesting ---
    if [[ "$kind" == "HelmRelease" ]]; then
      ctrls="$(yq eval-all "select(documentIndex == $di) | .spec.values.controllers | select(tag == \"!!map\") | keys | .[]" "$f" 2>/dev/null || true)"
      # Native (non-app-template) charts carry resources outside controllers:
      # flat `.spec.values.resources` (gitea chart) or `.spec.values.server`
      # /`.spec.values.statefulset` (victoria single charts). One container
      # class per chart; replicas from values.replicaCount. Lesson 2026-11-26:
      # forgejo + victorialogs were invisible to the census until this.
      if [[ -z "$ctrls" ]]; then
        for fb in ".spec.values.resources" ".spec.values.server.resources" ".spec.values.statefulset.resources"; do
          has="$(yq eval-all "select(documentIndex == $di) | $fb | select(tag == \"!!map\") | has(\"requests\")" "$f" 2>/dev/null || true)"
          [[ "$has" == "true" ]] || continue
          rep="$(yq eval-all "select(documentIndex == $di) | .spec.values.replicaCount // 1" "$f" 2>/dev/null || true)"
          [[ "$rep" =~ ^[0-9]+$ ]] || rep=1
          cname="$(yq eval-all "select(documentIndex == $di) | .metadata.name // \"chart\"" "$f" 2>/dev/null || true)"
          rcpu="$(yq eval-all "select(documentIndex == $di) | $fb.requests.cpu // \"MISSING\"" "$f" 2>/dev/null || true)"
          rmem="$(yq eval-all "select(documentIndex == $di) | $fb.requests.memory // \"MISSING\"" "$f" 2>/dev/null || true)"
          lcpu="$(yq eval-all "select(documentIndex == $di) | $fb.limits.cpu // \"MISSING\"" "$f" 2>/dev/null || true)"
          lmem="$(yq eval-all "select(documentIndex == $di) | $fb.limits.memory // \"MISSING\"" "$f" 2>/dev/null || true)"
          if [[ "$rcpu" == "MISSING" || "$rmem" == "MISSING" ]]; then
            MISSING+=("$rel :: HelmRelease/$cname/native ($fb, replicas=$rep)")
          else
            REQ_CPU_M=$((REQ_CPU_M + $(cpu_to_m "$rcpu") * rep))
            REQ_MEM_MI=$((REQ_MEM_MI + $(mem_to_mi "$rmem") * rep))
          fi
          [[ "$lcpu" != "MISSING" ]] && LIM_CPU_M=$((LIM_CPU_M + $(cpu_to_m "$lcpu") * rep))
          [[ "$lmem" != "MISSING" ]] && LIM_MEM_MI=$((LIM_MEM_MI + $(mem_to_mi "$lmem") * rep))
          ROWS+="| $cname/native [$fb] | $rep | $rcpu / $rmem | $lcpu / $lmem | $rel |"$'\n'
          ctrls="native-covered"
        done
      fi
      [[ -n "$ctrls" ]] || continue
      while IFS= read -r c; do
        [[ -n "$c" ]] || continue
        base=".spec.values.controllers.\"$c\""
        rep="$(yq eval-all "select(documentIndex == $di) | $base.replicas // 1" "$f" 2>/dev/null || true)"
        [[ "$rep" =~ ^[0-9]+$ ]] || rep=1
        for fld in "containers" "initContainers"; do
          names="$(yq eval-all "select(documentIndex == $di) | $base.$fld // {} | keys | .[]" "$f" 2>/dev/null || true)"
          while IFS= read -r n; do
            [[ -n "$n" ]] || continue
            rb="$base.$fld.\"$n\".resources"
            rcpu="$(yq eval-all "select(documentIndex == $di) | $rb.requests.cpu // \"MISSING\"" "$f" 2>/dev/null || true)"
            rmem="$(yq eval-all "select(documentIndex == $di) | $rb.requests.memory // \"MISSING\"" "$f" 2>/dev/null || true)"
            lcpu="$(yq eval-all "select(documentIndex == $di) | $rb.limits.cpu // \"MISSING\"" "$f" 2>/dev/null || true)"
            lmem="$(yq eval-all "select(documentIndex == $di) | $rb.limits.memory // \"MISSING\"" "$f" 2>/dev/null || true)"
            if [[ "$rcpu" == "MISSING" || "$rmem" == "MISSING" ]]; then
              MISSING+=("$rel :: HelmRelease/$c/$fld/$n (replicas=$rep)")
            else
              REQ_CPU_M=$((REQ_CPU_M + $(cpu_to_m "$rcpu") * rep))
              REQ_MEM_MI=$((REQ_MEM_MI + $(mem_to_mi "$rmem") * rep))
            fi
            [[ "$lcpu" != "MISSING" ]] && LIM_CPU_M=$((LIM_CPU_M + $(cpu_to_m "$lcpu") * rep))
            [[ "$lmem" != "MISSING" ]] && LIM_MEM_MI=$((LIM_MEM_MI + $(mem_to_mi "$lmem") * rep))
            ROWS+="| $c/$n | $rep | $rcpu / $rmem | $lcpu / $lmem | $rel |"$'\n'
          done <<< "$names"
        done
      done <<< "$ctrls"
      if ! grep -q "hardware-limits.md" "$f"; then
        UNJUSTIFIED+=("$rel :: HelmRelease (declares requests, no hardware-limits.md citation)")
      fi
      continue
    fi
    # --- native workloads ---
    podspec=""
    case "$kind" in
      Deployment|StatefulSet|DaemonSet|ReplicaSet) podspec=".spec.template.spec" ;;
      Job) podspec=".spec.template.spec" ;;
      CronJob) podspec=".spec.jobTemplate.spec.template.spec" ;;
    esac
    [[ -n "$podspec" ]] || continue
    rep=1
    [[ "$kind" != "CronJob" && "$kind" != "Job" ]] && {
      rep="$(yq eval-all "select(documentIndex == $di) | .spec.replicas // 1" "$f" 2>/dev/null || true)"
      [[ "$rep" =~ ^[0-9]+$ ]] || rep=1
    }
    ncont="$(yq eval-all "select(documentIndex == $di) | $podspec.containers // [] | length" "$f" 2>/dev/null || true)"
    [[ "$ncont" =~ ^[0-9]+$ && "$ncont" -gt 0 ]] || continue
    name="$(yq eval-all "select(documentIndex == $di) | .metadata.name // \"?\"" "$f" 2>/dev/null || true)"
    for ((ci=0; ci<ncont; ci++)); do
      cb="$podspec.containers[$ci]"
      rcpu="$(yq eval-all "select(documentIndex == $di) | $cb.resources.requests.cpu // \"MISSING\"" "$f" 2>/dev/null || true)"
      rmem="$(yq eval-all "select(documentIndex == $di) | $cb.resources.requests.memory // \"MISSING\"" "$f" 2>/dev/null || true)"
      lcpu="$(yq eval-all "select(documentIndex == $di) | $cb.resources.limits.cpu // \"MISSING\"" "$f" 2>/dev/null || true)"
      lmem="$(yq eval-all "select(documentIndex == $di) | $cb.resources.limits.memory // \"MISSING\"" "$f" 2>/dev/null || true)"
      cname="$(yq eval-all "select(documentIndex == $di) | $cb.name // \"c$ci\"" "$f" 2>/dev/null || true)"
      dest="steady"
      [[ "$kind" == "CronJob" || "$kind" == "Job" ]] && dest="sched"
      [[ "$kind" == "DaemonSet" ]] && dest="ds"
      if [[ "$rcpu" == "MISSING" || "$rmem" == "MISSING" ]]; then
        MISSING+=("$rel :: $kind/$name/$cname")
      elif [[ "$dest" == "steady" ]]; then
        REQ_CPU_M=$((REQ_CPU_M + $(cpu_to_m "$rcpu") * rep))
        REQ_MEM_MI=$((REQ_MEM_MI + $(mem_to_mi "$rmem") * rep))
      elif [[ "$dest" == "ds" ]]; then
        DS_REQ_CPU_M=$((DS_REQ_CPU_M + $(cpu_to_m "$rcpu") * rep))
        DS_REQ_MEM_MI=$((DS_REQ_MEM_MI + $(mem_to_mi "$rmem") * rep))
      else
        SCHED_CPU_M=$((SCHED_CPU_M + $(cpu_to_m "$rcpu")))
        SCHED_MEM_MI=$((SCHED_MEM_MI + $(mem_to_mi "$rmem")))
      fi
      [[ "$lcpu" != "MISSING" && "$dest" == "steady" ]] && LIM_CPU_M=$((LIM_CPU_M + $(cpu_to_m "$lcpu") * rep))
      [[ "$lmem" != "MISSING" && "$dest" == "steady" ]] && LIM_MEM_MI=$((LIM_MEM_MI + $(mem_to_mi "$lmem") * rep))
      ROWS+="| $name/$cname [$kind] | $rep | $rcpu / $rmem | $lcpu / $lmem | $rel |"$'\n'
    done
    if [[ "$kind" != "CronJob" && "$kind" != "Job" ]] && ! grep -q "hardware-limits.md" "$f"; then
      if grep -q "requests:" "$f"; then
        UNJUSTIFIED+=("$rel :: $kind/$name (declares requests, no hardware-limits.md citation)")
      fi
    fi
  done
done < <(find "$REPO_ROOT/apps" "$REPO_ROOT/infrastructure" "$REPO_ROOT/clusters" \
  -name "*.yaml" -not -path "*/artx3/*" -not -path "*/k3d/*" -print0 2>/dev/null)

REQ_MEM_GI="$(awk -v m="$REQ_MEM_MI" 'BEGIN { printf "%.2f", m / 1024 }')"
HEAD_CPU_M=$((8000 - REQ_CPU_M))
HEAD_MEM_MI=$((28 * 1024 - REQ_MEM_MI))
CAP_HEAD_CPU_M=$((7000 - REQ_CPU_M))
CAP_HEAD_MEM_MI=$(((24 * 1024) - REQ_MEM_MI))

MISSING_TXT="none"; ((${#MISSING[@]})) && MISSING_TXT="$(printf -- '- %s\n' "${MISSING[@]}")"
UNJUST_TXT="none"; ((${#UNJUSTIFIED[@]})) && UNJUST_TXT="$(printf -- '- %s\n' "${UNJUSTIFIED[@]}")"

DOC="$(cat <<EOF
# Cluster-wide capacity inventory (snapshot)

> GENERATED — do not hand-edit. Regenerate with \`./scripts/capacity-cluster-inventory.sh\`
> (\`--check\` fails on drift, \`--gate\` enforces the caps). Source of truth is the
> manifests in the last column; fix numbers there, then re-run.
>
> Method: same as the VM-plane pilot (scripts/capacity-vm-inventory.sh) extended
> cluster-wide per odd/tasks/resource-management.md. Live scheduler truth is
> \`kubectl describe node\` Allocated; this doc is what git declares.

Node budget (docs/conventions/hardware-limits.md): **8000m CPU / 28Gi memory**
available for workloads (12 threads − 4 reserved; 32GB − 4GB reserved).
Absolute caps: total steady-state requests ≤ 7000m CPU / 24Gi memory.

| Workload/container | Replicas | Requests cpu / mem | Limits cpu / mem | Source manifest |
|--------------------|----------|--------------------|------------------|-----------------|
$ROWS
## Steady-state totals (CronJobs/Jobs excluded — scheduled only; DaemonSets in own bucket)

- Requests: **${REQ_CPU_M}m CPU / ${REQ_MEM_MI}Mi (${REQ_MEM_GI}Gi)**
- Limits: **${LIM_CPU_M}m CPU / ${LIM_MEM_MI}Mi**
- Headroom vs workload budget: **${HEAD_CPU_M}m CPU / ${HEAD_MEM_MI}Mi** free
- Headroom vs absolute request caps: **${CAP_HEAD_CPU_M}m CPU / ${CAP_HEAD_MEM_MI}Mi** free
- DaemonSets (node-agents, own section): **${DS_REQ_CPU_M}m CPU / ${DS_REQ_MEM_MI}Mi**
- Scheduled (CronJob/Job, not steady-state): **${SCHED_CPU_M}m CPU / ${SCHED_MEM_MI}Mi**

## Gate findings

Missing requests:
$MISSING_TXT

Tier without hardware-limits.md citation:
$UNJUST_TXT
EOF
)"

if [[ "$MODE" == "gate" ]]; then
  fail=0
  if ((REQ_CPU_M > 7000)); then echo "::error::capacity-gate: steady-state CPU requests ${REQ_CPU_M}m exceed absolute cap 7000m"; fail=1; fi
  if ((REQ_MEM_MI > 24 * 1024)); then echo "::error::capacity-gate: steady-state memory requests ${REQ_MEM_MI}Mi exceed absolute cap 24Gi"; fail=1; fi
  if ((${#MISSING[@]})); then echo "::error::capacity-gate: ${#MISSING[@]} workload container(s) without resources.requests:"; printf -- '- %s\n' "${MISSING[@]}"; fail=1; fi
  if ((${#UNJUSTIFIED[@]})); then echo "::error::capacity-gate: ${#UNJUSTIFIED[@]} manifest(s) declare requests without hardware-limits.md citation:"; printf -- '- %s\n' "${UNJUSTIFIED[@]}"; fail=1; fi
  ((fail)) && exit 1
  echo "capacity-gate: PASS (${REQ_CPU_M}m CPU / ${REQ_MEM_MI}Mi steady-state)."
  exit 0
fi

if [[ "$MODE" == "check" ]]; then
  TMP="$(mktemp -d)"
  printf '%s\n' "$DOC" > "$TMP/capacity-cluster-plane.md"
  if diff -u "$OUT_FILE" "$TMP/capacity-cluster-plane.md"; then
    echo "capacity-cluster-plane.md in sync."
    rm -rf "$TMP"
  else
    echo "DRIFT: snapshot doc differs from manifests — re-run without --check." >&2
    rm -rf "$TMP"
    exit 1
  fi
else
  printf '%s\n' "$DOC" > "$OUT_FILE"
  echo "Wrote $OUT_FILE"
fi
