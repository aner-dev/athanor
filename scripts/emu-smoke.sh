#!/usr/bin/env bash
# emu-smoke.sh — smoke end-to-end del perfil de emulador como código (S5).
#
# Un perfil declarativo que nunca se ejercita es una intención, no una
# configuración. Este script compone tres chequeos ya existentes, en orden, y
# falla cerrado: cada uno prueba un eslabón distinto de la cadena
#
#     firmware presente -> config aplicada -> el emulador arranca
#
# y un eslabón que no se pudo probar se declara como hueco, nunca se saltea en
# silencio. Antes de esos tres corre `emu-restore.sh`: una prueba sintética de
# backup → mutación → restore sobre `/config`, que se reporta aparte y **no**
# entra en el 3/3 (S1/S6). No reimplementa nada: el firmware lo trae `sdrl.py firmware`
# (adaptador `openbios-mit`, validación de tamaño + firma) y la config la
# verifica `emu-apply.py --check` (drift = exit no cero). Este script sólo
# ordena, interpreta y nombra.
#
# Prueba adicional (no cuenta en el 3/3): `emu-restore.sh` corre sobre una
# fixture sintética de `/config` (BIOS, memcard y save-state), con artifacts en
# el scratch del smoke: backup → mutación → restore → sha256 idéntico. Si falla,
# se declara `restore-roundtrip-failed`; nunca se lee como arranque probado ni
# como prueba con disco real.
#
# Chequeos:
#
#   1. firmware  — `<config>/bios/openbios.bin` presente, 524288 bytes y firma
#                  `OpenBIOS` en 0x78 (la identidad que exige el adaptador y la
#                  que DuckStation usa para reconocerlo, `src/core/bios.cpp`).
#                  Si falta, se trae con
#                  `python3 scripts/sdrl.py firmware --source openbios-mit`.
#                  Si la descarga falla, es un hueco declarado, no un "siga".
#   2. config    — `python3 scripts/emu-apply.py --check`: drift => hueco.
#   3. boot      — `xvfb-run -a timeout 25 duckstation-qt` (xvfb por delante
#                  para no abrir ventana en el escritorio; sin xvfb-run se usa
#                  el DISPLAY real), capturando stdout/stderr: el arranque NO
#                  debe emitir `No BIOS image found`; se reportan las líneas de
#                  BIOS/arranque que sí aparezcan. Llegar al timeout con la
#                  ventana viva es el resultado esperado.
#
# Uso:
#   scripts/emu-smoke.sh [--home DIR] [--config-dir DIR] [--skip-boot] [--engine NAME]
#
#   --home DIR        HOME que ven los hijos: de ahí salen tanto la config de
#                     DuckStation (`DIR/.config/duckstation`) como sus datos.
#   --config-dir DIR  directorio de config explícito (default
#                     `<home>/.config/duckstation`). Con la forma
#                     `<home>/.config/duckstation` también deriva el HOME.
#   --skip-boot       no ejecuta el chequeo de arranque. Se reporta como hueco
#                     (`boot-skipped`), no como aprobado.
#   --engine NAME     `duckstation` (default) corre el 3/3 de siempre. `pcsx2` y
#                     `dolphin` (y `duckstation` cuando se pide explícitamente)
#                     corren el andamiaje T2: perfil por motor + controller check
#                     con hueco explícito. El andamiaje NO emite veredicto 3/3.
#
#   Sin nuevas banderas: el smoke también corre `scripts/emu-restore.sh` sobre
#   una fixture sintética. Se reporta como `[restore]`, no cuenta en el 3/3 y
#   no prueba un BIOS/save real: el arranque sin disco sigue siendo evidencia
#   negativa (guía §8).
#
# Códigos de salida:
#   0 los tres chequeos pasan y el restore sintético pasó (sólo modo default)
#   2 uso inválido / archivo requerido ausente del repo
#   4 hueco declarado: al menos un chequeo (o el restore) no pasó; en modo
#     andamiaje siempre hay hueco mientras no haya dispositivo medido
#
# Un 4 nunca es "casi verde": el script imprime el id del hueco y el detalle, y
# nada más de la salida debe leerse como aprobación.
# Fin de ayuda

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SDRL="${REPO_ROOT}/scripts/sdrl.py"
APPLIER="${REPO_ROOT}/scripts/emu-apply.py"
RESTORE="${REPO_ROOT}/scripts/emu-restore.sh"

