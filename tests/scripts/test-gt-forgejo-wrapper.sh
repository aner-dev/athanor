#!/usr/bin/env bash
# test-gt-forgejo-wrapper.sh — Offline, falsable suite for scripts/gt-forgejo.sh.
#
# Convention: `mise exec -- bash tests/scripts/test-gt-forgejo-wrapper.sh`
# (or just `bash tests/scripts/test-gt-forgejo-wrapper.sh`).
#
# Offline by construction: every external dependency (gt, curl, git) is
# either stubbed in a per-run mktemp dir or read-only. The suite NEVER writes
# to the repo, NEVER hits the network, and NEVER prints a credential.
#
# Falsability: the wrapper is a gatekeeper of the gt argv — a behavior change
# that drops `-R` must fail a case. We prove this by running the same suite
# against a deliberately broken copy (the `-R` injection disabled) and
# asserting at least one case goes red.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WRAPPER="$REPO_ROOT/scripts/gt-forgejo.sh"

# ---- sandbox stubs (in mktemp, never committed) ----
# Hermetic template on purpose: a hardcoded parent (e.g. /tmp/opencode/...) fails
# the whole suite with permission errors on machines where it does not exist.
# Plain `mktemp -d` respects $TMPDIR and always lands somewhere writable.
SB="$(mktemp -d)"
[ -n "${SB:-}" ] && [ -d "$SB" ] && [ -w "$SB" ] || { echo "test harness: mktemp sandbox unusable" >&2; exit 2; }
mkdir -p "$SB/xdg"
cleanup() { rm -rf "$SB"; }
trap cleanup EXIT

# ---- stub `gt`: help fixtures (gt 0.2.0 shape), auth status, argv capture ----
cat > "$SB/gt" <<'STUB_GT'
#!/usr/bin/env bash
# Every invocation is recorded so a case can assert the wrapper never ran a
# given subcommand (e.g. `auth status`, one keyring read per account).
printf '%s\n' "$*" >> "$(dirname "$0")/calls.log"
# auth status -> canned accounts (tokens never printed)
if [ "$1" = "auth" ] && [ "$2" = "status" ]; then
  echo 'https://forgejo.athanor.local	forgejo_admin	true	token	keyring	true'
  exit 0
fi
if [ "$1" = "doctor" ]; then
  echo 'ok	Instance	https://forgejo.athanor.local (--host)'
  echo 'ok	Account	forgejo_admin (active instance account)'
  exit 0
fi

# help path: last token is -h/--help -> print a help fixture
if [ "${@: -1}" = "-h" ] || [ "${@: -1}" = "--help" ]; then
  case "$1" in
    issue|pr|label|release|milestone)
      if [ -n "${2:-}" ] && [ "${2:-}" != "-h" ] && [ "${2:-}" != "--help" ]; then
        # leaf, e.g. `gt issue list --help`
        echo "Work with $1."
        echo
        echo 'USAGE'
        echo "  gt $1 $2 [flags]"
        echo
        echo 'INHERITED FLAGS'
        echo '  -R, --repo OWNER/REPO   Select a repository as OWNER/REPO or URL'
        echo '      --remote remote     Git remote used for repository discovery'
      else
        echo "Work with $1."
        echo
        echo 'USAGE'
        echo "  gt $1 <command> [flags]"
      fi
      ;;
    package)
      echo 'Manage packages'
      echo
      echo 'USAGE'
      echo "  gt package $2 [flags]"
      echo
      echo 'FLAGS'
      echo '      --owner string   User or organization whose packages to manage'
      echo
      echo 'INHERITED FLAGS'
      echo '  -R, --repo OWNER/REPO   Select a repository as OWNER/REPO or URL'
      ;;
    api)
      echo 'Make an authenticated request'
      echo
      echo 'USAGE'
      echo '  gt api <endpoint> [flags]'
      echo
      echo 'INHERITED FLAGS'
      echo '  -R, --repo OWNER/REPO   Select a repository as OWNER/REPO or URL'
      ;;
    auth)
      if [ -n "${2:-}" ] && [ "${2:-}" != "-h" ] && [ "${2:-}" != "--help" ]; then
        echo 'Authenticate gt.'
        echo
        echo 'USAGE'
        echo "  gt auth $2 [flags]"
      else
        echo 'Authenticate gt.'
        echo
        echo 'USAGE'
        echo '  gt auth <command> [flags]'
      fi
      ;;
    run|workflow)
      echo 'View and manage Actions workflow runs'
      echo
      echo 'USAGE'
      echo "  gt $1 $2 [flags]"
      echo
      echo 'INHERITED FLAGS'
      echo '  -R, --repo OWNER/REPO   Select a repository as OWNER/REPO or URL'
      ;;
    *)
      # unknown command: top-level help (exit 0, like real gt)
      echo 'Work seamlessly with Gitea from the command line.'
      echo
      echo 'USAGE'
      echo '  gt <command> <subcommand> [flags]'
      ;;
  esac
  exit 0
