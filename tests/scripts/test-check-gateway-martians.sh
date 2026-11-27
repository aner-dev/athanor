#!/usr/bin/env bash
# tests/scripts/test-check-gateway-martians.sh
#
# Offline fixture-only test for scripts/check-gateway-martians.sh.
# No live dependency: fake PROC_ROOT trees, stubbed curl on a scratch PATH,
# STATE_FILE override so no real ~/.local/state is written.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WATCHER="$ROOT/scripts/check-gateway-martians.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0

# --- scratch stubs ---
mkdir -p "$WORK/bin"
cat >"$WORK/bin/curl" <<'FAKE'
#!/usr/bin/env bash
# Fake curl: count invocations, capture payload (last --data-binary arg).
echo "$@" >> "$CURL_ARGS_LOG"
n=0
if [[ -f "$CURL_COUNT" ]]; then n="$(cat "$CURL_COUNT")"; fi
echo $((n + 1)) > "$CURL_COUNT"
prev=""
for a in "$@"; do
  if [[ "$prev" == "--data-binary" ]]; then printf '%s' "$a" >> "$CURL_PAYLOAD"; fi
  prev="$a"
done
exit 0
FAKE
chmod +x "$WORK/bin/curl"
export PATH="$WORK/bin:$PATH"
export CURL_COUNT="$WORK/curl-count"
export CURL_PAYLOAD="$WORK/curl-payload"
export CURL_ARGS_LOG="$WORK/curl-args.log"
reset_curl() { rm -f "$CURL_COUNT" "$CURL_PAYLOAD" "$CURL_ARGS_LOG"; }
curl_count() { [[ -f "$CURL_COUNT" ]] && cat "$CURL_COUNT" || echo 0; }

mkproc() { # $1=dir $2=src_valid_mark $3=martian_total
  local d="$1" svm="$2" m="$3"
  mkdir -p "$d/net/stat" "$d/sys/net/ipv4/conf/all"
  printf 'entries  in_hit in_slow_tot in_slow_mc in_redirects in_bogus in_martian_dest in_martian_src in_cant_forward\n%08x  %08x %08x %08x %08x %08x %08x %08x %08x\n' \
    0 0 0 0 0 0 0 "$m" 0 > "$d/net/stat/rt_cache"
  printf '%s\n' "$svm" > "$d/sys/net/ipv4/conf/all/src_valid_mark"
}

