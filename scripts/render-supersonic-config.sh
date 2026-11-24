#!/usr/bin/env bash
#
# render-supersonic-config.sh — render Supersonic's config.toml from the
# repository template. No secret values are read, stored or printed: the
# Navidrome password lives only in the desktop OS keyring.
#
# Usage: render-supersonic-config.sh [--dry-run] [--force]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE="$SCRIPT_DIR/../templates/supersonic/config.toml.tmpl"

DEFAULT_HOSTNAME='https://navidrome.athanor.local'
DEFAULT_ALT_HOSTNAME=''
DEFAULT_NICKNAME='Navidrome'
# uuid5(NAMESPACE_URL, "https://navidrome.athanor.local")
DEFAULT_SERVER_ID='b7e704d9-c64c-589d-b898-c345ab0fa872'

dry_run=0
force=0

usage() {
  printf '%s\n' \
    'Usage: render-supersonic-config.sh [--dry-run] [--force]' \
    '' \
    'Render templates/supersonic/config.toml.tmpl into:' \
    '  ${XDG_CONFIG_HOME:-$HOME/.config}/supersonic/config.toml' \
    '' \
    'Environment:' \
    '  SUPERSONIC_NAVIDROME_USER  required Navidrome login name' \
    '  SUPERSONIC_HOSTNAME        server URL (default: https://navidrome.athanor.local)' \
    '  SUPERSONIC_ALT_HOSTNAME    alternate URL (default: empty)' \
    '  SUPERSONIC_NICKNAME        local label (default: Navidrome)' \
    '  SUPERSONIC_SERVER_ID       server UUID / keyring account (default: derived from hostname)' \
    '' \
    '  --dry-run  print the target path and a redacted summary; write nothing' \
    '  --force    replace an existing config, keeping the old file as config.toml.bak (mode 600)' \
    '  --help     show this message'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) dry_run=1 ;;
    --force) force=1 ;;
    --help|-h) usage; exit 0 ;;
    *)
      printf 'error: unknown argument (expected --dry-run, --force or --help)\n' >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

# Values are inserted into single-quoted TOML literal strings, so a single
# quote or control character would break the file. Never echo the value itself.
check_literal() {
  local name="$1" value="$2"
  if [[ -z "$value" ]]; then
    if [[ "$name" != 'SUPERSONIC_ALT_HOSTNAME' ]]; then
      printf 'error: %s must not be empty\n' "$name" >&2
      exit 2
    fi
    return 0
  fi
  if [[ "$value" == *"'"* || "$value" =~ [[:cntrl:]] ]]; then
    printf 'error: %s contains a single quote or control character and cannot be rendered as a TOML literal string\n' "$name" >&2
    exit 2
  fi
}

username="${SUPERSONIC_NAVIDROME_USER:-}"
check_literal 'SUPERSONIC_NAVIDROME_USER' "$username"
hostname="${SUPERSONIC_HOSTNAME:-$DEFAULT_HOSTNAME}"
check_literal 'SUPERSONIC_HOSTNAME' "$hostname"
alt_hostname="${SUPERSONIC_ALT_HOSTNAME:-$DEFAULT_ALT_HOSTNAME}"
check_literal 'SUPERSONIC_ALT_HOSTNAME' "$alt_hostname"
nickname="${SUPERSONIC_NICKNAME:-$DEFAULT_NICKNAME}"
check_literal 'SUPERSONIC_NICKNAME' "$nickname"
server_id="${SUPERSONIC_SERVER_ID:-$DEFAULT_SERVER_ID}"
check_literal 'SUPERSONIC_SERVER_ID' "$server_id"

if [[ -n "${XDG_CONFIG_HOME:-}" ]]; then
  config_home="$XDG_CONFIG_HOME"
else
  config_home="${HOME:-}"
fi
if [[ -z "$config_home" ]]; then
  printf 'error: neither XDG_CONFIG_HOME nor HOME is set\n' >&2
  exit 2
fi
case "$config_home" in
  /*) ;;
  *) printf 'error: XDG_CONFIG_HOME/HOME must be an absolute path\n' >&2; exit 2 ;;
esac

config_dir="${config_home%/}/supersonic"
config_path="$config_dir/config.toml"

if [[ ! -f "$TEMPLATE" ]]; then
  printf 'error: template not found: %s\n' "$TEMPLATE" >&2
  exit 1
fi

if (( dry_run )); then
  printf 'Rendered path: %s\n' "$config_path"
  printf 'Hostname: %s\n' "$hostname"
  printf 'Alt hostname: %s\n' "${alt_hostname:-<empty>}"
  printf 'Nickname: %s\n' "$nickname"
  printf 'Server ID: %s\n' "$server_id"
  printf 'Username: <set, redacted>\n'
  printf 'Password: never in config.toml; OS keyring only (service supersonic, account = server ID)\n'
  if (( force )); then
    printf 'Write mode: --force (existing config kept as %s.bak, mode 600)\n' "$config_path"
  else
    printf 'Write mode: create only (use --force to replace an existing config)\n'
  fi
  exit 0
fi

umask 077
mkdir -p -- "$config_dir"

if [[ -e "$config_path" || -L "$config_path" ]]; then
  if (( ! force )); then
    printf 'error: %s already exists (pass --force to replace it; the old file is kept as .bak)\n' "$config_path" >&2
    exit 1
  fi
  cp -p -- "$config_path" "${config_path}.bak"
  chmod 600 -- "${config_path}.bak"
fi

ph_user='{{SUPERSONIC_USERNAME}}'
ph_host='{{SUPERSONIC_HOSTNAME}}'
ph_alt='{{SUPERSONIC_ALT_HOSTNAME}}'
ph_nick='{{SUPERSONIC_NICKNAME}}'
ph_id='{{SUPERSONIC_SERVER_ID}}'
line=''
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line//"$ph_user"/"$username"}"
  line="${line//"$ph_host"/"$hostname"}"
  line="${line//"$ph_alt"/"$alt_hostname"}"
  line="${line//"$ph_nick"/"$nickname"}"
  line="${line//"$ph_id"/"$server_id"}"
  printf '%s\n' "$line"
done < "$TEMPLATE" > "$config_path"
chmod 600 -- "$config_path"

printf 'Rendered %s\n' "$config_path"
