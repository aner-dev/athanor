#!/usr/bin/env bash
# gh-harness — drive GitHub through the `gh` CLI under this repo's rules.
#
# SSOT: scripts/gh-harness.sh in the homelab repo. `~/.local/bin/gh-harness`
# is a thin shim that execs this file, so the wrapper is versioned and any
# clone can read it instead of depending on one machine's home directory.
#
# Why this exists: `gh` reads its configuration from $GH_CONFIG_DIR (default
# $XDG_CONFIG_HOME/gh). Agent runtimes isolate XDG_CONFIG_HOME, so a bare
# `gh` in a sandbox sees ZERO logins even though they exist on the
# workstation. This wrapper pins the profile, validates the host, and
# refuses the one combination that silently mixes a machine token with the
# human login.
#
# Rules this wrapper enforces (normative source:
# docs/conventions/github-cli-standard.md):
#   1. GH_CONFIG_DIR is always set explicitly. Two profiles exist:
#      human  -> $HOME/.config/gh        (OAuth login, interactive)
#      agent  -> $HOME/.config/gh-agent  (agent logins only)
#      hosts.yml is never copied between them and never hand-edited.
#   2. GH_HOST must be in the allowlist (github.com). A request aimed at
#      another host is a configuration error, not something to route around.
#   3. An env token (GH_TOKEN / GITHUB_TOKEN) together with the HUMAN
#      profile is refused: that combination is how a machine credential
#      ends up acting as the human account, with no visible boundary.
#   4. `gh auth token` is never run and no token value is ever printed.
#      Errors name files, subcommands and exit codes, never contents.
#
# GitHub is NOT an origin in this repo: `forgejo` is canonical and
# `github` / `github-backup` / `origin` are mirrors. This wrapper never
# pushes and never opens a PR; mirror policy lives in the standard.
#
# Usage:
#   gh-harness whoami
#   gh-harness issue-new --repo OWNER/NAME --title "..." --body-file BODY.md
#   gh-harness issue-new --repo OWNER/NAME --title "..." --body-file BODY.md --publish
#   gh-harness notify-poll [--since ISO8601] [--state-file PATH]
#
# Environment:
#   GH_CONFIG_DIR  profile dir (default: $HOME/.config/gh)
#   GH_HOST        target host (default: github.com, allowlisted)
#   GH_HARNESS_STATE_DIR  dedupe state dir (default: $XDG_STATE_HOME/gh-harness)
set -euo pipefail

readonly ALLOWED_HOSTS="github.com"
readonly HUMAN_PROFILE="$HOME/.config/gh"
readonly AGENT_PROFILE="$HOME/.config/gh-agent"

profile_dir="${GH_CONFIG_DIR:-$HUMAN_PROFILE}"
host="${GH_HOST:-github.com}"
state_dir="${GH_HARNESS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/gh-harness}"

die() {
  # die <exit-code> <message...> — names the cause, never a credential.
  local code="$1"
  shift
  printf 'gh-harness: %s\n' "$*" >&2
  exit "$code"
}

usage() {
  sed -n '/^# Usage:/,/^# Environment:/p' "$0" | sed 's/^# \{0,1\}//'
}

preflight() {
  case ",${ALLOWED_HOSTS}," in
    *",${host},"*) ;;
    *) die 2 "host '${host}' is not in the allowlist (${ALLOWED_HOSTS})" ;;
  esac

  if [[ -n "${GH_TOKEN:-}" || -n "${GITHUB_TOKEN:-}" ]]; then
    if [[ "${profile_dir}" == "${HUMAN_PROFILE}" ]]; then
      die 2 "refusing to run: an env token (GH_TOKEN/GITHUB_TOKEN) is set together with the human profile (${profile_dir}) — use the agent profile (${AGENT_PROFILE}) or unset the token"
    fi
  fi

  command -v gh >/dev/null 2>&1 || die 127 "gh not found in PATH"
  export GH_CONFIG_DIR="${profile_dir}"
  export GH_HOST="${host}"
}

cmd_whoami() {
  printf 'profile: %s\n' "${profile_dir}"
  printf 'host:    %s\n' "${host}"
  printf 'gh:      %s\n' "$(gh --version | head -n 1)"

  # `gh auth status` prints account names, the host and the granted scopes —
  # plus a MASKED token line ("Token: github_pat_****"). Even masked, a token
  # prefix in a transcript is a credential artefact, and this repo's rule is
  # names only: drop that line, keep everything else.
  local status=0
  gh auth status 2>&1 | sed -E '/^[[:space:]]*- Token:/d' || status=$?
  if [[ "${status}" -ne 0 ]]; then
    printf 'no authenticated account in this profile (%s)\n' "${profile_dir}" >&2
    return "${status}"
  fi
}

