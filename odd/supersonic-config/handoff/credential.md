# Handoff: Supersonic/Navidrome credential (T5, S6)

Feature doc: `odd/tasks/supersonic-config.md`.
Branch: `feat/supersonic-config`; no other worktree touched, no merge, no push.

## Action taken (2026-11-22)

- Generated username `nd-ae8reqj1lm` locally (Python `secrets`) and a 32-character password with `keepassxc-cli add -g -L 32 -l -U -n -s --every-group --exclude-similar`.
- Stored both in the KeePassXC **machine DB** `~/.config/keepassxc/machine.kdbx` (keyfile `~/.config/keepassxc/machine.keyx`, `--no-password`, no D-Bus) under entry `navidrome-supersonic`, with URL `http://navidrome.athanor.local`.
- Verified by attribute reads only: `UserName` matches, `Password` length is 32 bytes. The password value was never printed, passed as an argument, or written into the repo.

## Config wiring

- `config/host/supersonic/settings.spec.json` now declares `Servers[0].Username = "nd-ae8reqj1lm"` (non-secret) and records in `_not_declared` that no password field exists in v0.22.1.
- `docs/guides/supersonic-config.md` documents the KeePassXC entry and the human-side retrieval command; it states the single unavoidable UI paste (Supersonic OS keyring) and that the agent cannot write that keyring.

## Boundary

No Vaultwarden/API ceremony (no `bw`/`rbw` installed; operator chose KeePassXC only). No other worktree modified or merged. No Navidrome user was created on the live cluster — that remains a post-merge human step using this credential at first admin login.
