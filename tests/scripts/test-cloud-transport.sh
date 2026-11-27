#!/usr/bin/env bash
# test-cloud-transport.sh — offline, by-effect invariants for
# scripts/cloud-transport.sh (docs/conventions/cloud-storage-transport.md T2/T4/T11).
#
# Convention: `bash tests/scripts/test-cloud-transport.sh`.
#
# No network, no credential, no real remote: a stub `rclone` sits first on PATH
# and records its argv, so every assertion is about what the wrapper *would*
# execute. The wrapper is exec'd, so the stub's exit code is the wrapper's.
#
# What this proves:
#   (a) every allowlisted verb reaches rclone and is not refused;
#   (b) every destructive verb is refused with exit 64 and names the verb,
#       without invoking rclone at all;
#   (c) the mandatory flags are always injected — `--ask-password=false` on every
#       verb, `--error-on-no-transfer` (+ `--immutable`) on `copy`;
#   (d) a missing verb exits non-zero with a usage line;
#   plus `--help` documents the allowlist, and the delete-family flags and a
#   flag-in-verb-position are refused.
#
# Why (c) is not "always both everywhere": upstream applies
# `--error-on-no-transfer` to the success path of *every* command
# (cmd/cmd.go resolveExitCode), so a read verb would always exit 9 and the exit
# code would stop meaning anything — the false clean this flag exists to close
# would come back through operator fatigue. The pinned behaviour is asserted
# below so a future edit cannot quietly change either half.
#
# Exit: 0 = every invariant held, 1 = at least one failed.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WRAPPER="${REPO_ROOT}/scripts/cloud-transport.sh"

[ -f "${WRAPPER}" ] || { printf 'suite: missing %s\n' "${WRAPPER}" >&2; exit 2; }

SB="$(mktemp -d)" || { printf 'suite: mktemp failed\n' >&2; exit 2; }
trap 'rm -rf "${SB}"' EXIT
mkdir -p "${SB}/bin"

# Stub rclone: records argv one argument per line, always succeeds.
cat >"${SB}/bin/rclone" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"${RCLONE_STUB_LOG}"
exit 0
STUB
chmod +x "${SB}/bin/rclone"

STUB_LOG="${SB}/argv.log"
export RCLONE_STUB_LOG="${STUB_LOG}"
export CLOUD_TRANSPORT_CONFIG="${SB}/no-such-rclone.conf"
export PATH="${SB}/bin:${PATH}"

# Nothing optional may leak in from the caller's shell.
unset CLOUD_TRANSPORT_MAX_TRANSFER CLOUD_TRANSFER_BWLIMIT 2>/dev/null || true
unset CLOUD_TRANSPORT_BWLIMIT CLOUD_TRANSPORT_TRANSFERS 2>/dev/null || true

fail=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; fail=1; }

ALLOWED=(copy check lsjson lsf size hashsum about version listremotes)
DENIED=(
  sync delete deletefile purge move moveto copyto copyurl bisync cleanup dedupe
  backend mount serve ncdu touch settier config selfupdate link test rc rcd
  obscure authorize archive convmv cryptdecode
  # never-implemented verbs that must still be refused
  lsd ls lsl
)

out="${SB}/out"
err="${SB}/err"
rc=0

# run <args...> — resets the argv record, runs the wrapper, sets rc/out/err.
run() {
  : >"${STUB_LOG}"
  rc=0
  bash "${WRAPPER}" "$@" >"${out}" 2>"${err}" || rc=$?
}

argv_has() { grep -qx -- "$1" "${STUB_LOG}" 2>/dev/null; }

# ---- (a) every allowlisted verb is accepted ------------------------------

for verb in "${ALLOWED[@]}"; do
  run "${verb}" "src:bucket/prefix" "dst:bucket/prefix"
  if [ "${rc}" -eq 64 ]; then
    bad "allowlisted verb '${verb}' was refused (exit 64)"
    continue
  fi
  if [ "${rc}" -ne 0 ]; then
    bad "allowlisted verb '${verb}' exited ${rc}: $(head -2 "${err}" | tr '\n' ' ')"
    continue
  fi
  if [ ! -s "${STUB_LOG}" ]; then
    bad "allowlisted verb '${verb}' never reached rclone"
    continue
  fi
  if [ "$(head -1 "${STUB_LOG}")" != "${verb}" ]; then
    bad "allowlisted verb '${verb}' reached rclone as '$(head -1 "${STUB_LOG}")'"
    continue
  fi
  ok "allowlisted verb '${verb}' reaches rclone"
done

