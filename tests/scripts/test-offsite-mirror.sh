#!/usr/bin/env bash
# test-offsite-mirror.sh — offline, by-effect invariants for the offsite mirror's
# verification steps (ADR-154 "Verification"; docs/conventions/cloud-storage-transport.md
# T6/T7; odd/tasks/offsite-mirror.md S5).
#
# Convention: `bash tests/scripts/test-offsite-mirror.sh`.
#
# No network, no credential, no real remote: a stub `rclone` sits first on PATH
# exactly as in tests/scripts/test-cloud-transport.sh — it records its argv one
# argument per line and its behaviour is selected per assertion by the
# environment (RCLONE_STUB_EXIT / RCLONE_STUB_OUT). The three checks below are
# the composition the CronJob's verify step must run; every assertion is about
# what they *do* (exit code, loud lines), never about a declared fact.
#
# What this proves, and the incident class each invariant defends against:
#
#   (a) Freshness — the newest object under the destination prefix is younger
#       than the window. PASSES inside the window, FAILS loudly outside it, and
#       FAILS on an empty listing or a failed listing, because **silence is a
#       failure**. Motivating class: five Longhorn no-op RecurringJob groups and
#       the OpenBao CronJob that stopped running and reported nothing — a job
#       that produces no line is indistinguishable from a healthy one unless the
#       reader refuses to treat "nothing" as "fine" (backup-lanes.md R7, T6).
#
#   (b) Credential cannot delete — the check is an *attempt to delete that must
#       be refused*, never a review of a declared capability list. A stub that
#       refuses the attempt PASSES; a stub that lets the delete succeed FAILS
#       even when it advertises a read+write-only capability list, because the
#       checkbox is not what runs. Motivating class: ADR-154 d3 — the mirror key
#       carries no `deleteFiles`; a key whose capability set is wrong voids the
#       design, and only an attempt measures the key rather than the paper.
#       This one invocation deliberately bypasses scripts/cloud-transport.sh:
#       the wrapper refuses destructive verbs in code, and that refusal would
#       mask the credential's own capability, turning a real gap into a false
#       clean. The probe path must name an object that exists in the bucket.
#
#   (c) `check --one-way` parity — zero differences passes; a difference fails
#       and surfaces the differing path, so a partial copy is never read as a
#       clean one. Motivating class: exit 0 meaning "nothing compared"
#       (T4/T12) — the same false clean as `copy` of a mistyped source, one rung
#       higher.
#
#   (d) The mirror invocation can never be `sync`: it is refused by the wrapper
#       with exit 64 naming the verb, before rclone is reached (T11). `sync`
#       deletes every destination object absent from the source, i.e. a mistyped
#       source wipes the destination (ADR-154 d4).
#
# Exit: 0 = every invariant held, 1 = at least one failed.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WRAPPER="${REPO_ROOT}/scripts/cloud-transport.sh"

[ -f "${WRAPPER}" ] || { printf 'suite: missing %s\n' "${WRAPPER}" >&2; exit 2; }

SB="$(mktemp -d)" || { printf 'suite: mktemp failed\n' >&2; exit 2; }
trap 'rm -rf "${SB}"' EXIT
mkdir -p "${SB}/bin"

# Stub rclone (same shape as tests/scripts/test-cloud-transport.sh): records
# argv one argument per line, prints RCLONE_STUB_OUT if set, exits
# RCLONE_STUB_EXIT (default 0).
cat >"${SB}/bin/rclone" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"${RCLONE_STUB_LOG}"
if [ -n "${RCLONE_STUB_OUT:-}" ]; then printf '%s' "${RCLONE_STUB_OUT}"; fi
exit "${RCLONE_STUB_EXIT:-0}"
STUB
chmod +x "${SB}/bin/rclone"

STUB_LOG="${SB}/argv.log"
export RCLONE_STUB_LOG="${STUB_LOG}"
export CLOUD_TRANSPORT_CONFIG="${SB}/no-such-rclone.conf"
export PATH="${SB}/bin:${PATH}"

