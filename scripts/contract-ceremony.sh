#!/usr/bin/env bash
# contract-ceremony.sh — authorized agent lane for one contract payload, end to end.
#
# odd/tasks/refine-secrets-contract.md S9: once the operator authorizes the
# operation (the `bao:auth` KeePassXC pop-up IS the per-operation authorization),
# the agent runs the whole ceremony in ONE shell — apply dry-run, apply, the
# `human-ceremony` puts, converge, the contract gate, audit and audit --live —
# instead of handing the operator a paste list.
#
# The lane never authenticates: no `bao:auth`, no token mint, no keyring, no
# `gh`/`gt`/`podman` credential. If BAO_TOKEN (or VAULT_TOKEN) is unset it
# refuses and prints the hint; the operator pops the token up in the shell that
# runs this script.
#
# MATERIAL boundary (S7): the script never receives a value on the command line,
# never reads one into a variable, never prints one. A `human-ceremony` value is
# staged by the operator in a file under /tmp and reaches OpenBao through a stdin
# redirection (`key=- < /tmp/x`). Logs carry path, property and length only.
#
# Refusals mirror scripts/contract-apply.sh: a refusal names the flag or the
# property, exits non-zero and writes nothing.
#
# Usage: scripts/contract-ceremony.sh --proposal FILE [--contract FILE]
#          [--ceremony-map FILE] [--dry-run | --approved-diff --proposal-sha256 HEX]
#
# Gate: bash scripts/validate-secrets-contract.sh (step e of the lane).

set -euo pipefail

# Byte comparison for the digest and the anchor; never locale-dependent.
export LC_ALL=C

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APPLY="${ROOT}/scripts/contract-apply.sh"
CONTRACT="secrets/contract.yaml"
PROPOSAL=""
CEREMONY_MAP=""
DRY_RUN=0
APPROVED=0
APPROVED_SHA=""

usage() {
  cat <<'EOF'
usage: contract-ceremony.sh --proposal FILE [--contract FILE] [--ceremony-map FILE]
                            [--dry-run | --approved-diff --proposal-sha256 HEX]

  --proposal FILE        proposal YAML: one contract payload entry (shape only)
  --contract FILE        payload contract (default: secrets/contract.yaml)
  --ceremony-map FILE    ceremony staging, one `KEY:/tmp/path` per line; blank
                         lines and `#` comments are ignored. KEY is
                         <contract path>.<property> and must be declared
                         `generator: human-ceremony` in the proposal; PATH must
                         be a regular non-empty file under /tmp staged by the
                         operator. The value reaches OpenBao by stdin
                         redirection (`key=- < /tmp/x`), never through argv,
                         logs or output.
  --dry-run              print the ordered lane [a]-[g] and run only [a]
                         (contract-apply --dry-run: the diff, nothing written)
  --approved-diff        the operator approved the printed diff; required
                         before anything is written
  --proposal-sha256 HEX  digest of the approved proposal; must match the file

The lane is one ordered chain, every step gated on the previous exit 0:
  [a] contract-apply --dry-run    re-prove the diff in this same shell
  [b] contract-apply              insert the entry (FORMA only)
  [c] bao kv patch per map entry  ceremony values, stdin redirection only
  [d] mise run bao:converge       generated/external material, additive
  [e] bash scripts/validate-secrets-contract.sh
  [f] mise run bao:audit          offline audit
  [g] mise run bao:audit --live   needs BAO_TOKEN from eval "$(mise run bao:auth)"

This script never authenticates and never prints a value. --strict-material is
not accepted: it refuses exactly the human-ceremony properties this lane
supplies (docs/conventions/external-secrets-contract.md §11).
EOF
}

