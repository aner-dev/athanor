#!/usr/bin/env bash
# gt-forgejo — run `gt` (gitea-cli 0.2.0) against Forgejo with host/user/repo injected.
#
# SSOT: scripts/gt-forgejo.sh in the homelab repo. Successor of the retired
# tea wrapper (retired with `tea`; see docs/guides/gt-agent-skills.md).
# `~/.local/bin/gt-forgejo` may be a PATH shim that execs this file.
#
# Why this exists: bare `gt` resolves instance/repo from git remotes, env, or
# stored config, which varies by sandbox. This wrapper pins the deterministic
# agent path: --host https://forgejo.athanor.local, --user forgejo_admin,
# -R <owner>/<repo> (from GT_FORGEJO_REPO or the `forgejo` git remote) —
# injected ONLY where the resolved subcommand declares them, and never
# duplicating caller-supplied values.
#
# Flag injection is CONDITIONAL and PROBED, never assumed. `gt` documents all
# global flags (--host/--user/--repo/...) as working "before or after the
# command name", but -R/--repo is an INHERITED flag: only subcommands that list
# `-R, --repo` in their help accept it (e.g. `gt auth status` does not). The
# wrapper resolves the subcommand path (depth 1..2) and greps the leaf help.
# Path validity is tested by MEMBERSHIP (the USAGE line names the resolved
# path), never by exit code: `gt frobnicate --help` exits 0 with top-level help.
#
# Repo slug: GT_FORGEJO_REPO wins, otherwise derived from the `forgejo` git
# remote. Commands that never take -R (auth, config, version, ...) never need
# a slug. `package list --owner/--org` and `label ... --org` are org-scoped and
# skip repo injection. `api` gets -R only when the endpoint references a repo
# ({owner}/{repo} placeholders or a repos/... path); `api user` must work with
# no repo context at all.
#
# Auth model (S4): gt keeps accounts in hosts.yml and tokens in the system
# keyring. GITEA_TOKEN + GITEA_CLI_HOST/GITEA_INSTANCE_URL
# replace stored credentials env-only with no persisted login — the wrapper
# never mints, never prints, and never reads a token. `gt auth token` PRINTS
# the access token: never call it, never wrap it. This wrapper never reads
# $GITEA_CLI_CONFIG_DIR/hosts.yml-adjacent secret material and never echoes
# an injected credential (there is none to echo: --host/--user/-R are names).
#
# Known upstream gap (S3, gitea/cli#53): `gt run list/view/logs` and
# `gt workflow list` fail with `repository ... not found` (verified on
# Forgejo 15 and 17 — re-probed 2026-11-01 on 17.0.1+gitea-1.22.0; gt calls a
# Gitea endpoint Forgejo lacks: .../actions/workflows 404s). Read-only
# run/job listing works via `gt api` (.../actions/runs, .../runs/{id},
# .../runs/{id}/jobs, .../actions/tasks). For CI logs/rerun use fj-ex
# (`mise run ci:logs`, `mise run ci:rerun-failed`); `gt pr checks`
# covers the head-commit check list that `tea` could not show.
#
# doctor subcommand (read-only): reports :443 health, the credential SOURCE
# (presence of GITEA_TOKEN/BAO_TOKEN — names and exit codes only, so is this
# the harness path or would a bare `gt` read the keyring?), and `gt doctor` for
# the pinned instance/repo. It never runs `gt auth status`: that command
# resolves every stored credential, so a keyring-backed account makes it read
# the Secret Service once per account — one KeePassXC pop-up per command, the
# exact cost this repo removes. Account enumeration is a human command.
# Opens no tunnels, prints no secrets.
#
# Usage (same arguments as `gt`, plus `doctor`):
#   gt-forgejo issue list --label bug --state all
#   gt-forgejo pr checks 14
#   gt-forgejo pr create --title "..." --body-file body.md --base main --head feat/foo
#   gt-forgejo package list --owner athanor --type container
#   gt-forgejo doctor
#
# Environment:
#   GT_FORGEJO_REPO   repo slug, default derived from `forgejo` git remote
#   GT_FORGEJO_HOST   instance URL (default https://forgejo.athanor.local)
#   GT_FORGEJO_USER   account name (default forgejo_admin)
set -euo pipefail

