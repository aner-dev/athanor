# Agent Privileged Ceremonies

How privileged operations (anything that touches a root token, a recovery
share, or a host-plane credential) are executed: the agent runs, the human
gates. A human relay — agent dictates commands, human pastes, agent reads
output back — is the defect this convention exists to remove (witness: the
PR #402 incident, ~40 minutes of relay resolved in four commands once the
agent was authorized to execute; see §8).

## 1. Execute, don't relay

Default: the agent executes the whole ceremony in as few shells as possible
and the human only gates (KeePassXC allow/deny, ack, GUI-held values). Relay
is reserved for steps that are intrinsically human-lane: typing a value only
a human holds, or a GUI confirmation no CLI can perform.

Before running, the agent states the pre-brief in one message: what it will
run, how many KeePassXC pop-ups to expect, and what each approval means. A
dismissed dialog is the denial — never re-prompt, never route around it.

## 2. One shell per ceremony

Fresh agent processes never inherit environment, so every ceremony is one
shell call: authenticate once, then run every step in the same process.

```sh
eval "$(mise run bao:auth)" && mise run bao:verify && <the actual work>
```

Never run `mise run bao:auth` bare (its stdout carries the export with the
secret). Never pipe the unlock eval either: `eval "$(mise run bao:auth)" | tail`
runs the eval in a pipeline subshell and the export dies with it — the next
command sees `BAO_TOKEN` unset and the failure reads exactly like a harness
or D-Bus defect (measured 2026-11-28, again 2026-11-29). Run the eval bare in
the same shell that consumes it and verify presence with `[ -n "${BAO_TOKEN:-}" ]`,
never by printing a value. Never store the token in a file, rc, or argv — environment only,
process-scoped, unset when done.

## 3. Shape-only outputs

Verification compares shapes, never values. Safe to show: exit codes, byte/line
counts, key names, label lists, accessors, truncated digests (16 hex chars),
boolean verdicts (`AUTH_SHAPE=OK`). Never shown: token values, share values,
passwords, OTPs, full `token lookup` output (it prints the token in `id` —
always use `-field=<name>`), full entry dumps.

Reference check: `mise run bao:verify` (exit 0 healthy with accessor,
policies, ttl; exit 1 naming the failure class: empty, dump, or stale).

## 4. Transport without printing

- Prefer the TTY prompt over argv (history survives argv, not keystrokes).
- For byte-exact input, pipe: `... | <cmd> -` where the tool reads the key
  from stdin (verified: `bao operator generate-root`, `rotate-keys`).
- Never copy secrets line-by-line out of rendered terminal text: extract with
  `secret-tool lookup <title> | sed -n '<N>p' | awk '{print $NF}'` and pipe in.
- File handoffs land in `0600` files, are read by the human owner only, and
  are shredded after a green verification — never before (verify-before-shred).
- Clear scrollback and clipboard after any ceremony that displayed or handled
  material, even incidentally.

## 5. Machine DB first, D-Bus as fallback

The keyfile-only machine DB (`~/.config/keepassxc/machine.{kdbx,keyx}`,
`keepassxc-cli show -a Password -s --no-password`) is the zero-dialog path:
no D-Bus, no per-call prompt. `secret-tool lookup` is the fallback while the
machine DB is missing or stale — and it prompts per call, so batch all vault
reads into the single shell that already authenticated.

Stale-machine-DB diagnosis (no values involved): shape check passes (single
value, no dump markers) but live lookup 403s → the stored value is not a
currently valid token → reprovision the entry, don't debug the network. See
the bao-operator skill for the full triage.

## 6. Quorum operations

`generate-root` and `rotate-keys` verify the same quorum; a mixed or lost
share set blocks both, and neither can bootstrap the other. Verified
2026-11-12: a valid root can mint its own replacement directly
(`bao token create -policy=root -orphan` yields `duration ∞`, non-renewable),
which needs no quorum at all. Order that day: mint to 0600 file → human
stores in KeePassXC + machine DB → verify new accessor zero-dialog → revoke
the old root by accessor → shred. Full protocol (including mixed-set
diagnosis: per-submit status, fresh nonce per round, `1/3` proves nothing,
three third-share failures against one verified pair = mixed set) lives in
the bao-operator skill.

## 7. Upstream note (proposal only, not implemented here)

The session safety policy blocks value-returning paths (correct) but has no
carve-out for shape-only diagnostics (`status`, `-field=accessor`, byte
counts), which pushes legitimate diagnosis into human relay. Suggested
upstream: an allowlist for read-only shape-only subcommands. This repo
implements nothing of that; the repo-side answer is `bao:verify` (§3).

## 8. Witness

PR #402 session, 2026-11-12: `-a Password` fix, exposed-root rotation,
mixed-set triage, root-mints-root recovery, label correction. Preserved in
`odd/tasks/fix-openbao-keepassxc-followup.md` and the feature doc
`odd/tasks/agent-privileged-ceremonies.md`.
