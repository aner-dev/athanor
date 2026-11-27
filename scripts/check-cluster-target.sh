#!/usr/bin/env bash
# check-cluster-target — SIGNAL for cluster mutation verbs with no declared target.
#
# WHAT IT ASKS
#   A command that MUTATES a cluster (`kubectl apply|delete|patch|scale|create`,
#   `flux reconcile|suspend`, `helm upgrade|install|uninstall`) must say which
#   cluster it means. Since odd/tasks/mise-cluster-target.md removed the global
#   `[env] KUBECONFIG` from mise.toml (S2), an undeclared verb resolves its
#   target from the environment — whatever the calling shell pointed at, the
#   live cluster included. That is the near miss measured 2026-11-16 (L2).
#   The per-task edits (T2) and the shared guard (T3) cover today's files; this
#   check is the durable half, because it covers the file nobody has written yet.
#
# WHAT COUNTS AS "DECLARED" (one hit per file: its first mutation verb)
#   task KUBECONFIG  mise.toml gives this task its own `[tasks."<name>".env]`
#                    KUBECONFIG — the declaration T2 introduced. Anchored on the
#                    exact task name: `flux:logs` declaring a kubeconfig never
#                    covers an undeclared `flux:other`.
#   guard            the file calls scripts/cluster-target-guard.sh, so the
#                    declared target is verified before anything runs (T3/S3).
#   lane             mise/tasks/k3d/* targets by cluster NAME by construction,
#                    never by kubeconfig — `k3d/down` in the task doc.
#   lane export      the script pins its own kubeconfig (`export KUBECONFIG=…`)
#                    inside its process before it runs anything, as k3d/* does.
#   tofu provider    a *.tf that pins `configuration_aliases` — an explicit
#                    provider configuration, not an ambient target.
#   dry-run client   the kubectl invocation carries `--dry-run=client`: it
#                    renders locally and reaches no API server (the reasoning
#                    recorded at mise/tasks/cluster/rotate-unseal:22-27).
#
# WHAT IS NOT CODE (never counted, however often it says the word)
#   comment lines, `#MISE description=` help text, `echo`/`printf`/`log`/`die`/
#   `warn`/`err` output lines, heredoc bodies, and `mise run <task>` lines (the
#   verb belongs to the task, whose declaration the first rule checks).
#
# BASELINE DISCIPLINE (docs/conventions/ci-workflow-standard.md)
#   This is a SIGNAL: it never blocks a PR (see .forgejo/workflows/pr-gate.yaml,
#   job `cluster-target-signal`). The baseline is recorded anyway because it is
#   the promotion condition — GATE only on a sustained streak of "NEW 0, stale
#   0" against scripts/check-cluster-target-baseline.txt. A STALE entry is also a
#   failure: a hit that got declared or deleted must shrink the baseline, or the
#   baseline is permanent amnesty.
#
# Usage:
#   scripts/check-cluster-target.sh                  # compare with the baseline
#   scripts/check-cluster-target.sh --list           # every hit, baseline ignored
#   scripts/check-cluster-target.sh --update-baseline
#   scripts/check-cluster-target.sh --baseline FILE  # compare with another file
#
# Exit: 0 = no NEW hits and no stale baseline entries
#       1 = NEW and/or stale hits, or no baseline recorded
#       2 = usage error
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
GUARD_HELPER="scripts/cluster-target-guard.sh"
BASELINE="${REPO_ROOT}/scripts/check-cluster-target-baseline.txt"
BUDGET="${CLUSTER_TARGET_BUDGET:-2000}"   # lines; a huge file is skipped, reported

mode="check"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --list) mode="list" ;;
    --update-baseline) mode="update" ;;
    --baseline)
      [ "$#" -ge 2 ] || { echo "check-cluster-target: --baseline needs a file" >&2; exit 2; }
      BASELINE="$2"; shift ;;
    --baseline=*) BASELINE="${1#*=}" ;;
    -h | --help)
      sed -n '2,/^set -/p' "${BASH_SOURCE[0]}" | sed '$d' | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *)
      echo "check-cluster-target: unknown argument $1" >&2
      exit 2 ;;
  esac
  shift
done

cd "${REPO_ROOT}" || exit 2

hits="$(mktemp)"
skipped="$(mktemp)"
trap 'rm -f "${hits}" "${skipped}"' EXIT

# --------------------------------------------------------------------- rules

# mise_task_name <path> — `mise/tasks/cluster/rotate-unseal` ->
# `cluster:rotate-unseal`, `mise/tasks/k3d/up` -> `k3d:up`: the key mise.toml
# uses for `[tasks."<name>".env]`.
mise_task_name() {
  printf '%s' "$1" | sed 's|^mise/tasks/||; s|/|:|g'
}

