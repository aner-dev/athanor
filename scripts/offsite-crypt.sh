#!/usr/bin/env bash
# offsite-crypt.sh — the uniform rclone-crypt layer over the B2 offsite mirror.
#
# WHY THIS EXISTS. The mirror copies `athanor-backups` — Kopia repository packs,
# CNPG/Barman dumps, the OpenBao raft snapshot, Ente's objects — to a provider we
# rent (ADR-154). Some of that payload is already encrypted by its producer
# (Kopia), some of it is not (a Barman dump, a raft snapshot), and *none* of it
# is safe from the provider reading the object NAMES: a bucket listing alone
# discloses the lane layout, the apps, and the run cadence. This script carries
# the one layer that closes both: a single rclone `crypt` remote over the whole
# destination bucket, so B2 stores ciphertext only.
#
# Rules implemented here (docs/conventions/cloud-storage-transport.md):
#   T2   every rclone access goes through scripts/cloud-transport.sh
#   T5   dated prefixes stay readable (directory names are NOT encrypted)
#   T10  the remote is configured from the environment, never a config file
#   T13  one crypt layer over the whole bucket; the destination stores
#        ciphertext only; file names encrypted, directory names not
#   T14  over a crypt layer rung 1 is ciphertext-only (no plaintext hash
#        exists), so rung 2 — a full read-back — is the only content proof, and
#        it is byte-scoped so a schedule cannot quietly cost a month of egress
#
# Usage:
#   offsite-crypt.sh <command> [options]
#   offsite-crypt.sh --help
#
# Commands:
#   env-check   validate the crypt layer's environment shape; prints the SHAPE,
#               never a value (run it before every copy, and after any change)
#   obscure     read a passphrase on stdin and print ONLY the rclone-obscured
#               form — the one ceremony step, human-driven, output to /tmp
#   shape       prove the destination holds no plaintext object name and that
#               the configured key opens every stored object ("rung 0")
#   verify      the honest verification ladder: --rung 1 (ciphertext only,
#               size-only) or --rung 2 (full read-back, the only content proof)
#
# Environment (a remote is configuration, never material — T10):
#   OFFSITE_CRYPT_REMOTE   crypt remote name (default athanor_b2_crypt);
#                          letters, digits and underscore only
#   RCLONE_CONFIG_<CRYPT>_TYPE=crypt
#   RCLONE_CONFIG_<CRYPT>_REMOTE=<b2 remote>:<bucket>   (bare bucket, no subpath)
#   RCLONE_CONFIG_<CRYPT>_FILENAME_ENCRYPTION=standard
#   RCLONE_CONFIG_<CRYPT>_DIRECTORY_NAME_ENCRYPTION=false
#   RCLONE_CONFIG_<CRYPT>_PASSWORD=<rclone-obscured passphrase>
#   OFFSITE_SOURCE         the source remote+path the rungs compare against
#                          (default rustfs:athanor-backups)
#   OFFSITE_CRYPT_RUNG2_MAX_BYTES
#                          byte cap for one --rung 2 read (default 12 GiB)
#
# Exit codes: 0 pass · 1 verification failed · 2 usage · 78 refused (the
# configuration or the request contradicts T13/T14, and nothing was run).
#
# Procedure and the human ceremony: docs/guides/offsite-crypt-ceremony.md
# Restore drill (the air-gapped key, on a fresh device):
# docs/guides/velero-kopia-verification.md §"The offsite leg's restore drill".

set -uo pipefail

readonly PROG='offsite-crypt'
readonly EX_FAIL=1
readonly EX_USAGE=2
readonly EX_REFUSED=78

