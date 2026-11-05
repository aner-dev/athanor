#!/usr/bin/env bash
# gt-check-scopes — fail-fast de scopes de `gt` al inicio de sesión.
#
# Compara los scopes que un track necesita contra los scopes registrados del
# account, e imprime diagnóstico + remedio exacto. El fallo aparece en el
# minuto 1, no en el 40 (casos #133/#134 con tea: `write:issue` faltante).
#
# Este helper SOLO diagnostica: jamás mintea, jamás imprime valores de token.
# Fuente de verdad: scripts/gt-check-scopes.manifest (metadata, sin valores).
# Jamás llames `gt auth token` — IMPRIME el token en stdout.
#
# Uso:
#   mise run gt:check-scopes -- --user <name> --require <scope> [--require ...]
#   scripts/gt-check-scopes.sh --user forgejo_admin --require read:issue --require write:issue
#
# Exit: 0 todos los requeridos están registrados; 1 falta al menos uno
# (diagnóstico + remedio en stdout); 2 uso incorrecto o account desconocido.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST=""
ACCOUNT=""
REQUIRED=()

usage() {
  echo "usage: $(basename "$0") --user <name> --require <scope> [--require ...] [--manifest <path>]" >&2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --user|--login) ACCOUNT="${2:-}"; shift 2 ;;
    --require) REQUIRED+=("${2:-}"); shift 2 ;;
    --manifest) MANIFEST="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: flag desconocido: $1" >&2; usage; exit 2 ;;
  esac
done

[ -z "$MANIFEST" ] && MANIFEST="$SCRIPT_DIR/gt-check-scopes.manifest"
[ -n "$ACCOUNT" ] || { echo "error: falta --user" >&2; usage; exit 2; }
[ "${#REQUIRED[@]}" -gt 0 ] || { echo "error: falta al menos un --require <scope>" >&2; usage; exit 2; }
[ -f "$MANIFEST" ] || { echo "error: manifest no encontrado: $MANIFEST" >&2; exit 2; }
DISP_MANIFEST="${MANIFEST#"$PWD"/}"

GRANTED=""
while IFS= read -r line; do
  case "$line" in
    \#*|"") continue ;;
  esac
  name="${line%%:*}"
  scopes="${line#*:}"
  if [ "$name" = "$ACCOUNT" ]; then
    GRANTED="$scopes"
    break
  fi
done < "$MANIFEST"

[ -n "$GRANTED" ] || { echo "error: account '$ACCOUNT' no registrado en $DISP_MANIFEST" >&2; exit 2; }

MISSING=()
for scope in "${REQUIRED[@]}"; do
  found=0
  for g in $GRANTED; do
    # zsh: este script corre con bash (shebang); el word splitting de $GRANTED
    # es intencional acá. No portar a zsh sin quotes explícitos (AGENTS.md:15).
    if [ "$g" = "$scope" ]; then found=1; break; fi
  done
  [ "$found" -eq 1 ] || MISSING+=("$scope")
done

# Liveness best-effort: si el manifest registra read:repository, un GET al
# repo prueba que el token sigue vivo. Falla duro (el token muerto también
# es un fallo de minuto 1). Sin read:repository registrado, se omite con aviso.
liveness_ok="skipped"
has_repo=0
for g in $GRANTED; do [ "$g" = "read:repository" ] && has_repo=1; done
if [ "$has_repo" -eq 1 ]; then
  if "$SCRIPT_DIR/gt-forgejo.sh" api "repos/{owner}/{repo}" >/dev/null 2>&1; then
    liveness_ok="ok"
  else
    echo "gt-check-scopes: FAIL liveness del account '$ACCOUNT' (el token puede estar muerto o revocado)." >&2
    echo "remedio: re-verificá con: scripts/gt-forgejo.sh api user" >&2
    exit 1
  fi
fi

if [ "${#MISSING[@]}" -eq 0 ]; then
  echo "gt-check-scopes: OK account '$ACCOUNT' (liveness: $liveness_ok) cubre: ${REQUIRED[*]}"
  exit 0
fi

echo "gt-check-scopes: FAIL account '$ACCOUNT' (liveness: $liveness_ok)."
echo "  faltan:    ${MISSING[*]}"
echo "  registrados: $GRANTED"
missing_args=""
for m in "${MISSING[@]}"; do missing_args+=" --scope $m"; done
cat <<EOF
  remedio (ADR-111: el agente puede mintear acotado, con ack humano):
    1. Pedir el minteo — imprime account, scopes, purpose, plan de DELETE y nonce, sin efectos:
       mise run host:mint -- request --account $ACCOUNT$missing_args --purpose "<track>"
    2. Registrar el ack humano en el Log del plan y mintear con ese nonce:
       mise run host:mint -- mint --account $ACCOUNT$missing_args --purpose "<track>" --ack <nonce>
    3. Cerrar el ciclo al terminar: mise run host:revoke -- <token_id>   (el id sale en la línea de auditoría)
    4. Si el scope NO está en el techo de '$ACCOUNT' en scripts/host-mint.manifest, esto es orden humana nueva
       (path (b) del lifecycle: password del humano en la API). El techo es el control, no una sugerencia.
    5. Si el token YA tiene el scope (falso negativo del manifest), verificalo con una operación real y
       registralo en $DISP_MANIFEST.
  ver: docs/conventions/forgejo-token-lifecycle.md y docs/adr/111-host-credential-provisioning-under-one-unlock.md
EOF
exit 1
