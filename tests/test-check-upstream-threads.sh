#!/usr/bin/env bash
# scripts/test-check-upstream-threads.sh — stubbed-source test for
# scripts/check-upstream-threads.sh (.agents/skills/watcher-author/SKILL.md
# Output Contract: green→green silent in --cron, transition→loud once,
# unreachable→exit 2, NTFY_URL guard, and NO live dependency).
#
# No network, no credential, no cluster: the two credential harnesses are
# replaced by stub scripts in a temp dir (UPSTREAM_THREADS_HARNESS_DIR — the
# same seam a fake `kubectl` gives tests/test-check-runner-path.sh), `curl` is a
# stub on PATH that records each push, and the state file lives in the temp dir.
#
# Convention: `bash tests/test-check-upstream-threads.sh` (exit 0 = pass).

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
target="${ROOT}/scripts/check-upstream-threads.sh"
[[ -x "${target}" ]] || { echo "FAIL: ${target} is missing or not executable" >&2; exit 1; }

STUB="$(mktemp -d)"
trap 'rm -rf "${STUB}"' EXIT

mkdir -p "${STUB}/fixtures" "${STUB}/harness" "${STUB}/bin"
export XDG_STATE_HOME="${STUB}/xdg"
STATE="${STUB}/upstream-threads.state"
PUSH_LOG="${STUB}/pushes.log"

# --- stubbed sources -------------------------------------------------------
# gt-harness stub: maps the Forgejo API endpoint to a fixture file.
cat >"${STUB}/harness/gt-harness.sh" <<'STUB_GT'
#!/usr/bin/env bash
set -euo pipefail
stub="${STUB_DIR}"
[[ -f "${stub}/forgejo.down" ]] && { echo "stub gt-harness: forgejo unreachable" >&2; exit 1; }
endpoint="${!#}"
case "${endpoint}" in
  *"issues/933"*)  f=issues-933.json ;;
  *"issues/809"*)  f=issues-809.json ;;
  *"issues/399"*)  f=issues-399.json ;;
  *"issues/1031"*) f=issues-1031.json ;;
  *"issues?"*)     f=issues-list.json ;;
  *) echo "stub gt-harness: unknown endpoint ${endpoint}" >&2; exit 1 ;;
esac
cat "${stub}/fixtures/${f}"
STUB_GT

# gh-harness stub: the notifications lane (no-op push) + the GraphQL row.
cat >"${STUB}/harness/gh-harness.sh" <<'STUB_GH'
#!/usr/bin/env bash
set -euo pipefail
stub="${STUB_DIR}"
case " $* " in
  *" notify-push "*)
    [[ -f "${stub}/gh.down" ]] && { echo "stub gh-harness: notifications API 403" >&2; exit 1; }
    echo "# notifications pushed: 0" >&2
    exit 0 ;;
  *" graphql "*)
    [[ -f "${stub}/github.down" ]] && { echo "stub gh-harness: graphql unreachable" >&2; exit 1; }
    cat "${stub}/fixtures/github-15022.json" ;;
  *) echo "stub gh-harness: unsupported args: $*" >&2; exit 2 ;;
esac
STUB_GH

# curl stub: records the topic URL and the pushed body, never leaves the box.
cat >"${STUB}/bin/curl" <<'STUB_CURL'
#!/usr/bin/env bash
set -euo pipefail
stub="${STUB_DIR}"
[[ -f "${stub}/curl.fail" ]] && exit 22
url="${!#}"
body=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -d) body="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done
printf 'TOPIC=%s\n%s\n---\n' "${url}" "${body}" >>"${stub}/pushes.log"
exit 0
STUB_CURL

chmod +x "${STUB}/harness/gt-harness.sh" "${STUB}/harness/gh-harness.sh" "${STUB}/bin/curl"

# --- fixtures (the "upstream" state under the stub's control) --------------
write_issue() {  # file number updated_at comments state title [merged] [pr]
  local file="$1" num="$2" updated="$3" comments="$4" state="$5" title="$6" merged="${7:-false}" kind="${8:-}"
  local pr=""
  if [[ "${kind}" == "pr" ]]; then
    pr=",\"pull_request\":{\"merged\":${merged}}"
  fi
  cat >"${STUB}/fixtures/${file}" <<JSON
{"number":${num},"updated_at":"${updated}","comments":${comments},"state":"${state}",
 "title":"${title}","html_url":"https://forgejo.example/forgejo_admin/athanor/issues/${num}",
 "user":{"login":"someone"}${pr}}
JSON
}

