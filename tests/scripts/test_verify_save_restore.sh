#!/usr/bin/env bash
# test_verify_save_restore.sh — public-interface proof for the synthetic
# save/BIOS/prefix restore verifier. All state lives in a fresh mktemp dir;
# no real home directory, prefix, bucket or cluster is touched.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
VERIFIER="$REPO/scripts/verify-save-restore.sh"
CONFIG_REL="config/arr-stack/saves/save-sources.toml"
CONFIG="$REPO/$CONFIG_REL"

PASS=0
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ok()  { PASS=$((PASS + 1)); printf '  ok: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL: %s\n' "$1"; }

assert_eq() {
  local desc="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then ok "$desc"; else bad "$desc (want [$want], got [$got])"; fi
}

assert_file_content() {
  local desc="$1" path="$2" want="$3"
  if [ -f "$path" ] && [ "$(cat "$path")" = "$want" ]; then
    ok "$desc"
  else
    bad "$desc"
  fi
}

assert_fixture_untouched() {
  local desc="$1" fixture="$2"
  if [ -e "$fixture/home" ] || [ -e "$fixture/vault" ]; then
    bad "$desc (writes found in rejected fixture)"
  else
    ok "$desc"
  fi
}

run_verifier() {
  local fixture="$1" cfg="$2"
  shift 2
  if bash "$VERIFIER" --config "$cfg" --fixture-root "$fixture" "$@" \
      >"$TMP/stdout" 2>"$TMP/stderr"; then
    STATUS=0
  else
    STATUS=$?
  fi
}

if [ ! -x "$VERIFIER" ]; then bad "verifier missing at scripts/verify-save-restore.sh"; fi
if [ ! -f "$CONFIG" ]; then bad "save-source data missing at $CONFIG_REL"; fi
if [ "$FAIL" -gt 0 ]; then
  echo "RESULT: $FAIL failed, $PASS passed"
  exit 1
fi

EXPECTED_STDOUT="$(printf '%s\n' \
  'verify-save-restore: config=schema1 destination=athanor-vault appid=000000' \
  'verify-save-restore: backup duckstation-retro family=retro files=3 destination=athanor-vault' \
  'verify-save-restore: backup pcsx2-retro family=retro files=3 destination=athanor-vault' \
  'verify-save-restore: backup dolphin-retro family=retro files=3 destination=athanor-vault' \
  'verify-save-restore: backup pc-proton-prefix family=pc files=3 destination=athanor-vault' \
  'verify-save-restore: mutation marker=RESTORE-PROBE-BYTES files=12' \
  'verify-save-restore: restore duckstation-retro family=retro files=3/3 byte-identical' \
  'verify-save-restore: restore pcsx2-retro family=retro files=3/3 byte-identical' \
  'verify-save-restore: restore dolphin-retro family=retro files=3/3 byte-identical' \
  'verify-save-restore: restore pc-proton-prefix family=pc files=3/3 byte-identical' \
  'PASS: 4/4 sources, 12/12 files byte-identical after synthetic mutation; no title admitted, no space released')"

# 1. Happy path: backup -> mutate -> restore -> byte comparison through the CLI.
FIX="$TMP/fixture-green"
mkdir -p "$FIX"
run_verifier "$FIX" "$CONFIG"
assert_eq "green exit code" 0 "$STATUS"
assert_eq "green stdout" "$EXPECTED_STDOUT" "$(cat "$TMP/stdout")"
assert_eq "green stderr" "" "$(cat "$TMP/stderr")"

assert_file_content "restored retro memcard bytes" \
  "$FIX/home/.config/duckstation/memcards/fixture-card.mcr" \
  'synthetic:duckstation-retro:memcards/fixture-card.mcr'
assert_file_content "restored pc prefix save bytes" \
  "$FIX/home/Games/compatdata/000000/pfx/drive_c/users/fixture/SavedGames/fixture-title/synthetic-save.dat" \
  'synthetic:pc-proton-prefix:drive_c/users/fixture/SavedGames/fixture-title/synthetic-save.dat'
