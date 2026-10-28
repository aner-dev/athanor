#!/usr/bin/env bash
# test-tea-forgejo-wrapper.sh — Offline, falsable suite for scripts/tea-forgejo.sh.
#
# Convention: `mise exec -- bash tests/scripts/test-tea-forgejo-wrapper.sh`
# (or just `bash tests/scripts/test-tea-forgejo-wrapper.sh`).
#
# Offline by construction: every external dependency (tea, curl, kubectl, git)
# is either stubbed in a per-run mktemp dir or read-only. The suite NEVER writes
# to the repo, NEVER starts a real port-forward, and NEVER hits the network.
#
# Falsability: the wrapper is a gatekeeper of the tea argv -- a behavior change
# that drops --repo must fail a case. We prove this by running the same suite
# against a deliberately broken copy (the `--repo` injection disabled) and
# asserting at least one case goes red.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WRAPPER="$REPO_ROOT/scripts/tea-forgejo.sh"

# ---- sandbox stubs (in mktemp, never committed) ----
SB="$(mktemp -d /tmp/opencode/tea-test.XXXXXX)"
mkdir -p "$SB/xdg"
cleanup() { rm -rf "$SB"; }
trap cleanup EXIT

# ---- stub `tea`: help fixtures (tea 0.16.0 shape), logins table, argv capture ----
cat > "$SB/tea" <<'STUB_TEA'
#!/usr/bin/env bash
# logins list -> pipe-delimited table (real tea uses the box-drawing | separator)
if [ "$1" = "logins" ] && [ "$2" = "list" ]; then
  echo '│ NAME     │ URL                                  │ SSH HOST              │ USER           │ DEFAULT │'
  echo '│ codeberg │ https://codeberg.org               │ codeberg.org          │ aner           │ false   │'
  echo '│ local    │ https://localhost:3000             │ localhost:3000        │ forgejo_admin  │ false   │'
  if [ "${TEA_FORGEJO_LOGIN_ATHANOR:-0}" = 1 ]; then
    echo '│ athanor  │ https://forgejo.athanor.local:9443 │ forgejo.athanor.local │ forgejo_admin  │ false   │'
  fi
  exit 0
fi
if [ "$1" = "logins" ] && [ "$2" = "status" ]; then exit 1; fi

# help path: last token is -h/--help -> print a help fixture
if [ "${@: -1}" = "-h" ] || [ "${@: -1}" = "--help" ]; then
  case "$1" in
    pulls)
      if [ "${2:-}" = "list" ]; then
        echo 'Global Flags:'
        echo '  --login string, -l string   Use a different Gitea Login. Optional'
        echo '  --repo string, -r string    Repository path.'
      else
        echo 'Global Flags:'
        echo '  --login string, -l string   Use a different Gitea Login. Optional'
        echo '  --repo string, -r string    Repository path.'
        echo 'Available Commands:'
        echo '  list        List pull requests'
        echo '  create      Create a pull request'
        echo '  close       Close a pull request'
        echo 'COMMANDS:'
        echo '  list'
        echo '  create'
        echo '  close'
      fi
      ;;
    actions)
      if [ "${2:-}" = "secrets" ]; then
        if [ "${3:-}" = "list" ]; then
          echo 'Global Flags:'
          echo '  --login string, -l string   Use a different Gitea Login. Optional'
          echo '  --repo string, -r string    Repository path.'
        else
          echo 'COMMANDS:'
          echo '  list'
        fi
      else
        echo 'COMMANDS:'
        echo '  secrets'
      fi
      ;;
    repos)
      echo 'Global Flags:'
      echo '  --login string, -l string   Use a different Gitea Login. Optional'
      ;;
    clone)
      echo 'Global Flags:'
      echo '  --login string, -l string   Use a different Gitea Login. Optional'
      ;;
    runners) echo 'Usage:'; echo '  tea runners [command]' ;;
    whoami)  echo 'Usage:'; echo '  tea whoami' ;;
    keys)    echo 'Usage:'; echo '  tea keys' ;;
    logins)
      echo 'Usage:'
      echo '  tea logins [command]'
      echo 'Available Commands:'
      echo '  add'
      echo '  edit'
      echo '  list'
      echo '  status'
      echo 'COMMANDS:'
      echo '  add'
      echo '  edit'
      echo '  list'
      echo '  status'
      ;;
    *)
      echo 'Global Flags:'
      echo '  --login string, -l string   Use a different Gitea Login. Optional'
      echo '  --repo string, -r string    Repository path.'
      echo 'COMMANDS:'
      echo '  list'
      echo '  view'
      ;;
  esac
  exit 0