fi

printf 'GT-ARGV: %s\n' "$*"
exit 0
STUB_GT
chmod +x "$SB/gt"

# ---- stub `curl`: supports -sf (exit code), -w '%{http_code}' ----
cat > "$SB/curl" <<'STUB_CURL'
#!/usr/bin/env bash
argv=("$@")
url=""; wcode=0; i=0
while [ "$i" -lt "$#" ]; do
  a="${argv[$i]}"
  case "$a" in
    -o) i=$((i+2)) ;;
    -w) wcode=1; i=$((i+2)) ;;
    --max-time) i=$((i+2)) ;;
    -o*|-sf|-s|-f|-k) i=$((i+1)) ;;
    --*) i=$((i+1)) ;;
    -*) i=$((i+1)) ;;
    *) url="$a"; i=$((i+1)) ;;
  esac
done
[ -n "$url" ] || exit 1
case "$url" in
  *forgejo.athanor.local/api/healthz) code=200 ;;
  *) code=403 ;;
esac
[ "$wcode" = 1 ] && printf '%s\n' "$code"
exit 0
STUB_CURL
chmod +x "$SB/curl"

# ---- test plumbing ----
pass=0
fail=0
ok()   { echo "  PASS: $1"; pass=$((pass+1)); }
bad()  { echo "  FAIL: $1 (got: $2)"; fail=$((fail+1)); }

# run_case <wrapper> <args...> : execs the wrapper with an isolated env
# (stubs first in PATH, no real gt/net). Returns stdout in capture.out,
# stderr in capture.err, exit in $?
run_case() {
  local w="$1"; shift
  ( cd "$REPO_ROOT" && env -i \
      PATH="$SB:/usr/bin:/bin" \
      GT_BIN="$SB/gt" \
      ${GT_HOST:+GT_FORGEJO_HOST="$GT_HOST"} \
      ${GT_REPO:+GT_FORGEJO_REPO="$GT_REPO"} \
      ${GITEA_PASSTHRU_HOST:+GITEA_CLI_HOST="$GITEA_PASSTHRU_HOST"} \
      ${CASE_GITEA_TOKEN:+GITEA_TOKEN="$CASE_GITEA_TOKEN"} \
      ${CASE_BAO_TOKEN:+BAO_TOKEN="$CASE_BAO_TOKEN"} \
      bash "$w" "$@" ) >"$SB/capture.out" 2>"$SB/capture.err"
  return $?
}
argv_line() { grep '^GT-ARGV:' "$SB/capture.out" 2>/dev/null | tail -1; }

# slug from the real forgejo remote (read-only)
SLUG="$(cd "$REPO_ROOT" && git remote get-url forgejo 2>/dev/null | sed -E 's#^([^:]+://)?[^/]+/##; s#\.git$##')"
HOST="https://forgejo.athanor.local"

echo "=== gt-forgejo wrapper (offline, falsable) ==="
echo "repo: $REPO_ROOT  derived slug: $SLUG"
echo

# =========================================================================
echo "--- A1: issue list injects --host/--user before path, -R after ---"
GT_HOST="" GT_REPO=""
run_case "$WRAPPER" issue list --limit 1; a1rc=$?
a1="$(argv_line)"
echo "  argv: $a1  [exit=$a1rc]"
[ "$a1" = "GT-ARGV: --host $HOST --user forgejo_admin issue list -R $SLUG --limit 1" ] && ok "A1 argv exact" || bad "A1 argv" "$a1"
[ "$a1rc" = 0 ] && ok "A1 exit 0" || bad "A1 exit" "$a1rc"

echo "--- A2: caller --host/--user/-R win, never duplicated ---"
run_case "$WRAPPER" --host "$HOST" issue list --user forgejo_admin -R "$SLUG" --limit 1
a2="$(argv_line)"
n2h="$(printf '%s\n' "$a2" | grep -o -- '--host' | wc -l | tr -d ' ')"
n2r="$(printf '%s\n' "$a2" | grep -o -- '\-R' | wc -l | tr -d ' ')"
[ "$n2h" = 1 ] && ok "A2 --host once" || bad "A2 --host count" "$n2h"
[ "$n2r" = 1 ] && ok "A2 -R once" || bad "A2 -R count" "$n2r"

echo "--- A3: env GITEA_CLI_HOST suppresses --host injection ---"
GITEA_PASSTHRU_HOST="$HOST" run_case "$WRAPPER" issue list --limit 1; a3rc=$?
a3="$(argv_line)"
[ "$a3rc" = 0 ] && ok "A3 exit 0" || bad "A3 exit" "$a3rc"
printf '%s\n' "$a3" | grep -q -- '--host' && bad "A3 env host wins" "injected" || ok "A3 no --host when GITEA_CLI_HOST set"

