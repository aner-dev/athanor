#!/usr/bin/env bash
# tests/scripts/test_rip_disc.sh — contrato host de volcado (T4, S1/S3).
# Sin hardware, sin red, sin secretos: el dumper se sustituye por un fixture
# mediante RIP_DISC_TOOL_HOOK. Ejecutar: bash tests/scripts/test_rip_disc.sh
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
RIP="$REPO/scripts/rip-disc.sh"
SELF="$REPO/tests/scripts/test_rip_disc.sh"
BASH_BIN="$(command -v bash)"
FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  ok: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL: %s\n' "$1"; }
capture() {
  CODE=0
  OUT="$(cd "$REPO" && "$@" 2>"$FIX/stderr")" || CODE=$?
  ERR="$(cat "$FIX/stderr")"
}
contains() { case "$1" in *"$2"*) ok "$3";; *) bad "$3 (missing: $2)";; esac; }
same() { if [ "$1" = "$2" ]; then ok "$3"; else bad "$3 (got: $1; want: $2)"; fi; }
expect_code() {
  if [ "$CODE" -eq "$1" ]; then ok "$2"
  else bad "$2 (exit $CODE, want $1; stderr: $ERR)"; fi
}

# ---------------------------------------------------------------- fixtures
printf '%s\n' 'not-a-disc' >"$FIX/fake-device"
mkdir -p "$FIX/empty" "$FIX/bin-only"
ln -s "$(command -v sha1sum)" "$FIX/bin-only/sha1sum"
ln -s "$(command -v mkdir)" "$FIX/bin-only/mkdir"

# argv canónico del hook: TOOL PLATFORM DRIVE RUN_DIR, con cwd = RUN_DIR.
printf '%s\n' \
  '#!/bin/bash' \
  'set -euo pipefail' \
  'printf "%s\n" "$*" > "$RIP_FAKE_ARGS"' \
  'printf "track-one-%s-%s" "$1" "$2" > track01.bin' \
  'if [ "$2" = psx ]; then printf "track-two-%s" "$1" > track02.bin; fi' \
  'printf "CUE fixture\n" > disc.cue' \
  'printf "noise\n" > unrelated.txt' \
  'printf "fixture stdout\n"' \
  'printf "fixture stderr\n" >&2' \
  >"$FIX/fake-good"
printf '%s\n' \
  '#!/bin/bash' \
  'set -euo pipefail' \
  'printf "partial" > track01.bin' \
  'printf "boom\n" >&2' \
  'exit 9' \
  >"$FIX/fake-fail"
printf '%s\n' \
  '#!/bin/bash' \
  'set -euo pipefail' \
  'printf "CUE fixture\n" > disc.cue' \
  >"$FIX/fake-notracks"
printf '%s\n' \
  '#!/bin/bash' \
  'set -euo pipefail' \
  'printf "one" > track01.bin' \
  'printf "three" > track03.bin' \
  >"$FIX/fake-gap"
printf '%s\n' 'no shebang, no executable bit' >"$FIX/fake-noexec"
chmod +x "$FIX/fake-good" "$FIX/fake-fail" "$FIX/fake-notracks" "$FIX/fake-gap"

sha_psx='ac3bdc1d392485742346b3c8c88c446e57beedd0  track01.bin
430443378998c55eb3b793094f82c2bfc6fc1c2c  track02.bin'
sha_ps2='2758527425f628f3d84134d4319b8078e3833cb1  track01.bin'

# --------------------------------------------------------------- sintaxis
capture bash -n "$RIP"
expect_code 0 "bash -n scripts/rip-disc.sh"
capture bash -n "$SELF"
expect_code 0 "bash -n tests/scripts/test_rip_disc.sh"

capture bash "$RIP" --help
expect_code 0 "--help sale 0"
contains "$OUT" "usage:" "--help muestra usage"
contains "$OUT" "RIP_DISC_TOOL_HOOK" "--help documenta el hook"

# -------------------------------------------------- PS1 / redumper (feliz)
out="$FIX/out-psx"
run="$out/incoming/psx/Final Fantasy VII (USA)/r1"
rm -f "$FIX/args-psx"
capture env PATH="$FIX/bin-only" RIP_DISC_TOOL_HOOK="$FIX/fake-good" \
  RIP_FAKE_ARGS="$FIX/args-psx" "$BASH_BIN" "$RIP" \
  --platform psx --drive "$FIX/fake-device" --out "$out" \
  --tool redumper --title "Final Fantasy VII (USA)" --run-id r1