GT_BIN="${GT_BIN:-gt}"
DEFAULT_HOST="https://forgejo.athanor.local"
HOST="${GT_FORGEJO_HOST:-$DEFAULT_HOST}"
USER_NAME="${GT_FORGEJO_USER:-forgejo_admin}"

# Health-gate for the :443 front door (CA by default, never -k).
health_443() {
  curl -sf -o /dev/null --max-time 2 \
    "https://forgejo.athanor.local/api/healthz" 2>/dev/null
}

# Print an HTTP status code (e.g. 200, 403, 000) for doctor. CA by default.
http_code() {
  curl -s -o /dev/null -w '%{http_code}' --max-time 2 "$1" 2>/dev/null || printf '000'
}

repo_slug() {
  if [ -n "${GT_FORGEJO_REPO:-}" ]; then
    printf '%s' "$GT_FORGEJO_REPO"
    return 0
  fi
  local url
  url="$(git remote get-url forgejo 2>/dev/null || true)"
  [ -n "$url" ] || return 1
  printf '%s' "$url" | sed -E 's#^([^:]+://)?[^/]+/##; s#\.git$##'
}

# Commands that never take -R/--repo (host- or account-level, or output-only).
no_repo_command() {
  case "$1" in
    auth|config|version|completion|alias|search|notification|admin|status) return 0 ;;
  esac
  return 1
}

args=("$@")

# Flags the caller already passed anywhere in argv are never duplicated.
seen_host=0; seen_user=0; seen_repo=0
for a in "$@"; do
  case "$a" in
    --host|--host=*) seen_host=1 ;;
    --user|--user=*) seen_user=1 ;;
    -R|--repo|--repo=*|-R*) seen_repo=1 ;;
    --remote|--remote=*) seen_repo=1 ;;
    --org|--org=*|--owner|--owner=*) seen_repo=1 ;; # org-scoped: repo context unwanted
  esac
done
# Env-provided instance/repo selection also suppresses injection.
[ -n "${GITEA_CLI_HOST:-}${GITEA_INSTANCE_URL:-}" ] && seen_host=1
[ -n "${GITEA_CLI_USER:-}" ] && seen_user=1
[ -n "${GITEA_CLI_REPO:-}" ] && seen_repo=1

# `doctor` is read-only diagnostics: resolve here, before any flag injection.
# It deliberately never runs `gt auth status` (see the header note): reading a
# stored credential is what costs a KeePassXC pop-up, so this block diagnoses
# the SOURCE — env token from the harness, or the keyring the human logged
# into — using presence checks and names only, never a value, never a lookup.
if [ "${args[0]:-}" = "doctor" ]; then
  echo "=== gt-forgejo doctor ==="
  echo
  echo "Health (HTTP status, CA by default):"
  printf '  :443  (forgejo.athanor.local)       %s\n' "$(http_code https://forgejo.athanor.local/api/healthz)"
  echo
  echo "Credential source (names only — this block never reads a credential):"
  if [ -n "${GITEA_TOKEN:-}" ]; then
    echo "  source    GITEA_TOKEN from env (harness/OpenBao path: mise run gt:agent) — value never printed"
  else
    echo "  source    keyring (the human login: a bare gt read asks KeePassXC once per command)"
  fi
  if [ -n "${BAO_TOKEN:-}" ]; then
    printf '  BAO_TOKEN set (BAO_ADDR=%s) — agent lookups can read the OpenBao record\n' "${BAO_ADDR:-unset}"
  else
    echo "  BAO_TOKEN unset — the one authorized pop-up: eval \"\$(mise run bao:auth)\""
  fi
  echo
  echo "Setup for the pinned instance/repo:"
  "$GT_BIN" --host "$HOST" --user "$USER_NAME" doctor 2>&1 || echo "(gt doctor reported problems — see above)"
  echo
  echo "Human-only commands (never an agent path):"
  echo "  gt auth status [--verify]   enumerates stored accounts and resolves each"
  echo "                              credential: one KeePassXC read per account"
  echo "  gt auth token               prints the access token — never call it"
  echo "Agent diagnosis instead: mise run gt:doctor (credential plane, no keyring read)"
  exit 0
fi