EXIT_OK=0
EXIT_USAGE=2
EXIT_GAP=4

# Identidad canónica del OpenBIOS MIT (misma tabla que `sdrl_openbios.py` y que
# la detección de DuckStation). Si el archivo no la cumple, no es este firmware.
FIRMWARE_NAME="openbios.bin"
FIRMWARE_SIZE=524288
FIRMWARE_SIGNATURE="OpenBIOS"
FIRMWARE_SIGNATURE_OFFSET=120   # 0x78

BOOT_TIMEOUT_SECONDS=25
BOOT_FAILURE_MARKER="No BIOS image found"
EMULATOR_BIN="${EMU_SMOKE_EMULATOR:-duckstation-qt}"

ENGINE="duckstation"
ENGINE_EXPLICIT=0
ENGINE_LABEL="DuckStation"
PROFILE=""

HOME_DIR="${HOME}"
REAL_HOME="${HOME}"
CONFIG_DIR=""
SKIP_BOOT=0
GAPS=()

usage() {
    sed -n '/^# Uso:/,/^# Fin de ayuda/p' "${BASH_SOURCE[0]}" |
        sed '$d' | sed 's/^# \{0,1\}//'
}

die_usage() {
    echo "emu-smoke: $1" >&2
    exit "${EXIT_USAGE}"
}

# --- argumentos -----------------------------------------------------------
while [ "$#" -gt 0 ]; do
    case "$1" in
        --home)
            [ "$#" -ge 2 ] || die_usage "--home necesita un directorio"
            HOME_DIR="$2"
            shift 2
            ;;
        --config-dir)
            [ "$#" -ge 2 ] || die_usage "--config-dir necesita un directorio"
            CONFIG_DIR="$2"
            shift 2
            ;;
        --skip-boot)
            SKIP_BOOT=1
            shift
            ;;
        --engine)
            [ "$#" -ge 2 ] || die_usage "--engine necesita duckstation, pcsx2 o dolphin"
            case "$2" in
                duckstation | pcsx2 | dolphin) : ;;
                *) die_usage "engine desconocido: $2 (ver --help)" ;;
            esac
            ENGINE="$2"
            ENGINE_EXPLICIT=1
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

# HOME y config dir se derivan uno del otro cuando la forma lo permite: las
# rutas que DuckStation lee son `<home>/.config/duckstation` (o
# `$XDG_CONFIG_HOME/duckstation`), así que un `--config-dir` con esa forma ya
# dice cuál es el HOME de los hijos.
home_of_config_dir() {
    case "$1" in
        */.config/duckstation) printf '%s\n' "${1%/.config/duckstation}" ;;
        *) return 1 ;;
    esac
}

case "${ENGINE}" in
    duckstation) ENGINE_LABEL="DuckStation" ;;
    pcsx2) ENGINE_LABEL="PCSX2" ;;
    dolphin) ENGINE_LABEL="Dolphin" ;;
esac
PROFILE="${REPO_ROOT}/config/arr-stack/emu/${ENGINE}.toml"

# Cuando el operador corre con XDG_CONFIG_HOME seteado, ése es el lugar real que
# el emulador lee, y DuckStation **ignora** HOME cuando XDG_CONFIG_HOME existe.
# Ignorarlo acá haría que el smoke verificara una config que el emulador no usa.
xdg_config_base() {
    if [ "${HOME_DIR}" != "${REAL_HOME}" ]; then
        printf '%s\n' "${HOME_DIR}/.config"
    else
        printf '%s\n' "${XDG_CONFIG_HOME:-${HOME_DIR}/.config}"
    fi
}

if [ -n "${CONFIG_DIR}" ]; then
    if [ "${HOME_DIR}" = "${REAL_HOME}" ]; then
        if derived="$(home_of_config_dir "${CONFIG_DIR}")"; then
            HOME_DIR="${derived}"
        elif [ -n "${XDG_CONFIG_HOME:-}" ] && [ "${CONFIG_DIR}" = "${XDG_CONFIG_HOME}/duckstation" ]; then
            HOME_DIR="$(dirname "${XDG_CONFIG_HOME}")"
        fi
    fi
else
    case "${ENGINE}" in
        duckstation) CONFIG_DIR="$(xdg_config_base)/duckstation" ;;
        pcsx2) CONFIG_DIR="$(xdg_config_base)/PCSX2/inis" ;;
        dolphin) CONFIG_DIR="$(xdg_config_base)/dolphin-emu" ;;
    esac