expect_code 0 "PS1/redumper con hook: exit 0"
[ -f "$run/track01.bin" ] && ok "track01.bin en incoming/<platform>/<title>/<run_id>/" || bad "track01.bin en incoming/<platform>/<title>/<run_id>/"
same "$(cat "$run/track01.bin" 2>/dev/null)" "track-one-redumper-psx" "contenido track01.bin del fixture"
same "$(cat "$run/track02.bin" 2>/dev/null)" "track-two-redumper" "contenido track02.bin del fixture"
[ -f "$run/disc.cue" ] && ok "artefacto cue del dumper conservado" || bad "artefacto cue del dumper conservado"
[ -f "$run/unrelated.txt" ] && ok "archivos no-track no entran al hash" || bad "archivos no-track no entran al hash"
same "$(cat "$run/SHA1SUMS" 2>/dev/null)" "$sha_psx" "SHA1SUMS exacto, relativo y ordenado"
log="$(cat "$run/rip.log" 2>/dev/null)"
contains "$log" "tool=redumper" "log registra tool"
contains "$log" "platform=psx" "log registra platform"
contains "$log" "title=Final Fantasy VII (USA)" "log registra title"
contains "$log" "run_id=r1" "log registra run_id"
contains "$log" "status=ok" "log registra status=ok"
contains "$log" "tracks=2" "log registra tracks=2"
[ -f "$run/tool.stdout.log" ] && ok "log de stdout de la corrida" || bad "log de stdout de la corrida"
[ -f "$run/tool.stderr.log" ] && ok "log de stderr de la corrida" || bad "log de stderr de la corrida"
contains "$(cat "$run/tool.stdout.log" 2>/dev/null)" "fixture stdout" "stdout del dumper capturado"
contains "$(cat "$run/tool.stderr.log" 2>/dev/null)" "fixture stderr" "stderr del dumper capturado"
same "$(cat "$FIX/args-psx" 2>/dev/null)" "redumper psx $FIX/fake-device $run" "hook recibe argv canónico"
same "$(cat "$FIX/fake-device")" "not-a-disc" "el dispositivo fixture nunca se abre ni se muta"

# --------------------------------------------------- PS2 / cdrdao (feliz)
out2="$FIX/out-ps2"
run2="$out2/incoming/ps2/Shadow of the Colossus/r1"
rm -f "$FIX/args-ps2"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-good" RIP_FAKE_ARGS="$FIX/args-ps2" \
  bash "$RIP" --platform ps2 --drive "$FIX/fake-device" --out "$out2" \
  --tool cdrdao --title "Shadow of the Colossus"
expect_code 0 "PS2/cdrdao con hook y run-id por defecto: exit 0"
same "$(cat "$run2/SHA1SUMS" 2>/dev/null)" "$sha_ps2" "PS2: una sola pista hasheada"
[ ! -e "$run2/track02.bin" ] && ok "PS2: fixture de una pista no inventa track02" || bad "PS2: fixture de una pista no inventa track02"
contains "$(cat "$run2/rip.log" 2>/dev/null)" "tool=cdrdao" "PS2: log registra cdrdao"
contains "$(cat "$run2/rip.log" 2>/dev/null)" "run_id=r1" "run-id por defecto es r1"
same "$(cat "$FIX/args-ps2" 2>/dev/null)" "cdrdao ps2 $FIX/fake-device $run2" "PS2: hook recibe argv canónico"

# ------------------------------------------- reproducibilidad / no colisión
out3="$FIX/out-repeat"
run3="$out3/incoming/psx/Final Fantasy VII (USA)/r1"
run4="$out3/incoming/psx/Final Fantasy VII (USA)/r2"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-good" RIP_FAKE_ARGS="$FIX/args-r1" \
  bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$out3" \
  --tool redumper --title "Final Fantasy VII (USA)" --run-id r1
expect_code 0 "primera corrida reproducible: exit 0"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-good" RIP_FAKE_ARGS="$FIX/args-r2" \
  bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$out3" \
  --tool redumper --title "Final Fantasy VII (USA)" --run-id r2
expect_code 0 "segunda corrida con otro run-id: exit 0"
same "$(cat "$run3/SHA1SUMS" 2>/dev/null)" "$(cat "$run4/SHA1SUMS" 2>/dev/null)" "SHA1SUMS determinista entre corridas"
[ -f "$run3/rip.log" ] && [ -f "$run4/rip.log" ] && ok "cada corrida tiene su propio log" || bad "cada corrida tiene su propio log"

# ------------------------------------------------------------- fail-closed
capture bash "$RIP" --platform gamecube --drive "$FIX/fake-device" --out "$FIX/out-bad" \
  --tool redumper --title Test
expect_code 2 "plataforma inválida: exit 2"
contains "$ERR" "--platform" "error nombra --platform"
capture bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$FIX/out-bad" \
  --tool terraclick --title Test
expect_code 2 "tool inválido: exit 2"
contains "$ERR" "--tool" "error nombra --tool"
capture bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$FIX/out-bad" \
  --tool redumper
expect_code 2 "--title ausente: exit 2"
capture bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$FIX/out-bad" \
  --tool redumper --title Test --network
expect_code 2 "flag de red desconocido: exit 2"
capture bash "$RIP" --platform
expect_code 2 "valor de flag ausente: exit 2"

