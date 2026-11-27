#!/usr/bin/env bash
# cloud-transport.sh — the only sanctioned way to run rclone in this repo.
#
# Why this exists: rclone has no read-only mode and no built-in subcommand
# allowlist, so any credential it holds can delete everything it can see.
# `--immutable` does not help — upstream documents that files "may still be
# deleted explicitly (e.g. delete, purge) or implicitly (e.g. sync, move)".
# The only in-code guard is therefore a verb allowlist, and the only structural
# append-only control is a credential minted without delete rights.
#
# Rules this implements (docs/conventions/cloud-storage-transport.md):
#   T2  every invocation goes through this wrapper
#   T4  unattended runs carry the mandatory flag set
#   T11 destructive verbs are refused in code, naming the verb
#
# Usage:
#   cloud-transport.sh <verb> [rclone args...]
#   cloud-transport.sh --help
#
# Allowed verbs (exactly these nine):
#   copy        transfer; adds + overwrites blocks are an error, never a delete
#   check       compare source and destination (--one-way / --download as needed)
#   lsjson      machine-readable listing
#   lsf         listing, filenames only
#   size        object count and total size at a path
#   hashsum     hashes for an ad-hoc comparison
#   about       provider quota and usage
#   version     the rclone build actually installed
#   listremotes the remotes the environment actually configured
#
# Injected flags (cannot be removed by the caller):
#   --ask-password=false      on every verb — the default is true, so an
#                             unattended run could block on a prompt forever
#   --error-on-no-transfer    on `copy` — exit 9 when nothing moved, because a
#                             mistyped source path otherwise exits 0 (false clean)
#   --immutable               on `copy` — modification implies corruption
#   --config <path>           deterministic config location for unattended runs
#
# Environment (optional, no credential ever lives here):
#   CLOUD_TRANSPORT_CONFIG        rclone config path
#                                 (default: ${XDG_CONFIG_HOME:-$HOME/.config}/rclone/rclone.conf)
#   CLOUD_TRANSPORT_MAX_TRANSFER  --max-transfer cap, e.g. 4G (transfer verbs)
#   CLOUD_TRANSPORT_BWLIMIT       --bwlimit cap, e.g. 8M (transfer verbs)
#   CLOUD_TRANSPORT_TRANSFERS     --transfers concurrency (transfer verbs)
#
# Exit codes: the wrapper's own refusals are 64 (EX_USAGE); everything else is
# rclone's (0 success, 3/4 path not found, 5/6 transient, 7 fatal,
# 8 transfer limit reached, 9 nothing transferred under --error-on-no-transfer).
#
# Refusing here is not a suggestion to find a workaround: deleting at a
# destination is a human action against the provider (console or lifecycle rule).

set -euo pipefail

readonly EX_USAGE=64

# Verbs that mutate or destroy, refused with a reason (T11). Anything else that
# is not in ALLOWED is refused too, with a different message.
readonly DENIED=(
  sync delete deletefile purge move moveto copyto copyurl bisync cleanup dedupe
  backend mount serve ncdu touch settier config selfupdate link test rc rcd
  obscure authorize archive convmv cryptdecode
)

readonly ALLOWED=(copy check lsjson lsf size hashsum about version listremotes)

# Flags that imply deletion, refused wherever they appear in argv.
readonly DENIED_FLAGS=(--delete-excluded --delete-before --delete-during --delete-after)

