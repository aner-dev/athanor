---
name: keepassxc-cli
description: >
  KeePassXC CLI operator for the athanor homelab — read and update entries
  through the keyfile-only machine DB or D-Bus without leaking values. Use
  when a task touches `keepassxc-cli show/edit`, `machine.kdbx`
  provisioning, or blind-prompt entry updates.
license: Apache-2.0
---

# KeePassXC CLI

`keepassxc-cli` is how agents and humans reach KeePassXC entries from a shell.
Two planes: the keyfile-only machine DB (`~/.config/keepassxc/machine.kdbx`
plus `machine.keyx`, opened with `--no-password`, no D-Bus, no prompt) and
the human DB over D-Bus (`secret-tool lookup`, which prompts per call). Flag
claims below are verified against keepassxc-cli 2.8.0 `--help`, not memory.

## Attested commands (nothing else is covered here)

- `show -a <attr> -s --no-password --key-file <keyfile> <db> '<entry>'` —
  `-a/--attributes` selects which attribute prints (repeatable, one line per
  attribute); without `-a`, `show` dumps the whole entry. `-s/--show-protected`
  reveals protected values in clear text. Always pass `-a Password` when only
  the secret is needed: a full dump stored in a token variable breaks
  consumers (measured 2026-11-12: multiline `BAO_TOKEN` rejected with 403).
- `edit --no-password --key-file <keyfile> <db> '<entry>' -p` — `-p`
  prompts for the new password without echo. The prompt also consumes piped
  stdin (verified: byte-exact pipe writes land correctly, no TTY required).
  There is no safe password-on-command-line flag by design — never invent one.
- `search --no-password --key-file <keyfile> <db> '<term>'` — find entries by
  title (names only, safe to show). There is no `locate` subcommand in 2.8.0.
- `ls --no-password --key-file <keyfile> <db> ['Group/']` — list entries and
  groups, including `Recycle Bin/`. A duplicate title in trash confuses
  title-based `show`/`edit` — rule that out before blaming the value.

## Rules

- Values never transit stdout, stderr, argv, chat, or transcripts: extract
  byte-exact with
  `secret-tool lookup <title> | sed -n '<N>p' | awk '{print $NF}'` and pipe in;
  verify with byte counts and prefix classes only.
- Never copy secret lines out of rendered terminal text: trailing spaces and
  cut characters are invisible and break secret verification (measured
  2026-11-12: three failed quorum rounds from hand copy).
- Machine DB first, D-Bus fallback — the same split `bao:auth` implements.
  The old-keyfile-format warning is cosmetic (regenerate out-of-band).

## Pointers

- `.agents/skills/bao-operator/SKILL.md` — the ceremony HOW that consumes this.
- `.agents/skills/vault-batch/SKILL.md` — one lookup per shell batching.
- `docs/conventions/agent-privileged-ceremonies.md` — the execution model.
