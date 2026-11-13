#!/usr/bin/env bash
# contract-apply.sh — brokered applier for the payload contract (FORMA only).
#
# `contracts/contract.yaml` holds shape (paths, property names, generators,
# rotation fields, targets, consumers) and never MATERIAL; material lives only
# in OpenBao. The harness blocks agents from writing that file, and the manual
# paste ceremony that replaced the write was friction without a security gain
# (odd/tasks/refine-secrets-contract.md S1-S4). So an agent writes a proposal
# YAML under /tmp, this script validates it against
# docs/conventions/external-secrets-contract.md, resolves the alphabetical
# `# --- <app> ---` anchor at runtime (never a hardcoded line number) and
# either prints the unified diff (--dry-run) or inserts the entry.
#
# Accepting the diff and running the converge step is the operator's risk
# decision (S2); the write here is FORMA only. This script never reads,
# generates, prints or writes a value: no `bao` call, no value, no length. A
# property whose material needs a ceremony is declared as
# `generator: human-ceremony` and supplied later by the operator on stdin (S7).
#
# Usage: scripts/contract-apply.sh --proposal FILE [--contract FILE]
#                                  [--dry-run] [--strict-material] [--resume-check]
#
# Gate: bash scripts/validate-secrets-contract.sh (after the insert).

set -euo pipefail

# Alphabetical section ordering is a byte comparison, never locale-dependent.
export LC_ALL=C

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONTRACT="contracts/contract.yaml"
PROPOSAL=""
DRY_RUN=0
STRICT_MATERIAL=0
RESUME_CHECK=0

usage() {
  cat <<'EOF'
usage: contract-apply.sh --proposal FILE [--contract FILE] [--dry-run] [--strict-material]
                         [--resume-check]

  --proposal FILE    proposal YAML: one contract payload entry (shape only)
  --contract FILE    payload contract (default: contracts/contract.yaml)
  --dry-run          print the unified diff and write nothing
  --strict-material  also refuse the properties converge would refuse right
                     now (human-ceremony, external: with the variable unset,
                     preserve on a payload that does not declare it). Off by
                     default: declaring the shape before the ceremony is the
                     point of the broker.
  --resume-check     the entry already ran through this applier in an earlier
                     attempt: re-validate the proposal and prove the live entry
                     is byte-identical to the anchored insert (the same diff,
                     expected empty). Writes nothing; a diverged entry refuses
                     instead of adopting the drift. Used by
                     scripts/contract-ceremony.sh --resume.

The proposal carries names, paths, generators and rotation fields. Any
value-carrying field is refused, because this applier handles no material.
EOF
}