cmd_issue_new() {
  local repo="" title="" body_file="" publish=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo) repo="${2:-}"; shift 2 ;;
      --title) title="${2:-}"; shift 2 ;;
      --body-file) body_file="${2:-}"; shift 2 ;;
      --publish) publish=1; shift ;;
      *) die 2 "unknown option for issue-new: $1" ;;
    esac
  done

  [[ -n "${repo}" ]] || die 2 "issue-new requires --repo OWNER/NAME"
  [[ -n "${title}" ]] || die 2 "issue-new requires --title"
  [[ -n "${body_file}" ]] || die 2 "issue-new requires --body-file"
  [[ -f "${body_file}" ]] || die 2 "body file not found: ${body_file}"

  if [[ "${publish}" -eq 0 ]]; then
    printf '==> DRAFT (not published)\n'
    printf 'repo:  %s\n' "${repo}"
    printf 'title: %s\n' "${title}"
    printf 'body:  %s\n' "${body_file}"
    printf '\nRe-run with --publish only after an explicit human confirmation of\nrepo + title + body.\n'
    return 0
  fi

  local url
  url="$(gh issue create --repo "${repo}" --title "${title}" --body-file "${body_file}")" \
    || die 1 "gh issue create failed for ${repo}"

  printf '%s\n' "${url}"

  # Identity verification: renames redirect silently, so compare the owner in
  # the returned URL with the requested repo.
  local url_owner requested_owner
  url_owner="$(printf '%s' "${url}" | sed -n 's#^https://github\.com/\([^/]*\)/.*#\1#p')"
  requested_owner="${repo%%/*}"
  if [[ -n "${url_owner}" && "${url_owner}" != "${requested_owner}" ]]; then
    printf 'WARNING: requested repo owner "%s" but the issue landed on "%s" — record the real home.\n' \
      "${requested_owner}" "${url_owner}" >&2
    return 3
  fi
}

cmd_notify_poll() {
  local since="" state_file="${state_dir}/notify-seen.tsv"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --since) since="${2:-}"; shift 2 ;;
      --state-file) state_file="${2:-}"; shift 2 ;;
      *) die 2 "unknown option for notify-poll: $1" ;;
    esac
  done

  mkdir -p "$(dirname "${state_file}")"

  local headers payload
  headers="$(mktemp)"
  payload="$(mktemp)"
  # shellcheck disable=SC2064
  trap "rm -f '${headers}' '${payload}'" RETURN

  local args=(--include "/notifications?all=false")
  [[ -n "${since}" ]] && args+=(--jq '.[] | select(.updated_at > "'"${since}"'")')
  gh api "${args[@]}" >"${headers}" 2>"${payload}" \
    || die 1 "gh api /notifications failed (see the Notifications API scope rule in the standard)"

  # C3 expiry check: a classic PAT carries an expiry header. Missing header
  # is a warning, not a failure — the poll itself may still be valid.
  if grep -qi '^expires-at:' "${headers}"; then
    printf '# token-expiry: %s\n' "$(grep -i '^expires-at:' "${headers}" | head -n 1 | tr -d '\r')" >&2
  else
    printf '# token-expiry: no expiry header in the response\n' >&2
  fi

  # Body of an --include response starts after the header block.
  local body
  body="$(awk 'BEGIN{h=0} /^\r?$/{h=1; next} h{print}' "${headers}")"

  # Dedupe by thread id + updated_at.
  local emitted=0
  while IFS=$'\t' read -r id updated_at; do
    [[ -n "${id}" ]] || continue
    if [[ -f "${state_file}" ]] && grep -qxF "${id}"$'\t'"${updated_at}" "${state_file}"; then
      continue
    fi
    printf '%s\t%s\n' "${id}" "${updated_at}" >>"${state_file}"
    printf '%s\n' "${id}"$'\t'"${updated_at}"
    emitted=$((emitted + 1))
  done < <(printf '%s\n' "${body}" | jq -r '.[] | [.id, .updated_at] | @tsv')

  printf '# new notifications: %d\n' "${emitted}" >&2
}

main() {
  local sub="${1:-}"
  [[ $# -gt 0 ]] && shift
  case "${sub}" in
    whoami) preflight; cmd_whoami "$@" ;;
    issue-new) preflight; cmd_issue_new "$@" ;;
    notify-poll) preflight; cmd_notify_poll "$@" ;;
    ""|-h|--help|help) usage ;;
    *) usage; die 2 "unknown subcommand: ${sub}" ;;
  esac
}

main "$@"
