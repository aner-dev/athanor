#!/usr/bin/env bash
# emu-restore.sh — prueba determinista de backup/restore del `/config` (T6, S1/S6).
#
# BIOS, tarjetas de memoria y save-states son irreemplazables (ADR-129 §4): no
# se pueden volver a descargar y no viven en `media/games`. Este script prueba
# el mecanismo de recuperación con una fixture **sintética** que él mismo crea:
#
#     config/ sintético -> backup/config -> mutación -> restore -> sha256 igual
#
# Nunca abre la config real del operador, nunca lee una ROM y nunca escribe en
# `media/games`: el artifacts dir se rechaza si cae bajo ese subárbol. La
# prueba es del mecanismo byte a byte, no de un BIOS o un save-state reales.
#
# Uso:
#   scripts/emu-restore.sh [--artifacts DIR]
#
#   --artifacts DIR  directorio nuevo o vacío donde quedan la fixture, el
#                    backup y los manifiests sha256. Sin esta bandera todo
#                    vive en un mktemp que se limpia al terminar.
#
# Códigos de salida:
#   0 round-trip byte-idéntico
#   2 uso inválido o artifacts bajo `media/games` / no vacío
#   4 el backup, la mutación o el restore no cumplieron la prueba
#
# Salida: `[restore] PASS backup → mutación → restore: N/N archivos byte-idénticos (sha256)`.
# Un FAIL se reporta con id y detalle; nunca se interpreta como aprobación.

set -uo pipefail

EXIT_OK=0
EXIT_USAGE=2
EXIT_GAP=4

# Tres clases de estado irreemplazable, con bytes deterministas y sintéticos.
FIXTURE_FILES=(
    "config/bios/openbios.bin"
    "config/memcards/shared.mcr"
    "config/savestates/SLUS-20911.sav"
)

ARTIFACTS=""
WORK=""
OWN_WORK=0

usage() {
    sed -n '/^# Uso:/,/^# Códigos de salida:/p' "${BASH_SOURCE[0]}" |
        sed '$d' | sed 's/^# \{0,1\}//'
}

die_usage() {
    printf 'emu-restore: %s\n' "$1" >&2
    exit "${EXIT_USAGE}"
}

fail() {
    printf '[restore] FAIL %s\n' "$1" >&2
    exit "${EXIT_GAP}"
}

say() { printf '%s\n' "$*"; }

# --- argumentos -----------------------------------------------------------
while [ "$#" -gt 0 ]; do
    case "$1" in
        --artifacts)
            [ "$#" -ge 2 ] || die_usage "--artifacts necesita un directorio"
            ARTIFACTS="$2"
            shift 2
            ;;
        -h | --help)
            usage
            exit "${EXIT_OK}"
            ;;
        *)
            die_usage "argumento desconocido: $1 (ver --help)"
            ;;
    esac
done

# `media/games` es de writer único y no es hogar de BIOS ni saves: ni siquiera
# una prueba sintética puede dejar artefactos ahí. Se decide antes de crear
# nada, y se normaliza la ruta para no burlar el guard con `..` o symlinks.
if [ -n "${ARTIFACTS}" ]; then
    RESOLVED="$(realpath -m "${ARTIFACTS}")" || die_usage "no se pudo resolver ${ARTIFACTS}"
    case "${RESOLVED}/" in
        */media/games/*)
            die_usage "artifacts bajo media/games (${ARTIFACTS}): BIOS y saves nunca viven en la biblioteca"
            ;;
    esac
    if [ -e "${ARTIFACTS}" ]; then
        [ -d "${ARTIFACTS}" ] || die_usage "artifacts no es un directorio: ${ARTIFACTS}"
        [ -z "$(ls -A "${ARTIFACTS}")" ] || die_usage "artifacts no está vacío: ${ARTIFACTS}"
    else
        mkdir -p "${ARTIFACTS}" || die_usage "no se pudo crear ${ARTIFACTS}"
    fi
    WORK="${ARTIFACTS}"
else
    WORK="$(mktemp -d "${TMPDIR:-/tmp}/emu-restore.XXXXXX")" ||
        die_usage "no se pudo crear el directorio temporal"
    OWN_WORK=1
    trap 'rm -rf "${WORK}"' EXIT
fi

FIXTURE="${WORK}/config"
BACKUP="${WORK}/backup"

# --- fixture sintética ----------------------------------------------------
mkdir -p "${FIXTURE}/bios" "${FIXTURE}/memcards" "${FIXTURE}/savestates" "${BACKUP}" ||
    fail "no se pudo crear la fixture bajo ${WORK}"

printf 'SYNTHETIC BIOS FIXTURE — no es firmware real\n' >"${FIXTURE}/bios/openbios.bin"
printf 'SYNTHETIC MEMCARD FIXTURE — block 0001\n' >"${FIXTURE}/memcards/shared.mcr"
printf 'SYNTHETIC SAVE STATE FIXTURE — slot 01\n' >"${FIXTURE}/savestates/SLUS-20911.sav"

hash_tree() {
    local root="$1" manifest="$2"
    (cd "${root}" && sha256sum "${FIXTURE_FILES[@]}") >"${manifest}" ||
        fail "no se pudieron calcular los sha256 de ${root}"
}

hash_tree "${WORK}" "${WORK}/hashes-before.sha256"

# --- backup ---------------------------------------------------------------
cp -a "${FIXTURE}" "${BACKUP}/config" || fail "no se pudo copiar la fixture al backup"
hash_tree "${BACKUP}" "${WORK}/hashes-backup.sha256"
cmp -s "${WORK}/hashes-before.sha256" "${WORK}/hashes-backup.sha256" ||
    fail "el backup no es byte-idéntico a la fixture original"

# --- mutación -------------------------------------------------------------
# Se mutan las tres clases de estado: si la mutación no cambiara los bytes, un
# restore trivial podría reportar PASS sin haber recuperado nada.
for relative in "${FIXTURE_FILES[@]}"; do
    printf 'MUTADO %s\n' "${relative##*/}" >"${WORK}/${relative}"
done
hash_tree "${WORK}" "${WORK}/hashes-mutated.sha256"
if cmp -s "${WORK}/hashes-before.sha256" "${WORK}/hashes-mutated.sha256"; then
    fail "la mutación no cambió ningún byte: el round-trip sería vacuo"
fi

# --- restore y prueba -----------------------------------------------------
cp -a "${BACKUP}/config/." "${FIXTURE}/" || fail "no se pudo restaurar desde el backup"
hash_tree "${WORK}" "${WORK}/hashes-restored.sha256"
cmp -s "${WORK}/hashes-before.sha256" "${WORK}/hashes-restored.sha256" ||
    fail "el restore no recuperó los bytes originales (sha256 divergente)"

hash_tree "${BACKUP}" "${WORK}/hashes-backup-after.sha256"
cmp -s "${WORK}/hashes-before.sha256" "${WORK}/hashes-backup-after.sha256" ||
    fail "el restore mutó el backup: no hay copia intacta que verificar"

say "emu-restore: fixture sintética config/ (BIOS, memcard, save-state), sin config real ni media/games"
say "[restore] PASS backup → mutación → restore: ${#FIXTURE_FILES[@]}/${#FIXTURE_FILES[@]} archivos byte-idénticos (sha256)"
say "emu-restore: prueba el mecanismo; no prueba un BIOS, un save-state ni un disco reales"
exit "${EXIT_OK}"