usage() {
  cat <<'EOF'
cloud-transport.sh — run rclone through the repo's allowlist wrapper.

Usage:
  cloud-transport.sh <verb> [rclone args...]
  cloud-transport.sh --help

Allowed verbs (exactly these nine):
  copy        transfer into a dated prefix (injects --immutable and
              --error-on-no-transfer)
  check       compare source and destination: --one-way weekly (hashes),
              add --download for the read-back rung (quarterly, or before any
              deletion)
  lsjson      machine-readable listing
  lsf         listing, filenames only
  size        object count and total size at a path
  hashsum     hashes for an ad-hoc comparison
  about       provider quota and usage
  version     the rclone build actually installed
  listremotes the remotes the environment actually configured

Refused (exit 64, naming the verb): sync, delete, deletefile, purge, move,
  moveto, copyto, copyurl, bisync, cleanup, dedupe, backend, mount, serve,
  ncdu, touch, settier, config, selfupdate, link, test, rc, rcd, obscure,
  authorize, archive, convmv, cryptdecode — and every verb not in the
  allowlist above. Also refused: --delete-excluded, --delete-before,
  --delete-during, --delete-after.

Injected flags (not removable):
  --ask-password=false                  every verb
  --error-on-no-transfer                transfer verbs (exit 9 = nothing moved)
  --immutable                           transfer verbs
  --config <path>                       deterministic config location

Environment:
  CLOUD_TRANSPORT_CONFIG        rclone config path (default
                                ${XDG_CONFIG_HOME:-$HOME/.config}/rclone/rclone.conf)
  CLOUD_TRANSPORT_MAX_TRANSFER  --max-transfer cap, e.g. 4G
  CLOUD_TRANSPORT_BWLIMIT       --bwlimit cap, e.g. 8M
  CLOUD_TRANSPORT_TRANSFERS     --transfers concurrency

Binding rules: docs/conventions/cloud-storage-transport.md.
Procedure: .agents/skills/rclone-transport/SKILL.md.
EOF
}

die_refused() {
  local verb="$1" why="$2"
  printf 'cloud-transport: refused verb %s: %s\n' "'${verb}'" "${why}" >&2
  printf 'cloud-transport: run with --help for the allowlist\n' >&2
  exit "${EX_USAGE}"
}

in_list() {
  local needle="$1"; shift
  local item
  for item in "$@"; do
    [ "${item}" = "${needle}" ] && return 0
  done
  return 1
}

# ---- argv ----------------------------------------------------------------

verb="${1:-}"
if [ -z "${verb}" ]; then
  printf 'cloud-transport: missing verb\n' >&2
  usage >&2
  exit "${EX_USAGE}"
fi

case "${verb}" in
  -h | --help) usage; exit 0 ;;
esac

case "${verb}" in
  -*)
    die_refused "${verb}" "a flag where a verb belongs; flags are not the interface"
    ;;
esac

if in_list "${verb}" "${DENIED[@]}"; then
  die_refused "${verb}" "destructive or mutating; deletion at a destination is a human action"
fi

if ! in_list "${verb}" "${ALLOWED[@]}"; then
  die_refused "${verb}" "not in the allowlist"
fi

for arg in "$@"; do
  for flag in "${DENIED_FLAGS[@]}"; do
    case "${arg}" in
      "${flag}" | "${flag}"=*)
        die_refused "${verb}" "flag ${flag} implies deletion"
        ;;
    esac
  done
done

rest=("${@:2}")

# ---- flags ---------------------------------------------------------------

config_path="${CLOUD_TRANSPORT_CONFIG:-${XDG_CONFIG_HOME:-${HOME}/.config}/rclone/rclone.conf}"

flags=(--ask-password=false --config "${config_path}")

# `--error-on-no-transfer` is deliberately NOT global: upstream applies it to
# the success path of every command (cmd/cmd.go resolveExitCode), so a read verb
# would always exit 9 and operators would learn to ignore the exit code — which
# is how the false clean comes back. It goes exactly where a transfer can be
# silently skipped (T4).
if [ "${verb}" = "copy" ]; then
  flags+=(--immutable --error-on-no-transfer)
  if [ -n "${CLOUD_TRANSPORT_MAX_TRANSFER:-}" ]; then
    flags+=(--max-transfer "${CLOUD_TRANSPORT_MAX_TRANSFER}")
  fi
  if [ -n "${CLOUD_TRANSPORT_BWLIMIT:-}" ]; then
    flags+=(--bwlimit "${CLOUD_TRANSPORT_BWLIMIT}")
  fi
  if [ -n "${CLOUD_TRANSPORT_TRANSFERS:-}" ]; then
    flags+=(--transfers "${CLOUD_TRANSPORT_TRANSFERS}")
  fi
fi

# ---- exec ----------------------------------------------------------------
# `rclone` is resolved from PATH on purpose: the binary name is not a knob a
# caller can point at something else. The config path is a path, never material.

exec rclone "${verb}" "${flags[@]}" "${rest[@]}"