# Resolve the subcommand path (depth 1..2). Validity by MEMBERSHIP: the leaf
# help's USAGE line must name the resolved path (`gt frobnicate --help` exits
# 0 with top-level help, so exit codes cannot discriminate).
path_len=0
path_help=""
if [ "${#args[@]}" -gt 0 ]; then
  case "${args[0]}" in
    -*) ;; # starts with a flag: the subcommand cannot be identified
    *)
      cmd_help="$("$GT_BIN" "${args[0]}" --help 2>&1 || true)"
      if printf '%s\n' "$cmd_help" | grep -q "gt ${args[0]}"; then
        path_len=1
        path_help="$cmd_help"
        if [ "${#args[@]}" -gt 1 ]; then
          case "${args[1]}" in
            -*) ;;
            *)
              leaf_help="$("$GT_BIN" "${args[0]}" "${args[1]}" --help 2>&1 || true)"
              if printf '%s\n' "$leaf_help" | grep -q "gt ${args[0]} ${args[1]}"; then
                path_len=2
                path_help="$leaf_help"
              fi
              ;;
          esac
        fi
      fi
      ;;
  esac
fi

# `gt auth ...` manages credentials: never inject --host/--user defaults there
# (login targets other instances; token/logout/switch name other accounts).
is_auth_path=0
[ "$path_len" -ge 1 ] && [ "${args[0]}" = "auth" ] && is_auth_path=1

extra_before=()  # --host/--user go before the subcommand path (global flags)
extra_after=()   # -R goes after the subcommand path (inherited flag)

if [ "$path_len" -gt 0 ] && [ "$is_auth_path" -eq 0 ]; then
  if [ "$seen_host" -eq 0 ]; then
    extra_before+=(--host "$HOST")
  fi
  if [ "$seen_user" -eq 0 ]; then
    extra_before+=(--user "$USER_NAME")
  fi
fi

if [ "$path_len" -gt 0 ] && [ "$is_auth_path" -eq 0 ]; then
  if printf '%s\n' "$path_help" | grep -q -- '-R, --repo'; then
    if [ "$seen_repo" -eq 0 ]; then
      inject_repo=1
      # `api` endpoints without a repo reference must work repo-less.
      if [ "${args[0]}" = "api" ] && [ "$path_len" -eq 1 ]; then
        endpoint="${args[1]:-}"
        case "$endpoint" in
          *'{owner}'*|*'{repo}'*|repos/*|/repos/*) inject_repo=1 ;;
          *) inject_repo=0 ;;
        esac
      fi
      if [ "$inject_repo" -eq 1 ]; then
        if slug="$(repo_slug)"; then
          extra_after+=(-R "$slug")
        else
          echo "gt-forgejo: '${args[0]}' needs a repo slug but there is no 'forgejo' git" >&2
          echo "  remote in $PWD and GT_FORGEJO_REPO is unset. Fix one of these:" >&2
          echo "    - run from a checkout that has the forgejo remote (git remote -v)" >&2
          echo "    - pass -R <owner>/<name> yourself" >&2
          echo "    - export GT_FORGEJO_REPO=<owner>/<name>" >&2
          exit 2
        fi
      fi
    fi
  fi
else
  if [ "$path_len" -eq 0 ]; then
    if [ "${args[0]:-}" = "gt" ]; then
      # The wrapper IS gt: every argument it receives is already a gt argument.
      # A leading 'gt' is read as the subcommand path and injects nothing, which
      # used to surface as a confusing second error from the real CLI.
      echo "gt-forgejo: drop the leading 'gt' — this wrapper already runs gt, so every" >&2
      echo "  argument is a gt argument. Use 'mise run gt:agent -- pr create …', never" >&2
      echo "  'mise run gt:agent -- gt pr create …'." >&2
      exit 2
    fi
    echo "gt-forgejo: could not identify a gt subcommand in the arguments (they start" >&2
    echo "  with a flag or name no subcommand), so nothing was injected. Put the" >&2
    echo "  subcommand first, e.g. 'gt-forgejo issue list', or call gt directly." >&2
  fi
fi

# ---- Assemble final argv: global flags + subcommand path + inherited flags + rest ----
final=()
if [ "${#extra_before[@]}" -gt 0 ]; then
  final+=("${extra_before[@]}")
fi
if [ "$path_len" -gt 0 ]; then
  final+=("${args[@]:0:$path_len}")
fi
if [ "${#extra_after[@]}" -gt 0 ]; then
  final+=("${extra_after[@]}")
fi
if [ "$path_len" -lt "${#args[@]}" ]; then
  final+=("${args[@]:$path_len}")
fi

exec "$GT_BIN" "${final[@]}"
