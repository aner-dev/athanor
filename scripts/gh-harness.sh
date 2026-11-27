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
#   gh-harness notify-push [--since ISO8601] [--state-file PATH]
#   gh-harness --credential c1 run api user
#   gh-harness issue-new --profile human --repo OWNER/NAME --title "..." --body-file BODY.md
#
# Credential classes (--credential):
#   human  the active profile, no token materialized — the OS keyring path.
#          Never a default: it is reachable only when asked for explicitly,
#          with --credential human or --profile human.
#   c1     the human credential, read from OpenBao and handed to the child
#          process as GH_TOKEN; the agent profile is forced. Use it when the
#          human's interactive gh must act from OpenBao, not the OS keyring.
#   c1a    the agent issue-filer credential, same mechanism (default for
#          whoami, issue-new and run)
#   c3     the agent notifications credential, same mechanism (default for
#          notify-poll and notify-push)
#   broker the GitHub App material, for `token` only (default for token)
#
# Defaults are agent-first: a subcommand with no --credential resolves to the
# OpenBao class above, and a failed OpenBao read is fatal — it names the
# record path and the property and never falls back to the keyring. The
# human/keyring path still works, explicitly.
#
# Environment:
#   GH_CONFIG_DIR  profile dir (default: $HOME/.config/gh)
#   GH_HOST        target host (default: github.com, allowlisted)
#   GH_HARNESS_STATE_DIR  dedupe state dir (default: $XDG_STATE_HOME/gh-harness)
#   NTFY_URL  ntfy topic URL for notify-push (required there, never printed)
#   GH_AGENT_TOKEN_PATH  OpenBao KVv2 record holding the agent credentials
#   BAO_ADDR / BAO_TOKEN  OpenBao endpoint and token (eval "$(mise run bao:auth)",
#                         or the 6h cached child: mise run cluster:bao-session)
set -euo pipefail

readonly ALLOWED_HOSTS="github.com"
readonly HUMAN_PROFILE="$HOME/.config/gh"
readonly AGENT_PROFILE="$HOME/.config/gh-agent"

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# Host-plane agent material. The record lives in OpenBao (the repo's
# machine-material home); one record, one property per credential class.
readonly AGENT_TOKEN_PATH_DEFAULT="secret/data/host/agent/gh"
readonly AGENT_TOKEN_PROPERTY_C1A="github_issue_filer_token"
readonly AGENT_TOKEN_PROPERTY_C3="github_notifications_token"
readonly AGENT_TOKEN_PROPERTY_C1="github_human_token"

# GitHub App broker material (T3 github-token-broker).
readonly BROKER_TOKEN_PATH_DEFAULT="secret/data/host/agent/gh"
readonly BROKER_PROPERTY_PRIVATE_KEY="github_app_private_key"
readonly BROKER_PROPERTY_APP_ID="github_app_id"
readonly BROKER_PROPERTY_INSTALLATION_ID="github_app_installation_id"

profile_dir="${GH_CONFIG_DIR:-$HUMAN_PROFILE}"
profile_name="custom"
host="${GH_HOST:-github.com}"
state_dir="${GH_HARNESS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/gh-harness}"
credential_class=""
# Human-readable origin of the materialized credential (record path +
# property, never a value). Empty on the human/keyring path.
credential_origin=""
# Where BAO_TOKEN came from: none (unset, no cache), env (the caller set it),
# or cache (adopted from the 6h read-only session child). Names only.
session_source="none"
# broker mode: when --credential broker, we mint installation tokens
broker_mode=0

die() {
  # die <exit-code> <message...> — names the cause, never a credential.
  local code="$1"
  shift
  printf 'gh-harness: %s\n' "$*" >&2
  exit "$code"
}

usage() {
  # The header owns the only `# Usage:` block. Stop at its `# Environment:`
  # sentinel: later comment blocks in this file (cmd_token's) also start with
  # `# Usage:` and must not leak into --help.
  awk '/^# Usage:/{seen=1} seen{print} /^# Environment:/{exit}' "$0" | sed 's/^# \{0,1\}//'
}

