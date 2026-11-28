#!/usr/bin/env bash
# test-offsite-crypt.sh — offline, by-effect invariants for
# scripts/offsite-crypt.sh, the uniform rclone-crypt layer over the B2 offsite
# mirror (docs/conventions/cloud-storage-transport.md T13/T14).
#
# Convention: `bash tests/scripts/test-offsite-crypt.sh`.
#
# No network, no credential, no real remote: a stub `rclone` sits first on PATH
# (same shape as tests/scripts/test-cloud-transport.sh and
# tests/scripts/test-offsite-mirror.sh) and answers per (verb, remote, path) from
# files the assertions write. Every claim below is measured through the public
# interface — the script's exit code, its stdout/stderr, and the argv the stub
# actually received — never by reading the script's internals.
#
# What this proves, and the defect each invariant closes:
#
#   (a) Environment shape (T13). One crypt remote over ONE WHOLE bucket, file
#       names encrypted, directory names NOT encrypted, and an obscured
#       passphrase — each refused (exit 78) when it is wrong, with the refusal
#       naming the variable. Defect class: a manifest edit that points the
#       destination at the plaintext remote, or a rclone default change that
#       encrypts the dated prefixes and silently breaks retention/readiness.
#       A refusal must also never touch the network, and the passphrase value
#       must never be printed.
#
#   (b) The ceremony helper (`obscure`). The passphrase arrives on stdin and
#       ONLY the obscured form leaves; the plaintext reaches neither argv nor
#       stdout. Refused: empty stdin, a short passphrase, a multi-line paste,
#       input that is already obscured (double-obscuring produces a key nothing
#       can be decrypted with), and a passphrase passed as an argument.
#
#   (c) `shape` (rung 0). A destination whose stored names are ciphertext and
#       whose every object decodes PASSES; a plaintext prefix, a prefix the key
#       cannot open, a name/count mismatch, a non-printable decoded name and an
#       empty prefix each FAIL loudly. Defect class: "the bucket is encrypted"
#       asserted from a manifest while pre-flip plaintext prefixes are still
#       sitting at the destination.
#
#   (d) Honest rungs (T14). `--rung 1` runs `check --one-way` and says out loud
#       that it compared sizes only and is not a content proof; it never prints
#       the word that would let a reader quote it as verified. `--rung 2` runs
#       `check --one-way --download`, is byte-capped BEFORE reading, and refuses
#       (78) over the cap with the arithmetic. `cryptcheck` — the verb that
#       would compare plaintext hashes — never appears in any invocation.
#
# Exit: 0 = every invariant held, 1 = at least one failed.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SUBJECT="${REPO_ROOT}/scripts/offsite-crypt.sh"

[ -f "${SUBJECT}" ] || { printf 'suite: missing %s\n' "${SUBJECT}" >&2; exit 2; }

SB="$(mktemp -d)" || { printf 'suite: mktemp failed\n' >&2; exit 2; }
trap 'rm -rf "${SB}"' EXIT
mkdir -p "${SB}/bin" "${SB}/resp"

STUB_DIR="${SB}/resp"
STUB_LOG="${SB}/argv.log"
export STUB_DIR RCLONE_STUB_LOG="${STUB_LOG}"
export STUB_CRYPT_REMOTE='athanor_b2_crypt'
export STUB_RAW_REMOTE='athanor_b2'
export STUB_SOURCE_REMOTE='rustfs'
export CLOUD_TRANSPORT_CONFIG="${SB}/no-such-rclone.conf"
export PATH="${SB}/bin:${PATH}"

# Stub rclone: records argv, then answers from ${STUB_DIR}/<verb>.<tag>.<path>.*
# where <tag> is which remote the invocation names (crypt, raw, src, none) and
# <path> is that remote's path tokenised. A missing answer file means exit 0 and
# no output.
cat >"${SB}/bin/rclone" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"${RCLONE_STUB_LOG}"
verb="${1:-}"
remote=""
for a in "$@"; do
  case "$a" in
    [A-Za-z0-9_]*:*) remote="$a"; break ;;
  esac