fi

# Con un home redirigido, los XDG también se redirigen: un hijo que respeta
# XDG_CONFIG_HOME (DuckStation lo hace) no puede escapar a la config real del
# operador. Sin redirección, el entorno del operador manda tal cual.
REDIRECT_HOME=0
[ "${HOME_DIR}" != "${REAL_HOME}" ] && REDIRECT_HOME=1
if [ "${REDIRECT_HOME}" -eq 1 ]; then
    EFFECTIVE_CONFIG_HOME="${HOME_DIR}/.config"
    EFFECTIVE_DATA_HOME="${HOME_DIR}/.local/share"
else
    EFFECTIVE_CONFIG_HOME="${XDG_CONFIG_HOME:-${HOME_DIR}/.config}"
    EFFECTIVE_DATA_HOME="${XDG_DATA_HOME:-${HOME_DIR}/.local/share}"
fi

FIRMWARE_PATH="${CONFIG_DIR}/bios/${FIRMWARE_NAME}"
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/emu-smoke.XXXXXX")" || die_usage "no se pudo crear el directorio temporal"
cleanup() { rm -rf "${SCRATCH}"; }
trap cleanup EXIT

add_gap() {
    GAPS+=("$1|$2")
    printf '[gap] %s — %s\n' "$1" "$2" >&2
}

say() { printf '%s\n' "$*"; }

# Los hijos ven el HOME resuelto **y** los XDG correspondientes: es lo que hace
# que un `--home` de test no escriba en la config real del operador.
run_isolated() {
    if [ "${REDIRECT_HOME}" -eq 1 ]; then
        HOME="${HOME_DIR}" \
            XDG_CONFIG_HOME="${HOME_DIR}/.config" \
            XDG_DATA_HOME="${HOME_DIR}/.local/share" \
            XDG_CACHE_HOME="${HOME_DIR}/.cache" \
            XDG_STATE_HOME="${HOME_DIR}/.local/state" \
            "$@"
    else
        HOME="${HOME_DIR}" "$@"
    fi
}

for required in "${SDRL}" "${RESTORE}" "${PROFILE}"; do
    [ -f "${required}" ] || {
        echo "emu-smoke: falta ${required} en el repo" >&2
        exit "${EXIT_USAGE}"
    }
done

say "emu-smoke: config dir ${CONFIG_DIR} · home ${HOME_DIR}"
say "emu-smoke: XDG_CONFIG_HOME efectivo ${EFFECTIVE_CONFIG_HOME}"
if [ "${REDIRECT_HOME}" -eq 0 ]; then
    say "emu-smoke: config real: el emulador puede reescribir su settings.ini"
fi