adopt_session_token() {
  # Session cache first (docs/conventions/host-credential-standard.md §4/§6):
  # while a 6h read-only child minted by `mise run cluster:bao-session` is live,
  # the agent lookups below run with no KeePassXC dialog. scripts/bao-session.sh
  # owns that file, its 0600 rule, its path and its reuse floor, so none of that
  # is re-implemented here; the helper never mints and never touches the keyring.
  if [[ -n "${BAO_TOKEN:-}" ]]; then
    if [[ "${session_source}" == "none" ]]; then
      session_source="env"
    fi
    return 0
  fi
  [[ -x "${script_dir}/bao-session.sh" ]] || return 0
  local session
  session="$(bash "${script_dir}/bao-session.sh" token 2>/dev/null || true)"
  [[ -n "${session}" ]] || return 0
  export BAO_TOKEN="${session}"
  unset session
  session_source="cache"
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
  else
    # Profile isolation depends on the profile OWNING an entry for the host.
    # With GH_HOST set, gh resolves the credential for that host from the OS
    # keyring when the profile has no hosts.yml entry for it — so an empty
    # agent profile silently acts as the human account. (Verified with gh
    # 2.102.0: GH_CONFIG_DIR=<empty> + GH_HOST=github.com authenticates as
    # the human login; without GH_HOST it reports no login.)
    # The broker class talks to the GitHub API with its own App material and
    # never runs `gh`, so a gh profile (and the keyring entry behind it) is
    # not a precondition there.
    if [[ "${broker_mode}" -eq 0 ]] && ! profile_owns_host; then
      die 2 "profile '${profile_name}' (${profile_dir}) has no hosts.yml entry for ${host} — gh would fall back to the OS keyring credential for that host and cross the profile boundary. Pass --credential c1a/c3 (OpenBao only, no profile needed) or, for the human path, provision the profile (gh auth login against ${profile_dir})."
    fi
  fi

  command -v gh >/dev/null 2>&1 || die 127 "gh not found in PATH"
  export GH_CONFIG_DIR="${profile_dir}"
  export GH_HOST="${host}"
}

profile_owns_host() {
  local hosts_file="${profile_dir}/hosts.yml"
  [[ -f "${hosts_file}" ]] || return 1
  grep -q "^[[:space:]]*${host}:" "${hosts_file}" 2>/dev/null
}

cmd_whoami() {
  printf 'profile: %s\n' "${profile_dir}"
  printf 'host:    %s\n' "${host}"
  printf 'gh:      %s\n' "$(gh --version | head -n 1)"

  if [[ -n "${GH_TOKEN:-}" || -n "${GITHUB_TOKEN:-}" ]]; then
    # An env credential has no hosts.yml entry, so `gh auth status` would
    # report "not logged in" while the credential works. Name the source
    # and the acting account instead of the account list.
    local source="GITHUB_TOKEN"
    [[ -n "${GH_TOKEN:-}" ]] && source="GH_TOKEN"
    if [[ -n "${credential_origin}" ]]; then
      # Materialized from OpenBao: name the record and the property, never the
      # value. This is the verification-by-effect line for the agent path.
      printf 'credential: %s\n' "${credential_origin}"
    else
      printf 'credential: env (%s)\n' "${source}"
    fi
    printf 'account: %s\n' "$(acting_account || echo unknown)"
    return 0
  fi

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

  # The acting account is part of the decision: an upstream issue is written
  # under a human identity, and the human confirms repo + title + body. Name
  # the account BEFORE publishing, never a token.
  local account
  account="$(acting_account || true)"

  if [[ "${publish}" -eq 0 ]]; then
    printf '==> DRAFT (not published)\n'
    printf 'repo:    %s\n' "${repo}"
    printf 'title:   %s\n' "${title}"
    printf 'body:    %s\n' "${body_file}"
    printf 'profile: %s\n' "${profile_name} (${profile_dir})"
    printf 'account: %s\n' "${account:-unknown}"
    printf '\nPre-draft checks (run before confirm):\n'
    # The suggested follow-ups go through this wrapper with the credential
    # this run resolved: a bare `gh` here would read the OS keyring.
    printf '  duplicate search: scripts/gh-harness.sh --credential %s run search issues --repo %s <keywords>  (paste top-5 hits into the draft)\n' "${credential_class}" "${repo}"
    printf '  YAML form check:  scripts/gh-harness.sh --credential %s run api repos/%s/contents/.github/ISSUE_TEMPLATE  (honor template_choices/form frontmatter; fall back to the 6-section body; never invent required answers)\n' "${credential_class}" "${repo}"
    printf '\nRe-run with --publish only after an explicit human confirmation of\nrepo + title + body.\n'
    return 0
  fi

  [[ -n "${account}" ]] || die 2 "cannot resolve the acting account for profile '${profile_name}' (${profile_dir}) — refusing to publish an issue under an unknown identity"

  printf '==> publishing as %s (profile %s)\n' "${account}" "${profile_name}"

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

  # Post-publish readback: verifiable proof independent of the create-call
  # output, in addition to the owner-URL check above. Never fatal: a
  # readback failure must not mask a successful create.
  local issue_number=""
  issue_number="$(printf '%s' "${url}" | sed -n 's#^https://github\.com/[^/]*/[^/]*/issues/\([0-9][0-9]*\).*#\1#p')"
  if [[ -n "${issue_number}" ]]; then
    gh issue view "${issue_number}" --repo "${repo}" --json number,state,author,title,url 2>/dev/null \
      || printf 'WARNING: post-publish readback failed for %s#%s (gh issue view %s --repo %s --json number,state,author,title,url) — the issue URL above is the record.\n' \
        "${repo}" "${issue_number}" "${issue_number}" "${repo}" >&2
  else
    printf 'WARNING: could not parse an issue number from %s — skipping readback (gh issue view <n> --repo %s --json number,state,author,title,url).\n' \
      "${url}" "${repo}" >&2
  fi
}