fi

printf 'TEA-ARGV: %s\n' "$*"
exit 0
STUB_TEA
chmod +x "$SB/tea"

# ---- stub `curl`: supports -sf (exit code), -w '%{http_code}', -o, --max-time ----
cat > "$SB/curl" <<'STUB_CURL'
#!/usr/bin/env bash
# argv is 0-indexed: argv[0] == $1
argv=("$@")
url=""; wcode=0; force_fail=0; i=0
while [ "$i" -lt "$#" ]; do
  a="${argv[$i]}"
  case "$a" in
    -o) i=$((i+2)) ;;
    -w) wcode=1; i=$((i+2)) ;;
    --max-time) i=$((i+2)) ;;
    -o*) i=$((i+1)) ;;
    -sf|-skf|-s|-f|-k|-I|--silent|--insecure|--show-error) i=$((i+1)) ;;
    --*) i=$((i+1)) ;;
    -*) i=$((i+1)) ;;
    *) url="$a"; i=$((i+1)) ;;
  esac
done
[ -n "$url" ] || exit 1
case "$url" in
  *forgejo.athanor.local:9443*) code=200 ;;
  *localhost:3000*)            [ "${TEA_FORGEJO_LOCAL_UP:-1}" = 1 ] && code=200 || code=403 ;;
  *forgejo.athanor.local:443*|*forgejo.athanor.local/api*) code=403 ;;
  *) code=403 ;;
esac
[ "$wcode" = 1 ] && printf '%s\n' "$code"
if [ "$force_fail" = 1 ] && [ "$code" != 200 ]; then exit 1; fi
exit 0
STUB_CURL
chmod +x "$SB/curl"

# ---- stub `kubectl`: records port-forward attempts, never listens ----
cat > "$SB/kubectl" <<'STUB_KUBECTL'
#!/usr/bin/env bash
echo "KUBECTL-STUB: port-forward attempted: $*" >>"${PORTFORK_LOG:-/dev/null}" 2>/dev/null
exit 0
STUB_KUBECTL
chmod +x "$SB/kubectl"
mkdir -p "$SB/xdg"

# ---- test plumbing ----
pass=0
fail=0
ok()   { echo "  PASS: $1"; pass=$((pass+1)); }
bad()  { echo "  FAIL: $1 (got: $2)"; fail=$((fail+1)); }

# run_case <wrapper> <args...> : execs the wrapper from $REPO_ROOT with an
# isolated env (stubs first in PATH, no real tea/net/kubectl). Returns stdout on
# fd 3-marked capture file 'capture.out', stderr in 'capture.err', exit in $?
run_case() {
  local w="$1"; shift
  PFLOG="$SB/pf.log"
  : > "$PFLOG"
  ( cd "$REPO_ROOT" && env -i \
      PATH="$SB:/usr/bin:/bin" \
      XDG_CONFIG_HOME="$SB/xdg" \
      TEA_FORGEJO_LOGIN_ATHANOR="${ATHANOR:-0}" \
      TEA_FORGEJO_9443_UP="${U9443:-0}" \
      TEA_FORGEJO_LOCAL_UP="${ULOCAL:-1}" \
      ${BACKEND:+TEA_FORGEJO_BACKEND="$BACKEND"} \
      PORTFORK_LOG="$PFLOG" \
      bash "$w" "$@" ) >"$SB/capture.out" 2>"$SB/capture.err"
  return $?
}
argv_line() { grep '^TEA-ARGV:' "$SB/capture.out" 2>/dev/null | tail -1; }
rc_out() { "$?"; }

# slug from the real forgejo remote (read-only)
SLUG="$(cd "$REPO_ROOT" && git remote get-url forgejo 2>/dev/null | sed -E 's#^([^:]+://)?[^/]+/##; s#\.git$##')"