write_issue issues-933.json  933  2026-11-20T10:00:00Z 3 open "RustFS object store lock"   false
write_issue issues-809.json  809  2026-11-19T08:00:00Z 1 open "Longhorn replica layout"     false
write_issue issues-399.json  399  2026-11-18T07:00:00Z 0 open "CSI snapshot class"           false
write_issue issues-1031.json 1031 2026-11-21T09:00:00Z 2 open "fix migration path" false pr
cat >"${STUB}/fixtures/issues-list.json" <<'JSON'
[{"number":1000,"updated_at":"2026-11-22T06:00:00Z","comments":1,"state":"open",
  "title":"authored thread","html_url":"https://forgejo.example/forgejo_admin/athanor/issues/1000",
  "user":{"login":"forgejo_admin"}},
 {"number":1001,"updated_at":"2026-11-22T07:00:00Z","comments":4,"state":"open",
  "title":"someone else's thread","html_url":"https://forgejo.example/forgejo_admin/athanor/issues/1001",
  "user":{"login":"another-human"}}]
JSON
cat >"${STUB}/fixtures/github-15022.json" <<'JSON'
{"data":{"repository":{"discussion":{"updatedAt":"2026-11-23T05:00:00Z",
 "title":"Migration to RustFS","url":"https://github.com/ente/ente/discussions/15022",
 "closed":false,"comments":{"totalCount":7}}}}}
JSON

# --- helpers ---------------------------------------------------------------
pass=0
ok()  { echo "ok   - $*"; pass=$((pass + 1)); }
die() { echo "FAIL - $*" >&2; exit 1; }
pushes() { local n; n="$(grep -c '^TOPIC=' "${PUSH_LOG}" 2>/dev/null || true)"; printf '%s' "${n:-0}"; }
run() {  # run the watcher with the stub environment; sets OUT/ERR/RC
  local out err rc=0
  out="${STUB}/run.out"; err="${STUB}/run.err"
  env -i \
    PATH="${STUB}/bin:${PATH}" \
    HOME="${HOME}" \
    STUB_DIR="${STUB}" \
    XDG_STATE_HOME="${XDG_STATE_HOME}" \
    UPSTREAM_THREADS_HARNESS_DIR="${STUB}/harness" \
    UPSTREAM_THREADS_STATE_FILE="${STATE}" \
    NTFY_URL="${NTFY_URL_STUB-https://ntfy.example/homelab-upstream-github-test}" \
    NTFY_URL_FORGEJO="${NTFY_URL_FORGEJO_STUB-https://ntfy.example/homelab-upstream-forgejo-test}" \
    bash "${target}" "$@" >"${out}" 2>"${err}" || rc=$?
  RC="${rc}"
  OUT="$(cat "${out}")"
  ERR="$(cat "${err}")"
}

# --- 1. NTFY_URL guard (rule 4): exit 2, nothing fetched, nothing written ---
rm -f "${PUSH_LOG}" "${STATE}"
NTFY_URL_STUB="" run --cron
[[ "${RC}" -eq 2 ]] || die "missing NTFY_URL must exit 2, got ${RC}"
grep -q 'NTFY_URL is required in --cron mode' <<<"${ERR}" || die "guard message missing: ${ERR}"
[[ ! -f "${STATE}" ]] || die "guard exit must not touch the state file"
ok "NTFY_URL guard: exit 2 without a topic, no state written"

# --- 2. first run under --cron: loud once per watched thread ---------------
# (no state file => previous is unknown => every thread reports first-seen)
rm -f "${PUSH_LOG}"
run --cron
[[ "${RC}" -eq 0 ]] || die "first --cron run must exit 0, got ${RC}: ${ERR}"
[[ "$(pushes)" -eq 6 ]] || die "first run must push 6 threads (933/809/399/1031 + sweep 1000 + github 15022), got $(pushes)"
grep -q 'forgejo:forgejo_admin/athanor#933' "${PUSH_LOG}" || die "933 not in the push log"
grep -q 'github:ente/ente#15022' "${PUSH_LOG}" || die "the explicit GitHub discussion row not pushed"
grep -q 'forgejo:forgejo_admin/athanor#1000' "${PUSH_LOG}" || die "authored sweep did not catch #1000"
if grep -q '#1001' "${PUSH_LOG}"; then die "sweep must ignore threads authored by someone else"; fi
[[ -s "${STATE}" ]] || die "state file was not written"
ok "first --cron run: 6 first-seen pushes (4 explicit forgejo + 1 sweep + 1 github)"

# --- 3. green -> green is silent (rule 2) ---------------------------------
before="$(pushes)"
run --cron
[[ "${RC}" -eq 0 ]] || die "steady-state run must exit 0, got ${RC}: ${ERR}"
[[ "$(pushes)" -eq "${before}" ]] || die "steady state pushed again ($(pushes) > ${before})"
[[ -z "${OUT}${ERR}" ]] || die "steady-state --cron run must print nothing, got: ${OUT}${ERR}"
ok "steady state: second --cron run silent, no push, no output"

