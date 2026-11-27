#!/usr/bin/env bash
# scripts/rip-disc.sh — contrato de volcado en el host para discos propios del operador.
# Sólo escribe en staging (incoming/); no verifica DAT, no convierte CHD, no publica.
# Sin red, sin tracker, sin descargas. Contrato: docs/guides/sdrl-rip-contract.md
set -uo pipefail

usage() {
  printf '%s\n' \
    'usage: rip-disc.sh --platform psx|ps2 --drive DEVICE --out DIR --tool redumper|cdrdao --title TITLE [--run-id ID]' \
    '' \
    '  --platform  psx o ps2 (define incoming/<platform>/)' \
    '  --drive     dispositivo existente; sin hook debe ser /dev/...' \
    '  --out       directorio raíz absoluto donde se crea incoming/' \
    '  --tool      redumper o cdrdao' \
    '  --title     título legible por el operador: letras, dígitos, espacio, . _ ( ) + -' \
    '  --run-id    identificador de corrida [A-Za-z0-9_-], por defecto r1' \
    '  --help      muestra esta ayuda' \
    '' \
    'Hook de prueba (sin hardware): RIP_DISC_TOOL_HOOK=/ruta/a/dumper' \
    '  argv: TOOL PLATFORM DRIVE RUN_DIR, con cwd = RUN_DIR.' \
    '  El hook debe crear trackNN.bin (NN=01,02,...) en RUN_DIR.' \
    '' \
    'Salida: incoming/<platform>/<title>/<run-id>/{trackNN.bin,SHA1SUMS,rip.log,tool.stdout.log,tool.stderr.log}' \
    'Exit: 0 ok | 2 argumentos | 3 drive ausente | 4 herramienta ausente | 5 corrida existente | 6 fallo de dumper/artefacto'
}

die() {
  printf 'rip-disc: %s\n' "$2" >&2
  exit "$1"
}

platform=''
drive=''
out=''
tool=''
title=''
run_id='r1'
hook="${RIP_DISC_TOOL_HOOK:-}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --platform | --drive | --out | --tool | --title | --run-id)
      [ "$#" -ge 2 ] || die 2 "falta el valor de $1"
      case "$1" in
        --platform) platform="$2" ;;
        --drive) drive="$2" ;;
        --out) out="$2" ;;
        --tool) tool="$2" ;;
        --title) title="$2" ;;
        --run-id) run_id="$2" ;;
      esac
      shift 2
      ;;
    *)
      die 2 "argumento desconocido: $1"
      ;;
  esac
done

[ -n "$platform" ] || die 2 "falta --platform"
[ -n "$drive" ] || die 2 "falta --drive"
[ -n "$out" ] || die 2 "falta --out"
[ -n "$tool" ] || die 2 "falta --tool"
[ -n "$title" ] || die 2 "falta --title"
[ -n "$run_id" ] || die 2 "falta --run-id"

case "$platform" in
  psx | ps2) ;;
  *) die 2 "--platform debe ser psx o ps2: $platform" ;;
esac
case "$tool" in
  redumper | cdrdao) ;;
  *) die 2 "--tool debe ser redumper o cdrdao: $tool" ;;