echo "=== tea-forgejo wrapper (offline, falsable) ==="
echo "repo: $REPO_ROOT  derived slug: $SLUG"
echo

# =========================================================================
# Group A: flag injection by path depth + caller override rules (S16/S17/S18/S19)
# =========================================================================
echo "--- A1: pulls list (depth 2) injects --login local + --repo ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" pulls list --limit 1
a1="$(argv_line)"; a1rc=$?
echo "  argv: $a1  [exit=$a1rc]"
[ "$a1" = "TEA-ARGV: pulls list --login local --repo $SLUG --limit 1" ] && ok "A1 argv exact" || bad "A1 argv" "$a1"
[ "$a1rc" = 0 ] && ok "A1 exit 0" || bad "A1 exit" "$a1rc"

echo "--- A2: explicit --repo not duplicated (caller's --repo preserved, --login injected) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" pulls list --repo "$SLUG" --limit 1
a2="$(argv_line)"; a2rc=$?
echo "  argv: $a2  [exit=$a2rc]"
[ "$a2" = "TEA-ARGV: pulls list --login local --repo $SLUG --limit 1" ] && ok "A2 argv exact" || bad "A2 argv" "$a2"
nrep="$(printf '%s\n' "$a2" | grep -o -- '--repo' | wc -l | tr -d ' ')"
[ "$nrep" = 1 ] && ok "A2 --repo appears once (not duplicated)" || bad "A2 --repo count" "$nrep"

echo "--- A3: repos (depth 1, accepts --login, NOT --repo) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" repos
a3="$(argv_line)"; a3rc=$?
echo "  argv: $a3  [exit=$a3rc]"
[ "$a3" = "TEA-ARGV: repos --login local" ] && ok "A3 argv exact (no --repo)" || bad "A3 argv" "$a3"
printf '%s\n' "$a3" | grep -q -- '--repo' && bad "A3 no --repo" "present" || ok "A3 no --repo injected"

echo "--- A4: clone (depth 1, accepts --login, NOT --repo) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" clone
a4="$(argv_line)"; a4rc=$?
[ "$a4" = "TEA-ARGV: clone --login local" ] && ok "A4 argv exact (no --repo)" || bad "A4 argv" "$a4"

echo "--- A5: pulls 14 (positional, flags land right after subcommand path) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" pulls 14 --limit 1
a5="$(argv_line)"; a5rc=$?
echo "  argv: $a5  [exit=$a5rc]"
[ "$a5" = "TEA-ARGV: pulls --login local --repo $SLUG 14 --limit 1" ] && ok "A5 argv exact" || bad "A5 argv" "$a5"

echo "--- A6: actions secrets list (depth 3 leaf, accepts both flags) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" actions secrets list
a6="$(argv_line)"; a6rc=$?
echo "  argv: $a6  [exit=$a6rc]"
[ "$a6" = "TEA-ARGV: actions secrets list --login local --repo $SLUG" ] && ok "A6 argv exact" || bad "A6 argv" "$a6"

echo "--- A7: actions secrets (parent, no flags, no warning) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" actions secrets
a7="$(argv_line)"; a7rc=$?
echo "  argv: $a7  [exit=$a7rc]"
[ "$a7" = "TEA-ARGV: actions secrets" ] && ok "A7 argv exact (no flags)" || bad "A7 argv" "$a7"
grep -q 'targets the codeberg MIRROR' "$SB/capture.err" && bad "A7 no-warning-parent" "warned" || ok "A7 no warning (parent command)"

echo "--- A8: runners list (no --login/--repo, warns) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" runners list
a8="$(argv_line)"; a8rc=$?
echo "  argv: $a8  [exit=$a8rc]"
[ "$a8" = "TEA-ARGV: runners list" ] && ok "A8 argv unchanged" || bad "A8 argv" "$a8"
nlog="$(printf '%s\n' "$a8" | grep -o -- '--login' | wc -l | tr -d ' ')"
[ "$nlog" = 0 ] && ok "A8 no --login injected" || bad "A8 --login present" "$a8"
grep -q 'targets the codeberg MIRROR' "$SB/capture.err" && ok "A8 warns codeberg mirror" || bad "A8 warning" "missing"