# A non-transfer verb must not drag transfer-only flags (see header).
run check --one-way "src:bucket/" "dst:bucket/"
if argv_has '--error-on-no-transfer'; then
  bad "'check' carries --error-on-no-transfer (would exit 9 on every clean check)"
else
  ok "'check' stays exit-0 clean: no --error-on-no-transfer"
fi

# ---- (b) every destructive verb is refused, naming the verb --------------

for verb in "${DENIED[@]}"; do
  run "${verb}" "dst:bucket/prefix"
  if [ "${rc}" -ne 64 ]; then
    bad "destructive verb '${verb}' exited ${rc}, expected 64"
    continue
  fi
  if ! grep -q "refused verb '${verb}'" "${err}"; then
    bad "refusal of '${verb}' does not name the verb: $(head -1 "${err}")"
    continue
  fi
  if [ -s "${STUB_LOG}" ]; then
    bad "destructive verb '${verb}' reached rclone before being refused"
    continue
  fi
  ok "destructive verb '${verb}' refused (exit 64, named, rclone never ran)"
done

# Delete-family flags are refused even on an allowlisted verb.
for flag in --delete-excluded --delete-before --delete-during --delete-after; do
  run copy "src:bucket/" "dst:bucket/" "${flag}"
  if [ "${rc}" -ne 64 ] || [ -s "${STUB_LOG}" ]; then
    bad "flag ${flag} was accepted on copy (rc=${rc})"
  else
    ok "flag ${flag} refused on copy"
  fi
done

# A flag where the verb belongs is a refusal, not a pass-through.
run --dry-run copy "src:bucket/" "dst:bucket/"
if [ "${rc}" -ne 64 ] || [ -s "${STUB_LOG}" ]; then
  bad "a flag in verb position was accepted (rc=${rc})"
else
  ok "a flag in verb position is refused"
fi

# ---- (c) mandatory flags are always injected -----------------------------

for verb in "${ALLOWED[@]}"; do
  run "${verb}" "src:bucket/" "dst:bucket/"
  if argv_has '--ask-password=false'; then
    ok "'${verb}' carries --ask-password=false"
  else
    bad "'${verb}' is missing --ask-password=false"
  fi
done

run copy "src:bucket/lane/" "dst:bucket/lane/2026-11-26/"
for flag in --error-on-no-transfer --immutable; do
  if argv_has "${flag}"; then
    ok "'copy' carries ${flag}"
  else
    bad "'copy' is missing ${flag}"
  fi
done

if argv_has "$(printf '%s' "${CLOUD_TRANSPORT_CONFIG}")" || grep -qx -e "${CLOUD_TRANSPORT_CONFIG}" "${STUB_LOG}"; then
  ok "'copy' carries the deterministic --config path"
else
  bad "'copy' did not pass the configured --config path"
fi

# Caller-supplied flags still reach rclone (the wrapper is a filter, not a wall).
run copy "src:bucket/" "dst:bucket/" --dry-run --stats-one-line
if grep -qx -- '--dry-run' "${STUB_LOG}"; then
  ok "caller flags are forwarded to rclone"
else
  bad "caller flags were dropped by the wrapper"
fi

# ---- (d) a missing verb is a usage error, not a silent success -----------

run
if [ "${rc}" -eq 0 ]; then
  bad "no-verb invocation exited 0"
elif ! grep -qi 'usage' "${err}"; then
  bad "no-verb invocation printed no usage line: $(head -1 "${err}")"
else
  ok "no-verb invocation exits ${rc} with a usage line"
fi

# ---- --help documents the allowlist --------------------------------------

run --help
if [ "${rc}" -ne 0 ]; then
  bad "--help exited ${rc}"
else
  missing=""
  for verb in "${ALLOWED[@]}"; do
    grep -q "  ${verb} " "${out}" || missing="${missing} ${verb}"
  done
  if [ -n "${missing}" ]; then
    bad "--help does not document:${missing}"
  elif ! grep -q 'Refused (exit 64, naming the verb)' "${out}"; then
    bad "--help does not state the refusal policy"
  else
    ok "--help documents the nine allowed verbs and the refusal policy"
  fi
fi

# ---- summary -------------------------------------------------------------

if [ "${fail}" -ne 0 ]; then
  printf 'FAIL: cloud-transport wrapper invariants\n' >&2
  exit 1
fi

printf 'PASS: cloud-transport allowlists 9 verbs, refuses %d verbs by name with exit 64 (rclone never invoked), and injects --ask-password=false always plus --error-on-no-transfer+--immutable on copy\n' \
  "${#DENIED[@]}"
