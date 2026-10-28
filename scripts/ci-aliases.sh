# ci-aliases — shell aliases for the Forgejo CI self-healing loop.
#
# Source-only file (not executable):
#   zsh:  source ./scripts/ci-aliases.sh
#   bash: source ./scripts/ci-aliases.sh
# Assumes ./scripts is reachable; aliases resolve the repo root via git.
#
# Aliases:
#   ciwatch   poll latest run until conclusion (read-only)
#   cilogs    fetch latest failed job logs (read-only)
#   cirerun   DRY-RUN re-run of failed jobs (prints command, touches nothing)
#   cirerun1  live re-run, attempt 1 of 2 (mutates CI state)
#   cirerun2  live re-run, attempt 2 of 2 (mutates CI state; last allowed)

# shellcheck shell=sh
# shellcheck disable=SC2142

alias ciwatch='sh "$(git rev-parse --show-toplevel)/scripts/ci-watch.sh" --latest'
alias cilogs='sh "$(git rev-parse --show-toplevel)/scripts/ci-logs.sh" --latest --job-index 0'
alias cirerun='sh "$(git rev-parse --show-toplevel)/scripts/ci-rerun-failed.sh" --latest --dry-run'
alias cirerun1='sh "$(git rev-parse --show-toplevel)/scripts/ci-rerun-failed.sh" --latest --attempt 1 --live'
alias cirerun2='sh "$(git rev-parse --show-toplevel)/scripts/ci-rerun-failed.sh" --latest --attempt 2 --live'