echo "--- A4: auth status gets NO injection (credential management) ---"
run_case "$WRAPPER" auth status; a4rc=$?
a4="$(argv_line)"
[ "$a4rc" = 0 ] && ok "A4 exit 0" || bad "A4 exit" "$a4rc"
printf '%s\n' "$a4" | grep -q -- '--host\|--user\|-R' && bad "A4 no injection to auth" "leaked" || ok "A4 no --host/--user/-R on auth status"

echo "--- A5: package list --owner skips -R but keeps --host/--user ---"
run_case "$WRAPPER" package list --owner athanor --type container
a5="$(argv_line)"
echo "  argv: $a5"
printf '%s\n' "$a5" | grep -q -- '\-R' && bad "A5 no -R with --owner" "present" || ok "A5 no -R (org-scoped)"
printf '%s\n' "$a5" | grep -q -- '--host' && ok "A5 --host kept" || bad "A5 --host" "missing"

echo "--- A6: api with repo endpoint gets -R ---"
run_case "$WRAPPER" api 'repos/{owner}/{repo}/labels'
a6="$(argv_line)"
echo "  argv: $a6"
printf '%s\n' "$a6" | grep -q -- "\-R $SLUG" && ok "A6 -R injected for repo endpoint" || bad "A6 argv" "$a6"

echo "--- A7: api user gets NO -R (must work repo-less) ---"
run_case "$WRAPPER" api user
a7="$(argv_line)"
echo "  argv: $a7"
printf '%s\n' "$a7" | grep -q -- '\-R' && bad "A7 no -R for api user" "present" || ok "A7 no -R (repo-less endpoint)"

echo "--- A8: unknown subcommand passes through, warns, injects nothing ---"
run_case "$WRAPPER" frobnicate --limit 1; a8rc=$?
a8="$(argv_line)"
echo "  argv: $a8  [exit=$a8rc]"
[ "$a8" = "GT-ARGV: frobnicate --limit 1" ] && ok "A8 argv unchanged" || bad "A8 argv" "$a8"
grep -q 'could not identify' "$SB/capture.err" && ok "A8 warns unidentified subcommand" || bad "A8 warning" "missing"

echo "--- A9: GT_FORGEJO_REPO overrides derived slug ---"
GT_REPO="custom/org"; export GT_REPO
run_case "$WRAPPER" issue list
a9="$(argv_line)"; unset GT_REPO
printf '%s\n' "$a9" | grep -q -- '\-R custom/org' && ok "A9 env slug wins" || bad "A9 argv" "$a9"

echo "--- A10: pr create gets -R injected (agent shape: mise run gt:agent -- pr create) ---"
GT_HOST="" GT_REPO=""
run_case "$WRAPPER" pr create --title "docs: shape" --body-file /tmp/pr-body.md --base main --head docs/foo --no-input; a10rc=$?
a10="$(argv_line)"
echo "  argv: $a10  [exit=$a10rc]"
printf '%s\n' "$a10" | grep -q -- "\-R $SLUG" && ok "A10 -R injected for pr create" || bad "A10 -R injection" "$a10"
printf '%s\n' "$a10" | grep -q -- '--host .* --user forgejo_admin pr create' && ok "A10 --host/--user before path" || bad "A10 global flags" "$a10"
[ "$a10rc" = 0 ] && ok "A10 exit 0" || bad "A10 exit" "$a10rc"

echo "--- A11: a leading 'gt' is refused, because the wrapper already IS gt ---"
GT_HOST="" GT_REPO=""
run_case "$WRAPPER" gt pr create --title "x" --body-file /tmp/pr-body.md --base main --head docs/foo; a11rc=$?
a11="$(argv_line)"
echo "  argv: ${a11:-<gt not invoked>}  [exit=$a11rc]"
[ "$a11rc" = 2 ] && ok "A11 exit 2" || bad "A11 exit" "$a11rc"
[ -z "$a11" ] && ok "A11 gt never invoked" || bad "A11 gt invoked" "$a11"
grep -q "drop the leading 'gt'" "$SB/capture.err" && ok "A11 names the fix" || bad "A11 message" "$(cat "$SB/capture.err" 2>/dev/null)"

# =========================================================================
echo
echo "--- B1: doctor is read-only diagnostics ---"
run_case "$WRAPPER" doctor
b1rc=$?
[ "$b1rc" = 0 ] && ok "B1 exit 0" || bad "B1 exit" "$b1rc"
grep -q 'gt-forgejo doctor' "$SB/capture.out" && ok "B1 header" || bad "B1 header" "missing"
grep -q ':443' "$SB/capture.out" && ok "B1 health row" || bad "B1 health" "missing"
grep -q 'gt auth token' "$SB/capture.out" && ok "B1 warns never to print token" || bad "B1 token warning" "missing"

