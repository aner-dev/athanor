# TIL: an agent shell cannot sign when pinentry fails silently

Date: 2026-10-22. From the signed-commit flow used on the `fix/known-red-baseline` branch.

## What you see

A commit from an agent shell dies with:

```
PINENTRY_LAUNCHED … gtk2 1.3.3 … :0
gpg: signing failed: No passphrase given
```

No window opens, no error reaches the caller, and `gpg-agent` stays alive. The 12 h cache had
expired, so the symptom reads as "the passphrase is wrong" — it is not. `git commit` reports only
that the signature failed, never why.

The chain on this host:

- `git config user.signingkey` points at an **encryption subkey** (`…FDF7C3AA`). GnuPG resolves it
  to the primary ed25519 key (`…2C86EA98`) and signs with that. The indirection is harmless, but it
  means listing the configured subkey does not show the key that actually signs.
- `/usr/bin/pinentry` is a Debian **wrapper** that probes backends with `ldd`. It prefers
  `pinentry-gnome3`, which is broken here (`libgcr-base-3.so.1` missing), then falls back to
  `pinentry-gtk` 1.3.3 — which launches against `:0` and returns an empty PIN.
- `gpg-agent` runs `--daemon`, reparented to init, so the pinentry stderr that would explain the
  empty PIN is detached. The caller only ever sees `No passphrase given`.
- `DBUS_SESSION_BUS_ADDRESS` in the agent shell points at a sandbox bus under `/tmp`, not
  `/run/user/1000/bus`: another reason not to make a portal backend load-bearing.

## Why

Signing is a human-owned secret operation, and a broken pinentry fails by **silence**, not with a
prompt. An agent that reacts by disabling `commit.gpgsign`, switching to loopback with a stored
passphrase, or writing the passphrase to a file turns a cosmetic prompt problem into a
secret-handling violation. The invariant: **the human unlocks, the agent signs.**

## Next time

- Pin the backend that provably works: `pinentry-program /usr/bin/pinentry-gtk` in
  `~/.gnupg/gpg-agent.conf`, then `gpgconf --reload gpg-agent`. Do not install a library to
  resurrect a portal backend the sandbox cannot reach.
- Warm the cache from the **human's** terminal with `~/.local/bin/gpg-unlock` (key via `-u` or
  `GPG_UNLOCK_KEY`); the agent then signs from the 12 h cache.
- Prove the chain without committing: `gpg --local-user <signing key> --detach-sign --yes
  -o /tmp/t.sig /tmp/t`, then check for `G` in `git log --format='%h %G?'`.
- If it recurs, inspect the backend (`gpgconf --show-programs`, `/usr/bin/pinentry --version`)
  before suspecting the passphrase.