# task_declares_target <task-name> — does mise.toml give this task its own
# KUBECONFIG? Anchored on the exact task name, so one task's declaration cannot
# cover another's omission.
task_declares_target() {
  [ -f mise.toml ] || return 1
  awk -v task="$1" '
    $0 == "[tasks.\"" task "\".env]" { inenv = 1; next }
    /^\[/                            { inenv = 0 }
    inenv && /KUBECONFIG[[:space:]]*=/ { found = 1 }
    END { exit(found ? 0 : 1) }
  ' mise.toml
}

# declaration_reason <relpath> <file> — prints the declaration that covers the
# file, or nothing. Empty means "undeclared": report it.
declaration_reason() {
  local rel="$1" file="$2"
  case "$rel" in
    mise/tasks/*)
      if task_declares_target "$(mise_task_name "$rel")"; then
        printf 'task KUBECONFIG'
        return 0
      fi
      ;;
  esac
  if grep -qF "${GUARD_HELPER}" "$file" 2>/dev/null; then
    printf 'guard'
    return 0
  fi
  case "$rel" in
    mise/tasks/k3d/*) printf 'lane'; return 0 ;;
  esac
  if grep -qE '^[[:space:]]*export[[:space:]]+KUBECONFIG=' "$file" 2>/dev/null; then
    printf 'lane export'
    return 0
  fi
  case "$rel" in
    *.tf)
      if grep -qE '^[[:space:]]*configuration_aliases' "$file" 2>/dev/null; then
        printf 'tofu provider'
        return 0
      fi
      ;;
  esac
  return 1
}

# mutations <file> — every line of real code that carries a mutation verb, as
# `lineno<TAB>line`. awk decides what is code, in one pass, so a mention in a
# comment, in help text, in an echo or inside a heredoc is never a hit.
mutations() {
  # The program is ONE single-quoted argument, so bash never expands the awk
  # field references ($0, NR). A heredoc body — from `<<TAG` to the TAG alone
  # on a line — is dropped before the verb test, which is what keeps the
  # prompt text of `kubectl ... <<EOF` samples out of the report.
  awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    function emit(n, s) {
      t = trim(s)
      if (t == "") return
      if (t ~ /^#/) return                                        # comment / help
      if (t ~ /^(echo|printf|log|die|warn|err)([ \t(]|$)/) return  # output text
      if (t ~ /--dry-run=client/) return                          # local-only render (logical line)
      if (t ~ /(kubectl[ \t]+(apply|delete|patch|scale|create)|flux[ \t]+(reconcile|suspend)|helm[ \t]+(upgrade|install|uninstall))/) {
        print n "\t" s
      }
    }
    {
      if (inhd == 1) { if (trim($0) == h) inhd = 0; next }
      if (buf == "") start = NR
      line = $0
      if (line ~ /\\[ \t]*$/) { sub(/\\[ \t]*$/, " ", line); buf = buf line; next }
      buf = buf line
      if (match(buf, /<<-?["\047]?[A-Za-z_][A-Za-z0-9_]*["\047]?/)) {
        h = substr(buf, RSTART, RLENGTH)
        sub(/^<<-?/, "", h)
        gsub(/["\047]/, "", h)
        inhd = 1
        buf = ""
        next
      }
      emit(start, buf)
      buf = ""
    }
    END { if (buf != "") emit(start, buf) }
  ' "$1"
}

# ------------------------------------------------------------------- collect
# One hit per file: the first undeclared mutation verb in it, at its real line
# number — `file:line` is the reportable unit, the reviewer opens the line.
mapfile -t files < <(find scripts mise/tasks -type f 2>/dev/null | sort)

: >"${hits}"
: >"${skipped}"
for f in "${files[@]}"; do
  rel="${f#./}"
  case "$rel" in
    scripts/doc-links.baseline | scripts/check-cluster-target-baseline.txt) continue ;;
  esac
  lines="$(wc -l <"$f" 2>/dev/null | tr -d ' ')"
  [ -n "$lines" ] || continue
  if [ "${lines:-0}" -gt "$BUDGET" ]; then
    printf '%s\t%s line(s), over the %s-line budget\n' "$rel" "$lines" "$BUDGET" >>"${skipped}"
    continue
  fi

  # A NUL byte anywhere in the file means binary (the trailing-newline check
  # would also miss a file whose first 512 bytes are plain text). `tr -d '\0'`
  # and compare byte counts: a text file loses nothing.
  raw="$(wc -c <"$f" 2>/dev/null | tr -d ' ')"
  clean="$(tr -d '\0' <"$f" 2>/dev/null | wc -c | tr -d ' ')"
  [ "${raw:-1}" = "${clean:-0}" ] || continue

  first="$(mutations "$f" | head -1)"
  [ -n "$first" ] || continue    # no mutation verb in code at all

  ln="${first%%$'\t'*}"
  verb="$(printf '%s' "${first#*$'\t'}" |
    grep -oE 'kubectl[ \t]+(apply|delete|patch|scale|create)|flux[ \t]+(reconcile|suspend)|helm[ \t]+(upgrade|install|uninstall)' |
    head -1 | tr -s ' \t' ' ')"

  # Every hit is reported as `file:line` — declared or not. For a declared file
  # the line is the first mutation verb; the reason column says WHY it is
  # covered, so --list is the readable inventory and the baseline is line-based.
  reason="$(declaration_reason "$rel" "$f")" || reason=""
  if [ -n "$reason" ]; then
    printf '%s:%s\tdeclared\t%s\n' "$rel" "$ln" "$reason" >>"${hits}"
    continue
  fi

  printf '%s:%s\tundeclared\t%s\n' "$rel" "$ln" "${verb:-cluster verb}" >>"${hits}"
  verb="$(printf '%s' "${first#*$'\t'}" |
    grep -oE 'kubectl[ \t]+(apply|delete|patch|scale|create)|flux[ \t]+(reconcile|suspend)|helm[ \t]+(upgrade|install|uninstall)' |
    head -1 | tr -s ' \t' ' ')"
  printf '%s:%s\tundeclared\t%s\n' "$rel" "$ln" "${verb:-cluster verb}" >>"${hits}"
done

sort -u -o "${hits}" "${hits}"
total="$(wc -l <"${hits}" | tr -d ' ')"
undeclared="$(awk -F'\t' '$2 == "undeclared"' "${hits}" | wc -l | tr -d ' ')"

if [ -s "${skipped}" ]; then
  echo "check-cluster-target: SKIPPED (over budget, review by hand):" >&2
  sed 's/^/  /' "${skipped}" >&2
fi

# ---------------------------------------------------------------- reporting
if [ "${mode}" = "list" ]; then
  echo "check-cluster-target: ${total} file(s) with a cluster mutation verb (baseline ignored)"
  sed 's/^/  /; s/\t/  ->  /g' "${hits}"
  exit 0
fi

if [ "${mode}" = "update" ]; then
  cp "${hits}" "${BASELINE}"
  echo "check-cluster-target: baseline updated with ${total} file(s) -> ${BASELINE#"${REPO_ROOT}/"}"
  exit 0
fi

if [ ! -f "${BASELINE}" ]; then
  echo "check-cluster-target: no baseline at ${BASELINE#"${REPO_ROOT}/"}; record one with --update-baseline" >&2
  exit 1
fi

new_file="$(mktemp)"
stale_file="$(mktemp)"
base_file="$(mktemp)"
trap 'rm -f "${hits}" "${skipped}" "${new_file}" "${stale_file}" "${base_file}"' EXIT

# The identity of a hit is its `file:line` column; the reason/verb columns are
# descriptive and may be reworded without moving the baseline.
cut -f1 "${BASELINE}" | sort -u >"${base_file}"
cut -f1 "${hits}" | sort -u >"${hits}.ids"
comm -23 "${hits}.ids" "${base_file}" >"${new_file}"
comm -13 "${hits}.ids" "${base_file}" >"${stale_file}"

new_count="$(wc -l <"${new_file}" | tr -d ' ')"
stale_count="$(wc -l <"${stale_file}" | tr -d ' ')"
base_count="$(wc -l <"${base_file}" | tr -d ' ')"

echo "check-cluster-target: ${total} file(s) with a mutation verb | undeclared ${undeclared} | baseline ${base_count} | NEW ${new_count} | stale ${stale_count}"

status=0
if [ "${new_count}" -gt 0 ]; then
  echo
  echo "NEW — a mutation verb with no declared cluster target:"
  while IFS= read -r id; do
    printf '  %s\n' "$(grep -F "${id}"$'\t' "${hits}" | head -1 | sed 's/\t/  ->  /')"
  done <"${new_file}"
  echo "  declare it: [tasks.\"<name>\".env] KUBECONFIG, or ${GUARD_HELPER} --expect <target>"
  status=1
fi
if [ "${stale_count}" -gt 0 ]; then
  echo
  echo "STALE baseline entries (the verb is gone or now declared — shrink the baseline):"
  sed 's/^/  /' "${stale_file}"
  status=1
fi
if [ "${status}" -eq 0 ]; then
  echo "PASS: no new undeclared cluster verb; no stale baseline entries"
fi
exit "${status}"