fetch_notifications() {
  # Prints one TSV line per notification:
  #   id \t updated_at \t reason \t subject \t repo \t url
  # The expiry header (C3 check) goes to stderr; the body is never logged.
  local since="${1:-}"
  local headers payload
  headers="$(mktemp)"
  payload="$(mktemp)"
  # shellcheck disable=SC2064
  trap "rm -f '${headers}' '${payload}'" RETURN

  gh api --include "/notifications?all=false" >"${headers}" 2>&1 \
    || die 1 "gh api /notifications failed (see the Notifications API scope rule in the standard)"

  # C3 expiry check: a classic PAT carries an expiry header. Missing header
  # is a warning, not a failure — the poll itself may still be valid.
  # GitHub's documented name is github-authentication-token-expiration;
  # expires-at is kept as a fallback because older harness docs cite it.
  if grep -qi '^github-authentication-token-expiration:' "${headers}"; then
    printf '# token-expiry: %s\n' "$(grep -i '^github-authentication-token-expiration:' "${headers}" | head -n 1 | tr -d '\r')" >&2
  elif grep -qi '^expires-at:' "${headers}"; then
    printf '# token-expiry: %s\n' "$(grep -i '^expires-at:' "${headers}" | head -n 1 | tr -d '\r')" >&2
  else
    printf '# token-expiry: no expiry header in the response\n' >&2
  fi

  # Body of an --include response starts after the header block.
  local body
  body="$(awk 'BEGIN{h=0} /^\r?$/{h=1; next} h{print}' "${headers}")"

  # The `since` bound is passed as a jq argument, never interpolated into
  # the filter program.
  # .subject is an OBJECT ({title,url,type}): @tsv needs the title string.
  # .subject.url is an API URL; Click wants the human URL (same path shape
  # for issues, pulls and discussions).
  local fields='[(.id|tostring), .updated_at, (.reason // ""), (.subject.title // ""), (.repository.full_name // ""), ((.subject.url // "") | sub("^https://api\\.github\\.com/repos/"; "https://github.com/"))] | @tsv'
  local filter
  if [[ -n "${since}" ]]; then
    filter=".[] | select(.updated_at > \$since) | ${fields}"
    printf '%s\n' "${body}" | jq -r --arg since "${since}" "${filter}"
  else
    filter=".[] | ${fields}"
    printf '%s\n' "${body}" | jq -r "${filter}"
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

  # Dedupe by thread id + updated_at.
  local emitted=0 id updated_at rest
  while IFS=$'\t' read -r id updated_at rest; do
    [[ -n "${id}" ]] || continue
    if [[ -f "${state_file}" ]] && grep -qxF "${id}"$'\t'"${updated_at}" "${state_file}"; then
      continue
    fi
    printf '%s\t%s\n' "${id}" "${updated_at}" >>"${state_file}"
    printf '%s\n' "${id}"$'\t'"${updated_at}"
    emitted=$((emitted + 1))
  done < <(fetch_notifications "${since}")

  printf '# new notifications: %d\n' "${emitted}" >&2
}