# A diceware passphrase is ~45 characters; this floor (≈4 words) exists so a
# typo or a placeholder is refused at ceremony time instead of becoming a key.
readonly MIN_PASSPHRASE_CHARS=20
# rclone's obscured form is base64url of (16-byte IV || ciphertext of the same
# length as the passphrase). 36 bytes encode to 48 base64url characters with no
# padding, so 48 is exactly the floor MIN_PASSPHRASE_CHARS implies.
readonly MIN_OBSCURED_CHARS=48
# One --rung 2 read of the latest prefix. The payload is ≈10.5 GiB (backup-classes
# §6); 12 GiB leaves headroom for growth and refuses a full-history read that
# nobody budgeted (B2 grants egress of 3× average stored bytes).
readonly DEFAULT_RUNG2_MAX_BYTES=$((12 * 1024 * 1024 * 1024))

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly WRAPPER="${SCRIPT_DIR}/cloud-transport.sh"

usage() {
  cat <<'EOF'
offsite-crypt.sh — the uniform rclone-crypt layer over the B2 offsite mirror.

Usage:
  offsite-crypt.sh <command> [options]
  offsite-crypt.sh --help

Commands:
  env-check   Validate the crypt layer's environment shape and print the shape.
              Prints no value: names, booleans, lengths only. Refuses (78) when
              the layer is not whole-bucket, not one remote, not encrypting file
              names, or encrypting directory names (which would break the dated
              prefixes T5 and retention depend on).
  obscure     Read a passphrase from stdin and write ONLY the rclone-obscured
              form to stdout. This is the single ceremony helper: the passphrase
              never enters argv, a repo file, or a transcript, and the obscured
              form is the only thing that reaches OpenBao.
  shape       "rung 0" over the whole bucket (or --prefix): prove that no object
              name at the destination is stored in plaintext, that the raw and
              decrypted listings correspond one-to-one, and that the configured
              key opens every stored object. Name-level only: this is NOT a
              content proof.

  verify --rung 1 --prefix <YYYY-MM-DD>
              "check --one-way" through the crypt remote. Size-only: rclone
              stores no hash of the plaintext for a crypt remote, so no hash is
              compared. Detects objects missing at the destination. Never a
              content proof.
  verify --rung 2 --prefix <YYYY-MM-DD> [--max-bytes N]
              "check --one-way --download" through the crypt remote: every byte
              is read back and authenticated. The ONLY content proof (T14).
              Refused (78) when the prefix exceeds the byte cap, before a single
              byte is read.

Options:
  --prefix <YYYY-MM-DD>   the dated prefix to operate on (default for `shape`
                          and `verify --rung 2`: the newest prefix present;
                          REQUIRED for --rung 1, because a rung-1 comparison only
                          pairs the source with the run that wrote it)
  --max-bytes <N>         byte cap for one rung-2 read; suffixes K, M, G, T are
                          binary (default 12G)

Environment:
  OFFSITE_CRYPT_REMOTE             crypt remote name (default athanor_b2_crypt)
  OFFSITE_SOURCE                   source for the rungs (default rustfs:athanor-backups)
  OFFSITE_CRYPT_RUNG2_MAX_BYTES    default byte cap for --rung 2 (default 12G)

Exit codes: 0 pass · 1 verification failed · 2 usage · 78 refused (nothing ran).

Refused on purpose: `cryptcheck` (the wrapper refuses it, T11 — the verb that
would compare plaintext hashes is deliberately absent from the transport
surface) and every destructive verb (deletion at the destination is a human
action, T11).

Binding rules: docs/conventions/cloud-storage-transport.md (T13/T14).
Procedure: docs/guides/offsite-crypt-ceremony.md.
EOF
}

refuse() {
  printf '%s: refused: %s\n' "${PROG}" "$1" >&2
  printf '%s: nothing was run\n' "${PROG}" >&2
  exit "${EX_REFUSED}"
}

fail() {
  printf '%s: FAIL: %s\n' "${PROG}" "$1" >&2
  exit "${EX_FAIL}"
}

die_usage() {
  printf '%s: %s\n' "${PROG}" "$1" >&2
  printf '%s: run --help\n' "${PROG}" >&2
  exit "${EX_USAGE}"
}

