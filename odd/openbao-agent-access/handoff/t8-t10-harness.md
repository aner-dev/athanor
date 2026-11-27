# Handoff T8-T10 — gh-harness agent-first (worker mwdzisy5-2-94fg)

S9 + S11. Agent path OpenBao-only by default; keyring explicit-only.

Changes:
- `scripts/gh-harness.sh`: `default_credential_class()` per subcommand (whoami/issue-new/run → c1a, notify-* → c3, token → broker); `--profile human` pins human; conflict guard; OpenBao failure dies naming `secret/data/host/agent/gh` + property; `credential_origin` line; draft hints harness-prefixed; broker skips gh-profile preflight; `cmd_token` die escaping fixed (`\$(mise run bao:auth)`).
- `mise/tasks/system/gh-*`: whoami/issue-new → `--credential ${GH_CREDENTIAL_CLASS:-c1a}`; notify-* → `--credential c3`; gh-token via `eval "$(mise run bao:auth)"` when BAO_TOKEN unset.
- `docs/guides/github-credentials-runbook.md`: agent-first defaults, no secret-tool, harness forms.

Checks: bash -n 7/7, diff-check clean, check-odd-plan PASS (at worker time), rg secret-tool 0 hits in gh route, closed-port probes exit 2 naming record+property.

Risk CRÍTICO: pre-existing unescaped `$(mise run bao:auth)` in `cmd_token` die interpoló el root token en el transcript del worker durante la probe; escaping corregido y re-verificado con stub; tratar ese root como comprometido — rotación pendiente (ceremonia humana).