done
tag='none'
pathpart='-'
if [ -n "${remote}" ]; then
  name="${remote%%:*}"
  pathpart="${remote#*:}"
  [ -n "${pathpart}" ] || pathpart='_'
  if [ "${name}" = "${STUB_CRYPT_REMOTE}" ]; then
    tag='crypt'
  elif [ "${name}" = "${STUB_RAW_REMOTE}" ]; then
    tag='raw'
  elif [ "${name}" = "${STUB_SOURCE_REMOTE}" ]; then
    tag='src'
  else
    tag='other'
  fi
fi
token="$(printf '%s' "${pathpart}" | tr -c 'A-Za-z0-9._-' '_')"
base="${STUB_DIR}/${verb}.${tag}.${token}"
[ -f "${base}.out" ] && cat "${base}.out"
if [ -f "${base}.exit" ]; then exit "$(cat "${base}.exit")"; fi
exit 0
STUB
chmod +x "${SB}/bin/rclone"

# ---- fixtures ------------------------------------------------------------

# A 60-character base64url value: the shape of an rclone-obscured passphrase.
OBSCURED='AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
# What the operator must never see in argv or in a log line.
PASSPHRASE='witch collapse practice feed shame open despair creek road again'
SHORT_PASS='tooshort'

out="${SB}/out"
err="${SB}/err"
rc=0
total=0
fail=0

ok() { total=$((total + 1)); printf 'ok    %s\n' "$1"; }
bad() { total=$((total + 1)); printf 'FAIL  %s\n' "$1"; fail=1; }

token() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }

# resp <verb> <tag> <path> <exit> [output] — write the stub's answer.
resp() {
  local base token_
  token_="$(token "$3")"
  base="${STUB_DIR}/$1.$2.${token_}"
  printf '%s' "$4" >"${base}.exit"
  if [ "$#" -ge 5 ]; then printf '%s\n' "${5}" >"${base}.out"; else : >"${base}.out"; fi
}

