#!/usr/bin/env bash
# ps1-ingest.sh — convierte y VERIFICA una imagen de disco para emuladores.
#
# ALCANCE: este script NO tiene relacion con el BIOS. Solo transforma y verifica
# imagenes de disco (.cue/.bin/.iso -> .chd) y arma el .m3u. El BIOS/firmware es
# otra cosa (se vuelca de la consola propia) y ningun script lo genera.
# Uso:
#   ps1-ingest.sh <imagen.cue|.bin|.iso> [<disc2> <disc3> ...] [--out DIR]
# Reglas:
#   - .cue/.bin -> chdman createcd   (CD: PS1, Saturn, SegaCD)
#   - .iso      -> chdman createdvd  (DVD: PS2, PSP)
#   - verify SIEMPRE; si falla, aborta y no deja nada a medias.
#   - >1 disco: escribe un .m3u con los .chd en orden.
set -euo pipefail
command -v chdman >/dev/null || { echo "FALTA chdman (pacman -S mame-tools)" >&2; exit 1; }

OUT="."
ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[ ${#ARGS[@]} -gt 0 ] || { echo "uso: $0 <imagen> [disc2 ...] [--out DIR]" >&2; exit 2; }
mkdir -p "$OUT"

CHDS=()
for src in "${ARGS[@]}"; do
  [ -f "$src" ] || { echo "no existe: $src" >&2; exit 3; }
  base="$(basename "${src%.*}")"
  dst="$OUT/$base.chd"
  case "${src,,}" in
    *.cue|*.bin|*.gdi) mode=createcd ;;
    *.iso)             mode=createdvd ;;
    *) echo "extension no soportada: $src" >&2; exit 4 ;;
  esac
  printf '>> %-8s %s -> %s\n' "$mode" "$src" "$dst"
  chdman "$mode" -i "$src" -o "$dst" >/dev/null
  # El veredicto es el EXIT CODE, no el texto: `chdman verify` sobre un CHD
  # sin compresión imprime "No verification to be done" y saldría 0 igual.
  vlog=$(mktemp)
  if chdman verify -i "$dst" >"$vlog" 2>&1; then
    if grep -qi "No verification to be done" "$vlog"; then
      printf '   verify N/A (CHD sin compresión: no hay nada que verificar)\n'
    else
      # sin `exit` en awk: cerrar el pipe antes de tiempo da SIGPIPE y con
      # `set -o pipefail` mataria el script (141) en medio de la conversion.
      sha=$(chdman info -i "$dst" 2>/dev/null | awk -F': *' '/^SHA1/{s=$2} END{print s}')
      printf '   verify OK  sha1=%s\n' "${sha:-?}"
    fi
  else
    echo "   VERIFY FALLÓ — se descarta $dst" >&2
    tail -3 "$vlog" >&2; rm -f "$dst" "$vlog"; exit 5
  fi
  rm -f "$vlog"
  CHDS+=("$dst")
done

if [ ${#CHDS[@]} -gt 1 ]; then
  M3U="$OUT/$(basename "${ARGS[0]}" | sed 's/ (Disc [0-9]*)//; s/\.[^.]*$//').m3u"
  : > "$M3U"
  for c in "${CHDS[@]}"; do basename "$c" >> "$M3U"; done
  printf '>> m3u     %s (%d discos)\n' "$M3U" "${#CHDS[@]}"
  TARGET="$M3U"
else
  TARGET="${CHDS[0]}"
fi

cat <<EOF

Listo. Cargá esto en DuckStation: $TARGET
Baseline (dos corridas, mismo tramo):
  MANGOHUD_CONFIG=arch,fps_metrics=avg,0.001,frametime,gpu_stats,cpu_stats \\
    mangohud --log=baseline-\$(basename "$TARGET" | tr ' ' '_')-run1.csv duckstation-qt "$TARGET"
Reportá 0.1% low, no el promedio.
EOF