for title in '../escape' 'a/b' '..' '.' ''; do
  capture bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$FIX/out-bad" \
    --tool redumper --title "$title"
  expect_code 2 "title inseguro '$title': exit 2"
done
capture bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$FIX/out-bad" \
  --tool redumper --title Test --run-id '../r1'
expect_code 2 "run-id inseguro: exit 2"
[ ! -e "$FIX/out-bad" ] && ok "validación fallida no crea incoming/" || bad "validación fallida no crea incoming/"

rm -f "$FIX/args-nodev"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-good" RIP_FAKE_ARGS="$FIX/args-nodev" \
  bash "$RIP" --platform psx --drive "$FIX/no-such-drive" --out "$FIX/out-nodev" \
  --tool redumper --title Test
expect_code 3 "drive ausente: exit 3"
contains "$ERR" "drive" "error nombra drive"
[ ! -e "$FIX/args-nodev" ] && ok "drive ausente: hook no se llama" || bad "drive ausente: hook no se llama"
[ ! -e "$FIX/out-nodev" ] && ok "drive ausente: no crea salida" || bad "drive ausente: no crea salida"

capture env PATH="$FIX/empty" "$BASH_BIN" "$RIP" --platform psx --drive /dev/null \
  --out "$FIX/out-notool" --tool redumper --title Test
expect_code 4 "tool real ausente: exit 4"
contains "$ERR" "redumper" "error nombra el tool ausente"
[ ! -e "$FIX/out-notool" ] && ok "tool ausente: no crea salida" || bad "tool ausente: no crea salida"

capture env PATH="$FIX/empty" RIP_DISC_TOOL_HOOK="$FIX/fake-good" \
  RIP_FAKE_ARGS="$FIX/args-nosha" "$BASH_BIN" "$RIP" \
  --platform psx --drive "$FIX/fake-device" --out "$FIX/out-nosha" \
  --tool redumper --title Test
expect_code 4 "sha1sum ausente: exit 4"
contains "$ERR" "sha1sum" "error nombra sha1sum"

capture env RIP_DISC_TOOL_HOOK="$FIX/fake-noexec" bash "$RIP" \
  --platform psx --drive "$FIX/fake-device" --out "$FIX/out-noexec" \
  --tool redumper --title Test
expect_code 4 "hook no ejecutable: exit 4"

mkdir -p "$FIX/out-exists/incoming/psx/Title/r1"
printf '%s\n' 'sentinel' >"$FIX/out-exists/incoming/psx/Title/r1/sentinel"
rm -f "$FIX/args-exists"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-good" RIP_FAKE_ARGS="$FIX/args-exists" \
  bash "$RIP" --platform psx --drive "$FIX/fake-device" --out "$FIX/out-exists" \
  --tool redumper --title Title
expect_code 5 "run existente: exit 5 (sin overwrite)"
same "$(cat "$FIX/out-exists/incoming/psx/Title/r1/sentinel")" "sentinel" "run existente: contenido intacto"
[ ! -e "$FIX/args-exists" ] && ok "run existente: hook no se llama" || bad "run existente: hook no se llama"

runfail="$FIX/out-fail/incoming/psx/Title/r1"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-fail" bash "$RIP" \
  --platform psx --drive "$FIX/fake-device" --out "$FIX/out-fail" \
  --tool redumper --title Title
expect_code 6 "dumper fallido: exit 6"
contains "$(cat "$runfail/rip.log" 2>/dev/null)" "status=fail" "dumper fallido: log status=fail"
contains "$(cat "$runfail/rip.log" 2>/dev/null)" "exit=9" "dumper fallido: log registra exit real"
[ ! -e "$runfail/SHA1SUMS" ] && ok "dumper fallido: sin SHA1SUMS" || bad "dumper fallido: sin SHA1SUMS"

runempty="$FIX/out-empty/incoming/psx/Title/r1"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-notracks" bash "$RIP" \
  --platform psx --drive "$FIX/fake-device" --out "$FIX/out-empty" \
  --tool redumper --title Title
expect_code 6 "sin pistas: exit 6"
contains "$(cat "$runempty/rip.log" 2>/dev/null)" "status=fail" "sin pistas: log status=fail"
[ ! -e "$runempty/SHA1SUMS" ] && ok "sin pistas: sin SHA1SUMS" || bad "sin pistas: sin SHA1SUMS"

rungap="$FIX/out-gap/incoming/psx/Title/r1"
capture env RIP_DISC_TOOL_HOOK="$FIX/fake-gap" bash "$RIP" \
  --platform psx --drive "$FIX/fake-device" --out "$FIX/out-gap" \
  --tool redumper --title Title
expect_code 6 "numeración de pistas con hueco: exit 6"
[ ! -e "$rungap/SHA1SUMS" ] && ok "pistas con hueco: sin SHA1SUMS" || bad "pistas con hueco: sin SHA1SUMS"

printf '\nresultado: %s ok, %s FAIL\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