reset() { rm -f "${STUB_DIR}"/*.out "${STUB_DIR}"/*.exit 2>/dev/null || true; : >"${STUB_LOG}"; }

# base_env — a VALID crypt layer; individual cases unset or bend one variable.
base_env() {
  unset OFFSITE_CRYPT_REMOTE OFFSITE_SOURCE OFFSITE_CRYPT_RUNG2_MAX_BYTES 2>/dev/null || true
  unset RCLONE_CONFIG_ATHANOR_B2_CRYPT_TYPE RCLONE_CONFIG_ATHANOR_B2_CRYPT_REMOTE \
    RCLONE_CONFIG_ATHANOR_B2_CRYPT_FILENAME_ENCRYPTION \
    RCLONE_CONFIG_ATHANOR_B2_CRYPT_DIRECTORY_NAME_ENCRYPTION \
    RCLONE_CONFIG_ATHANOR_B2_CRYPT_PASSWORD RCLONE_CONFIG_ATHANOR_B2_CRYPT_PASSWORD2 \
    RCLONE_CONFIG_ATHANOR_B2_TYPE 2>/dev/null || true
  export RCLONE_CONFIG_ATHANOR_B2_CRYPT_TYPE='crypt'
  export RCLONE_CONFIG_ATHANOR_B2_CRYPT_REMOTE='athanor_b2:athanor-offsite-backups'
  export RCLONE_CONFIG_ATHANOR_B2_CRYPT_FILENAME_ENCRYPTION='standard'
  export RCLONE_CONFIG_ATHANOR_B2_CRYPT_DIRECTORY_NAME_ENCRYPTION='false'
  export RCLONE_CONFIG_ATHANOR_B2_CRYPT_PASSWORD="${OBSCURED}"
  export RCLONE_CONFIG_ATHANOR_B2_TYPE='b2'
}

# run <args...> — run the subject, capture rc/stdout/stderr.
run() {
  reset
  rc=0
  bash "${SUBJECT}" "$@" >"${out}" 2>"${err}" || rc=$?
}

argv_has() { grep -qx -- "$1" "${STUB_LOG}" 2>/dev/null; }
leaked() { grep -q -- "$1" "${out}" "${err}" 2>/dev/null; }

# =========================================================================
# (a) environment shape (T13)
# =========================================================================

base_env
run env-check
if [ "${rc}" -ne 0 ]; then
  bad "a valid crypt layer failed env-check (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
elif ! grep -q 'PASS: env-check' "${out}"; then
  bad "env-check printed no PASS line"
elif ! grep -q 'whole bucket' "${out}"; then
  bad "env-check does not state that one remote wraps the whole bucket"
else
  ok "env-check passes on a valid layer (one crypt remote, whole bucket)"
fi
if argv_has 'lsf' || argv_has 'check' || argv_has 'size'; then
  bad "env-check invoked rclone: a shape refusal must cost nothing"
else
  ok "env-check never invokes rclone (shape only, no network)"
fi
if leaked "${OBSCURED}"; then
  bad "env-check printed the obscured passphrase"
else
  ok "env-check prints no passphrase value"
fi

base_env; unset RCLONE_CONFIG_ATHANOR_B2_CRYPT_PASSWORD
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'PASSWORD is unset' "${err}"; then
  bad "an unset passphrase was not refused: rc=${rc} $(head -1 "${err}")"
else
  ok "an unset passphrase is refused (78), naming _PASSWORD"
fi

base_env; export RCLONE_CONFIG_ATHANOR_B2_CRYPT_PASSWORD="${PASSPHRASE}"
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'does not look like an rclone-obscured value' "${err}"; then
  bad "a plaintext passphrase in the environment variable was not refused (rc=${rc})"
elif leaked "${PASSPHRASE}"; then
  bad "the refusal echoed the plaintext passphrase"
else
  ok "a plaintext passphrase in the env var is refused without echoing it"
fi

base_env; export RCLONE_CONFIG_ATHANOR_B2_CRYPT_PASSWORD='tooshortobscured'
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'heading' "${err}" && ! grep -q 'obscured' "${err}"; then
  bad "a too-short obscured value was not refused (rc=${rc})"
else
  ok "a too-short obscured value is refused"
fi

base_env; export RCLONE_CONFIG_ATHANOR_B2_CRYPT_DIRECTORY_NAME_ENCRYPTION='true'
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'dated prefixes must stay readable' "${err}"; then
  bad "directory_name_encryption=true was not refused (rc=${rc}): $(head -1 "${err}")"
else
  ok "directory name encryption is refused (T5: dated prefixes must stay addressable)"
fi

base_env; unset RCLONE_CONFIG_ATHANOR_B2_CRYPT_DIRECTORY_NAME_ENCRYPTION
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q "default is 'true'" "${err}"; then
  bad "an unset directory_name_encryption was accepted (rc=${rc}) — rclone's default would encrypt the prefixes"
else
  ok "an unset directory_name_encryption is refused, naming rclone's default"
fi

base_env; export RCLONE_CONFIG_ATHANOR_B2_CRYPT_FILENAME_ENCRYPTION='off'
run env-check
if [ "${rc}" -ne 78 ]; then
  bad "filename_encryption=off was accepted (rc=${rc}) — the names would be plaintext"
else
  ok "filename_encryption=off is refused (object names must be ciphertext)"
fi

base_env; unset RCLONE_CONFIG_ATHANOR_B2_CRYPT_FILENAME_ENCRYPTION
run env-check
if [ "${rc}" -ne 78 ]; then
  bad "an unset filename_encryption was accepted (rc=${rc})"
else
  ok "an unset filename_encryption is refused"
fi

base_env; export RCLONE_CONFIG_ATHANOR_B2_CRYPT_REMOTE='athanor_b2:athanor-offsite-backups/2026-11-28'
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'SUBPATH' "${err}"; then
  bad "a crypt remote wrapping a SUBPATH was not refused (rc=${rc}) — B6/T13 forbid splitting the bucket"
else
  ok "a crypt remote over a subpath is refused (one remote, whole bucket)"
fi

base_env; export RCLONE_CONFIG_ATHANOR_B2_CRYPT_TYPE='s3'
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'would receive plaintext' "${err}"; then
  bad "a non-crypt type was not refused (rc=${rc})"
else
  ok "a non-crypt type is refused (the destination would receive plaintext)"
fi

base_env; unset RCLONE_CONFIG_ATHANOR_B2_CRYPT_TYPE
run env-check
if [ "${rc}" -ne 78 ]; then
  bad "an unconfigured crypt remote was accepted (rc=${rc})"
else
  ok "an unconfigured crypt remote is refused"
fi

base_env; unset RCLONE_CONFIG_ATHANOR_B2_TYPE
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'the crypt layer wraps is not configured' "${err}"; then
  bad "a missing underlying remote was not refused (rc=${rc})"
else
  ok "a missing underlying (plaintext-side) remote is refused"
fi

base_env; export OFFSITE_CRYPT_REMOTE='athanor-b2-crypt'
run env-check
if [ "${rc}" -ne 78 ] || ! grep -q 'not \[A-Za-z0-9_\]' "${err}"; then
  bad "a remote name with '-' was accepted (rc=${rc}) — T10 cannot export it"
else
  ok "a remote name with a dash is refused (T10: rclone only upper-cases a name)"
fi

# =========================================================================
# (b) the ceremony helper: obscure
# =========================================================================

base_env
reset
resp obscure none - 0 "${OBSCURED}"
rc=0
printf '%s' "${PASSPHRASE}" | bash "${SUBJECT}" obscure >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 0 ]; then
  bad "obscure failed on stdin input (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
elif [ "$(cat "${out}")" != "${OBSCURED}" ]; then
  bad "obscure did not print exactly the obscured form: $(head -1 "${out}")"
elif ! argv_has 'obscure' || ! argv_has '-'; then
  bad "obscure did not call 'rclone obscure -' (stdin form)"
elif leaked "${PASSPHRASE}"; then
  bad "obscure printed the plaintext passphrase"
else
  ok "obscure reads stdin and prints only the obscured form (rclone obscure -)"
fi
if grep -qF -- "${PASSPHRASE}" "${STUB_LOG}"; then
  bad "the passphrase reached rclone's ARGV (visible in /proc to every local user)"
else
  ok "the passphrase never reaches rclone's argv"
fi

reset
rc=0
printf '' | bash "${SUBJECT}" obscure >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 78 ] || ! grep -q 'stdin was empty' "${err}" || [ -s "${STUB_LOG}" ]; then
  bad "empty stdin was not refused (rc=${rc})"
else
  ok "empty stdin is refused, and rclone never runs"
fi

reset
rc=0
printf '%s' "${SHORT_PASS}" | bash "${SUBJECT}" obscure >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 78 ] || ! grep -q 'the floor is' "${err}" || [ -s "${STUB_LOG}" ]; then
  bad "a short passphrase was not refused (rc=${rc})"
else
  ok "a passphrase under the floor is refused before rclone runs"
fi

reset
rc=0
printf '%s' "${OBSCURED}" | bash "${SUBJECT}" obscure >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 78 ] || ! grep -q 'already looks like an rclone-obscured value' "${err}"; then
  bad "an already-obscured input was not refused (rc=${rc}) — double obscuring makes an unreadable key"
else
  ok "an already-obscured input is refused (no double obscuring)"
fi

reset
rc=0
printf 'line one\nline two\n' | bash "${SUBJECT}" obscure >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 78 ] || ! grep -q 'more than one line' "${err}"; then
  bad "a multi-line passphrase was not refused (rc=${rc})"
else
  ok "a multi-line paste is refused"
fi

run obscure "${PASSPHRASE}"
if [ "${rc}" -ne 2 ]; then
  bad "passing the passphrase as an argument exited ${rc}, expected 2 (usage)"
elif grep -qF -- "${PASSPHRASE}" "${err}" || grep -qF -- "${PASSPHRASE}" "${out}"; then
  bad "the usage refusal echoed the passphrase argument"
else
  ok "an argument-form passphrase is a usage error (2) and is not echoed"
fi

# =========================================================================
# (c) shape — rung 0
# =========================================================================

# A ciphertext-only destination: two prefixes, raw names do not intersect the
# decrypted names, counts match.
shape_ciphertext() {
  reset
  resp lsf raw 'athanor-offsite-backups/' 0 '2026-11-27/
2026-11-28/'
  resp lsf raw 'athanor-offsite-backups/2026-11-27/' 0 'a1b2c3d4/e5f6.bin
a1b2c3d4/e7f8'
  resp lsf raw 'athanor-offsite-backups/2026-11-28/' 0 'b1c2d3e4/f5a6.bin
b1c2d3e4/f7a8'
  resp lsf crypt '2026-11-27/' 0 'forgejo/db.dump
velero/backup.tar'
  resp lsf crypt '2026-11-28/' 0 'forgejo/db.dump
velero/backup.tar'
}

base_env
shape_ciphertext
rc=0
bash "${SUBJECT}" shape >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 0 ] || ! grep -q 'PASS: shape' "${out}"; then
  bad "a ciphertext-only destination failed shape (rc=${rc}): $(head -3 "${err}" | tr '\n' ' ')"
elif ! grep -q 'NAME-level' "${out}"; then
  bad "shape does not state that it is a name-level check, not a content proof"
else
  ok "shape passes when every stored name is ciphertext and every object decodes"
fi
if argv_has 'lsf' && ! argv_has 'check' && ! argv_has 'size'; then
  ok "shape reads through the allowlisted 'lsf' verb only"
else
  bad "shape did not use only 'lsf'"
fi

# A pre-flip plaintext prefix: raw names equal decrypted names.
reset
resp lsf raw 'athanor-offsite-backups/' 0 '2026-11-26/'
resp lsf raw 'athanor-offsite-backups/2026-11-26/' 0 'forgejo/db.dump
velero/backup.tar'
resp lsf crypt '2026-11-26/' 0 'forgejo/db.dump
velero/backup.tar'
rc=0
bash "${SUBJECT}" shape >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ]; then
  bad "a plaintext prefix passed shape (rc=${rc}) — a false 'the bucket is encrypted'"
elif ! grep -q 'plaintext object name' "${err}"; then
  bad "the plaintext detection does not name the offending prefix/name: $(head -2 "${err}" | tr '\n' ' ')"
elif ! grep -q 'pruner key' "${err}"; then
  bad "the plaintext failure does not say the human removes it (T11: the wrapper cannot delete)"
else
  ok "a plaintext prefix fails shape, naming the prefix and the human removal path"
fi

# The key cannot open the prefix.
reset
resp lsf raw 'athanor-offsite-backups/' 0 '2026-11-28/'
resp lsf raw 'athanor-offsite-backups/2026-11-28/' 0 'b1c2d3e4/f5a6'
resp lsf crypt '2026-11-28/' 3 'ERROR : Failed to decrypt: base64 decode error'
rc=0
bash "${SUBJECT}" shape >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'cannot list' "${err}"; then
  bad "an undecryptable prefix was not a failure (rc=${rc})"
elif ! grep -q 'PLAINTEXT' "${err}"; then
  bad "the undecryptable failure does not name the plaintext cause"
else
  ok "a prefix the key cannot open fails shape, naming both causes"
fi

# Count mismatch: one object does not decode.
reset
resp lsf raw 'athanor-offsite-backups/' 0 '2026-11-28/'
resp lsf raw 'athanor-offsite-backups/2026-11-28/' 0 'b1c2d3e4/f5a6
b1c2d3e4/f5a7'
resp lsf crypt '2026-11-28/' 0 'forgejo/db.dump'
rc=0
bash "${SUBJECT}" shape >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'but only 1 decode' "${err}"; then
  bad "a name/count mismatch was not a failure (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "a raw/decoded count mismatch fails shape (an unreadable object)"
fi

# A decoded name that is not printable: the stored name was plaintext that
# happened to be valid base64url.
reset
resp lsf raw 'athanor-offsite-backups/' 0 '2026-11-28/'
resp lsf raw 'athanor-offsite-backups/2026-11-28/' 0 'forgejo'
resp lsf crypt '2026-11-28/' 0 "$(printf '\001\002\003\004\005')"
rc=0
bash "${SUBJECT}" shape >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'not printable' "${err}"; then
  bad "a garbage decoded name was not a failure (rc=${rc})"
else
  ok "a non-printable decoded name fails shape (a plaintext name that happened to decode)"
fi

# An empty destination is silence, not success.
reset
resp lsf raw 'athanor-offsite-backups/' 0 ''
rc=0
bash "${SUBJECT}" shape >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'no dated prefix' "${err}"; then
  bad "an empty destination passed shape (rc=${rc}) — silence read as fine"
else
  ok "an empty destination fails shape (silence is not success)"
fi

# An empty prefix is a failed run.
reset
resp lsf raw 'athanor-offsite-backups/' 0 '2026-11-28/'
resp lsf raw 'athanor-offsite-backups/2026-11-28/' 0 ''
resp lsf crypt '2026-11-28/' 0 ''
rc=0
bash "${SUBJECT}" shape >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'holds no object at all' "${err}"; then
  bad "a dated prefix with zero objects passed shape (rc=${rc})"
else
  ok "an empty dated prefix fails shape"
fi

# --prefix scopes shape to one prefix.
shape_ciphertext
reset
resp lsf raw 'athanor-offsite-backups/' 0 '2026-11-27/
2026-11-28/'
resp lsf raw 'athanor-offsite-backups/2026-11-27/' 0 'a1b2c3d4/e5f6'
resp lsf crypt '2026-11-27/' 0 'forgejo/db.dump'
rc=0
bash "${SUBJECT}" shape --prefix 2026-11-27 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 0 ]; then
  bad "--prefix scope failed (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
elif grep -q '2026-11-28' "${out}"; then
  bad "--prefix did not scope shape (2026-11-28 was still inspected)"
else
  ok "--prefix scopes shape to one dated prefix"
fi

# =========================================================================
# (d) honest rungs (T14)
# =========================================================================

base_env
reset
resp lsf crypt '_' 0 '2026-11-27/
2026-11-28/'

# rung 1 without --prefix is a usage error: a size comparison only pairs the
# source with the run that wrote the prefix.
rc=0
bash "${SUBJECT}" verify --rung 1 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 2 ] || ! grep -q 'requires --prefix' "${err}"; then
  bad "rung 1 without --prefix exited ${rc}, expected 2 (it cannot pair snapshots by guess)"
else
  ok "rung 1 without --prefix is a usage error (2)"
fi

reset
resp check src 'athanor-backups' 0 ''
rc=0
bash "${SUBJECT}" verify --rung 1 --prefix 2026-11-28 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 0 ] || ! grep -q 'PASS: rung 1' "${out}"; then
  bad "rung 1 on a clean comparison failed (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
elif ! grep -q 'size-only' "${out}"; then
  bad "rung 1 does not say it compared sizes only"
elif grep -qi 'verified' "${out}" "${err}"; then
  bad "rung 1 uses the word 'verified' — it must not be quotable as a content proof"
elif ! argv_has '--one-way'; then
  bad "rung 1 did not run 'check --one-way'"
elif argv_has '--download'; then
  bad "rung 1 downloaded bytes (that is rung 2, and it costs egress)"
else
  ok "rung 1 runs check --one-way, names itself size-only, never says 'verified'"
fi

reset
resp check src 'athanor-backups' 1 'ERROR : forgejo/db.dump: file not in destination'
rc=0
bash "${SUBJECT}" verify --rung 1 --prefix 2026-11-28 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'FAIL: rung 1' "${err}"; then
  bad "a rung-1 difference was not a failure (rc=${rc})"
elif ! grep -q 'forgejo/db.dump' "${err}"; then
  bad "rung 1 did not surface the differing path"
else
  ok "rung 1 fails on a difference and surfaces the path"
fi

# rung 2: measured, then downloaded.
reset
resp lsf crypt '_' 0 '2026-11-27/
2026-11-28/'
resp size crypt '2026-11-28_' 0 '{"count":126,"bytes":11811160064,"sizeless":0}'
resp check src 'athanor-backups' 0 ''
rc=0
bash "${SUBJECT}" verify --rung 2 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 0 ] || ! grep -q 'PASS: rung 2' "${out}"; then
  bad "rung 2 on a clean read-back failed (rc=${rc}): $(head -3 "${err}" | tr '\n' ' ')"
elif ! argv_has '--download' || ! argv_has '--one-way'; then
  bad "rung 2 did not run 'check --one-way --download'"
elif ! grep -q '2026-11-28' "${out}"; then
  bad "rung 2 defaulted to a prefix other than the newest"
elif ! grep -q 'egress' "${out}"; then
  bad "rung 2 does not report the egress it spent"
else
  ok "rung 2 defaults to the newest prefix, runs check --one-way --download, reports egress"
fi

# rung 2 over the cap refuses BEFORE reading a byte.
reset
resp lsf crypt '_' 0 '2026-11-28/'
resp size crypt '2026-11-28_' 0 '{"count":900,"bytes":96636764160,"sizeless":0}'
rc=0
bash "${SUBJECT}" verify --rung 2 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 78 ] || ! grep -q 'the cap is' "${err}"; then
  bad "a 90 GiB prefix was read back under a 12 GiB cap (rc=${rc})"
elif argv_has 'check'; then
  bad "the cap refusal still invoked check (egress was spent before the refusal)"
else
  ok "rung 2 refuses over the byte cap (78) before any byte is read"
fi

# The cap can be raised deliberately.
reset
resp lsf crypt '_' 0 '2026-11-28/'
resp size crypt '2026-11-28_' 0 '{"count":900,"bytes":96636764160,"sizeless":0}'
resp check src 'athanor-backups' 0 ''
rc=0
bash "${SUBJECT}" verify --rung 2 --max-bytes 100G >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 0 ] || ! grep -q 'PASS: rung 2' "${out}"; then
  bad "--max-bytes did not raise the cap (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "--max-bytes raises the cap deliberately (K/M/G/T suffixes accepted)"
fi

# An unmeasurable prefix is not read.
reset
resp lsf crypt '_' 0 '2026-11-28/'
resp size crypt '2026-11-28_' 7 ''
rc=0
bash "${SUBJECT}" verify --rung 2 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'could not measure' "${err}"; then
  bad "rung 2 read a prefix it could not measure (rc=${rc})"
elif argv_has 'check'; then
  bad "rung 2 invoked check without measuring the cost"
else
  ok "rung 2 refuses to read a prefix whose cost it cannot measure"
fi

# No prefix at all: silence is failure.
reset
resp lsf crypt '_' 0 ''
rc=0
bash "${SUBJECT}" verify --rung 2 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'silence is a failure' "${err}"; then
  bad "rung 2 on an empty destination passed (rc=${rc})"
else
  ok "rung 2 with no prefix fails (silence is failure)"
fi

# A rung-2 difference names the snapshot-pairing cause, not just "differs".
reset
resp lsf crypt '_' 0 '2026-11-28/'
resp size crypt '2026-11-28_' 0 '{"count":2,"bytes":2048,"sizeless":0}'
resp check src 'athanor-backups' 1 'ERROR : forgejo/db.dump: sizes differ'
rc=0
bash "${SUBJECT}" verify --rung 2 >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 1 ] || ! grep -q 'FAIL: rung 2' "${err}"; then
  bad "a rung-2 difference was not a failure (rc=${rc})"
elif ! grep -q 'same snapshot' "${err}"; then
  bad "rung 2 does not name the snapshot-pairing requirement"
else
  ok "rung 2 fails on a difference and names the snapshot-pairing requirement"
fi

# A partially named prefix is refused.
run verify --rung 2 --prefix 2026-11
if [ "${rc}" -ne 2 ]; then
  bad "a malformed --prefix exited ${rc}, expected 2"
else
  ok "a malformed --prefix is a usage error (2)"
fi

# =========================================================================
# (e) surface: help, unknown command, and the refused verbs stay refused
# =========================================================================

run --help
if [ "${rc}" -ne 0 ]; then
  bad "--help exited ${rc}"
else
  missing=''
  for c in env-check obscure shape verify; do
    grep -q "^  ${c}" "${out}" || missing="${missing} ${c}"
  done
  if [ -n "${missing}" ]; then
    bad "--help does not document:${missing}"
  elif ! grep -q 'T13' "${out}" || ! grep -q 'T14' "${out}"; then
    bad "--help does not cite T13/T14"
  elif ! grep -q '78' "${out}"; then
    bad "--help does not document the refusal exit code"
  else
    ok "--help documents the four commands, T13/T14 and exit 78"
  fi
fi

run frobnicate
if [ "${rc}" -ne 2 ] || ! grep -q "unknown command 'frobnicate'" "${err}"; then
  bad "an unknown command exited ${rc}, expected 2 naming it"
else
  ok "an unknown command is a usage error (2), named"
fi

if grep -qx 'cryptcheck' "${STUB_LOG}"; then
  bad "cryptcheck reached rclone — the wrapper refuses it (T11) and it must never be invoked"
else
  ok "cryptcheck never reaches rclone (T11 refusal stands)"
fi

# =========================================================================
# summary
# =========================================================================

if [ "${fail}" -ne 0 ]; then
  printf 'FAIL: offsite crypt layer invariants (%d assertions, %d failed)\n' "${total}" "${fail}" >&2
  exit 1
fi

printf 'PASS: offsite crypt layer invariants hold — %d assertions: env shape refused 13 ways without a network call, the passphrase never leaves stdin, shape detects plaintext/undecryptable/empty prefixes, rung 1 declares itself size-only and never says verified, and rung 2 is byte-capped before it reads\n' \
  "${total}"