die() {
  printf 'ERROR %s\n' "$*" >&2
  exit 1
}
warn() { printf 'WARN %s\n' "$*"; }
info() { printf 'INFO %s\n' "$*"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --proposal)
      [[ $# -ge 2 ]] || { echo "ERROR usage: --proposal needs a value" >&2; exit 2; }
      PROPOSAL="$2"
      shift 2
      ;;
    --contract)
      [[ $# -ge 2 ]] || { echo "ERROR usage: --contract needs a value" >&2; exit 2; }
      CONTRACT="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --strict-material)
      STRICT_MATERIAL=1
      shift
      ;;
    --resume-check)
      RESUME_CHECK=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR usage: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[[ -n "${PROPOSAL}" ]] || { echo "ERROR usage: --proposal is required" >&2; usage >&2; exit 2; }

# A path given relative to the caller's cwd wins; otherwise it resolves against
# the repo root, so `--contract contracts/contract.yaml` works from anywhere.
resolve_path() {
  local given="$1"
  if [[ "${given}" == /* ]]; then
    printf '%s' "${given}"
    return
  fi
  if [[ -e "${given}" ]]; then
    printf '%s/%s' "$(cd "$(dirname "${given}")" && pwd)" "$(basename "${given}")"
    return
  fi
  printf '%s/%s' "${ROOT}" "${given}"
}

CONTRACT="$(resolve_path "${CONTRACT}")"
PROPOSAL="$(resolve_path "${PROPOSAL}")"

[[ -f "${PROPOSAL}" ]] || die "proposal: not found: ${PROPOSAL}"
[[ -f "${CONTRACT}" ]] || die "contract: not found: ${CONTRACT}"

contract_json="$(yq -o=json '.' "${CONTRACT}" 2>/dev/null)" \
  || die "contract: cannot parse ${CONTRACT}"
[[ "$(jq -r '.kind // empty' <<<"${contract_json}")" == "SecretPayloadContract" ]] \
  || die "contract: ${CONTRACT} is not a SecretPayloadContract"

proposal_json="$(yq -o=json '.' "${PROPOSAL}" 2>/dev/null)" \
  || die "proposal: cannot parse ${PROPOSAL}"

vocabulary="$(jq -r '.spec.responsibilityVocabulary // [] | .[]' <<<"${contract_json}" | paste -sd' ' -)"
[[ -n "${vocabulary}" ]] || die "contract: responsibilityVocabulary is empty"

###############################################################################
# Refuse material on arrival — this applier writes shape only
###############################################################################

leak="$(jq -r '
  [paths(scalars) as $p
   | select($p[-1] | tostring | test("^(value|values|material|data|raw|secretValue)$"))
   | ($p | map(tostring) | join("."))]
  | first // empty
' <<<"${proposal_json}")"
[[ -z "${leak}" ]] \
  || die "material: proposal carries a value at ${leak}; declare generator: human-ceremony and let the operator supply the value on stdin (contract §11)"

# The proposal is either the payload entry itself or {"payload": {...}}.
entry="$(jq -c 'if (.payload | type) == "object" then .payload else . end' <<<"${proposal_json}")"

namespace="$(jq -r '.namespace // empty' <<<"${entry}")"
path="$(jq -r '.path // empty' <<<"${entry}")"
responsibility="$(jq -r '.responsibility // empty' <<<"${entry}")"
secret_name="$(jq -r '.target.secretName // empty' <<<"${entry}")"
notes="$(jq -r '.notes // empty' <<<"${entry}")"

[[ -n "${namespace}" ]] || die "contract-schema: payload with no namespace"
[[ -n "${path}" ]] || die "contract-schema: ${namespace}: payload with no path"
[[ -n "${responsibility}" ]] || die "contract-schema: ${path}: payload with no responsibility"
[[ -n "${secret_name}" ]] || die "contract-schema: ${path}: target.secretName is required"
[[ "$(jq -r '(.target.keys // {}) | length' <<<"${entry}")" -gt 0 ]] \
  || die "contract-schema: ${path}: target.keys is empty"
[[ "$(jq -r '(.properties // []) | length' <<<"${entry}")" -gt 0 ]] \
  || die "contract-schema: ${path}: properties is empty"

id="${namespace}/${secret_name}"

###############################################################################
# Shape rules — mirrors mise/tasks/cluster/bao-audit and bao-converge
###############################################################################

[[ "${path}" == k8s/* ]] \
  || die "key-form: ${path}: contract path must be mount-relative k8s/<ns>/<app>"
[[ "${path#k8s/}" == "${namespace}/"* ]] \
  || die "key-form: ${path}: path must start with k8s/${namespace}/"

case " ${vocabulary} " in
  *" ${responsibility} "*) ;;
  *) die "naming-vocabulary: ${path}: responsibility '${responsibility}' is outside the vocabulary" ;;
esac

app="${secret_name%-${responsibility}}"
if [[ "${secret_name}" != *"-${responsibility}" || -z "${app}" || "${app}" == "${secret_name}" ]]; then
  die "naming-vocabulary: ${path}: target ${secret_name} must be <app>-${responsibility}"
fi

# Closed generator vocabulary (contract §6).
while IFS='|' read -r name generator rotation_class rotation_owner; do
  [[ -n "${name}" ]] || die "contract-schema: ${path}: property with no name"
  [[ "${name}" =~ ^[a-z][a-z0-9_]*$ ]] \
    || die "property-case: ${path}.${name}: contract properties must be snake_case"
  [[ -n "${generator}" ]] || die "contract: ${path}.${name} has no generator"
  [[ -n "${rotation_class}" ]] || die "rotation-class: ${path}.${name} has no rotationClass"
  if [[ "${rotation_class}" == "generated" && -z "${rotation_owner}" ]]; then
    die "rotation-owner: ${path}.${name} is generated but rotationOwner is empty"
  fi

  case "${generator}" in
    random:hex32|random:b64-32|human-ceremony|preserve) ;;
    external:*)
      [[ -n "${generator#external:}" ]] \
        || die "generator: ${path}.${name} declares external: with no environment variable name"
      ;;
    adopt:*)
      [[ -n "${generator#adopt:}" ]] \
        || die "generator: ${path}.${name} declares adopt: with no legacy property"
      ;;
    *)
      die "generator: ${path}.${name} uses unsupported generator ${generator}"
      ;;
  esac

  # Every declared property must be projected onto a Secret key (contract §5).
  jq -e --arg n "${name}" '(.target.keys // {}) | has($n)' <<<"${entry}" >/dev/null \
    || die "target-keys: ${path}: property ${name} has no target.keys entry"

  if [[ "${STRICT_MATERIAL}" -eq 1 ]]; then
    case "${generator}" in
      human-ceremony)
        die "human-ceremony: ${path}.${name} is missing and must be supplied by an operator"
        ;;
      external:*)
        env_name="${generator#external:}"
        printenv "${env_name}" >/dev/null 2>&1 \
          || die "external: ${path}.${name} needs environment variable ${env_name}, which is unset"
        ;;
      preserve)
        jq -e --arg p "${path}" --arg n "${name}" \
          'any(.spec.payloads[]? | select(.path == $p) | .properties[]?; .name == $n)' \
          <<<"${contract_json}" >/dev/null \
          || die "preserve: ${path}.${name} is missing and must not be generated"
        ;;
    esac
  fi
done < <(jq -r '
  (.properties // [])[]
  | [.name, .generator, (.rotationClass // ""), (.rotationOwner // "")]
  | join("|")
' <<<"${entry}")

# target.keys must not project a property the contract does not declare.
while IFS= read -r key; do
  [[ -n "${key}" ]] || continue
  jq -e --arg n "${key}" 'any((.properties // [])[]; .name == $n)' <<<"${entry}" >/dev/null \
    || die "target-keys: ${path}: key ${key} maps no declared property"
done < <(jq -r '(.target.keys // {}) | keys[]' <<<"${entry}")

# Duplicate property declarations inside one proposal.
dupe="$(jq -r '[(.properties // [])[].name] | group_by(.) | map(select(length > 1)) | .[0][0] // empty' <<<"${entry}")"
[[ -z "${dupe}" ]] || die "contract-schema: ${path}: property ${dupe} is declared twice"

###############################################################################
# Collision with the contract as it stands
###############################################################################

target_present=0
if jq -e --arg id "${id}" \
  'any(.spec.payloads[]?; (.namespace + "/" + .target.secretName) == $id)' \
  <<<"${contract_json}" >/dev/null; then
  target_present=1
  [[ "${RESUME_CHECK}" -eq 1 ]] \
    || die "duplicate target ${id}; one payload per Secret"
  info "resume: ${id} is already declared in ${CONTRACT}; proving the entry, not adding it"
elif [[ "${RESUME_CHECK}" -eq 1 ]]; then
  die "resume: ${id} is not in ${CONTRACT}; there is nothing to resume — run without --resume"
fi

# Every property the entry would add is declared already, so this refusal is
# exactly what a resumed attempt expects to see.
if [[ "${target_present}" -eq 0 ]]; then
  while IFS='|' read -r name generator rotation_class; do
    [[ -n "${name}" ]] || continue
    declared="$(jq -r --arg p "${path}" --arg n "${name}" \
      '[.spec.payloads[]? | select(.path == $p) | .properties[]? | select(.name == $n)
        | [.generator, (.rotationClass // "")] | join("|")] | first // ""' <<<"${contract_json}")"
    [[ -n "${declared}" ]] || continue
    declared_generator="${declared%%|*}"
    declared_class="${declared#*|}"
    [[ "${declared_generator}" == "${generator}" && "${declared_class}" == "${rotation_class}" ]] \
      || die "contract: ${path}.${name} is declared with conflicting generators"
    die "contract: ${path}.${name} is already declared by the contract; this applier adds payloads, it never amends them"
  done < <(jq -r '(.properties // [])[] | [.name, .generator, (.rotationClass // "")] | join("|")' <<<"${entry}")
fi

###############################################################################
# Build the block
###############################################################################

# Emit a YAML scalar: plain when unambiguous, double-quoted otherwise.
scalar() {
  local value="$1" plain='^[A-Za-z0-9_][A-Za-z0-9_./@=+~(),:<>-]*$'
  if [[ "${value}" =~ ${plain} ]] && [[ "${value}" != *":" ]]; then
    printf '%s' "${value}"
  else
    printf '"%s"' "${value//\"/\\\"}"
  fi
}

###############################################################################
# Resume check: prove the live entry is the anchored insert (S11)
###############################################################################

# `--resume-check` answers one question: is the entry already in the file exactly
# as the insert below would put it? It drops the target record from a scratch
# copy, replays the very same insertion on that copy and compares the result
# with the live file: an empty diff is the proof, any difference is drift and
# refuses. Drift is never silently adopted.
strip_target_record() {
  local src="$1" out="$2" start="" end="" ds de
  read -r start end < <(awk -v wp="${path}" -v wn="${secret_name}" '
    function close_rec() {
      if (!in_rec) return
      n++
      rs[n] = rec_start
      re[n] = NR - 1
      rp[n] = cur_path
      rn[n] = cur_name
      in_rec = 0
    }
    # A section banner belongs to the record that follows it: the insert always
    # writes its banner with the block, so the banner has to leave with it.
    /^[[:space:]]*# --- / {
      close_rec()
      pending_banner = NR
      next
    }
    /^    - / {
      close_rec()
      in_rec = 1
      rec_start = (pending_banner ? pending_banner : NR)
      pending_banner = 0
      cur_path = ""
      cur_name = ""
    }
    in_rec {
      line = $0
      if (line ~ /^      path: /) {
        sub(/^      path: /, "", line); gsub(/"/, "", line); cur_path = line
      }
      if (line ~ /^        secretName: /) {
        sub(/^        secretName: /, "", line); gsub(/"/, "", line); cur_name = line
      }
    }
    END {
      if (in_rec) { n++; rs[n] = rec_start; re[n] = NR; rp[n] = cur_path; rn[n] = cur_name }
      for (i = 1; i <= n; i++) {
        if (rp[i] == wp && rn[i] == wn) { print rs[i], re[i]; exit }
      }
    }
  ' "${src}")
  [[ -n "${start}" && -n "${end}" ]] || return 1

  # The insertion glues a blank line on each side of the block. Dropping the
  # same glue restores the file the insert started from, so replaying the
  # insert on it must reproduce the live bytes.
  ds="${start}"
  de="${end}"
  local prev_blank next_blank
  read -r prev_blank next_blank < <(awk -v s="${start}" -v e="${end}" '
    { lines[NR] = $0 }
    END {
      pb = 0; nb = 0
      if (s > 1) { t = lines[s-1]; gsub(/[[:space:]]/, "", t); if (t == "") pb = 1 }
      if (e < NR) { t = lines[e+1]; gsub(/[[:space:]]/, "", t); if (t == "") nb = 1 }
      print pb, nb
    }
  ' "${src}")
  [[ "${prev_blank}" -eq 1 ]] && ds=$((start - 1))
  [[ "${next_blank}" -eq 1 ]] && de=$((end + 1))

  awk -v ds="${ds}" -v de="${de}" 'NR < ds || NR > de' "${src}" > "${out}"
  [[ -s "${out}" ]] || return 1
  return 0
}

work="$(mktemp -d)"
cleanup() { rm -rf "${work}"; }
trap cleanup EXIT

block="${work}/block.yaml"
candidate="${work}/candidate.yaml"
anchor_base="${CONTRACT}"
if [[ "${RESUME_CHECK}" -eq 1 ]]; then
  anchor_base="${work}/resume-base.yaml"
  strip_target_record "${CONTRACT}" "${anchor_base}" \
    || die "resume: cannot locate the ${id} record in ${CONTRACT}; nothing written"
fi

prefix="    # --- ${app} "
pad=$((75 - ${#prefix}))
(( pad < 3 )) && pad=3
banner="${prefix}$(printf '%*s' "${pad}" '' | tr ' ' '-')"

{
  printf '%s\n' "${banner}"
  printf '    - namespace: %s\n' "$(scalar "${namespace}")"
  printf '      path: %s\n' "$(scalar "${path}")"
  printf '      responsibility: %s\n' "$(scalar "${responsibility}")"
  printf '      target:\n'
  printf '        secretName: %s\n' "$(scalar "${secret_name}")"
  printf '        keys:\n'
  while IFS='|' read -r key value; do
    [[ -n "${key}" ]] || continue
    printf '          %s: %s\n' "$(scalar "${key}")" "$(scalar "${value}")"
  done < <(jq -r '(.target.keys // {}) | to_entries[] | [.key, .value] | join("|")' <<<"${entry}")
  printf '      properties:\n'
  while IFS='|' read -r name generator rotation_class rotation_owner; do
    [[ -n "${name}" ]] || continue
    [[ -n "${rotation_owner}" ]] || rotation_owner="none"
    printf '        - name: %s\n' "$(scalar "${name}")"
    printf '          generator: %s\n' "$(scalar "${generator}")"
    printf '          rotationClass: %s\n' "$(scalar "${rotation_class}")"
    printf '          rotationOwner: %s\n' "$(scalar "${rotation_owner}")"
  done < <(jq -r '
    (.properties // [])[]
    | [.name, .generator, (.rotationClass // ""), (.rotationOwner // "")]
    | join("|")
  ' <<<"${entry}")
  if [[ "$(jq -r '(.consumers // []) | length' <<<"${entry}")" -gt 0 ]]; then
    printf '      consumers:\n'
    while IFS= read -r consumer; do
      [[ -n "${consumer}" ]] || continue
      printf '        - %s\n' "$(scalar "${consumer}")"
    done < <(jq -r '(.consumers // [])[]' <<<"${entry}")
  else
    printf '      consumers: []\n'
  fi
  [[ -z "${notes}" ]] || printf '      notes: %s\n' "$(scalar "${notes}")"
} > "${block}"

###############################################################################
# Alphabetical anchor, computed at runtime
###############################################################################

insert_line=""
insert_app=""
while IFS=: read -r line_no line_text; do
  [[ -n "${line_no:-}" ]] || continue
  banner_app="$(printf '%s' "${line_text}" \
    | sed -E 's/^[[:space:]]*# ---[[:space:]]*//; s/[[:space:]]*-+[[:space:]]*$//; s/[[:space:]]+$//')"
  [[ -n "${banner_app}" ]] || continue
  # Sections are alphabetical: keep scanning while this banner sorts at or
  # before the new app, so an existing section for the same app stays intact
  # and the block lands at the end of it.
  if [[ "${banner_app}" < "${app}" || "${banner_app}" == "${app}" ]]; then
    continue
  fi
  insert_line="${line_no}"
  insert_app="${banner_app}"
  break
done < <(grep -n '^[[:space:]]*# --- ' "${anchor_base}" || true)

if [[ -n "${insert_line}" ]]; then
  info "anchor: insert before '# --- ${insert_app} ---' at line ${insert_line}:${path}"
  awk -v n="${insert_line}" -v blockf="${block}" '
    NR == n {
      if (prev != "") print ""
      while ((getline line < blockf) > 0) print line
      close(blockf)
      print ""
      print
      prev = $0
      next
    }
    { print; prev = $0 }
  ' "${anchor_base}" > "${candidate}"
else
  info "anchor: append after the final section: ${path}"
  {
    cat "${anchor_base}"
    [[ -z "$(tail -c 1 "${anchor_base}")" ]] || printf '\n'
    printf '\n'
    cat "${block}"
  } > "${candidate}"
fi

###############################################################################
# Prove the merged file before touching the contract
###############################################################################

merged_json="$(yq -o=json '.' "${candidate}" 2>/dev/null)" \
  || die "yaml: the inserted block does not parse; nothing written"

old_count="$(jq -r '.spec.payloads | length' <<<"${contract_json}")"
new_count="$(jq -r '.spec.payloads | length' <<<"${merged_json}")"
if [[ "${RESUME_CHECK}" -eq 1 ]]; then
  # The live file already holds the entry, so the replay must land on the same
  # count: one more means the record was not dropped, one less that it was.
  [[ "${new_count}" -eq "${old_count}" ]] \
    || die "resume: replaying the insert changes the payload count (${old_count} -> ${new_count}); nothing written"
else
  [[ "${new_count}" -eq $((old_count + 1)) ]] \
    || die "yaml: expected one new payload, found $((new_count - old_count)); nothing written"
fi
jq -e --arg id "${id}" \
  '[.spec.payloads[]? | select((.namespace + "/" + .target.secretName) == $id)] | length == 1' \
  <<<"${merged_json}" >/dev/null \
  || die "yaml: the new payload ${id} is not addressable in the merged file; nothing written"
jq -e --arg p "${path}" \
  '[.spec.payloads[]? | select(.path == $p) | .properties[]?.name] | length > 0' \
  <<<"${merged_json}" >/dev/null \
  || die "yaml: the new payload ${path} lost its properties; nothing written"

###############################################################################
# Diff, then write
###############################################################################

# The label is repo-relative only when the contract lives inside the repo; a
# fixture outside it keeps an absolute label.
label="${CONTRACT}"
if [[ "${CONTRACT}" == "${ROOT}/"* ]]; then
  label="${CONTRACT#${ROOT}/}"
fi
candidate_label="proposed: ${label}"
[[ "${RESUME_CHECK}" -eq 1 ]] && candidate_label="replayed insert: ${label}"
diff -u --label "current: ${label}" --label "${candidate_label}" "${CONTRACT}" "${candidate}" || true

if [[ "${RESUME_CHECK}" -eq 1 ]]; then
  cmp -s "${candidate}" "${CONTRACT}" \
    || die "resume: ${id} is in ${label} but not as the anchored insert of this proposal; the drift is not adopted — restore the entry, or remove it and run again without --resume (diff above)"
  info "resume: ${id} in ${label} is byte-identical to the anchored insert; nothing written"
  exit 0
fi

while IFS='|' read -r name generator rotation_class rotation_owner; do
  [[ -n "${name}" ]] || continue
  info "plan: ${path}.${name} generator=${generator} rotationClass=${rotation_class} rotationOwner=${rotation_owner:-none} (shape only; no material handled)"
done < <(jq -r '
  (.properties // [])[]
  | [.name, .generator, (.rotationClass // ""), (.rotationOwner // "")]
  | join("|")
' <<<"${entry}")

if [[ "${DRY_RUN}" -eq 1 ]]; then
  info "contract-apply: dry-run for ${id}; nothing written"
  exit 0
fi

cat "${candidate}" > "${CONTRACT}"
info "contract-apply: wrote ${id} to ${label} (FORMA only)"
cat <<'EOF'
next: bash scripts/validate-secrets-contract.sh && mise run bao:audit
      then the operator runs mise run bao:converge (supply external:/human-ceremony values there)
EOF