# cfg <remote> <KEY> — the value of RCLONE_CONFIG_<REMOTE>_<KEY>, empty if unset.
# rclone upper-cases a remote name and does NOT translate '-'/'.' to '_' (T10),
# which is why every remote name here is validated to [A-Za-z0-9_] first.
cfg() {
  local remote="$1" key="$2" upper var
  upper="$(printf '%s' "${remote}" | tr '[:lower:]' '[:upper:]')"
  var="RCLONE_CONFIG_${upper}_${key}"
  printf '%s' "${!var:-}"
}

# is_remote_name <name> — T10: letters, digits and underscore only.
is_remote_name() {
  case "$1" in
    '' | *[!A-Za-z0-9_]*) return 1 ;;
  esac
  return 0
}

# is_obscured_shape <value> — does this look like rclone's obscured form?
# rclone's obscuring is base64url of (IV || ciphertext); it is NOT encryption,
# so this only separates "an obscured value" from "somebody pasted the plaintext
# passphrase into the environment by mistake", which is the failure it prevents.
is_obscured_shape() {
  local value="$1"
  [ "${#value}" -ge "${MIN_OBSCURED_CHARS}" ] || return 1
  case "${value}" in
    *[!A-Za-z0-9_-]*) return 1 ;;
  esac
  return 0
}

# ---- environment shape (T13) ---------------------------------------------

crypt_remote=''
raw_remote=''
bucket=''