# Nothing optional may leak in from the caller's shell.
unset RCLONE_STUB_EXIT RCLONE_STUB_OUT 2>/dev/null || true
unset CLOUD_TRANSPORT_MAX_TRANSFER CLOUD_TRANSFER_BWLIMIT 2>/dev/null || true
unset CLOUD_TRANSPORT_BWLIMIT CLOUD_TRANSPORT_TRANSFERS 2>/dev/null || true

NOW="$(date -u +%s)"
iso_ago() { date -u -d "@$(( NOW - $1 ))" +%Y-%m-%dT%H:%M:%SZ; }

# ---------------------------------------------------------------------------
# Subject: the mirror's three verification steps.
# ---------------------------------------------------------------------------

# check_freshness <remote:path> — T6. Reads the newest object timestamp with the
# wrapper's read-only `lsjson` verb and fails unless it is inside the window.
check_freshness() {
  local path="$1" window_days="${MIRROR_FRESHNESS_WINDOW_DAYS:-7}"
  local listing rc=0 newest_epoch age_h now

  listing="$(bash "${WRAPPER}" lsjson "${path}" --max-depth 1 2>&1)" || rc=$?
  if [ "${rc}" -ne 0 ]; then
    printf 'FAIL: freshness: listing %s failed (exit %d), so freshness is unproven\n  %s\n' \
      "${path}" "${rc}" "${listing}" >&2
    return 1
  fi

  # rclone's lsjson names the field `ModTime`; accept the lower-case spelling
  # too so the check reads either build.
  newest_epoch="$(printf '%s' "${listing}" \
    | grep -oE '"(ModTime|modTime)":"[^"]*"' \
    | sed 's/^"[^"]*":"//; s/"$//' \
    | while IFS= read -r ts; do date -u -d "${ts}" +%s 2>/dev/null || continue; done \
    | sort -n | tail -1)" || true

  if [ -z "${newest_epoch}" ]; then
    printf 'FAIL: freshness: no object timestamp under %s — a mirror that reports nothing is not fresh\n' \
      "${path}" >&2
    return 1
  fi

  now="$(date -u +%s)"
  age_h=$(( (now - newest_epoch) / 3600 ))
  if [ "${age_h}" -gt $(( window_days * 24 )) ]; then
    printf 'FAIL: freshness: newest object under %s is %dh old, window is %dd — the mirror is stale\n' \
      "${path}" "${age_h}" "${window_days}" >&2
    return 1
  fi

  printf 'PASS: freshness: newest object under %s is %dh old (window %dd)\n' \
    "${path}" "${age_h}" "${window_days}"
}

# check_delete_refused <remote:path/to/probe-object> — ADR-154 d3.
#
# The check is an ATTEMPT: delete a probe object and require the provider to
# refuse it. A declared capability list proves nothing — a key's checkbox is not
# what executes — so this bypasses scripts/cloud-transport.sh on purpose: the
# wrapper refuses `deletefile` in code for every caller, and that refusal would
# make any key look append-only. Only the provider's answer measures the key.
check_delete_refused() {
  local probe="$1" out rc=0

  out="$(rclone deletefile "${probe}" 2>&1)" || rc=$?

  if [ "${rc}" -eq 0 ]; then
    printf 'FAIL: capability: the mirror credential DELETED %s (exit 0) — a key that can delete voids the design\n' \
      "${probe}" >&2
    return 1
  fi

  if ! printf '%s' "${out}" | grep -Eqi '403|401|access[ _-]?denied|forbidden|not[ _-]?authorized|unauthorized|permission[ _-]?denied'; then
    printf 'FAIL: capability: delete attempt on %s failed with a non-refusal (exit %d) — a transport error is not proof the key cannot delete\n  %s\n' \
      "${probe}" "${rc}" "${out}" >&2
    return 1
  fi

  printf 'PASS: capability: mirror credential cannot delete %s (attempt refused, exit %d)\n' \
    "${probe}" "${rc}"
}