# --- 1. firmware ----------------------------------------------------------
# La identidad se mide acá aunque el adaptador ya la haya medido: el smoke no
# repite el fetch, repite la comparación. Un adaptador que miente (o una copia
# truncada después del fetch) tiene que caer en este chequeo, no en el arranque.
firmware_identity_ok() {
    local size signature
    size="$(stat -c '%s' "${FIRMWARE_PATH}" 2>/dev/null || echo 0)"
    if [ "${size}" -ne "${FIRMWARE_SIZE}" ]; then
        add_gap firmware-unexpected-size \
            "${FIRMWARE_PATH} mide ${size} bytes y el OpenBIOS canónico mide ${FIRMWARE_SIZE}"
        return 1
    fi
    signature="$(dd if="${FIRMWARE_PATH}" bs=1 skip="${FIRMWARE_SIGNATURE_OFFSET}" \
        count="${#FIRMWARE_SIGNATURE}" 2>/dev/null | tr -d '\000')"
    if [ "${signature}" != "${FIRMWARE_SIGNATURE}" ]; then
        add_gap firmware-bad-signature \
            "${FIRMWARE_PATH} mide ${size} bytes pero no tiene ${FIRMWARE_SIGNATURE} en 0x78: no es el OpenBIOS canónico"
        return 1
    fi
    say "[firmware] PASS ${FIRMWARE_PATH} (${size} bytes, firma ${FIRMWARE_SIGNATURE} en 0x78)"
    return 0
}

check_firmware() {
    if [ -f "${FIRMWARE_PATH}" ]; then
        firmware_identity_ok
        return
    fi

    say "[firmware] ausente en ${FIRMWARE_PATH}: fetch por sdrl.py (fuente openbios-mit, MIT)"
    local fetch_log="${SCRATCH}/firmware.log"
    local fetch_rc
    run_isolated python3 "${SDRL}" firmware --source openbios-mit \
        --destination "${FIRMWARE_PATH}" >"${fetch_log}" 2>&1
    fetch_rc=$?
    if [ "${fetch_rc}" -ne 0 ]; then
        add_gap firmware-fetch-failed \
            "el fetch de openbios-mit falló (rc=${fetch_rc}): la descarga o la verificación de ${FIRMWARE_SIZE} bytes + firma no pasó; ver ${FIRMWARE_PATH}"
        sed 's/^/    /' "${fetch_log}" >&2
        return 1
    fi
    say "[firmware] traído por sdrl.py, verificando la identidad del archivo escrito"
    sed 's/^/    /' "${fetch_log}"
    firmware_identity_ok
}

# --- 2. config aplicada ---------------------------------------------------
# Se le pasan home y config dir al applier sólo si los declara en --help: el
# script no inventa banderas ajenas. Con HOME ya resuelto, un applier que sólo
# conoce `~/.config/duckstation` sigue apuntando al mismo lugar.
applier_supports() {
    local flag="$1"
    [ -f "${APPLIER}" ] || return 1
    python3 "${APPLIER}" --help 2>&1 | grep -q -e "${flag}"
}

check_config() {
    if [ ! -f "${APPLIER}" ]; then
        add_gap applier-missing \
            "falta ${APPLIER}: sin applier no hay verdad sobre la config aplicada (S2/S3)"
        return 1
    fi
    local -a args=(--check)
    if applier_supports "--home"; then
        args+=(--home "${HOME_DIR}")
    fi
    if applier_supports "--config-dir"; then
        args+=(--config-dir "${CONFIG_DIR}")
    fi
    if [ "${ENGINE}" != "duckstation" ] && applier_supports "--profile"; then
        args+=(--profile "${PROFILE}")
    fi
    local log="${SCRATCH}/apply.log"
    local rc
    run_isolated python3 "${APPLIER}" "${args[@]}" >"${log}" 2>&1
    rc=$?
    if [ "${rc}" -eq 0 ]; then
        say "[config] PASS emu-apply.py --check sin drift en ${CONFIG_DIR}"
        sed 's/^/    /' "${log}"
        return 0
    fi
    if [ "${rc}" -eq 3 ]; then
        add_gap config-drift \
            "emu-apply.py --check reportó drift (exit 3) en ${CONFIG_DIR}: el settings.ini no coincide con el perfil; aplicar el applier y volver a correr"
    elif [ "${rc}" -eq 4 ]; then
        add_gap config-missing \
            "emu-apply.py --check no encontró config dir o settings.ini (exit 4) en ${CONFIG_DIR}: ${ENGINE_LABEL} todavía no corrió ahí, así que no hay config que verificar"
    else
        add_gap config-check-failed \
            "emu-apply.py --check salió con rc=${rc} (ni drift ni config ausente): el chequeo no se pudo completar; ver ${CONFIG_DIR}"
    fi
    sed 's/^/    /' "${log}" >&2
    return 1
}

# --- controller: andamiaje T2, nunca un PASS sin dispositivo ---------------
# El device map con VID/PID y nodos observados lo produce T1. Mientras el perfil
# diga `unmeasured`, el chequeo se reporta como hueco; y aunque dijera `measured`,
# este andamiaje no inventa un dispositivo: sin medición en host no hay PASS.
input_field() {
    python3 - "${PROFILE}" "$1" <<'PY'
import sys
import tomllib

try:
    with open(sys.argv[1], "rb") as handle:
        profile = tomllib.load(handle)
    value = profile.get("input", {}).get(sys.argv[2], "")
    print(value if isinstance(value, str) else "")
except Exception:
    print("")
PY
}

check_controller() {
    local status device_map
    status="$(input_field status)"
    device_map="$(input_field device_map)"
    if [ "${status}" != "measured" ] || [ -z "${device_map}" ] ||
        [ "${device_map}" = "unmeasured" ]; then
        add_gap controller-unmeasured \
            "${ENGINE_LABEL}: input.status=${status:-<missing>} y device_map=${device_map:-<missing>} en ${PROFILE}; sin VID/PID medido de T1 no se afirma PASS de controlador"
        return 1
    fi
    add_gap controller-device-missing \
        "${ENGINE_LABEL}: device map ${device_map} declarado, pero sin dispositivo medido en este host; el andamiaje no reporta controller PASS sin evidencia de hardware"
    return 1
}

# --- 3. arranque ----------------------------------------------------------
# DuckStation loguea a archivo cuando no hay consola adjunta, así que el
# chequeo mira dos fuentes: lo capturado de stdout/stderr y lo que se agregó al
# log durante la corrida (sólo la cola nueva: un log viejo no es evidencia de
# este arranque).
duckstation_log_candidates() {
    printf '%s\n' \
        "${CONFIG_DIR}/duckstation.log" \
        "${EFFECTIVE_DATA_HOME}/duckstation/duckstation.log"
}

check_boot() {
    if [ "${SKIP_BOOT}" -eq 1 ]; then
        add_gap boot-skipped "--skip-boot: el arranque no se ejercitó, así que la cadena no está probada de punta a punta"
        return 1
    fi
    if ! command -v "${EMULATOR_BIN}" >/dev/null 2>&1; then
        add_gap boot-emulator-missing "no hay ${EMULATOR_BIN} en PATH: el chequeo de arranque no se puede ejecutar"
        return 1
    fi

    local -a runner
    local how
    # `xvfb-run` primero aunque haya DISPLAY: un smoke no debe abrir una ventana
    # en el escritorio del operador ni depender del backend de video del host.
    # Sin `xvfb-run`, un DISPLAY real es la única forma de ejercitar el arranque.
    if command -v xvfb-run >/dev/null 2>&1; then
        runner=(xvfb-run -a timeout "${BOOT_TIMEOUT_SECONDS}" "${EMULATOR_BIN}")
        how="xvfb-run -a"
    elif [ -n "${DISPLAY:-}" ]; then
        runner=(timeout "${BOOT_TIMEOUT_SECONDS}" "${EMULATOR_BIN}")
        how="sin xvfb-run, sobre DISPLAY=${DISPLAY}"
    else
        add_gap boot-no-display "no hay xvfb-run ni DISPLAY: el arranque no se puede ejercitar headless"
        return 1
    fi

    local -a logs=()
    local candidate
    while IFS= read -r candidate; do
        if [ -f "${candidate}" ]; then
            logs+=("${candidate}")
            stat -c '%s' "${candidate}" >"${SCRATCH}/logsize.$(basename "${candidate}")"
        fi
    done < <(duckstation_log_candidates)

    local out="${SCRATCH}/boot.log"
    local started elapsed
    started=$(date +%s)
    run_isolated "${runner[@]}" >"${out}" 2>&1
    local rc=$?
    elapsed=$(($(date +%s) - started))

    local log_tail="${SCRATCH}/boot-log-tail.txt"
    : >"${log_tail}"
    local log_path size_before offset
    for log_path in "${logs[@]:-}"; do
        [ -n "${log_path}" ] || continue
        size_before="$(cat "${SCRATCH}/logsize.$(basename "${log_path}")" 2>/dev/null || echo 0)"
        offset="$(stat -c '%s' "${log_path}" 2>/dev/null || echo 0)"
        if [ "${offset}" -gt "${size_before}" ]; then
            tail -c "+$((size_before + 1))" "${log_path}" >>"${log_tail}"
        fi
    done

    say "[boot] ${how} · rc=${rc} · ${elapsed}s (timeout ${BOOT_TIMEOUT_SECONDS}s)"
    if [ -s "${out}" ]; then
        say "[boot] stdout/stderr:"
        sed 's/^/    /' "${out}"
    else
        say "[boot] stdout/stderr: (vacío)"
    fi

    local startup_lines="${SCRATCH}/startup.txt"
    grep -i -E 'bios|boot' "${out}" >>"${startup_lines}" 2>/dev/null
    [ -s "${log_tail}" ] && grep -i -E 'bios|boot' "${log_tail}" >>"${startup_lines}" 2>/dev/null
    if [ -s "${startup_lines}" ]; then
        say "[boot] líneas de BIOS/arranque observadas:"
        sed 's/^/    /' "${startup_lines}"
    else
        say "[boot] líneas de BIOS/arranque observadas: ninguna"
    fi

    local failure_marker
    failure_marker="$(printf '%s' "${BOOT_FAILURE_MARKER}" | tr '[:upper:]' '[:lower:]')"
    if grep -i -q -F "${failure_marker}" "${out}" 2>/dev/null ||
        grep -i -q -F "${failure_marker}" "${log_tail}" 2>/dev/null; then
        add_gap boot-no-bios \
            "el arranque emitió '${BOOT_FAILURE_MARKER}': DuckStation no encontró BIOS seleccionable, así que el firmware no está en uso"
        return 1
    fi
    case "${rc}" in
        0 | 124) : ;;
        *)
            add_gap boot-failed \
                "${EMULATOR_BIN} salió con rc=${rc} después de ${elapsed}s (antes del timeout): mirar stdout/stderr arriba"
            return 1
            ;;
    esac

    say "[boot] PASS arrancó ${elapsed}s bajo ${how} sin emitir '${BOOT_FAILURE_MARKER}'"
    return 0
}