# check_env — every T13 invariant on the environment, no network, no value out.
# Sets crypt_remote/raw_remote/bucket on success.
check_env() {
  local type_value remote_value filename_enc dir_enc password remote2 raw_type upper

  crypt_remote="${OFFSITE_CRYPT_REMOTE:-athanor_b2_crypt}"

  is_remote_name "${crypt_remote}" \
    || refuse "crypt remote name '${crypt_remote}' is not [A-Za-z0-9_]; rclone upper-cases a remote name and does not translate '-' or '.' to '_' (T10), so such a name cannot be exported as RCLONE_CONFIG_... by a shell"

  upper="$(printf '%s' "${crypt_remote}" | tr '[:lower:]' '[:upper:]')"

  type_value="$(cfg "${crypt_remote}" TYPE)"
  [ -n "${type_value}" ] \
    || refuse "RCLONE_CONFIG_${upper}_TYPE is unset: the crypt remote is not configured, and an unconfigured remote either fails the run or — worse — makes an edit that points at the plaintext remote look harmless"
  [ "${type_value}" = 'crypt' ] \
    || refuse "RCLONE_CONFIG_${upper}_TYPE is '${type_value}', not 'crypt': the destination would receive plaintext"

  remote_value="$(cfg "${crypt_remote}" REMOTE)"
  [ -n "${remote_value}" ] \
    || refuse "RCLONE_CONFIG_${upper}_REMOTE is unset: a crypt remote with no remote option wraps nothing"
  case "${remote_value}" in
    */*)
      refuse "RCLONE_CONFIG_${upper}_REMOTE is '${remote_value}': it names a SUBPATH. T13 wraps the whole bucket — one remote, one key, no per-class or per-lane split (B6), with the dated prefixes as top-level names (T5)"
      ;;
    *:*:*) refuse "RCLONE_CONFIG_${upper}_REMOTE is '${remote_value}': more than one ':' is not a remote:path" ;;
    *:*) ;;
    *) refuse "RCLONE_CONFIG_${upper}_REMOTE is '${remote_value}': expected <remote>:<bucket>" ;;
  esac

  raw_remote="${remote_value%%:*}"
  bucket="${remote_value#*:}"
  [ -n "${raw_remote}" ] && [ -n "${bucket}" ] \
    || refuse "RCLONE_CONFIG_${upper}_REMOTE is '${remote_value}': the remote name or the bucket is empty"
  is_remote_name "${raw_remote}" \
    || refuse "the underlying remote '${raw_remote}' is not [A-Za-z0-9_] (T10)"

  raw_type="$(cfg "${raw_remote}" TYPE)"
  [ -n "${raw_type}" ] \
    || refuse "RCLONE_CONFIG_$(printf '%s' "${raw_remote}" | tr '[:lower:]' '[:upper:]')_TYPE is unset: the remote the crypt layer wraps is not configured in this environment"

  filename_enc="$(cfg "${crypt_remote}" FILENAME_ENCRYPTION)"
  case "${filename_enc}" in
    standard) ;;
    '') refuse "RCLONE_CONFIG_${upper}_FILENAME_ENCRYPTION is unset: rclone's default is 'off', which would store every object name in plaintext (T13)" ;;
    *) refuse "RCLONE_CONFIG_${upper}_FILENAME_ENCRYPTION is '${filename_enc}': only 'standard' is accepted — 'off' discloses the names, and 'obfuscate' keeps the length and the character set of the plaintext name" ;;
  esac

  dir_enc="$(cfg "${crypt_remote}" DIRECTORY_NAME_ENCRYPTION)"
  case "${dir_enc}" in
    false) ;;
    '') refuse "RCLONE_CONFIG_${upper}_DIRECTORY_NAME_ENCRYPTION is unset: rclone's default is 'true', which encrypts the dated prefixes and breaks every name-based tool (T5 dated prefixes, retention by name, the readiness check). Declare it 'false' explicitly so a default change cannot do this silently" ;;
    *) refuse "RCLONE_CONFIG_${upper}_DIRECTORY_NAME_ENCRYPTION is '${dir_enc}': the dated prefixes must stay readable so retention and the freshness check can address them by name (T5); file NAMES are encrypted instead" ;;
  esac

  password="$(cfg "${crypt_remote}" PASSWORD)"
  [ -n "${password}" ] \
    || refuse "RCLONE_CONFIG_${upper}_PASSWORD is unset: the layer has no key. The value is the rclone-obscured form of the operator's passphrase; run '${PROG} obscure' and land it through the contract ceremony"
  is_obscured_shape "${password}" \
    || refuse "RCLONE_CONFIG_${upper}_PASSWORD does not look like an rclone-obscured value (a plaintext passphrase in this variable is a disclosure in every pod spec and every 'kubectl get -o yaml'). It must be ≥${MIN_OBSCURED_CHARS} characters of [A-Za-z0-9_-]: run '${PROG} obscure'"

  # password2 (a separate salt for the filename key) is optional. If it is set it
  # must be obscured material like the password; if it is set *later* the objects
  # written before it become unreadable, which is why the decision is recorded in
  # docs/guides/offsite-crypt-ceremony.md §"One key or two".
  remote2="$(cfg "${crypt_remote}" PASSWORD2)"
  if [ -n "${remote2}" ] && ! is_obscured_shape "${remote2}"; then
    refuse "RCLONE_CONFIG_${upper}_PASSWORD2 is set but does not look obscured; it must be ceremony material like the password"
  fi

  return 0
}

cmd_env_check() {
  local upper password password2_note
  check_env
  upper="$(printf '%s' "${crypt_remote}" | tr '[:lower:]' '[:upper:]')"
  password="$(cfg "${crypt_remote}" PASSWORD)"
  if [ -n "$(cfg "${crypt_remote}" PASSWORD2)" ]; then
    password2_note='set (own salt)'
  else
    password2_note='unset (single air-gapped item — see the ceremony §"One key or two")'
  fi

  printf 'env-check: shape\n'
  printf '  crypt remote              %s (RCLONE_CONFIG_%s_*)\n' "${crypt_remote}" "${upper}"
  printf '  type                      crypt\n'
  printf '  wraps                     %s:%s (whole bucket, no subpath)\n' "${raw_remote}" "${bucket}"
  printf '  filename encryption       standard (object names are ciphertext)\n'
  printf '  directory encryption      false (dated prefixes stay addressable — T5)\n'
  printf '  passphrase                set, obscured, %d chars (value never printed)\n' "${#password}"
  printf '  password2                 %s\n' "${password2_note}"
  printf 'PASS: env-check: one crypt remote over one whole bucket, file names encrypted, directory names readable\n'
}

# ---- obscure (the ceremony helper) ---------------------------------------

cmd_obscure() {
  local pass obscured upper

  [ "$#" -eq 0 ] \
    || die_usage "obscure takes no arguments: the passphrase must arrive on stdin, never in argv"

  if [ -t 0 ]; then
    refuse "stdin is a terminal. This step refuses to prompt: a prompt hides where the value came from and lets a transcript own it. Pipe it in —
  read -s \"PW?passphrase: \" && printf '%s' \"\$PW\" | ${PROG} obscure > /tmp/b2-crypt.obscured"
  fi

  # Command substitution strips trailing newlines, which is what a heredoc or a
  # `printf '%s\n'` adds; an embedded newline is refused below.
  pass="$(cat)"

  [ -n "${pass}" ] || refuse "stdin was empty: nothing to obscure"
  case "${pass}" in
    *$'\n'*) refuse "the passphrase spans more than one line; a diceware passphrase is one line, and a multi-line value is a paste accident" ;;
  esac
  [ "${#pass}" -ge "${MIN_PASSPHRASE_CHARS}" ] \
    || refuse "the passphrase is ${#pass} characters; the floor is ${MIN_PASSPHRASE_CHARS} (≈4 diceware words — the ceremony recommends 6+). A short passphrase is the whole key to the offsite copy"
  if is_obscured_shape "${pass}"; then
    refuse "this input already looks like an rclone-obscured value (≥${MIN_OBSCURED_CHARS} chars of [A-Za-z0-9_-]); obscuring it again would produce a value that no stored object can be decrypted with. Pass the plaintext passphrase, not the output"
  fi

  if ! command -v rclone >/dev/null 2>&1; then
    refuse "rclone is not on PATH. This step needs the rclone binary that produced the objects (the pinned image in the mirror CronJob: docker.io/rclone/rclone:1.76.0) and it never opens a network connection — run it where that binary is, or stage the ceremony from a shell that has it"
  fi

  # `rclone obscure -` reads the passphrase from stdin, so it never appears in
  # argv (which /proc exposes to every local user) or in shell history. The
  # pipeline is the only place the plaintext exists, and it is a pipe.
  obscured="$(printf '%s' "${pass}" | rclone obscure - 2>/dev/null)" \
    || refuse "'rclone obscure -' failed. It is the only supported invocation here: the argv form ('rclone obscure <passphrase>') would put the passphrase in the process table, so there is deliberately no fallback. If the pinned build rejects '-', say so and stop — do not switch to argv"

  if ! is_obscured_shape "${obscured}"; then
    refuse "'rclone obscure -' returned something that is not an obscured value (${#obscured} chars); refusing to emit it"
  fi

  upper="$(printf '%s' "${OFFSITE_CRYPT_REMOTE:-athanor_b2_crypt}" | tr '[:lower:]' '[:upper:]')"
  printf '%s\n' "${obscured}"
  printf '%s: staged the obscured passphrase on stdout (%d chars) for RCLONE_CONFIG_%s_PASSWORD.\n' \
    "${PROG}" "${#obscured}" "${upper}" >&2
  printf '%s: the obscured form is NOT encryption — anyone holding it can read the bucket. Redirect it to the contract ceremony (map → stdin), never to a repo file, and shred the staging file afterwards.\n' \
    "${PROG}" >&2
}

# ---- shape (rung 0) ------------------------------------------------------

# printable_check <name> — is this decrypted name printable ASCII/UTF-8?
# A plaintext name decrypted as base64url yields arbitrary bytes; this is one of
# the four plaintext detectors `shape` reports.
is_printable_name() {
  case "$1" in
    *[!\ -~]*) return 1 ;;
  esac
  return 0
}

cmd_shape() {
  local prefix='' prefixes='' raw_list crypt_list common raw_n crypt_n name offenders p

  while [ "$#" -gt 0 ]; do
    case "$1" in
      --prefix) shift; prefix="${1:-}"; [ -n "${prefix}" ] || die_usage "--prefix needs a value" ;;
      *) die_usage "unknown option '$1'" ;;
    esac
    shift
  done

  check_env

  if [ -n "${prefix}" ]; then
    prefixes="${prefix}"
  else
    prefixes="$(bash "${WRAPPER}" lsf "${raw_remote}:${bucket}/" --dirs-only --max-depth 1 2>&1)" \
      || fail "listing the destination prefixes failed, so nothing about the destination is proven:
${prefixes}"
  fi

  # Strip trailing slashes; drop blank lines.
  prefixes="$(printf '%s\n' "${prefixes}" | sed 's:/*$::' | grep -v '^$' || true)"
  [ -n "${prefixes}" ] \
    || fail "the destination holds no dated prefix. Silence is not success: there is nothing to prove and nothing stored"

  offenders=''
  # shellcheck disable=SC2086 # a whitespace-separated prefix list is the point
  for p in ${prefixes}; do
    raw_list="$(bash "${WRAPPER}" lsf "${raw_remote}:${bucket}/${p}/" --recursive 2>&1)" \
      || fail "listing '${raw_remote}:${bucket}/${p}/' failed, so ciphertext-only is unproven:
${raw_list}"

    # A failed listing through the crypt remote means the key does not open the
    # prefix: either the passphrase is wrong, or the objects were written in
    # plaintext by the plain remote (rclone cannot decrypt those names).
    crypt_list="$(bash "${WRAPPER}" lsf "${crypt_remote}:${p}/" --recursive 2>&1)" \
      || fail "the configured key cannot list '${crypt_remote}:${p}/'. Two causes, and both are defects: (i) the obscured passphrase in OpenBao is not the one the objects were written with, (ii) the prefix was written in PLAINTEXT by the plain remote, so its names do not decrypt:
${crypt_list}"

    raw_list="$(printf '%s\n' "${raw_list}" | grep -v '^$' || true)"
    crypt_list="$(printf '%s\n' "${crypt_list}" | grep -v '^$' || true)"
    raw_n="$(printf '%s\n' "${raw_list}" | grep -c . || true)"
    crypt_n="$(printf '%s\n' "${crypt_list}" | grep -c . || true)"

    # (B) An empty prefix is a broken run, not a small one.
    if [ "${raw_n}" -eq 0 ]; then
      offenders="${offenders}
  ${p}: holds no object at all — a dated prefix with no content is a failed run, not a clean one"
    fi

    # (A) A name that is identical on both sides was never encrypted.
    common="$(comm -12 \
      <(printf '%s\n' "${raw_list}" | sort) \
      <(printf '%s\n' "${crypt_list}" | sort) 2>/dev/null | grep -v '^$' || true)"
    if [ -n "${common}" ]; then
      offenders="${offenders}
  ${p}: plaintext object name(s): $(printf '%s\n' "${common}" | head -3 | tr '\n' ' ')"
    fi

    # (C) One-to-one correspondence: every stored object must decode to a name.
    if [ "${raw_n}" -ne "${crypt_n}" ]; then
      offenders="${offenders}
  ${p}: ${raw_n} stored object(s) but only ${crypt_n} decode with the configured key — ${raw_n}−${crypt_n} object(s) are unreadable (plaintext, or a different passphrase)"
    fi

    # (D) A decoded name that is not printable is base64url garbage, i.e. the
    # stored name was plaintext and happened to decode.
    name="$(printf '%s\n' "${crypt_list}" | while IFS= read -r n; do
      is_printable_name "${n}" || { printf '%s' "${n}"; break; }
    done)"
    if [ -n "${name}" ]; then
      offenders="${offenders}
  ${p}: a decrypted name is not printable — the stored name was not ciphertext of a name"
    fi

    printf 'shape: %s — %s stored object(s), %s decodable through the crypt layer\n' \
      "${p}" "${raw_n}" "${crypt_n}"
  done

  if [ -n "${offenders}" ]; then
    printf '%s: FAIL: the destination is not ciphertext-only:%s\n' "${PROG}" "${offenders}" >&2
    printf '%s: a plaintext prefix is removed by the HUMAN with the pruner key — the wrapper refuses delete/purge in code (T11), and hiding a version instead of deleting it leaves the plaintext in the bucket (see the ceremony doc §"Pre-flip plaintext")\n' "${PROG}" >&2
    exit "${EX_FAIL}"
  fi

  printf 'PASS: shape: every object name at the destination is ciphertext and the configured key opens every object.\n'
  printf 'shape: this is a NAME-level check. It proves nothing about content — rung 2 (--download) is the only content proof (T14).\n'
}

# ---- verify (the honest ladder) ------------------------------------------

# parse_bytes <N[K|M|G|T]> — binary suffixes; prints bytes, refuses garbage.
parse_bytes() {
  local value="$1" number suffix mult
  case "${value}" in
    *[Kk]) mult=1024 suffix='K' ;;
    *[Mm]) mult=$((1024 * 1024)) suffix='M' ;;
    *[Gg]) mult=$((1024 * 1024 * 1024)) suffix='G' ;;
    *[Tt]) mult=$((1024 * 1024 * 1024 * 1024)) suffix='T' ;;
    *) mult=1 suffix='' ;;
  esac
  number="${value%"${suffix}"}"
  case "${number}" in
    '' | *[!0-9]*) die_usage "--max-bytes needs a number with an optional K/M/G/T suffix, got '${value}'" ;;
  esac
  printf '%s' "$((number * mult))"
}

human_gib() {
  awk -v b="$1" 'BEGIN { printf "%.2f GiB", b / 1073741824 }'
}

newest_prefix() {
  bash "${WRAPPER}" lsf "${crypt_remote}:/" --dirs-only --max-depth 1 2>/dev/null \
    | sed 's:/*$::' | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | tail -1
}

# prefix_bytes <prefix> — rclone's size through the crypt layer. Crypt reports
# the decoded (plaintext) size, so this under-states the wire bytes by the 32-byte
# header and 16-byte MAC per 64 KiB chunk (≈0.03%) — the right side to round down.
prefix_bytes() {
  local out bytes
  out="$(bash "${WRAPPER}" size "${crypt_remote}:$1/" --json 2>/dev/null)" || return 1
  bytes="$(printf '%s' "${out}" | sed -n 's/.*"bytes"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -1)"
  [ -n "${bytes}" ] || return 1
  printf '%s' "${bytes}"
}

cmd_verify() {
  local rung='' prefix='' max_bytes_raw="${OFFSITE_CRYPT_RUNG2_MAX_BYTES:-}" max_bytes bytes rc=0 out src

  while [ "$#" -gt 0 ]; do
    case "$1" in
      --rung) shift; rung="${1:-}"; [ -n "${rung}" ] || die_usage "--rung needs 1 or 2" ;;
      --prefix) shift; prefix="${1:-}"; [ -n "${prefix}" ] || die_usage "--prefix needs a value" ;;
      --max-bytes) shift; max_bytes_raw="${1:-}"; [ -n "${max_bytes_raw}" ] || die_usage "--max-bytes needs a value" ;;
      *) die_usage "unknown option '$1'" ;;
    esac
    shift
  done

  case "${rung}" in
    1 | 2) ;;
    '') die_usage "verify needs --rung 1 or --rung 2" ;;
    *) die_usage "--rung takes 1 or 2, got '${rung}'" ;;
  esac

  check_env
  src="${OFFSITE_SOURCE:-rustfs:athanor-backups}"

  if [ -n "${prefix}" ]; then
    case "${prefix}" in
      [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
      *) die_usage "--prefix takes a dated prefix (YYYY-MM-DD), got '${prefix}' — a partially named prefix silently compares the wrong set" ;;
    esac
  elif [ "${rung}" = '1' ]; then
    die_usage "--rung 1 requires --prefix: a size comparison only pairs the source with the run that wrote that prefix, and guessing which run is how a green means nothing"
  else
    prefix="$(newest_prefix)"
    [ -n "${prefix}" ] \
      || fail "no dated prefix at '${crypt_remote}:' — silence is a failure, not a clean run"
  fi

  if [ "${rung}" = '1' ]; then
    out="$(bash "${WRAPPER}" check --one-way "${src}" "${crypt_remote}:${prefix}/" 2>&1)" || rc=$?
    if [ "${rc}" -ne 0 ]; then
      printf '%s: FAIL: rung 1 (ciphertext, size-only) reported differences for %s (exit %d):\n%s\n' \
        "${PROG}" "${prefix}" "${rc}" "${out}" >&2
      exit "${EX_FAIL}"
    fi
    printf '%s: rung 1 (ciphertext, size-only) — %s vs %s: no differences\n' "${PROG}" "${src}" "${crypt_remote}:${prefix}/"
    printf '%s: rung 1 is NOT a content proof. rclone stores no hash of the plaintext for a crypt remote, so this compared sizes only (T14). Do not report this run as proof that the bytes survived.\n' "${PROG}"
    printf 'PASS: rung 1\n'
    return 0
  fi

  # ---- rung 2: the only content proof, byte-capped before it starts ----
  max_bytes="${max_bytes_raw:-${DEFAULT_RUNG2_MAX_BYTES}}"
  max_bytes="$(parse_bytes "${max_bytes}")"

  bytes="$(prefix_bytes "${prefix}")" \
    || fail "could not measure '${crypt_remote}:${prefix}/' before reading it back, so the egress cost of a full download is unknown and the read is not started. A full-history read with no measurement is how a schedule spends a month of egress"

  if [ "${bytes}" -gt "${max_bytes}" ]; then
    refuse "prefix ${prefix} holds $(human_gib "${bytes}") and rung 2 reads it back in full, so it costs that much B2 download; the cap is $(human_gib "${max_bytes}"). Raise it deliberately with --max-bytes (B2 grants egress of 3× average stored bytes), do not remove the check"
  fi

  printf '%s: rung 2 (content, full read-back) — %s, %s\n' "${PROG}" "${prefix}" "$(human_gib "${bytes}")"
  out="$(bash "${WRAPPER}" check --one-way --download "${src}" "${crypt_remote}:${prefix}/" 2>&1)" || rc=$?
  if [ "${rc}" -ne 0 ]; then
    printf '%s: FAIL: rung 2 (content) reported differences for %s (exit %d):\n%s\n' \
      "${PROG}" "${prefix}" "${rc}" "${out}" >&2
    printf '%s: rung 2 requires the source and the prefix to be the same snapshot — run it in the job that wrote the prefix. A later comparison reads a legitimate change as corruption\n' "${PROG}" >&2
    exit "${EX_FAIL}"
  fi

  printf '%s: every byte of %s was read back through the crypt layer and matched the source\n' "${PROG}" "${prefix}"
  printf '%s: egress: ≈%s downloaded by this read. Budget it: B2 grants 3× average stored bytes per month, and the retained peak is S×(N+1) ≈ 90 GB (backup-classes.md §6)\n' \
    "${PROG}" "$(human_gib "${bytes}")"
  printf 'PASS: rung 2\n'
}

# ---- argv ----------------------------------------------------------------

main() {
  [ -f "${WRAPPER}" ] || {
    printf '%s: missing %s (the transport wrapper is the only sanctioned rclone entry point, T2)\n' "${PROG}" "${WRAPPER}" >&2
    exit "${EX_FAIL}"
  }

  local command="${1:-}"
  case "${command}" in
    -h | --help) usage; exit 0 ;;
    '') die_usage 'missing command' ;;
    -*) die_usage "'${command}' is a flag where a command belongs" ;;
  esac
  shift

  case "${command}" in
    env-check) cmd_env_check "$@" ;;
    obscure) cmd_obscure "$@" ;;
    shape) cmd_shape "$@" ;;
    verify) cmd_verify "$@" ;;
    *) die_usage "unknown command '${command}'" ;;
  esac
}

main "$@"