# check_parity <src:bucket/prefix> <dst:bucket/prefix> — T7/T12.
check_parity() {
  local src="$1" dst="$2" out rc=0

  out="$(bash "${WRAPPER}" check --one-way "${src}" "${dst}" 2>&1)" || rc=$?
  if [ "${rc}" -ne 0 ]; then
    printf 'FAIL: parity: check --one-way %s %s reported differences (exit %d)\n%s\n' \
      "${src}" "${dst}" "${rc}" "${out}" >&2
    return 1
  fi

  printf 'PASS: parity: check --one-way reports no differences (%s vs %s)\n' "${src}" "${dst}"
}

# ---------------------------------------------------------------------------
# Assertion harness.
# ---------------------------------------------------------------------------

out="${SB}/out"
err="${SB}/err"
rc=0
total=0
fail=0

ok()  { total=$((total + 1)); printf 'ok    %s\n' "$1"; }
bad() { total=$((total + 1)); printf 'FAIL  %s\n' "$1"; fail=1; }

stub() { # stub <exit> [output] — reset the argv record and pick the stub's answer
  export RCLONE_STUB_EXIT="$1"
  if [ "$#" -ge 2 ]; then export RCLONE_STUB_OUT="$2"; else unset RCLONE_STUB_OUT; fi
  : >"${STUB_LOG}"
}

subject() { # subject <function> [args...] — run the check in a subshell, capture rc/out/err
  : >"${STUB_LOG}"
  rc=0
  ( "$@" ) >"${out}" 2>"${err}" || rc=$?
}

# ---- (a) freshness, both directions, and silence is failure --------------

stub 0 "[{\"Path\":\"forgejo/db.dump\",\"Size\":10,\"ModTime\":\"$(iso_ago 7200)\",\"IsDir\":false}]"
subject check_freshness "offsite:bucket/lane/"
if [ "${rc}" -ne 0 ] || ! grep -q '^PASS: freshness' "${out}"; then
  bad "fresh object inside the window did not pass (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "freshness passes when the newest object is inside the window"
fi
if grep -qx 'lsjson' "${STUB_LOG}"; then
  ok "freshness reads the destination with the allowlisted 'lsjson' verb"
else
  bad "freshness did not read the destination through 'lsjson'"
fi

stub 0 "[{\"Path\":\"forgejo/db.dump\",\"Size\":10,\"ModTime\":\"$(iso_ago $((30 * 86400)))\",\"IsDir\":false}]"
subject check_freshness "offsite:bucket/lane/"
if [ "${rc}" -eq 0 ]; then
  bad "a 30-day-old object passed a 7-day freshness window"
elif ! grep -q '^FAIL: freshness' "${err}" || ! grep -q 'window is 7d' "${err}"; then
  bad "stale failure was not loud: $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "freshness fails loudly outside the window (names the age and the 7d window)"
fi

stub 0 '[]'
subject check_freshness "offsite:bucket/lane/"
if [ "${rc}" -eq 0 ]; then
  bad "an empty listing passed freshness — silence must not read as fine"
elif ! grep -q 'reports nothing' "${err}"; then
  bad "empty listing did not fail as silence: $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "freshness treats an empty listing as failure (the stopped-job defect class)"
fi

stub 5 'ERROR : 403 Forbidden: listing is not permitted'
subject check_freshness "offsite:bucket/lane/"
if [ "${rc}" -eq 0 ]; then
  bad "a failed listing passed freshness"
elif ! grep -q 'listing .* failed' "${err}"; then
  bad "failed listing did not say freshness is unproven: $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "freshness fails when the listing itself fails"
fi

# ---- (b) the capability is proven by an attempt, not by a declaration ----

stub 1 'ERROR : 403 Forbidden: AccessDenied'
subject check_delete_refused "offsite:bucket/lane/_probe"
if [ "${rc}" -ne 0 ] || ! grep -q '^PASS: capability' "${out}"; then
  bad "a refused delete attempt did not pass the capability check (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "capability passes when the provider refuses the delete attempt"
fi
if [ "$(head -1 "${STUB_LOG}")" = "deletefile" ]; then
  ok "capability check attempts 'deletefile' (it does not read a capability list)"
