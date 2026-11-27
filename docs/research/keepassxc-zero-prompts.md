# KeePassXC zero-prompt plan (executes in `~/sysadmin`, not here)

Goal: agent vault access without per-command dialogs. Decided 2026-11-09:
tactical = `vault-batch` skill (this repo, done); strategic = keyfile path
below (sysadmin repo, human-driven). Fallback = `ConfirmAccessItem=false` on
a machine-only group. Rejected: persistent D-Bus client (build+maintain),
"Allow always" (broken upstream), raising idle-lock (wrong prompt type).

## Why batching is not enough

Every `secret-tool lookup` opens a new D-Bus connection and KeePassXC
authorizes per connection (`keepassxreboot/keepassxc#7464`, fix PR #13610
still draft: "an authorization lives only as long as the DBus connection").
Unlock idle-timeout skips only the *unlock* prompt, never the *access* one.
So batching caps the cost at 1 pop-up per vault-touching call — the floor
below that needs no-D-Bus or no-confirmation.

## Option 1 (recommended): `keepassxc-cli` + machine-only DB

1. New database `machine.kdbx`, **keyfile-only** (no password), keyfile at
   `~/.config/keepassxc/machine.keyx` (0600), both chezmoi-managed.
   Personal DB untouched.
2. Move ONLY machine entries there (OpenBao root token + any agent credential
   currently triggering dialogs). Nothing personal, ever.
3. Point `bao:auth` at it: `keepassxc-cli show -s --key-file <keyfile>
   machine.kdbx 'openbao root token'` (secret to stdout once, for the calling
   process — same contract as `secret-tool`, minus D-Bus).
4. Migrate agent call sites from `secret-tool lookup` to the cli form;
   keep the one-lookup-per-call batching rule (`vault-batch` skill).
5. Verify: `unset BAO_TOKEN; eval "$(mise run bao:auth)" && echo OK` from a
   fresh non-interactive shell with KeePassXC closed — expect zero dialogs.

## Option 2 (fallback): `ConfirmAccessItem=false`, scoped

- In chezmoi `keepassxc.ini`: `[FdoSecrets] ConfirmAccessItem=false`, with
  exposure limited to the machine-only group. Zero prompts, but ANY local
  process reads exposed entries silently. Never with personal entries
  exposed. Never edit the ini with KeePassXC open (QSettings overwrites).

## What NOT to do

- Machine entries in the personal DB + confirm off (silent read of everything).
- `~/.vault-token` or exported `BAO_TOKEN` in rc files (ambient root credential).
- Marking this done without the fresh-shell zero-dialog proof in step 5.