cmd_notify_push() {
  # The ntfy lane: every NEW notification becomes one ntfy message on the
  # topic URL in NTFY_URL. The topic URL is a credential (a long random
  # topic is the access control), so it is never printed, never logged and
  # never written to the state file.
  local since="" state_file="${state_dir}/notify-seen.tsv" topic_url="${NTFY_URL:-}"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --since) since="${2:-}"; shift 2 ;;
      --state-file) state_file="${2:-}"; shift 2 ;;
      --topic-url) topic_url="${2:-}"; shift 2 ;;
      *) die 2 "unknown option for notify-push: $1" ;;
    esac
  done

  [[ -n "${topic_url}" ]] || die 2 "notify-push requires NTFY_URL (the ntfy topic URL); a run with nowhere to push would fail silently"
  command -v curl >/dev/null 2>&1 || die 127 "curl not found in PATH"

  mkdir -p "$(dirname "${state_file}")"

  local pushed=0 id updated_at reason subject repo url
  while IFS=$'\t' read -r id updated_at reason subject repo url; do
    [[ -n "${id}" ]] || continue
    if [[ -f "${state_file}" ]] && grep -qxF "${id}"$'\t'"${updated_at}" "${state_file}"; then
      continue
    fi
    printf '%s\t%s\n' "${id}" "${updated_at}" >>"${state_file}"

    local title body
    title="GitHub: ${subject:-notification}"
    body="${repo:-unknown repo} — ${reason:-updated}
${url:-}"

    if curl -sS --max-time 15 \
      -H "Title: ${title}" \
      -H "Priority: default" \
      -H "Tags: github" \
      ${url:+-H "Click: ${url}"} \
      -d "${body}" \
      "${topic_url}" >/dev/null 2>&1; then
      pushed=$((pushed + 1))
    else
      # The dedupe entry is already written: the notification is not lost,
      # it is not retried. The failure is reported loudly instead.
      printf 'gh-harness: ntfy POST failed for thread %s (already marked as seen)\n' "${id}" >&2
    fi
  done < <(fetch_notifications "${since}")

  printf '# notifications pushed: %d\n' "${pushed}" >&2
}

acting_account() {
  # The login NAME of the credential in the active profile. Never the token.
  local login
  login="$(gh api user --jq .login 2>/dev/null)" || return 1
  [[ -n "${login}" ]] || return 1
  printf '%s\n' "${login}"
}

agent_token_path() {
  printf '%s' "${GH_AGENT_TOKEN_PATH:-${AGENT_TOKEN_PATH_DEFAULT}}"
}

agent_property_for() {
  # One record, one property per credential class.
  case "$1" in
    c1) printf '%s' "${GH_AGENT_TOKEN_PROPERTY_C1:-${AGENT_TOKEN_PROPERTY_C1}}" ;;
    c1a) printf '%s' "${GH_AGENT_TOKEN_PROPERTY_C1A:-${AGENT_TOKEN_PROPERTY_C1A}}" ;;
    c3) printf '%s' "${GH_AGENT_TOKEN_PROPERTY_C3:-${AGENT_TOKEN_PROPERTY_C3}}" ;;
    *) die 2 "unknown credential class: $1" ;;
  esac
}