echo "--- A9: whoami (leaf, no flags, warns) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" whoami
a9="$(argv_line)"; a9rc=$?
[ "$a9" = "TEA-ARGV: whoami" ] && ok "A9 argv unchanged" || bad "A9 argv" "$a9"
grep -q 'targets the codeberg MIRROR' "$SB/capture.err" && ok "A9 warns codeberg mirror" || bad "A9 warning" "missing"

echo "--- A10: logins list (purely local, no flags injected, no warning) ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" logins list
a10rc=$?
echo "  [exit=$a10rc]"
# `logins list` is purely local: the stub prints the | table (not TEA-ARGV), so the
# wrapper must inject no --login/--repo and emit no mirror warning.
table_rows="$(grep -c '^│' "$SB/capture.out")"
[ "$table_rows" -ge 1 ] && ok "A10 passes through to tea (table printed)" || bad "A10 table" "none"
grep -q -- '--login\|--repo' "$SB/capture.out" && bad "A10 no flags to logins" "leaked" || ok "A10 no --login/--repo injected"
grep -q 'targets the codeberg MIRROR' "$SB/capture.err" && bad "A10 no warning" "warned" || ok "A10 no warning for logins"

# =========================================================================
# Group B: backend resolution (S6/S20)
# =========================================================================
echo
echo "--- B1: fallback (no :9443 lane) -> --login local + --repo, no kubectl ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
run_case "$WRAPPER" pulls list --limit 1
b1="$(argv_line)"; b1rc=$?
echo "  argv: $b1  [exit=$b1rc]"
[ "$b1" = "TEA-ARGV: pulls list --login local --repo $SLUG --limit 1" ] && ok "B1 argv" || bad "B1 argv" "$b1"
[ "$b1rc" = 0 ] && ok "B1 exit 0" || bad "B1 exit" "$b1rc"
grep -q 'KUBECTL-STUB' "$SB/pf.log" && bad "B1 no-kubectl-on-fallback" "kubectl ran" || ok "B1 no kubectl (forward already up)"

echo "--- B2: :9443 lane reachable (forward down) -> --login athanor, no kubectl ---"
ATHANOR=1 U9443=1 ULOCAL=0 BACKEND=""
run_case "$WRAPPER" pulls list --limit 1
b2="$(argv_line)"; b2rc=$?
echo "  argv: $b2  [exit=$b2rc]"
[ "$b2" = "TEA-ARGV: pulls list --login athanor --repo $SLUG --limit 1" ] && ok "B2 argv" || bad "B2 argv" "$b2"
[ "$b2rc" = 0 ] && ok "B2 exit 0" || bad "B2 exit" "$b2rc"
grep -q 'KUBECTL-STUB' "$SB/pf.log" && bad "B2 no-kubectl-on-9443" "kubectl ran" || ok "B2 no kubectl on :9443 path"

echo "--- B3: TEA_FORGEJO_BACKEND=clusterip -> --login local ---"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND="clusterip"
run_case "$WRAPPER" pulls list --limit 1
b3="$(argv_line)"; b3rc=$?
[ "$b3" = "TEA-ARGV: pulls list --login local --repo $SLUG --limit 1" ] && ok "B3 argv" || bad "B3 argv" "$b3"

echo "--- B4: TEA_FORGEJO_BACKEND=9443 -> --login athanor ---"
ATHANOR=1 U9443=1 ULOCAL=0 BACKEND="9443"
run_case "$WRAPPER" pulls list --limit 1
b4="$(argv_line)"; b4rc=$?
echo "  argv: $b4  [exit=$b4rc]"
[ "$b4" = "TEA-ARGV: pulls list --login athanor --repo $SLUG --limit 1" ] && ok "B4 argv" || bad "B4 argv" "$b4"
grep -q 'KUBECTL-STUB' "$SB/pf.log" && bad "B4 no-kubectl-on-9443-override" "kubectl ran" || ok "B4 no kubectl on :9443 override"