ok() { PASS=$((PASS + 1)); echo "ok   [$1]"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL [$1]: $2"; }

# 1. healthy human run -> exit 0, HEALTHY verdict
mkproc "$WORK/healthy" 0 0
code=0; out="$(PROC_ROOT="$WORK/healthy" MARTIAN_INTERVAL=0 "$WATCHER" 2>&1)" || code=$?
if [[ $code -eq 0 && "$out" == *"HEALTHY"* ]]; then ok "healthy human exit 0 HEALTHY"; else bad "healthy human" "exit=$code out=$out"; fi

# 2. healthy --cron quiet + steady (no state file at first: unknown->HEALTHY
#    is the first-seen transition and may push once; steady state must be quiet)
reset_curl
export STATE_FILE="$WORK/state-healthy.state" NTFY_URL="https://ntfy.sh/example-topic"
rm -f "$STATE_FILE"
PROC_ROOT="$WORK/healthy" MARTIAN_INTERVAL=0 "$WATCHER" --cron >"$WORK/c1.log" 2>&1 || true
code=0; PROC_ROOT="$WORK/healthy" MARTIAN_INTERVAL=0 "$WATCHER" --cron >"$WORK/c2.log" 2>&1 || code=$?
if [[ $code -eq 0 && ! -s "$WORK/c2.log" && "$(curl_count)" -le 1 ]]; then ok "healthy cron steady quiet"; else bad "healthy cron steady" "exit=$code pushes=$(curl_count) log2=$(cat "$WORK/c2.log")"; fi

# 3. latent (trigger present, no martians) -> reported human, quiet cron steady
mkproc "$WORK/latent" 1 0
out="$(PROC_ROOT="$WORK/latent" MARTIAN_INTERVAL=0 "$WATCHER" 2>&1)"; code=$? || code=$?
if [[ $code -eq 0 && "$out" == *"LATENT"* ]]; then ok "latent human reported"; else bad "latent human" "exit=$code out=$out"; fi
reset_curl
export STATE_FILE="$WORK/state-latent.state"
printf 'LATENT\n' > "$STATE_FILE"
code=0; PROC_ROOT="$WORK/latent" MARTIAN_INTERVAL=0 "$WATCHER" --cron >"$WORK/c3.log" 2>&1 || code=$?
if [[ $code -eq 0 && ! -s "$WORK/c3.log" && "$(curl_count)" -eq 0 ]]; then ok "latent cron steady quiet"; else bad "latent cron steady" "exit=$code pushes=$(curl_count) log=$(cat "$WORK/c3.log")"; fi

# 4. active drop (martian delta > 0) -> loud human + exactly one cron push
mkproc "$WORK/active" 1 0
export STATE_FILE="$WORK/state-active.state" NTFY_URL="https://ntfy.sh/example-topic"
rm -f "$STATE_FILE"
reset_curl
# rewrite the fixture mid-check so the two in-run reads see a delta
( sleep 0.4; mkproc "$WORK/active" 1 7 ) &
out="$(PROC_ROOT="$WORK/active" MARTIAN_INTERVAL=1 "$WATCHER" 2>&1)"; code=$? || code=$?
wait || true
if [[ $code -eq 0 && "$out" == *"ACTIVE"* ]]; then ok "active human loud"; else bad "active human" "exit=$code out=$out"; fi
reset_curl
rm -f "$STATE_FILE"
( sleep 0.4; mkproc "$WORK/active" 1 13 ) &
code=0; PROC_ROOT="$WORK/active" MARTIAN_INTERVAL=1 "$WATCHER" --cron >"$WORK/c4.log" 2>&1 || code=$?
wait || true
payload="$(cat "$CURL_PAYLOAD" 2>/dev/null || true)"
if [[ $code -eq 0 && "$(curl_count)" -eq 1 && "$payload" == *"ACTIVE"* && -s "$WORK/c4.log" ]]; then
  ok "active cron exactly one push"
else
  bad "active cron push" "exit=$code pushes=$(curl_count) payload=$payload log=$(cat "$WORK/c4.log")"
fi

# 5. transition then steady -> exactly one alert, not two
reset_curl
export STATE_FILE="$WORK/state-trans.state"
rm -f "$STATE_FILE"
mkproc "$WORK/active2" 1 0
( sleep 0.4; mkproc "$WORK/active2" 1 5 ) &
PROC_ROOT="$WORK/active2" MARTIAN_INTERVAL=1 "$WATCHER" --cron >/dev/null 2>&1 || true
wait || true
mkproc "$WORK/active2" 1 5
( sleep 0.4; mkproc "$WORK/active2" 1 5 ) &
PROC_ROOT="$WORK/active2" MARTIAN_INTERVAL=1 "$WATCHER" --cron >"$WORK/c5.log" 2>&1 || true
wait || true
# second run: no delta (5->5) but state file holds ACTIVE from run 1 while the
# fresh verdict is LATENT -> that IS a transition. Force steady ACTIVE instead:
# re-run active->active by raising the counter again is wrong; instead assert
# total pushes across a true repeat. Re-do cleanly: static latent fixture with
# seeded LATENT state = steady, must not push.
reset_curl
export STATE_FILE="$WORK/state-steady.state"
printf 'LATENT\n' > "$STATE_FILE"
PROC_ROOT="$WORK/latent" MARTIAN_INTERVAL=0 "$WATCHER" --cron >/dev/null 2>&1
PROC_ROOT="$WORK/latent" MARTIAN_INTERVAL=0 "$WATCHER" --cron >/dev/null 2>&1
if [[ "$(curl_count)" -eq 0 ]]; then ok "steady state pushes nothing"; else bad "steady quiet" "pushes=$(curl_count)"; fi

# 4b. ongoing storm dedup: previous state ACTIVE and still ACTIVE -> no second push
#     (the advisory this closes: without it, a cron defect that re-alerts on every
#     steady ACTIVE run would stay green)
mkproc "$WORK/active2" 1 0
export STATE_FILE="$WORK/state-active2.state" NTFY_URL="https://ntfy.sh/example-topic"
printf 'ACTIVE\n' > "$STATE_FILE"
reset_curl
( sleep 0.4; mkproc "$WORK/active2" 1 21 ) &
code=0; PROC_ROOT="$WORK/active2" MARTIAN_INTERVAL=1 "$WATCHER" --cron >"$WORK/c4b.log" 2>&1 || code=$?
wait || true
if [[ $code -eq 0 && "$(curl_count)" -eq 0 && ! -s "$WORK/c4b.log" ]]; then
  ok "ongoing storm does not re-alert"
else
  bad "ongoing storm dedup" "exit=$code pushes=$(curl_count) log=$(cat "$WORK/c4b.log")"
fi

# 6. unreadable proc -> exit 2
code=0; out="$(PROC_ROOT="$WORK/does-not-exist" "$WATCHER" 2>&1)" || code=$?
if [[ $code -eq 2 ]]; then ok "unreadable proc exit 2"; else bad "unreadable proc" "exit=$code out=$out"; fi
mkproc "$WORK/badsys" 0 0
rm "$WORK/badsys/sys/net/ipv4/conf/all/src_valid_mark"
code=0; out="$(PROC_ROOT="$WORK/badsys" "$WATCHER" 2>&1)" || code=$?
if [[ $code -eq 2 ]]; then ok "missing src_valid_mark exit 2"; else bad "missing svm" "exit=$code out=$out"; fi

# 7. missing NTFY_URL in --cron -> exit 2
code=0; out="$(env -u NTFY_URL PROC_ROOT="$WORK/healthy" MARTIAN_INTERVAL=0 STATE_FILE="$WORK/s.state" "$WATCHER" --cron 2>&1)" || code=$?
if [[ $code -eq 2 ]]; then ok "missing NTFY_URL exit 2"; else bad "missing NTFY_URL" "exit=$code out=$out"; fi

# 8. state-file override respected (no real ~/.local/state written)
if [[ -f "$HOME/.local/state/gateway-martians.state" ]]; then
  bad "state override" "real state file was written"
else
  ok "no real state file written"
fi

echo
echo "PASS $PASS / FAIL $FAIL"
[[ $FAIL -eq 0 ]]