resolve_agent_token() {
  # Reads one agent credential from OpenBao and returns it on stdout.
  # The value is captured by the caller into a variable and handed to the
  # child process as an env var; it is never logged and never printed by the
  # harness itself.
  local class="$1"
  local path property
  path="$(agent_token_path)"
  property="$(agent_property_for "${class}")"

  command -v bao >/dev/null 2>&1 || die 127 "bao (OpenBao CLI) not found in PATH"
  adopt_session_token
  # Explicit gate: before this, an unset token fell through to the read and sent
  # an unauthenticated request at the vault. Refuse first, name the fix.
  [[ -n "${BAO_TOKEN:-}" ]] \
    || die 2 "BAO_TOKEN is unset and no live session cache exists — one authorized pop-up: run 'mise run cluster:bao-session' (mints the 6h read-only child and caches it 0600) or 'eval \"\$(mise run bao:auth)\"' for a root token in this shell, then retry"

  local raw
  if ! raw="$(bao read -format=json "${path}" 2>/dev/null)"; then
    die 2 "cannot read property '${property}' from OpenBao (${path}) — the agent path has no keyring fallback. Check BAO_ADDR (${BAO_ADDR:-unset}) and BAO_TOKEN: run 'mise run cluster:bao-session' (one authorized pop-up, 6h read-only child cached 0600) or 'eval \"\$(mise run bao:auth)\"' for a root token in this shell. Connectivity first move is the declarative route: BAO_ADDR=https://bao.athanor.local (no port-forward needed). The manual forward is break-glass only, when the route itself is down: kubectl port-forward -n openbao svc/openbao-openbao 8200:8200"
  fi

  local value
  if ! value="$(printf '%s' "${raw}" | jq -er --arg p "${property}" '.data.data[$p] // empty' 2>/dev/null)"; then
    die 2 "property '${property}' not found in OpenBao (${path})"
  fi
  [[ -n "${value}" ]] || die 2 "property '${property}' is empty in OpenBao (${path})"
  printf '%s' "${value}"
}

materialize_agent_credential() {
  # Exactly one credential in play: an inherited env token is refused rather
  # than silently overridden.
  local class="$1"
  if [[ -n "${GH_TOKEN:-}" || -n "${GITHUB_TOKEN:-}" ]]; then
    die 2 "an env token (GH_TOKEN/GITHUB_TOKEN) is already set — unset it before asking for --credential ${class}, so exactly one credential is in play"
  fi
  local token
  if ! token="$(resolve_agent_token "${class}")"; then
    exit 2
  fi
  export GH_TOKEN="${token}"
  unset token
  credential_origin="OpenBao $(agent_token_path) property $(agent_property_for "${class}")"
  # The agent credential never lives in the keyring: the keyring slot belongs
  # to the human login for this (host, account) pair.
  profile_dir="${AGENT_PROFILE}"
  profile_name="agent"
}

default_credential_class() {
  # Agent-first default, per subcommand. `${2}` is the explicitly requested
  # profile, and `--profile human` is the explicit opt-in to the keyring path,
  # so it pins the human class even when the subcommand default is agent-side.
  local sub="$1" explicit_profile="${2:-}"
  if [[ "${explicit_profile}" == "human" ]]; then
    printf 'human'
    return 0
  fi
  case "${sub}" in
    notify-poll|notify-push) printf 'c3' ;;
    whoami|issue-new|run) printf 'c1a' ;;
    token) printf 'broker' ;;
    *) printf 'human' ;;
  esac
}

# ---- GitHub App Token Broker (T3) -------------------------------------------
# Mints short-lived installation tokens from the GitHub App private key.
# Usage: gh-harness --credential broker token --purpose <purpose> [--ttl <min>]
# Purpose table (deny-by-default): repo-metadata, labels, release-publish, mirror-sync