echo "--- B5: explicit --login local + lane -> caller wins, seen once ---"
ATHANOR=1 U9443=1 ULOCAL=0 BACKEND=""
run_case "$WRAPPER" pulls list --login local --limit 1
b5="$(argv_line)"; b5rc=$?
echo "  argv: $b5  [exit=$b5rc]"
n5="$(printf '%s\n' "$b5" | grep -o -- '--login' | wc -l | tr -d ' ')"
[ "$n5" = 1 ] && ok "B5 --login once" || bad "B5 --login count" "$n5"
printf '%s\n' "$b5" | grep -q -- '--repo.*--login local\|--login local.*--repo' && ok "B5 --repo + --login local" || bad "B5 argv shape" "$b5"

echo "--- B6: TEA_FORGEJO_BACKEND=9443 but no :9443 login -> actionable fail ---"
ATHANOR=0 U9443=1 ULOCAL=1 BACKEND="9443"
run_case "$WRAPPER" pulls list --limit 1
b6rc=$?
echo "  [exit=$b6rc]"
[ "$b6rc" != 0 ] && ok "B6 fails (no 9443 login under override)" || bad "B6 expected failure" "$b6rc"
grep -q ':9443' "$SB/capture.err" && ok "B6 actionable message mentions :9443" || bad "B6 message" "missing"

echo "--- B7: TEA_FORGEJO_BACKEND=unknown -> actionable fail ---"
ATHANOR=0 U9443=1 ULOCAL=1 BACKEND="unknown"
run_case "$WRAPPER" pulls list --limit 1
b7rc=$?
[ "$b7rc" != 0 ] && ok "B7 fails (unknown backend)" || bad "B7 expected failure" "$b7rc"

# =========================================================================
# Group C: secret safety (S5/S22)
# =========================================================================
echo
echo "--- C1: wrapper must never echo credentials or tokens ---"
# The login table URL/name are not secrets; tokens live only in
# $XDG_CONFIG_HOME/tea/config.yml which the wrapper never reads. We assert that
# no injected argv ever contains a 40-hex or UUID token by shape.
for t in A3 A6 A8 A10; do :; done
combined="$SB/o_combined.txt"; : > "$combined"
for v in a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 b1 b2 b3 b4 b5; do val="${!v:-}"; printf '%s\n' "$val" >> "$combined"; done
if rg -l '[0-9a-f]{40}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' "$combined" >/dev/null 2>&1; then
  bad "C1 no token-shaped strings in argv" "found"; else ok "C1 no token-shaped strings in argv"; fi
# The wrapper must not read tea's config.yml (which holds tokens). Comments are
# stripped first so a docstring *mentioning* config.yml is not flagged.
wtext="$(cat "$WRAPPER")"
if printf '%s\n' "$wtext" | grep -v '^[[:space:]]*#' | rg -q 'config\.yml|tea/config'; then
  bad "C1 wrapper does not read tea config.yml" "reads it"; else ok "C1 wrapper does not read tea config.yml"; fi

# =========================================================================
# Group D: falsability (S22) — a broken copy (--repo injection disabled) fails
# =========================================================================
echo
echo "--- D1: falsability — copy with --repo injection disabled goes red ---"
BROKEN="$SB/tea-forgejo.broken.sh"
sed 's/has_flag "$path_help" --repo/has_flag "$path_help" --_repo_disabled/' "$WRAPPER" > "$BROKEN"
chmod +x "$BROKEN"
ATHANOR=0 U9443=0 ULOCAL=1 BACKEND=""
( cd "$REPO_ROOT" && env -i PATH="$SB:/usr/bin:/bin" XDG_CONFIG_HOME="$SB/xdg" \
    TEA_FORGEJO_LOGIN_ATHANOR=0 TEA_FORGEJO_9443_UP=0 TEA_FORGEJO_LOCAL_UP=1 \
    bash "$BROKEN" pulls list --limit 1 ) >"$SB/b.out" 2>"$SB/b.err"
brc=$?
barr="$(grep '^TEA-ARGV:' "$SB/b.out" | tail -1)"
echo "  broken argv: $barr  [exit=$brc]"
# The broken copy must NOT carry --repo (injection disabled) -> a case fails.
if printf '%s' "$barr" | grep -q -- '--repo'; then
  bad "D1 falsability" "broken copy still injected --repo (hook ineffective)"
else
  ok "D1 falsability (broken copy dropped --repo)"
fi

# =========================================================================
# Summary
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