die() {
  printf 'ERROR %s\n' "$*" >&2
  exit 1
}
usage_die() {
  printf 'ERROR usage: %s\n' "$*" >&2
  usage >&2
  exit 2
}
warn() { printf 'WARN %s\n' "$*"; }
info() { printf 'INFO %s\n' "$*"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --proposal)
      [[ $# -ge 2 ]] || usage_die "--proposal needs a value"
      PROPOSAL="$2"
      shift 2
      ;;
    --contract)
      [[ $# -ge 2 ]] || usage_die "--contract needs a value"
      CONTRACT="$2"
      shift 2
      ;;
    --ceremony-map)
      [[ $# -ge 2 ]] || usage_die "--ceremony-map needs a value"
      CEREMONY_MAP="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --approved-diff)
      APPROVED=1
      shift
      ;;
    --proposal-sha256)
      [[ $# -ge 2 ]] || usage_die "--proposal-sha256 needs a value"
      APPROVED_SHA="$2"
      shift 2
      ;;
    --strict-material)
      usage_die "--strict-material is not accepted here: it refuses exactly the human-ceremony properties this lane supplies (contract §11); run contract-apply for that check"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage_die "unknown argument: $1"
      ;;
  esac
done

[[ -n "${PROPOSAL}" ]] || usage_die "--proposal is required"

# A path given relative to the caller's cwd wins; otherwise it resolves against
# the repo root, so `--contract secrets/contract.yaml` works from anywhere.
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
[[ -z "${CEREMONY_MAP}" ]] || CEREMONY_MAP="$(resolve_path "${CEREMONY_MAP}")"

[[ -f "${PROPOSAL}" ]] || die "proposal: not found: ${PROPOSAL}"
[[ -f "${CONTRACT}" ]] || die "contract: not found: ${CONTRACT}"
[[ -x "${APPLY}" ]] || die "apply: broker not found or not executable: ${APPLY}"

proposal_json="$(yq -o=json '.' "${PROPOSAL}" 2>/dev/null)" \
  || die "proposal: cannot parse ${PROPOSAL}"
contract_json="$(yq -o=json '.' "${CONTRACT}" 2>/dev/null)" \
  || die "contract: cannot parse ${CONTRACT}"

mount="$(jq -r '.spec.store.mount // empty' <<<"${contract_json}")"
[[ -n "${mount}" ]] || die "contract: spec.store.mount is required"

# The proposal is either the payload entry itself or {"payload": {...}}.
entry="$(jq -c 'if (.payload | type) == "object" then .payload else . end' <<<"${proposal_json}")"
entry_path="$(jq -r '.path // empty' <<<"${entry}")"
[[ -n "${entry_path}" ]] || die "proposal: payload with no path"

# sha256sum is coreutils; keep a fallback so the digest check never depends on a
# tool the operator's shell may lack.
sha256_of() {
  local file="$1" digest
  if command -v sha256sum >/dev/null 2>&1; then
    digest="$(sha256sum -- "${file}")"
  elif command -v shasum >/dev/null 2>&1; then
    digest="$(shasum -a 256 -- "${file}")"
  else
    die "digest: neither sha256sum nor shasum is available"
  fi
  digest="${digest%% *}"
  printf '%s' "${digest,,}"
}

proposal_sha="$(sha256_of "${PROPOSAL}")"

###############################################################################
# Preflight (local, no live step): the ceremony map
###############################################################################

declare -a map_keys=()
declare -a map_files=()
declare -a map_lens=()
declare -A map_seen=()

if [[ -n "${CEREMONY_MAP}" ]]; then
  [[ -f "${CEREMONY_MAP}" ]] || die "ceremony-map: not found: ${CEREMONY_MAP}"

  lineno=0
  while IFS= read -r raw || [[ -n "${raw}" ]]; do
    lineno=$((lineno + 1))
    line="${raw%$'\r'}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -n "${line}" ]] || continue
    [[ "${line}" == \#* ]] && continue

    # A map line carries a location, never a value: `KEY:/tmp/path`. Every
    # refusal below names the line number or the KEY, never the rest of the
    # line: a value typed into the map must not come back out in an error.
    [[ "${line}" != *=* ]] \
      || die "ceremony-map: ${line%%=*}: line ${lineno} carries a value; the map holds KEY:/tmp/path pairs only and the value stays in the file the operator staged"
    [[ "${line}" == *:* ]] \
      || die "ceremony-map: line ${lineno} of ${CEREMONY_MAP} is not KEY:/tmp/path"

    key="${line%%:*}"
    staged="${line#*:}"
    key="${key%"${key##*[![:space:]]}"}"
    staged="${staged#"${staged%%[![:space:]]*}"}"

    [[ -n "${key}" && -n "${staged}" ]] \
      || die "ceremony-map: line ${lineno} of ${CEREMONY_MAP} is not KEY:/tmp/path"
    [[ "${key}" == *.* ]] \
      || die "ceremony-map: ${key} must be <contract path>.<property>"
    [[ -z "${map_seen[${key}]:-}" ]] \
      || die "ceremony-map: ${key} is staged twice; one value per property"
    map_seen["${key}"]=1

    key_path="${key%.*}"
    key_prop="${key##*.}"
    [[ "${key_path}" == "${entry_path}" ]] \
      || die "ceremony-map: ${key} is not on the proposal path ${entry_path}"

    generator="$(jq -r --arg n "${key_prop}" \
      '[.properties[]? | select(.name == $n) | .generator] | first // empty' <<<"${entry}")"
    [[ -n "${generator}" ]] \
      || die "ceremony-map: ${key} is not declared by the proposal"
    [[ "${generator}" == "human-ceremony" ]] \
      || die "ceremony-map: ${key} is declared generator ${generator}; only human-ceremony properties are staged by hand (contract §11)"

    # Staged material lives under /tmp: literal prefix first, then the resolved
    # path so a symlink cannot smuggle a repo or home file into the lane.
    [[ "${staged}" == /tmp/* ]] \
      || die "ceremony-map: ${key} stages ${staged}, which is outside /tmp; the operator stages the value under /tmp"
    resolved="$(realpath -e -- "${staged}" 2>/dev/null)" \
      || die "ceremony-map: ${key} stages ${staged}, which does not exist"
    [[ "${resolved}" == /tmp/* ]] \
      || die "ceremony-map: ${key} stages ${staged}, which resolves to ${resolved} outside /tmp"
    [[ -f "${resolved}" ]] \
      || die "ceremony-map: ${key} stages ${staged}, which is not a regular file"
    len="$(wc -c < "${resolved}")"
    len="${len//[[:space:]]/}"
    [[ "${len}" -gt 0 ]] \
      || die "ceremony-map: ${key} stages an empty file; a zero-length value is not a ceremony"

    map_keys+=("${key}")
    map_files+=("${resolved}")
    map_lens+=("${len}")
  done < "${CEREMONY_MAP}"
fi

# A declared human-ceremony property with no staged file is legal (converge
# preserves it once it exists), so this is a warning, not a refusal.
while IFS= read -r name; do
  [[ -n "${name}" ]] || continue
  [[ -z "${map_seen[${entry_path}.${name}]:-}" ]] || continue
  warn "ceremony: ${entry_path}.${name} is declared human-ceremony with no staged file; converge refuses it while it is still missing"
done < <(jq -r '(.properties // [])[] | select(.generator == "human-ceremony") | .name' <<<"${entry}")

###############################################################################
# Preflight (local, no live step): the approval gate
###############################################################################

if [[ "${DRY_RUN}" -eq 0 ]]; then
  if [[ "${APPROVED}" -eq 0 ]]; then
    die "approval: this lane writes; the operator approves the diff printed by --dry-run and reruns with --approved-diff --proposal-sha256 ${proposal_sha}"
  fi
  [[ -n "${APPROVED_SHA}" ]] \
    || die "approval: --approved-diff needs --proposal-sha256 ${proposal_sha} (the digest the dry-run printed)"
  [[ "${APPROVED_SHA,,}" == "${proposal_sha}" ]] \
    || die "approval: proposal digest is ${proposal_sha}, not ${APPROVED_SHA,,}; the file changed since the diff was approved"

  # The lane never authenticates: it refuses and names the hint instead.
  if [[ -z "${BAO_TOKEN:-}${VAULT_TOKEN:-}" ]]; then
    die "bao-token: BAO_TOKEN is unset; run eval \"\$(mise run bao:auth)\" in this shell first (the KeePassXC pop-up is the authorization for this operation) and rerun"
  fi
elif [[ "${APPROVED}" -eq 1 || -n "${APPROVED_SHA}" ]]; then
  info "ceremony: --dry-run ignores --approved-diff/--proposal-sha256; nothing is written"
fi

###############################################################################
# The lane
###############################################################################

ceremony_command() {
  local i="$1"
  printf 'bao kv patch -mount=%s %s %s=- < %s' \
    "${mount}" "${entry_path}" "${map_keys[${i}]##*.}" "${map_files[${i}]}"
}

# Runs from the repo root so the `mise run` steps resolve the house tasks.
cd "${ROOT}"

if [[ "${DRY_RUN}" -eq 1 ]]; then
  printf '\n== contract ceremony: ordered lane (dry-run, nothing live runs) ==\n'
  printf '  [a] apply --dry-run   scripts/contract-apply.sh --proposal %s --contract %s --dry-run\n' "${PROPOSAL}" "${CONTRACT}"
  printf '  [b] apply             scripts/contract-apply.sh --proposal %s --contract %s\n' "${PROPOSAL}" "${CONTRACT}"
  if [[ "${#map_keys[@]}" -gt 0 ]]; then
    for i in "${!map_keys[@]}"; do
      printf '  [c] ceremony          %s\n' "$(ceremony_command "${i}")"
    done
  else
    printf '  [c] ceremony          (no --ceremony-map: no human-ceremony value staged)\n'
  fi
  printf '  [d] converge          mise run bao:converge -- --contract %s\n' "${CONTRACT}"
  printf '  [e] validate          bash scripts/validate-secrets-contract.sh\n'
  printf '  [f] audit             mise run bao:audit -- --contract %s\n' "${CONTRACT}"
  printf '  [g] audit --live      mise run bao:audit -- --contract %s --live\n' "${CONTRACT}"

  printf '\n== [a] contract-apply --dry-run (diff only, nothing written) ==\n'
  "${APPLY}" --proposal "${PROPOSAL}" --contract "${CONTRACT}" --dry-run

  printf '\nnext: approve the diff above, then run\n'
  printf '      mise run contract:ceremony -- --proposal %s --contract %s' "${PROPOSAL}" "${CONTRACT}"
  [[ -z "${CEREMONY_MAP}" ]] || printf ' --ceremony-map %s' "${CEREMONY_MAP}"
  printf ' --approved-diff --proposal-sha256 %s\n' "${proposal_sha}"
  printf '      steps [b]-[g] then run in one shell and need BAO_TOKEN: eval "$(mise run bao:auth)"\n'
  exit 0
fi

printf '\n== [a] contract-apply --dry-run ==\n'
"${APPLY}" --proposal "${PROPOSAL}" --contract "${CONTRACT}" --dry-run \
  || die "step-a: contract-apply --dry-run refused; nothing written, the lane stopped"

printf '\n== [b] contract-apply (FORMA only) ==\n'
"${APPLY}" --proposal "${PROPOSAL}" --contract "${CONTRACT}" \
  || die "step-b: contract-apply refused; the lane stopped before any live step"

if [[ "${#map_keys[@]}" -gt 0 ]]; then
  printf '\n== [c] ceremony puts (stdin redirection, values never printed) ==\n'
  for i in "${!map_keys[@]}"; do
    info "ceremony: ${map_keys[${i}]} len=${map_lens[${i}]} (stdin from ${map_files[${i}]})"
    # `patch`, never `put`: a KVv2 put replaces the whole record and would wipe
    # the sibling properties (docs/til/2026-11-05-overwrite-is-rotation.md).
    bao kv patch -mount="${mount}" "${entry_path}" "${map_keys[${i}]##*.}=-" < "${map_files[${i}]}" >/dev/null \
      || die "step-c: ceremony put for ${map_keys[${i}]} failed; the lane stopped"
  done
else
  printf '\n== [c] ceremony puts: no --ceremony-map, skipped ==\n'
fi

printf '\n== [d] mise run bao:converge ==\n'
mise run bao:converge -- --contract "${CONTRACT}" \
  || die "step-d: bao:converge failed; the lane stopped"

printf '\n== [e] bash scripts/validate-secrets-contract.sh ==\n'
bash scripts/validate-secrets-contract.sh \
  || die "step-e: the contract gate failed; the lane stopped"

printf '\n== [f] mise run bao:audit ==\n'
mise run bao:audit -- --contract "${CONTRACT}" \
  || die "step-f: bao:audit failed; the lane stopped"

printf '\n== [g] mise run bao:audit --live ==\n'
mise run bao:audit -- --contract "${CONTRACT}" --live \
  || die "step-g: bao:audit --live failed; every earlier step already passed"

printf '\n==> contract ceremony done: %s (apply, ceremony, converge, validate, audit, audit --live)\n' "${entry_path}"