# --- prueba de restore (fuera del 3/3) -----------------------------------
# Va primero: comprueba el mecanismo de recuperación del estado irreemplazable,
# no un cuarto eslabón de la cadena de arranque.
check_restore() {
    local log="${SCRATCH}/restore.log"
    local rc
    say "emu-smoke: proof de restore sintético (no cuenta en el 3/3)"
    if bash "${RESTORE}" --artifacts "${SCRATCH}/emu-restore" >"${log}" 2>&1; then
        sed 's/^/    /' "${log}"
        return 0
    else
        rc=$?
        add_gap restore-roundtrip-failed \
            "emu-restore.sh salió con rc=${rc}: backup/mutación/restore no probó recuperación byte-idéntica de la fixture sintética"
        sed 's/^/    /' "${log}" >&2
        return 1
    fi
}

# --- andamiaje por engine (T2) --------------------------------------------
# No reemplaza al 3/3 de DuckStation: es una superficie explícita de huecos
# mientras no hay dispositivo medido ni imagen de disco real.
check_firmware_scaffold() {
    case "${ENGINE}" in
        pcsx2)
            add_gap firmware-unverified \
                "PCSX2 exige BIOS de consola: este andamiaje no la descarga ni verifica procedencia; la prueba de host queda pendiente"
            ;;
        *)
            add_gap firmware-scaffolded \
                "${ENGINE_LABEL}: el módulo firmware del 3/3 no se ejerce en modo andamiaje"
            ;;
    esac
    return 1
}