echo "--- B2: doctor never runs 'gt auth status' (one keyring read per account) ---"
: > "$SB/calls.log"
GT_HOST="" GT_REPO=""
run_case "$WRAPPER" doctor; b2rc=$?
[ "$b2rc" = 0 ] && ok "B2 exit 0" || bad "B2 exit" "$b2rc"
if grep -q '^auth status' "$SB/calls.log"; then
  bad "B2 doctor never runs auth status" "$(grep -c '^auth status' "$SB/calls.log") call(s)"
else
  ok "B2 doctor never runs auth status"
fi

echo "--- B3: doctor names the credential SOURCE (harness vs keyring), never a value ---"
SENTINEL="sentinel-value-must-never-be-printed"
CASE_GITEA_TOKEN="$SENTINEL" CASE_BAO_TOKEN="$SENTINEL" run_case "$WRAPPER" doctor; b3rc=$?
b3="$(cat "$SB/capture.out")"
[ "$b3rc" = 0 ] && ok "B3 exit 0" || bad "B3 exit" "$b3rc"
printf '%s\n' "$b3" | grep -q 'source    GITEA_TOKEN' && ok "B3 names the env/harness source" || bad "B3 env source" "$(printf '%s\n' "$b3" | grep -i 'source\|credential' || echo missing)"
printf '%s\n' "$b3" | grep -q 'BAO_TOKEN set' && ok "B3 reports BAO_TOKEN presence" || bad "B3 BAO_TOKEN" "missing"
if printf '%s\n%s\n' "$b3" "$(cat "$SB/capture.err")" | grep -q "$SENTINEL"; then
  bad "B3 never prints a credential value" "value leaked"
else
  ok "B3 never prints a credential value"
fi
CASE_GITEA_TOKEN="" CASE_BAO_TOKEN=""
run_case "$WRAPPER" doctor
b3k="$(cat "$SB/capture.out")"
printf '%s\n' "$b3k" | grep -q 'source    keyring' && ok "B3 names the keyring source when no env token" || bad "B3 keyring source" "$(printf '%s\n' "$b3k" | grep -i 'source\|credential' || echo missing)"
printf '%s\n' "$b3k" | grep -q 'mise run gt:doctor' && ok "B3 points the agent at mise run gt:doctor" || bad "B3 agent pointer" "missing"

echo "--- B4: doctor still probes the pinned instance with gt doctor (preserved) ---"
grep -q '^--host https://forgejo.athanor.local --user forgejo_admin doctor' "$SB/calls.log" \
  && ok "B4 gt doctor pinned to instance/account" || bad "B4 gt doctor invocation" "$(cat "$SB/calls.log" | tail -3)"

# =========================================================================
echo
echo "--- C1: wrapper never echoes credentials or token material ---"
combined="$SB/o_combined.txt"; : > "$combined"
for v in a1 a2 a3 a4 a5 a6 a7 a8 a9 a10; do val="${!v:-}"; printf '%s\n' "$val" >> "$combined"; done
if rg -l '[0-9a-f]{40}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' "$combined" >/dev/null 2>&1; then
  bad "C1 no token-shaped strings in argv" "found"; else ok "C1 no token-shaped strings in argv"; fi
wtext="$(cat "$WRAPPER")"
if printf '%s\n' "$wtext" | grep -v '^[[:space:]]*#' | grep -v 'echo' | rg -q 'config\.yml|tea/config|auth token|GITEA_TOKEN='; then
  bad "C1 wrapper never touches token material" "reads it"; else ok "C1 wrapper never touches token material"; fi

# =========================================================================
echo
echo "--- D1: falsability — copy with -R injection disabled goes red ---"
BROKEN="$SB/gt-forgejo.broken.sh"
sed "s/extra_after+=(-R \"\$slug\")/:/" "$WRAPPER" > "$BROKEN"
chmod +x "$BROKEN"
GT_HOST="" GT_REPO=""
( cd "$REPO_ROOT" && env -i PATH="$SB:/usr/bin:/bin" GT_BIN="$SB/gt" \
    bash "$BROKEN" issue list --limit 1 ) >"$SB/b.out" 2>"$SB/b.err"
brc=$?
barr="$(grep '^GT-ARGV:' "$SB/b.out" | tail -1)"
echo "  broken argv: $barr  [exit=$brc]"
if printf '%s' "$barr" | grep -q -- '-R'; then
  bad "D1 falsability" "broken copy still injected -R (hook ineffective)"
else
  ok "D1 falsability (broken copy dropped -R)"
fi

# =========================================================================
echo
echo "=== Results: Pass=$pass Fail=$fail ==="
if [ "$fail" -eq 0 ]; then
  echo "ALL GREEN"
  exit 0
else
  echo "SOME RED"
  exit 1
fi