assert_file_content "vault backup retains the same bytes" \
  "$FIX/vault/athanor-vault/pc-proton-prefix/drive_c/users/fixture/SavedGames/fixture-title/synthetic-save.dat" \
  'synthetic:pc-proton-prefix:drive_c/users/fixture/SavedGames/fixture-title/synthetic-save.dat'
if [ -s "$FIX/vault/athanor-vault/duckstation-retro/manifest.sha256" ]; then
  ok "vault manifest written"
else
  bad "vault manifest written"
fi
if grep -Rqs 'RESTORE-PROBE-BYTES' "$FIX/home"; then
  bad "mutation marker removed after restore"
else
  ok "mutation marker removed after restore"
fi
assert_eq "restored source file count" 12 "$(find "$FIX/home" -type f | wc -l | tr -d ' ')"
assert_eq "vault artifact count (12 copies + 4 manifests)" 16 \
  "$(find "$FIX/vault" -type f | wc -l | tr -d ' ')"

# 2. Fail closed: a source under media/games is rejected before any write.
BAD_PATH_CFG="$TMP/bad-media-path.toml"
sed 's#~/Games/compatdata/<appid>/pfx/#~/media/games/<appid>/pfx/#' "$CONFIG" >"$BAD_PATH_CFG"
FIX_BAD_PATH="$TMP/fixture-bad-path"
mkdir -p "$FIX_BAD_PATH"
run_verifier "$FIX_BAD_PATH" "$BAD_PATH_CFG"
assert_eq "media/games path exit code" 1 "$STATUS"
assert_eq "media/games path stdout" "" "$(cat "$TMP/stdout")"
assert_eq "media/games path stderr" \
  "verify-save-restore: FAIL: source 'pc-proton-prefix' path points under media/games" \
  "$(cat "$TMP/stderr")"
assert_fixture_untouched "media/games rejection leaves fixture untouched" "$FIX_BAD_PATH"

# 3. Fail closed: a source that redirects to athanor-media is rejected before any write.
BAD_DST_CFG="$TMP/bad-destination.toml"
sed '/id = "pc-proton-prefix"/,/files = \[/ s/destination = "athanor-vault"/destination = "athanor-media"/' \
  "$CONFIG" >"$BAD_DST_CFG"
FIX_BAD_DST="$TMP/fixture-bad-destination"
mkdir -p "$FIX_BAD_DST"
run_verifier "$FIX_BAD_DST" "$BAD_DST_CFG"
assert_eq "athanor-media destination exit code" 1 "$STATUS"
assert_eq "athanor-media destination stdout" "" "$(cat "$TMP/stdout")"
assert_eq "athanor-media destination stderr" \
  "verify-save-restore: FAIL: source 'pc-proton-prefix' destination must be athanor-vault (got athanor-media)" \
  "$(cat "$TMP/stderr")"
assert_fixture_untouched "athanor-media rejection leaves fixture untouched" "$FIX_BAD_DST"

# 4. Fail closed: an absolute source path cannot escape the synthetic fixture.
BAD_ABS_CFG="$TMP/bad-absolute-path.toml"
sed 's#path = "~/.config/duckstation/"#path = "/tmp/outside-fixture/"#' "$CONFIG" >"$BAD_ABS_CFG"
FIX_BAD_ABS="$TMP/fixture-bad-absolute"
mkdir -p "$FIX_BAD_ABS"
run_verifier "$FIX_BAD_ABS" "$BAD_ABS_CFG"
assert_eq "absolute path exit code" 1 "$STATUS"
assert_eq "absolute path stdout" "" "$(cat "$TMP/stdout")"
assert_eq "absolute path stderr" \
  "verify-save-restore: FAIL: source 'duckstation-retro' path must be relative to fixture root" \
  "$(cat "$TMP/stderr")"
assert_fixture_untouched "absolute path rejection leaves fixture untouched" "$FIX_BAD_ABS"

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