# --- 4. one transition -> loud once --------------------------------------
# comment count changes (updated_at unchanged) and the PR merges.
write_issue issues-933.json  933  2026-11-20T10:00:00Z 5 open "RustFS object store lock" false
write_issue issues-1031.json 1031 2026-11-24T09:00:00Z 2 closed "fix migration path" true pr
before="$(pushes)"
run --cron
[[ "${RC}" -eq 0 ]] || die "transition run must exit 0, got ${RC}: ${ERR}"
[[ "$(pushes)" -eq $((before + 2)) ]] || die "transition run must push exactly 2 changes, got $(( $(pushes) - before ))"
grep -q 'comments 3 -> 5' "${PUSH_LOG}" || die "comment-count transition not reported"
grep -q 'state open -> merged' "${PUSH_LOG}" || die "PR state transition not reported"
grep -q 'forgejo:forgejo_admin/athanor#933' <<<"${ERR}" || die "transition must be loud on stderr (the cron log)"
ok "transition: exactly 2 pushes (comments 3 -> 5, state open -> merged)"

# --- 5. the same transition is quiet on the next run ---------------------
before="$(pushes)"
run --cron
[[ "${RC}" -eq 0 ]] || die "post-transition run must exit 0, got ${RC}: ${ERR}"
[[ "$(pushes)" -eq "${before}" ]] || die "the transition re-pushed (no dedupe)"
[[ -z "${OUT}${ERR}" ]] || die "post-transition --cron run must be silent, got: ${OUT}${ERR}"
ok "transition reported once, then quiet again"

# --- 6. unreachable source -> exit 2, state preserved --------------------
: >"${STUB}/forgejo.down"
before="$(pushes)"
run --cron
[[ "${RC}" -eq 2 ]] || die "unreachable Forgejo must exit 2, got ${RC}"
grep -q 'could not be determined' <<<"${ERR}" || die "undetermined verdict not reported: ${ERR}"
grep -q 'issues/809: unreachable' <<<"${ERR}" || die "the failing endpoint is not named: ${ERR}"
[[ "$(pushes)" -eq "${before}" ]] || die "an unreachable source must not push (it has no data to report)"
grep -q 'forgejo:forgejo_admin/athanor#933' "${STATE}" || die "state entries were lost on the failed run"
rm -f "${STUB}/forgejo.down"
run --cron
[[ "${RC}" -eq 0 ]] || die "recovery run must exit 0, got ${RC}: ${ERR}"
[[ "$(pushes)" -eq "${before}" ]] || die "recovery re-pushed already-seen threads after the outage"
[[ -z "${OUT}${ERR}" ]] || die "recovery run must be silent, got: ${OUT}${ERR}"
ok "unreachable: exit 2, no false push, state preserved, recovery silent"

# --- 7. a failing ntfy push is loud and exits 2 --------------------------
write_issue issues-809.json 809 2026-11-25T08:00:00Z 2 open "Longhorn replica layout" false
: >"${STUB}/curl.fail"
run --cron
[[ "${RC}" -eq 2 ]] || die "a failed push must exit 2, got ${RC}"
grep -q 'ntfy push failed for forgejo:forgejo_admin/athanor#809' <<<"${ERR}" || die "push failure not named: ${ERR}"
rm -f "${STUB}/curl.fail"
run --cron
[[ "${RC}" -eq 0 ]] || die "run after a push failure must exit 0, got ${RC}: ${ERR}"
ok "push failure: exit 2 and named; the entry is kept (no retry loop)"

# --- 8. a failing GitHub lane is undetermined, not silent ----------------
: >"${STUB}/gh.down"
run --cron
[[ "${RC}" -eq 2 ]] || die "a failing notifications lane must exit 2, got ${RC}"
grep -q 'github notifications lane: exit 1' <<<"${ERR}" || die "the lane failure is not named: ${ERR}"
rm -f "${STUB}/gh.down"
ok "GitHub notifications lane failure: exit 2 and named"

# --- 9. topics: one per source, never crossed ---------------------------
grep -q '^TOPIC=https://ntfy.example/homelab-upstream-forgejo-test$' "${PUSH_LOG}" \
  || die "forgejo pushes did not use NTFY_URL_FORGEJO"
grep -q '^TOPIC=https://ntfy.example/homelab-upstream-github-test$' "${PUSH_LOG}" \
  || die "github pushes did not use NTFY_URL"
if grep -q 'homelab-upstream-forgejo-test' <<<"${STATE}"; then die "a topic URL leaked into the state file"; fi
ok "one topic per source; no topic URL in the state file"

echo "PASS - ${pass} assertions"