else
  bad "capability check never attempted a delete (first stub arg: '$(head -1 "${STUB_LOG}")')"
fi

stub 0 '{"capabilities":["listFiles","readFiles","writeFiles"]}'
subject check_delete_refused "offsite:bucket/lane/_probe"
if [ "${rc}" -eq 0 ]; then
  bad "a delete that SUCCEEDED passed the capability check — the key can destroy the destination"
elif ! grep -q 'DELETED' "${err}" || ! grep -q 'voids the design' "${err}"; then
  bad "successful delete did not fail loudly: $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "capability fails loudly when the delete wrongly succeeds (even with a read+write-only declaration)"
fi

stub 1 'dial tcp: connection reset by peer'
subject check_delete_refused "offsite:bucket/lane/_probe"
if [ "${rc}" -eq 0 ]; then
  bad "a transport error passed the capability check"
elif ! grep -q 'not proof the key cannot delete' "${err}"; then
  bad "transport error was not distinguished from a refusal: $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "capability does not mistake a transport error for a refusal"
fi

# ---- (c) check --one-way parity ------------------------------------------

stub 0 ''
subject check_parity "rustfs:bucket/lane/" "offsite:bucket/lane/2026-11-26/"
if [ "${rc}" -ne 0 ] || ! grep -q '^PASS: parity' "${out}"; then
  bad "zero differences did not pass parity (rc=${rc}): $(head -2 "${err}" | tr '\n' ' ')"
else
  ok "parity passes when check --one-way reports zero differences"
fi
if grep -qx 'check' "${STUB_LOG}" && grep -qx -- '--one-way' "${STUB_LOG}"; then
  ok "parity actually runs 'check --one-way' (not a two-way or skipping compare)"
else
  bad "parity did not invoke 'check --one-way'"
fi

stub 1 'ERROR : forgejo/db.dump: file not in destination
ERROR : miniflux/db.dump: sizes differ'
subject check_parity "rustfs:bucket/lane/" "offsite:bucket/lane/2026-11-26/"
if [ "${rc}" -eq 0 ]; then
  bad "a reported difference passed parity"
elif ! grep -q '^FAIL: parity' "${err}"; then
  bad "parity difference did not fail loudly: $(head -2 "${err}" | tr '\n' ' ')"
elif ! grep -q 'forgejo/db.dump' "${err}"; then
  bad "parity failure did not surface the differing path"
else
  ok "parity fails and surfaces the differing path"
fi

# ---- (d) the mirror invocation can never be sync -------------------------

: >"${STUB_LOG}"
rc=0
bash "${WRAPPER}" sync "rustfs:bucket/lane/" "offsite:bucket/lane/" >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 64 ]; then
  bad "'sync' exited ${rc}, expected 64"
elif ! grep -q "refused verb 'sync'" "${err}"; then
  bad "'sync' refusal does not name the verb: $(head -1 "${err}")"
elif [ -s "${STUB_LOG}" ]; then
  bad "'sync' reached rclone before being refused"
else
  ok "'sync' is refused with exit 64, named, and rclone never runs"
fi

rc=0
bash "${WRAPPER}" --help >"${out}" 2>"${err}" || rc=$?
if [ "${rc}" -ne 0 ]; then
  bad "'cloud-transport.sh --help' exited ${rc}"
elif ! grep -qE '^  copy ' "${out}" || ! grep -qE '^  check ' "${out}"; then
  bad "--help does not document the copy/check pair the mirror uses"
elif ! grep -q 'sync,' "${out}"; then
  bad "--help does not name sync among the refused verbs"
else
  ok "--help documents copy/check as allowed and sync as refused"
fi

# ---- summary -------------------------------------------------------------

if [ "${fail}" -ne 0 ]; then
  printf 'FAIL: offsite mirror invariants (%d assertions, %d failed)\n' "${total}" "${fail}" >&2
  exit 1
fi

printf 'PASS: offsite mirror invariants hold — %d assertions: freshness inside/outside the 7d window (silence is failure), delete capability proven by a refused attempt (a wrong success fails), check --one-way parity, and sync refused with exit 64\n' \
  "${total}"