cmd_token() {
  [[ "${broker_mode}" -eq 1 ]] || die 2 "token requires --credential broker"

  local purpose="" ttl=30
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --purpose) purpose="${2:-}"; shift 2 ;;
      --purpose=*) purpose="${arg#--purpose=}"; shift ;;
      --ttl) ttl="${2:-}"; shift 2 ;;
      --ttl=*) ttl="${arg#--ttl=}"; shift ;;
      *) die 2 "unknown option for token: $1" ;;
    esac
  done

  [[ -n "${purpose}" ]] || die 2 "token requires --purpose <repo-metadata|labels|release-publish|mirror-sync>"

  # Purpose table: deny-by-default
  local perms=""
  case "${purpose}" in
    repo-metadata)
      [[ ${ttl} -le 15 ]] || die 2 "repo-metadata max TTL is 15 min"
      perms='"metadata":"read"'
      ;;
    labels)
      [[ ${ttl} -le 15 ]] || die 2 "labels max TTL is 15 min"
      perms='"issues":"write"'
      ;;
    release-publish)
      [[ ${ttl} -le 30 ]] || die 2 "release-publish max TTL is 30 min"
      perms='"contents":"write"'
      ;;
    mirror-sync)
      [[ ${ttl} -le 30 ]] || die 2 "mirror-sync max TTL is 30 min"
      perms='"contents":"read"'
      ;;
    *)
      die 2 "unknown purpose '${purpose}' — allowed: repo-metadata, labels, release-publish, mirror-sync"
      ;;
  esac

  # Read broker credentials from OpenBao
  local path="${GH_AGENT_TOKEN_PATH:-${BROKER_TOKEN_PATH_DEFAULT}}"
  command -v bao >/dev/null 2>&1 || die 127 "bao (OpenBao CLI) not found in PATH"
  adopt_session_token

  local raw
  if ! raw="$(bao read -format=json "${path}" 2>/dev/null)"; then
    die 2 "cannot read broker credentials from OpenBao (${path}) — check BAO_ADDR and BAO_TOKEN (run 'mise run cluster:bao-session' for the 6h read-only child, or eval \"\$(mise run bao:auth)\" for a root token). Connectivity first move is the declarative route (BAO_ADDR=https://bao.athanor.local); the manual port-forward is break-glass only"
  fi

  local private_key app_id installation_id
  private_key="$(printf '%s' "${raw}" | jq -er --arg p "${BROKER_PROPERTY_PRIVATE_KEY}" '.data.data[$p] // empty' 2>/dev/null)" || die 2 "private key not found in OpenBao (${path})"
  app_id="$(printf '%s' "${raw}" | jq -er --arg p "${BROKER_PROPERTY_APP_ID}" '.data.data[$p] // empty' 2>/dev/null)" || die 2 "app_id not found in OpenBao (${path})"
  installation_id="$(printf '%s' "${raw}" | jq -er --arg p "${BROKER_PROPERTY_INSTALLATION_ID}" '.data.data[$p] // empty' 2>/dev/null)" || die 2 "installation_id not found in OpenBao (${path})"

  [[ -n "${private_key}" ]] || die 2 "private key is empty in OpenBao (${path})"
  [[ -n "${app_id}" ]] || die 2 "app_id is empty in OpenBao (${path})"
  [[ -n "${installation_id}" ]] || die 2 "installation_id is empty in OpenBao (${path})"

  # Generate JWT (RS256)
  # GitHub requires JWT exp - iat <= 10 min (600s)
  # Use iat = now - 60s, exp = iat + 540s (9 min) for 60s clock skew buffer
  local now iat payload header signature jwt
  now="$(date +%s)"
  iat=$((now - 60))  # 60s in past for clock skew
  local jwt_exp=$((iat + 540))  # JWT exp max 9 min from iat (buffer 1 min)

  header='{"alg":"RS256","typ":"JWT"}'
  payload="{\"iat\":${iat},\"exp\":${jwt_exp},\"iss\":${app_id}}"

  # Base64URL encode (no padding)
  b64url() { openssl base64 -e -A | tr '+/' '-_' | tr -d '='; }
  header_b64="$(printf '%s' "${header}" | b64url)"
  payload_b64="$(printf '%s' "${payload}" | b64url)"
  signing_input="${header_b64}.${payload_b64}"

  # Sign with private key (PEM)
  signature="$(printf '%s' "${signing_input}" | openssl dgst -sha256 -sign <(printf '%s' "${private_key}") | b64url)"
  jwt="${signing_input}.${signature}"

  # Exchange JWT for installation token
  local token_response token
  token_response="$(curl -sS -X POST \
    -H "Authorization: Bearer ${jwt}" \
    -H "Accept: application/vnd.github+json" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "https://api.github.com/app/installations/${installation_id}/access_tokens" \
    -d "{\"permissions\":{${perms}}}" 2>/dev/null)" || die 1 "failed to request installation token from GitHub"

  token="$(printf '%s' "${token_response}" | jq -er '.token // empty' 2>/dev/null)" || die 1 "invalid response from GitHub: ${token_response}"
  [[ -n "${token}" ]] || die 1 "empty token in GitHub response"

  # Audit log (no token value)
  local fingerprint
  fingerprint="$(printf '%s' "${token}" | sha256sum | cut -c1-16)"
  printf 'gh-harness: broker issuance — purpose=%s ttl=%dmin app_id=%s installation_id=%s token_sha256=%s\n' \
    "${purpose}" "${ttl}" "${app_id}" "${installation_id}" "${fingerprint}" >&2

  # Output token ONCE to stdout for the caller to capture
  printf '%s\n' "${token}"
}

