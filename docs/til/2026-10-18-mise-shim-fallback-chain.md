# TIL: a dangling mise shim falls through to the next binary on PATH

- **Date:** 2026-10-18
- **Context:** `gentle-shell` and `pi` stopped working immediately after `gsh upgrade`, with an error that blamed mise.

## What confused me

`gentle-shell` had run fine for months while its mise shim was already orphaned. It broke the instant an unrelated command — `npm uninstall -g gentle-pi`, run by the gentle-shell installer — removed a *different* binary: the one mise had been silently falling through to.

```sh
$ ~/.local/share/mise/shims/gentle-shell --version
mise ERROR No version is set for shim: gentle-shell
Set a global default version with one of the following:
mise use -g npm:gentle-pi@3.7.0
```

The suggestion points at `npm:gentle-pi`, a package deliberately abandoned months earlier. Nothing in the message names the real trigger.

## Root cause

A mise shim is a symlink to the mise binary; mise resolves which tool it stands for from your config. When it cannot resolve one it does **not** fail — it falls through to the next same-named binary on `PATH` (`__MISE_SHIM_FALLBACK_CHAIN`). Two consequences:

- The shim keeps "working" as long as something else on `PATH` supplies that name, so an orphaned shim is invisible.
- Delete the fallback and the shim hard-fails, blaming mise instead of the change that removed the fallback.

Orphans are born when a tool is removed from `mise.toml` without being uninstalled. `mise ls` shows them as rows with an empty config-file column, and they keep generating shims.

## What to do next time

1. When a shim errors, check `whence -a <cmd>` (zsh) for a same-named binary later on `PATH` — that is the hidden fallback, not the real command.
2. Fix the root cause, not the shim: `mise uninstall --all <tool>` removes the install and its shims. `mise reshim` alone does **not** clean orphans.
3. Audit with `mise ls` and look for rows with no config-file column.