check_boot_scaffold() {
    if [ "${SKIP_BOOT}" -eq 1 ]; then
        add_gap boot-skipped "--skip-boot: el arranque no se ejercitó, así que la cadena no está probada de punta a punta"
        return 1
    fi
    add_gap boot-image-missing \
        "sin imagen de disco real no se ejercita el arranque de ${ENGINE_LABEL}: el scaffold no fabrica un boot PASS"
    return 1
}

run_scaffold() {
    say "emu-smoke: engine ${ENGINE} · perfil ${PROFILE}"
    say "emu-smoke: engine ${ENGINE} — andamiaje T2, sin veredicto 3/3"
    if [ "${ENGINE}" = "duckstation" ]; then
        check_restore || :
    else
        say "[restore] n/a para ${ENGINE_LABEL}: la fixture sintética es del config de DuckStation"
    fi
    check_firmware_scaffold || :
    check_config || :
    check_controller || :
    check_boot_scaffold || :

    say ""
    say "emu-smoke: ${ENGINE} — ${#GAPS[@]} hueco(s) declarado(s); sin PASS de controlador ni de arranque con imagen real"
    for gap in "${GAPS[@]}"; do
        say "  ${gap%%|*}: ${gap#*|}"
    done
    exit "${EXIT_GAP}"
}

# --- ejecución ordenada ---------------------------------------------------
passed=0
total=3
say ""
[ "${ENGINE_EXPLICIT}" -eq 1 ] && run_scaffold

check_restore || :
if check_firmware; then passed=$((passed + 1)); fi
if check_config; then passed=$((passed + 1)); fi
if check_boot; then passed=$((passed + 1)); fi

say ""
if [ "${#GAPS[@]}" -eq 0 ]; then
    say "emu-smoke: ${passed}/${total} PASS — firmware presente, config aplicada y arranque limpio"
    exit "${EXIT_OK}"
fi

say "emu-smoke: ${passed}/${total} PASS · ${#GAPS[@]} hueco(s) declarado(s)"
for gap in "${GAPS[@]}"; do
    say "  ${gap%%|*}: ${gap#*|}"
done
exit "${EXIT_GAP}"