cmd_run() {
  # Run any gh command with the credential this invocation resolved.
  [[ $# -gt 0 ]] || die 2 "run requires a gh command (e.g. run api user)"
  exec gh "$@"
}

select_profile() {
  case "${1:-}" in
    human) profile_dir="${HUMAN_PROFILE}"; profile_name="human" ;;
    agent) profile_dir="${AGENT_PROFILE}"; profile_name="agent" ;;
    *) die 2 "unknown profile '${1}': expected 'human' or 'agent'" ;;
  esac
}

main() {
  # Global flags (--profile, --credential) may appear before OR after the
  # subcommand; the first non-flag argument is the subcommand and everything
  # else belongs to it.
  local rest=() arg sub="" explicit_profile="" cred_set=0
  while [[ $# -gt 0 ]]; do
    arg="$1"
    case "${arg}" in
      --profile) explicit_profile="${2:-}"; select_profile "${2:-}"; shift 2 ;;
      --profile=*) explicit_profile="${arg#--profile=}"; select_profile "${arg#--profile=}"; shift ;;
      --credential) credential_class="${2:-}"; cred_set=1; shift 2 ;;
      --credential=*) credential_class="${arg#--credential=}"; cred_set=1; shift ;;
      *)
        if [[ -z "${sub}" ]]; then
          sub="${arg}"
        else
          rest+=("${arg}")
        fi
        shift ;;
    esac
  done
  # Empty rest must expand to zero words: "${rest[@]:-}" yields one empty
  # argument, which every subcommand then rejects as an unknown option.
  if ((${#rest[@]} > 0)); then
    set -- "${rest[@]}"
  else
    set --
  fi

  # Agent-first: with no --credential the subcommand decides (see
  # default_credential_class). Nothing here can wander into the keyring by
  # omission — `human` has to be asked for by name.
  if [[ "${cred_set}" -eq 0 ]]; then
    credential_class="$(default_credential_class "${sub}" "${explicit_profile}")"
  elif [[ "${explicit_profile}" == "human" && "${credential_class}" != "human" ]]; then
    die 2 "--profile human conflicts with --credential ${credential_class}: the human profile is the keyring path, and ${credential_class} materializes from OpenBao with the agent profile forced"
  fi

  # The credential class is resolved BEFORE the preflight: materializing the
  # agent credential forces the agent profile, and the preflight's rules are
  # about the pair (credential, profile).
  case "${credential_class}" in
    human) ;;
    c1|c1a|c3) materialize_agent_credential "${credential_class}" ;;
    broker) broker_mode=1 ;;
    *) die 2 "unknown credential class '${credential_class}': expected human, c1, c1a, c3 or broker" ;;
  esac

  case "${sub}" in
    whoami) preflight; cmd_whoami "$@" ;;
    issue-new) preflight; cmd_issue_new "$@" ;;
    notify-poll) preflight; cmd_notify_poll "$@" ;;
    notify-push) preflight; cmd_notify_push "$@" ;;
    token) preflight; cmd_token "$@" ;;
    run) preflight; cmd_run "$@" ;;
    ""|-h|--help|help) usage ;;
    *) usage; die 2 "unknown subcommand: ${sub}" ;;
  esac
}

main "$@"