esac
case "$out" in
  /*) ;;
  *) die 2 "--out debe ser una ruta absoluta: $out" ;;
esac

case "$title" in
  *'..'*) die 2 "--title no puede contener '..': $title" ;;
esac
i=0
while [ "$i" -lt "${#title}" ]; do
  ch="${title:$i:1}"
  case "$ch" in
    [A-Za-z0-9] | ' ' | '.' | '_' | '(' | ')' | '+' | '-') ;;
    *) die 2 "--title contiene un carácter no permitido: $ch" ;;
  esac
  i=$((i + 1))
done

i=0
while [ "$i" -lt "${#run_id}" ]; do
  ch="${run_id:$i:1}"
  case "$ch" in
    [A-Za-z0-9_-] | '-') ;;
    *) die 2 "--run-id contiene un carácter no permitido: $ch" ;;
  esac
  i=$((i + 1))
done

if [ -z "$hook" ]; then
  case "$drive" in
    /dev/*) ;;
    *) die 2 "sin hook, --drive debe ser una ruta /dev/...: $drive" ;;
  esac
fi
[ -e "$drive" ] || die 3 "drive missing: $drive"

if [ -n "$hook" ]; then
  [ -f "$hook" ] && [ -x "$hook" ] || die 4 "hook missing or not executable: $hook"
else
  command -v "$tool" >/dev/null 2>&1 || die 4 "tool missing: $tool"
fi
command -v sha1sum >/dev/null 2>&1 || die 4 "tool missing: sha1sum"

parent="$out/incoming/$platform/$title"
run_dir="$parent/$run_id"
[ -e "$run_dir" ] && die 5 "run already exists: $run_dir"
mkdir -p "$parent" || die 5 "no se pudo crear $parent"
mkdir "$run_dir" || die 5 "no se pudo crear $run_dir"

log="$run_dir/rip.log"
{
  printf 'tool=%s\n' "$tool"
  printf 'platform=%s\n' "$platform"
  printf 'drive=%s\n' "$drive"
  printf 'title=%s\n' "$title"
  printf 'run_id=%s\n' "$run_id"
  printf 'hook=%s\n' "${hook:-none}"
} >"$log" || die 6 "no se pudo escribir $log"

if [ -n "$hook" ]; then
  (cd "$run_dir" && "$hook" "$tool" "$platform" "$drive" "$run_dir") \
    >"$run_dir/tool.stdout.log" 2>"$run_dir/tool.stderr.log"
  tool_status=$?
else
  case "$tool" in
    redumper)
      (cd "$run_dir" && redumper disc --drive "$drive" --retries=100) \
        >"$run_dir/tool.stdout.log" 2>"$run_dir/tool.stderr.log"
      tool_status=$?
      ;;
    cdrdao)
      (cd "$run_dir" && cdrdao read-cd --device "$drive" --datafile track01.bin disc.cue) \
        >"$run_dir/tool.stdout.log" 2>"$run_dir/tool.stderr.log"
      tool_status=$?
      ;;
  esac
fi
if [ "$tool_status" -ne 0 ]; then
  printf 'status=fail\nexit=%s\n' "$tool_status" >>"$log"
  die 6 "dumper failed with exit $tool_status"
fi

fail_run() {
  printf 'status=fail\nreason=%s\n' "$2" >>"$log"
  die "$1" "$2"
}

tracks=0
n=1
while :; do
  name="$(printf 'track%02d.bin' "$n")"
  [ -f "$run_dir/$name" ] || break
  tracks=$((tracks + 1))
  n=$((n + 1))
done
found=0
for f in "$run_dir"/track[0-9][0-9].bin; do
  [ -e "$f" ] || continue
  found=$((found + 1))
done
[ "$tracks" -gt 0 ] || fail_run 6 "no trackNN.bin files in $run_dir"
[ "$found" -eq "$tracks" ] || fail_run 6 "non-sequential trackNN.bin files in $run_dir"

NL='
'
sums=''
n=1
while [ "$n" -le "$tracks" ]; do
  name="$(printf 'track%02d.bin' "$n")"
  line="$(sha1sum <"$run_dir/$name")"
  [ "$?" -eq 0 ] || fail_run 6 "sha1sum failed for $name"
  hash="${line%% *}"
  case "$hash" in
    '' | *[!0-9a-f]*) fail_run 6 "sha1sum produced an invalid hash for $name" ;;
  esac
  sums="${sums}${hash}  ${name}${NL}"
  n=$((n + 1))
done
printf '%s' "$sums" >"$run_dir/SHA1SUMS" || fail_run 6 "no se pudo escribir SHA1SUMS"
printf 'status=ok\ntracks=%s\n' "$tracks" >>"$log"

printf '%s\n' "$run_dir"
exit 0
